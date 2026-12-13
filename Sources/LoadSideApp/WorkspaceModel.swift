import AppKit
import Foundation
import LoadSideCore
import SwiftUI
import UniformTypeIdentifiers

enum ProfileInspection: Sendable {
    case inspecting
    case valid(ProvisioningProfile)
    case invalid(message: String, recovery: String)
}

@MainActor
final class WorkspaceModel: ObservableObject {
    typealias ProfileInspector = @Sendable (URL) async throws -> ProvisioningProfile

    @Published var section: AppSection = .workspace
    @Published var jobMode: JobMode = .sign {
        didSet { if oldValue != jobMode, !isRunning { activeJobID = nil } }
    }
    let localLibrary: LocalLibraryModel
    let disclosurePreferences: DisclosurePreferences
    @Published var ipa: URL? {
        didSet {
            if !isRunning { activeJobID = nil }
            refreshIPAInspection()
        }
    }
    @Published var certificate: URL? {
        didSet {
            // A session password belongs to the selected identity. Never carry it
            // into a different certificate or a later save-profile operation.
            if certificate != oldValue { password = "" }
            if !applyingSavedSelection { invalidateSavedSelection() }
        }
    }
    @Published var password = ""
    @Published var profiles: [URL] = [] {
        didSet {
            refreshProfiles(reinspect: applyingSavedSelection)
            if !applyingSavedSelection { invalidateSavedSelection() }
        }
    }
    @Published private(set) var profileInspections: [URL: ProfileInspection] = [:]
    @Published var injections: [URL] = []
    @Published var bundleIdentifier = "" { didSet { refreshIdentifierSuggestion() } }
    @Published var identifierPolicy: BundleIdentifierPolicy = .preserve { didSet { refreshIdentifierSuggestion() } }
    @Published private(set) var ipaInspection: IPAInspection?
    @Published private(set) var isInspectingIPA = false
    @Published private(set) var ipaInspectionError: String?
    @Published private(set) var ipaInspectionRecovery: String?
    @Published private(set) var identifierSuggestion: BundleIdentifierSuggestion?
    @Published private(set) var identifierSuggestionError: String?
    @Published private(set) var identifierSuggestionRecovery: String?
    @Published private(set) var unmatchedExtensionIdentifiers: [String] = []
    @Published private(set) var unmatchedNestedAppIdentifiers: [String] = []
    @Published private(set) var savedSigningProfiles: [SavedSigningProfile] = []
    @Published private(set) var selectedSigningProfileID: UUID?
    @Published private(set) var isManagingSigningProfiles = false
    @Published var savedProfileNotice: String?
    @Published var displayName = ""
    @Published var policy: EntitlementPolicy = .strict
    @Published var removeExtensions = false { didSet { refreshIdentifierSuggestion() } }
    @Published var extensionProfilePolicy: ExtensionProfilePolicy = .reuseMain
    @Published var history: [JobRecord] = []
    @Published var activeJobID: UUID?
    @Published var selectedJobID: UUID?
    @Published var isRunning = false
    @Published var isCancelling = false
    @Published var notice: String?
    @Published var storageNotice: String?
    @Published var showAdvanced = false {
        didSet { disclosurePreferences.setExpanded(showAdvanced, for: .appOverrides) }
    }
    private var task: Task<Void, Never>?
    private var inspectionTokens: [URL: UUID] = [:]
    private var profileInspectionTasks: [URL: Task<Void, Never>] = [:]
    private let profileInspector: ProfileInspector
    private var ipaInspectionToken = UUID()
    private var ipaInspectionTask: Task<Void, Never>?
    private var savedSelectionToken = UUID()
    private var applyingSavedSelection = false
    private let savedProfileStore: SavedSigningProfileStore
    private let historyStore: JobHistoryStore
    private var initialLoadTask: Task<Void, Never>?

    init(
        historyStore: JobHistoryStore = JobHistoryStore(),
        savedProfileStore: SavedSigningProfileStore = SavedSigningProfileStore(),
        localLibrary: LocalLibraryModel = LocalLibraryModel(),
        disclosurePreferences: DisclosurePreferences = DisclosurePreferences(),
        profileInspector: @escaping ProfileInspector = { try ProvisioningProfile.inspect($0) }
    ) {
        self.historyStore = historyStore
        self.savedProfileStore = savedProfileStore
        self.localLibrary = localLibrary
        self.disclosurePreferences = disclosurePreferences
        showAdvanced = disclosurePreferences.isExpanded(.appOverrides)
        self.profileInspector = profileInspector
        loadHistory()
        initialLoadTask = Task { [weak self] in await self?.loadSavedSigningProfiles(restoreSelection: true) }
    }

    /// Wait for this instance's startup work without scheduling duplicate loads.
    func waitForInitialLoad() async {
        await initialLoadTask?.value
        await waitForProfileInspections()
        await localLibrary.waitForInitialLoad()
    }

    func waitForProfileInspections() async {
        let pending = Array(profileInspectionTasks.values)
        for inspection in pending { await inspection.value }
    }

    deinit {
        for inspection in profileInspectionTasks.values { inspection.cancel() }
    }

    // MARK: - Input readiness

    var inputsLocked: Bool { isRunning || isManagingSigningProfiles }

    var suggestedExportName: String? {
        guard let ipa else { return nil }
        return ipa.deletingPathExtension().lastPathComponent + (jobMode == .sign ? "-signed.ipa" : "-injected-unsigned.ipa")
    }

    var profilesReady: Bool {
        !profiles.isEmpty
            && profiles.allSatisfy { url in
                if case .valid(let profile) = profileInspections[url] { return profile.distribution != "App Store" }
                return false
            }
    }
    var canSign: Bool {
        guard ipa != nil, !inputsLocked, !isInspectingIPA, ipaInspection != nil else { return false }
        if jobMode == .injectOnly { return !injections.isEmpty }
        return certificate != nil && profilesReady && identifierSuggestion != nil && unmatchedNestedAppIdentifiers.isEmpty
            && (removeExtensions || blockingExtensionIdentifiers.isEmpty)
    }
    var compatibilityExtensionIdentifiers: [String] {
        guard extensionProfilePolicy == .reuseMain, let plan = identifierSuggestion else { return [] }
        let mainProfiles = profiles.compactMap { url -> ProvisioningProfile? in
            if case .valid(let profile) = profileInspections[url], profile.bundleIdentifierPattern == plan.profileBundleIdentifier {
                return profile
            }
            return nil
        }
        guard Set(mainProfiles.map(\.uuid)).count == 1, let mainProfile = mainProfiles.first else { return [] }
        return unmatchedExtensionIdentifiers.filter {
            mainProfile.canReuseIdentity(forExtension: $0, mainBundleIdentifier: plan.effectiveIdentifier)
        }
    }
    var blockingExtensionIdentifiers: [String] {
        unmatchedExtensionIdentifiers.filter { !compatibilityExtensionIdentifiers.contains($0) }
    }
    var canSaveSigningProfile: Bool { certificate != nil && profilesReady && !isRunning && !isManagingSigningProfiles }
    var selectedSigningProfile: SavedSigningProfile? { savedSigningProfiles.first { $0.id == selectedSigningProfileID } }
    var currentJob: JobRecord? { history.first { $0.id == activeJobID } }
    var selectedJob: JobRecord? { history.first { $0.id == selectedJobID } ?? history.first }
    var missingInputs: String {
        if ipa == nil { return "Add an IPA to begin" }
        if isInspectingIPA { return "Inspecting the application…" }
        if ipaInspection == nil { return "Resolve the application inspection error" }
        if isManagingSigningProfiles { return "Loading signing files…" }
        if jobMode == .injectOnly { return injections.isEmpty ? "Add a DEB, dylib, or framework" : "Ready to inject and export unsigned" }
        if certificate == nil { return "Add a signing certificate" }
        if profiles.isEmpty { return "Add a provisioning profile" }
        if profiles.contains(where: {
            if case .inspecting = profileInspections[$0] { return true }
            return false
        }) {
            return "Checking provisioning profiles…"
        }
        if !profilesReady { return "Resolve provisioning profile errors" }
        if identifierSuggestion == nil { return "Resolve the bundle identifier plan" }
        if !unmatchedNestedAppIdentifiers.isEmpty { return "Add matching profiles for nested apps" }
        if !removeExtensions && !blockingExtensionIdentifiers.isEmpty { return "Add matching profiles to keep app extensions" }
        if !removeExtensions && !compatibilityExtensionIdentifiers.isEmpty { return "Ready with experimental extension compatibility" }
        if identifierSuggestion?.usesProfileIdentity == true { return "Ready with profile signing identity" }
        return "Ready to sign and export"
    }

    func chooseIPA() { selectFiles(kind: .ipa) }
    func chooseCertificate() { selectFiles(kind: .certificate) }
    func chooseSigningFiles() { selectFiles(kind: .signingFiles) }
    func chooseProfiles() { selectFiles(kind: .profile) }
    func chooseInjections() { selectFiles(kind: .injection) }

    /// The two checkbox controls share one nonoptional policy, so exactly one
    /// remains selected. Clicking the selected choice cannot clear the policy.
    func selectExtensionProfilePolicy(_ policy: ExtensionProfilePolicy, isSelected: Bool) {
        guard isSelected, !isRunning else { return }
        extensionProfilePolicy = policy
    }

    // MARK: - Input inspection and signing plan

    @discardableResult
    func inspectProfile(_ url: URL) -> Task<Void, Never> {
        profileInspectionTasks[url]?.cancel()
        let token = UUID()
        inspectionTokens[url] = token
        profileInspections[url] = .inspecting
        let task = Task { [weak self, profileInspector] in
            defer {
                if self?.inspectionTokens[url] == token {
                    self?.profileInspectionTasks[url] = nil
                }
            }
            guard !Task.isCancelled else { return }
            let worker = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                // Security's synchronous CMS validation cannot be interrupted. Check at
                // both boundaries so cancelled work never publishes an obsolete result.
                let profile = try await profileInspector(url)
                try Task.checkCancellation()
                return profile
            }
            let inspection: ProfileInspection
            do {
                let profile = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }
                try Task.checkCancellation()
                inspection = .valid(profile)
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                inspection = .invalid(
                    message: error.localizedDescription,
                    recovery: (error as? LocalizedError)?.recoverySuggestion
                        ?? "Choose a current, unmodified Apple-issued provisioning profile.")
            }
            guard let self, profiles.contains(url), inspectionTokens[url] == token else { return }
            profileInspections[url] = inspection
            refreshIdentifierSuggestion()
        }
        profileInspectionTasks[url] = task
        return task
    }

    private func refreshProfiles(reinspect: Bool = false) {
        for url in profileInspectionTasks.keys where !profiles.contains(url) {
            profileInspectionTasks.removeValue(forKey: url)?.cancel()
        }
        profileInspections = profileInspections.filter { profiles.contains($0.key) }
        inspectionTokens = inspectionTokens.filter { profiles.contains($0.key) }
        for url in profiles where reinspect || profileInspections[url] == nil { inspectProfile(url) }
        refreshIdentifierSuggestion()
    }

    private func refreshIPAInspection() {
        ipaInspectionTask?.cancel()
        let token = UUID()
        ipaInspectionToken = token
        ipaInspection = nil
        ipaInspectionError = nil
        ipaInspectionRecovery = nil
        refreshIdentifierSuggestion()
        guard let source = ipa else {
            isInspectingIPA = false
            return
        }
        isInspectingIPA = true
        ipaInspectionTask = Task { [weak self] in
            let worker = Task.detached(priority: .userInitiated) { try SigningPreflight.inspectIPA(source) }
            do {
                let value = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }
                guard let self, ipaInspectionToken == token, ipa == source else { return }
                ipaInspection = value
                isInspectingIPA = false
                refreshIdentifierSuggestion()
            } catch {
                guard let self, ipaInspectionToken == token, ipa == source else { return }
                isInspectingIPA = false
                if !(error is CancellationError) {
                    ipaInspectionError = error.localizedDescription
                    ipaInspectionRecovery = (error as? LocalizedError)?.recoverySuggestion
                }
                refreshIdentifierSuggestion()
            }
        }
    }

    private func refreshIdentifierSuggestion() {
        identifierSuggestion = nil
        identifierSuggestionError = nil
        identifierSuggestionRecovery = nil
        unmatchedExtensionIdentifiers = []
        unmatchedNestedAppIdentifiers = []
        guard let inspection = ipaInspection else { return }
        let checked = profiles.compactMap { url -> ProvisioningProfile? in
            if case .valid(let profile) = profileInspections[url] { return profile }
            return nil
        }
        guard !checked.isEmpty, checked.count == profiles.count else { return }
        do {
            let nested = (removeExtensions ? [] : inspection.extensionBundleIdentifiers) + inspection.nestedAppBundleIdentifiers
            let suggestion = try SigningPreflight.suggestBundleIdentifier(
                original: inspection.bundleIdentifier, profiles: checked, policy: identifierPolicy, override: nonempty(bundleIdentifier),
                nestedOriginalIdentifiers: nested)
            identifierSuggestion = suggestion
            for original in inspection.extensionBundleIdentifiers {
                let effective = suggestion.identifier(forOriginalBundleIdentifier: original)
                let matches = checked.contains { $0.matches(bundleIdentifier: effective) }
                if !matches { unmatchedExtensionIdentifiers.append(effective) }
            }
            unmatchedNestedAppIdentifiers = inspection.nestedAppBundleIdentifiers.compactMap { original in
                let effective = suggestion.identifier(forOriginalBundleIdentifier: original)
                return checked.contains { $0.matches(bundleIdentifier: effective) } ? nil : effective
            }
        } catch {
            identifierSuggestionError = error.localizedDescription
            identifierSuggestionRecovery = (error as? LocalizedError)?.recoverySuggestion
        }
    }

    // MARK: - Saved signing profiles

    func loadSavedSigningProfiles(restoreSelection: Bool = false) async {
        do {
            let library = try await savedProfileStore.library()
            savedSigningProfiles = library.profiles
            if !library.issues.isEmpty { savedProfileNotice = library.issues.joined(separator: "\n") }
            if restoreSelection, certificate == nil, profiles.isEmpty, let selected = library.lastSelectedID {
                await selectSigningProfile(selected)
            }
        } catch { savedProfileNotice = "Saved signing profiles could not be loaded: \(error.localizedDescription)" }
    }

    func saveSigningProfile(name: String, rememberPassword: Bool = false, enteredPassword: String? = nil) async {
        guard canSaveSigningProfile, let certificate else { return }
        isManagingSigningProfiles = true
        savedProfileNotice = nil
        let token = UUID()
        savedSelectionToken = token
        let sourceProfiles = profiles
        let suppliedPassword = enteredPassword ?? password
        defer { isManagingSigningProfiles = false }
        do {
            let saved = try await savedProfileStore.save(
                name: name, certificate: certificate, password: suppliedPassword, profiles: sourceProfiles,
                rememberPassword: rememberPassword)
            await loadSavedSigningProfiles()
            guard savedSelectionToken == token else { return }
            let selection = try await savedProfileStore.select(saved.id, loadPassword: false)
            if let selection { applySavedSelection(selection) }
            password = suppliedPassword
            savedProfileNotice =
                selection?.passwordNotice
                ?? (rememberPassword
                    ? "Signing files saved privately. The password is remembered in this Mac’s Keychain."
                    : "Signing files saved privately. The current password remains only in this session and was not saved.")
        } catch { savedProfileNotice = redact(error.localizedDescription, secret: suppliedPassword) }
    }

    func selectSigningProfile(_ id: UUID?) async {
        guard !isRunning, !isManagingSigningProfiles else { return }
        isManagingSigningProfiles = true
        savedProfileNotice = nil
        let token = UUID()
        savedSelectionToken = token
        defer { isManagingSigningProfiles = false }
        do {
            let selection = try await savedProfileStore.select(id, loadPassword: false)
            guard savedSelectionToken == token else { return }
            if let selection {
                applySavedSelection(selection)
            } else if id == nil {
                clearSavedSelection()
            }
        } catch {
            guard savedSelectionToken == token else { return }
            savedProfileNotice = error.localizedDescription
        }
    }

    func renameSigningProfile(_ id: UUID, name: String) async {
        guard !isRunning, !isManagingSigningProfiles else { return }
        isManagingSigningProfiles = true
        defer { isManagingSigningProfiles = false }
        do {
            try await savedProfileStore.rename(id, name: name)
            await loadSavedSigningProfiles()
        } catch { savedProfileNotice = error.localizedDescription }
    }

    func deleteSigningProfile(_ id: UUID) async {
        guard !isRunning, !isManagingSigningProfiles else { return }
        isManagingSigningProfiles = true
        defer { isManagingSigningProfiles = false }
        do {
            try await savedProfileStore.delete(id)
            if selectedSigningProfileID == id { clearSavedSelection() }
            await loadSavedSigningProfiles()
        } catch { savedProfileNotice = error.localizedDescription }
    }

    private func clearSavedSelection() {
        applyingSavedSelection = true
        certificate = nil
        profiles = []
        password = ""
        selectedSigningProfileID = nil
        savedProfileNotice = nil
        applyingSavedSelection = false
    }

    func applySavedSelection(_ selection: SavedSigningProfileSelection) {
        applyingSavedSelection = true
        certificate = selection.certificate
        profiles = selection.provisioningProfiles
        password = selection.password ?? ""
        selectedSigningProfileID = selection.profile.id
        applyingSavedSelection = false
        // profiles.didSet schedules exactly one fresh CMS/date check per file,
        // including when the same saved selection is chosen again.
        savedProfileNotice = selection.passwordNotice
    }

    private func invalidateSavedSelection() {
        guard selectedSigningProfileID != nil else { return }
        selectedSigningProfileID = nil
        savedSelectionToken = UUID()
        Task { [weak self] in
            do { _ = try await self?.savedProfileStore.select(nil) } catch {
                self?.savedProfileNotice = "The last selected profile could not be updated: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - File selection

    enum InputKind {
        case ipa, certificate, profile, signingFiles, injection
        var extensions: [String] {
            switch self {
            case .ipa: ["ipa"]
            case .certificate: ["p12", "pfx"]
            case .profile: ["mobileprovision"]
            case .signingFiles: InputKind.certificate.extensions + InputKind.profile.extensions
            case .injection: ["deb", "dylib", "framework"]
            }
        }
        var title: String {
            switch self {
            case .ipa: "Choose a decrypted IPA"
            case .certificate: "Choose a signing certificate"
            case .profile: "Choose provisioning profiles"
            case .signingFiles: "Choose a P12 and provisioning profiles"
            case .injection: "Choose libraries or DEB packages"
            }
        }
    }

    private func selectFiles(kind: InputKind) {
        guard !isRunning, !isManagingSigningProfiles else { return }
        let panel = NSOpenPanel()
        panel.title = kind.title
        panel.prompt = "Add"
        panel.allowsMultipleSelection = kind == .profile || kind == .injection || kind == .signingFiles
        panel.canChooseDirectories = kind == .injection
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = kind.extensions.compactMap { UTType(filenameExtension: $0) }
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            self?.accept(panel.urls, kind: kind)
        }
    }

    @discardableResult
    func accept(_ urls: [URL], kind: InputKind? = nil) -> Bool {
        guard !inputsLocked, !urls.isEmpty else { return false }
        // Classify the entire drop before changing any inputs. Finder's order must
        // never choose the app, identity or which profiles survive an import.
        var archive: URL?
        var identity: URL?
        var incomingProfiles: [URL] = []
        var libraries: [URL] = []
        var seen = Set<URL>()
        for url in urls where seen.insert(url).inserted {
            let ext = url.pathExtension.lowercased()
            var directory: ObjCBool = false
            guard url.isFileURL, kind?.extensions.contains(ext) ?? true,
                FileManager.default.fileExists(atPath: url.path, isDirectory: &directory),
                directory.boolValue == (ext == "framework")
            else {
                notice = "Could not add \(url.lastPathComponent). Check the file and try again. Your inputs are unchanged."
                return false
            }
            switch ext {
            case "ipa":
                guard archive == nil else {
                    notice = "Choose one IPA at a time. Your inputs are unchanged."
                    return false
                }
                archive = url
            case "p12", "pfx":
                guard identity == nil else {
                    notice = "Choose one certificate at a time. Your inputs are unchanged."
                    return false
                }
                identity = url
            case "mobileprovision": incomingProfiles.append(url)
            case "deb", "dylib", "framework": libraries.append(url)
            default:
                notice = "Unsupported file \(url.lastPathComponent). Choose an IPA, P12, provisioning profile, DEB, dylib or framework."
                return false
            }
        }
        if jobMode == .injectOnly, kind != .signingFiles, identity != nil || !incomingProfiles.isEmpty {
            notice = "Inject only uses an IPA and libraries. Switch to Sign & export to add signing files."
            return false
        }

        if let archive { ipa = archive }
        if let identity { certificate = identity }
        if identity != nil && (kind == .signingFiles || !incomingProfiles.isEmpty) {
            // A complete identity import replaces the old profile set. The
            // dedicated Replace button changes only the certificate.
            profiles = incomingProfiles
        } else {
            let additions = incomingProfiles.filter { !profiles.contains($0) }
            if !additions.isEmpty { profiles.append(contentsOf: additions) }
        }
        let newLibraries = libraries.filter { !injections.contains($0) }
        if !newLibraries.isEmpty { injections.append(contentsOf: newLibraries) }
        if kind == .signingFiles { jobMode = .sign }
        section = .workspace
        return true
    }

    // MARK: - Export lifecycle

    func beginSigning() {
        guard canSign else { return }
        if jobMode == .sign, password.isEmpty, let selected = selectedSigningProfile, selected.remembersPassword {
            isManagingSigningProfiles = true
            let selectionID = selected.id
            let token = UUID()
            savedSelectionToken = token
            Task { [weak self] in
                guard let self else { return }
                do {
                    let selection = try await savedProfileStore.select(selectionID)
                    guard savedSelectionToken == token, selectedSigningProfileID == selectionID else {
                        isManagingSigningProfiles = false
                        return
                    }
                    guard let remembered = selection?.password else {
                        savedProfileNotice =
                            selection?.passwordNotice ?? "The remembered password is unavailable. Enter it again before signing."
                        notice = savedProfileNotice
                        isManagingSigningProfiles = false
                        return
                    }
                    // An explicitly remembered empty password is valid and must not trigger recursion.
                    password = remembered
                    isManagingSigningProfiles = false
                    presentExportPanel()
                } catch {
                    isManagingSigningProfiles = false
                    savedProfileNotice = error.localizedDescription
                    notice = "The saved signing profile could not be loaded: \(error.localizedDescription)"
                }
            }
            return
        }
        presentExportPanel()
    }

    private func presentExportPanel() {
        guard canSign, let suggestedExportName else { return }
        let panel = NSSavePanel()
        panel.title = jobMode == .sign ? "Export signed IPA" : "Export unsigned injected IPA"
        panel.prompt = jobMode == .sign ? "Sign & Export" : "Inject & Export"
        panel.allowedContentTypes = [UTType(filenameExtension: "ipa") ?? .data]
        panel.nameFieldStringValue = suggestedExportName
        panel.canCreateDirectories = true
        panel.message =
            jobMode == .sign
            ? "The export is written only after all signing and verification steps succeed."
            : "No certificate is needed. This export must be signed before ordinary iOS installation."
        panel.begin { [weak self] response in
            guard response == .OK, let output = panel.url else { return }
            self?.run(output: output)
        }
    }

    private func run(output: URL) {
        guard canSign, let ipa else { return }
        if output.standardizedFileURL == ipa.standardizedFileURL {
            notice = "Choose a different export name. Your original IPA must be preserved."
            return
        }
        if FileManager.default.fileExists(atPath: output.path) {
            notice = "An export already exists at this destination. Choose a new name to preserve the existing file."
            return
        }
        let mode = jobMode
        let request =
            mode == .sign
            ? certificate.map { certificate in
                SigningRequest(
                    ipa: ipa, certificate: certificate, password: password, profiles: profiles,
                    injections: injections, output: output,
                    bundleIdentifier: nonempty(bundleIdentifier), displayName: nonempty(displayName),
                    removeExtensions: removeExtensions, entitlementPolicy: policy, bundleIdentifierPolicy: identifierPolicy,
                    extensionProfilePolicy: removeExtensions ? .matching : extensionProfilePolicy
                )
            } : nil
        let injectionRequest = InjectionRequest(
            ipa: ipa, injections: injections, output: output,
            displayName: nonempty(displayName), removeExtensions: removeExtensions)
        let jobID = UUID()
        let record = JobRecord(
            id: jobID, startedAt: Date(), sourceName: ipa.lastPathComponent,
            status: .running, output: output, events: [], entitlementPolicy: policy,
            profileCount: mode == .sign ? profiles.count : 0, injectionNames: injections.map(\.lastPathComponent),
            removeExtensions: removeExtensions, bundleIdentifierPolicy: mode == .sign ? identifierPolicy : nil,
            savedSigningProfileID: mode == .sign ? selectedSigningProfileID : nil,
            extensionProfilePolicy: request?.extensionProfilePolicy, jobMode: mode
        )
        history.insert(record, at: 0)
        history = Array(history.prefix(50))
        activeJobID = jobID
        selectedJobID = jobID
        isRunning = true
        isCancelling = false
        section = .workspace
        persistHistory()
        let secret = mode == .sign ? password : ""
        password = ""
        task = Task { [weak self] in
            do {
                let onEvent: @Sendable (SigningEvent) -> Void = { [weak self] event in
                    Task { @MainActor [weak self] in
                        self?.receive(event, for: jobID, secret: secret)
                    }
                }
                if let request {
                    let result = try await SigningEngine().run(request, onEvent: onEvent)
                    self?.finish(jobID, result: result)
                } else {
                    let result = try await InjectionEngine().run(injectionRequest, onEvent: onEvent)
                    self?.finish(jobID, injectionResult: result)
                }
            } catch {
                self?.finish(jobID, error: error, secret: secret)
            }
        }
    }

    private func receive(_ event: SigningEvent, for id: UUID, secret: String) {
        guard let index = history.firstIndex(where: { $0.id == id }) else { return }
        history[index].events.append(event.redacting(secret: secret))
        if history[index].events.count > 1_000 { history[index].events.removeFirst() }
        persistHistory()
    }

    private func finish(_ id: UUID, result: SigningResult) {
        guard let index = history.firstIndex(where: { $0.id == id }) else { return }
        history[index].status = .completed
        history[index].result = result
        history[index].finishedAt = Date()
        didFinish()
        Task { await localLibrary.add(result) }
    }

    private func finish(_ id: UUID, injectionResult: InjectionExportResult) {
        guard let index = history.firstIndex(where: { $0.id == id }) else { return }
        history[index].status = .completed
        history[index].injectionResult = injectionResult
        history[index].finishedAt = Date()
        didFinish()
    }

    private func finish(_ id: UUID, error: Error, secret: String) {
        guard let index = history.firstIndex(where: { $0.id == id }) else { return }
        let cancelled = error is CancellationError || (error as? LoadSideError)?.code == "cancelled"
        history[index].status = cancelled ? .cancelled : .failed
        history[index].failure = cancelled ? "The export was cancelled." : redact(error.localizedDescription, secret: secret)
        history[index].recovery =
            cancelled
            ? "Your input files are unchanged. Start a new export when ready."
            : (error as? LocalizedError)?.recoverySuggestion.map { redact($0, secret: secret) }
                ?? "Review the diagnostics, update your inputs, and try again."
        history[index].errorCode = (error as? LoadSideError)?.code
        history[index].finishedAt = Date()
        didFinish()
    }

    private func didFinish() {
        isRunning = false
        isCancelling = false
        task = nil
        persistHistory()
    }

    func cancel() {
        guard isRunning else { return }
        isCancelling = true
        task?.cancel()
    }

    func reset() {
        guard !isRunning, !isManagingSigningProfiles else { return }
        section = .workspace
        savedProfileNotice = nil
        ipa = nil
        password = ""
        jobMode = .sign
        if selectedSigningProfileID == nil {
            certificate = nil
            profiles = []
        }
        injections = []
        bundleIdentifier = ""
        identifierPolicy = .preserve
        displayName = ""
        policy = .strict
        removeExtensions = false
        extensionProfilePolicy = .reuseMain
        activeJobID = nil
    }

    func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    // MARK: - Activity and diagnostics

    func exportDiagnostics(_ job: JobRecord) {
        let panel = NSSavePanel()
        panel.title = "Export diagnostics"
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "LoadSide-\(job.id.uuidString.prefix(8))-diagnostics.json"
        panel.message =
            "Includes event messages, source file names, certificate identity, and the export path. Review before sharing. Passwords are never included."
        panel.begin { [weak self] response in
            guard response == .OK, let output = panel.url else { return }
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                encoder.dateEncodingStrategy = .iso8601
                try encoder.encode(job).write(to: output, options: .atomic)
                self?.reveal(output)
            } catch {
                self?.notice = "Could not save diagnostics: \(error.localizedDescription)"
            }
        }
    }

    func clearHistory() {
        history.removeAll { $0.id != activeJobID || !isRunning }
        if !isRunning {
            activeJobID = nil
            selectedJobID = nil
        }
        persistHistory()
    }

    private func loadHistory() {
        guard FileManager.default.fileExists(atPath: historyStore.url.path) else { return }
        do {
            history = try historyStore.load()
            persistHistory()
        } catch {
            storageNotice = "Previous activity could not be loaded. Your signing files are unaffected."
        }
    }

    private func persistHistory() {
        do {
            try historyStore.save(history)
        } catch {
            storageNotice = "Activity could not be saved: \(error.localizedDescription)"
        }
    }

    private func nonempty(_ value: String) -> String? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private func redact(_ text: String, secret: String) -> String {
        secret.isEmpty ? text : text.replacingOccurrences(of: secret, with: "[redacted]")
    }
}
