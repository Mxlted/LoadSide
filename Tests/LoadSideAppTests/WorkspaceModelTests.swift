import Foundation
import XCTest

@testable import LoadSideApp
@testable import LoadSideCore

final class WorkspaceModelTests: XCTestCase {
    @MainActor
    func testNewWorkspaceUsesDefaultPoliciesAndRequiresValidatedInputs() async throws {
        let (model, _) = try await makeWorkspace()

        XCTAssertEqual(model.section, .workspace)
        XCTAssertEqual(model.jobMode, .sign)
        XCTAssertEqual(model.policy, .strict)
        XCTAssertEqual(model.identifierPolicy, .preserve)
        XCTAssertEqual(model.extensionProfilePolicy, .reuseMain)
        XCTAssertFalse(model.removeExtensions)
        XCTAssertFalse(model.showAdvanced)
        XCTAssertFalse(model.profilesReady)
        XCTAssertFalse(model.canSign)
        XCTAssertFalse(model.canSaveSigningProfile)
        XCTAssertEqual(model.missingInputs, "Add an IPA to begin")
        XCTAssertTrue(model.savedSigningProfiles.isEmpty)
        XCTAssertTrue(model.history.isEmpty)
        XCTAssertTrue(model.localLibrary.apps.isEmpty)
    }

    @MainActor
    func testResetClearsSessionInputsAndRestoresDefaultPolicies() async throws {
        let (model, root) = try await makeWorkspace()
        model.certificate = root.appendingPathComponent("fixture.p12")
        model.password = "public-session-fixture"
        model.injections = [root.appendingPathComponent("fixture.dylib")]
        model.jobMode = .injectOnly
        model.bundleIdentifier = "com.example.override"
        model.identifierPolicy = .automatic
        model.displayName = "Custom name"
        model.policy = .compatible
        model.removeExtensions = true
        model.extensionProfilePolicy = .matching
        model.showAdvanced = true
        model.activeJobID = UUID()

        model.reset()

        XCTAssertNil(model.ipa)
        XCTAssertNil(model.certificate)
        XCTAssertTrue(model.password.isEmpty)
        XCTAssertTrue(model.profiles.isEmpty)
        XCTAssertTrue(model.injections.isEmpty)
        XCTAssertTrue(model.bundleIdentifier.isEmpty)
        XCTAssertTrue(model.displayName.isEmpty)
        XCTAssertEqual(model.jobMode, .sign)
        XCTAssertEqual(model.identifierPolicy, .preserve)
        XCTAssertEqual(model.policy, .strict)
        XCTAssertEqual(model.extensionProfilePolicy, .reuseMain)
        XCTAssertFalse(model.removeExtensions)
        XCTAssertTrue(model.showAdvanced)
        XCTAssertNil(model.activeJobID)
        XCTAssertFalse(model.canSign)
    }

    @MainActor
    func testCertificateReplacementAndRemovalClearOnlyThePreviousSessionPassword() async throws {
        let (model, root) = try await makeWorkspace()
        let original = root.appendingPathComponent("original.p12")
        let replacement = root.appendingPathComponent("replacement.p12")
        model.certificate = original
        model.password = "public-session-fixture"

        model.certificate = original
        XCTAssertEqual(model.password, "public-session-fixture", "Reselecting the same identity should preserve its password")

        model.certificate = replacement
        XCTAssertTrue(model.password.isEmpty, "A different identity must not inherit the previous certificate's password")

        model.password = "replacement-session-fixture"
        model.certificate = nil
        XCTAssertTrue(model.password.isEmpty, "Removing the identity must also remove its session password")
    }

    @MainActor
    func testApplyingSavedSelectionUsesOnlyItsOwnPassword() async throws {
        let (model, root) = try await makeWorkspace()
        model.certificate = root.appendingPathComponent("previous.p12")
        model.password = "previous-session-fixture"
        let selection = SavedSigningProfileSelection(
            profile: SavedSigningProfile(
                id: UUID(), name: "Synthetic selection", createdAt: Date(), profileCount: 0,
                remembersPassword: true, expiresAt: Date().addingTimeInterval(60)),
            certificate: root.appendingPathComponent("saved.p12"), provisioningProfiles: [],
            password: "selected-session-fixture", passwordNotice: nil)

        model.applySavedSelection(selection)

        XCTAssertEqual(model.certificate, selection.certificate)
        XCTAssertEqual(model.password, "selected-session-fixture")
        XCTAssertEqual(model.selectedSigningProfileID, selection.profile.id)
    }

    @MainActor
    func testRunningJobPreventsResetInputReplacementAndPolicyChanges() async throws {
        let (model, root) = try await makeWorkspace()
        let original = root.appendingPathComponent("original.p12")
        let replacement = root.appendingPathComponent("replacement.p12")
        try Data("public-file-fixture".utf8).write(to: replacement)
        model.certificate = original
        model.password = "public-session-fixture"
        model.extensionProfilePolicy = .matching
        let activeID = UUID()
        model.activeJobID = activeID
        model.isRunning = true

        model.reset()
        model.selectExtensionProfilePolicy(.reuseMain, isSelected: true)
        XCTAssertFalse(model.accept([replacement], kind: .certificate))

        XCTAssertEqual(model.certificate, original)
        XCTAssertEqual(model.password, "public-session-fixture")
        XCTAssertEqual(model.extensionProfilePolicy, .matching)
        XCTAssertEqual(model.activeJobID, activeID)
        XCTAssertTrue(model.isRunning)
        XCTAssertFalse(model.canSign)
        XCTAssertFalse(model.canSaveSigningProfile)
        model.isRunning = false
    }

    @MainActor
    func testInputAcceptanceDeduplicatesLibrariesAndRejectsWrongOrMissingFiles() async throws {
        let (model, root) = try await makeWorkspace()
        let library = root.appendingPathComponent("fixture.DYLIB")
        let certificate = root.appendingPathComponent("fixture.P12")
        try Data("public-file-fixture".utf8).write(to: library)
        try Data("public-file-fixture".utf8).write(to: certificate)
        model.section = .guide

        XCTAssertTrue(model.accept([library, library], kind: .injection))
        XCTAssertEqual(model.injections, [library])
        XCTAssertEqual(model.section, .workspace)
        XCTAssertFalse(model.accept([library], kind: .certificate))
        XCTAssertNil(model.certificate)
        XCTAssertFalse(model.accept([root.appendingPathComponent("missing.p12")], kind: .certificate))
        XCTAssertFalse(model.accept([try XCTUnwrap(URL(string: "https://example.invalid/fixture.p12"))]))
        XCTAssertTrue(model.accept([certificate], kind: .certificate))
        XCTAssertEqual(model.certificate, certificate)
        XCTAssertFalse(model.canSign, "File selection alone cannot bypass IPA and provisioning-profile validation")
        XCTAssertFalse(model.canSaveSigningProfile)
    }

    @MainActor
    func testBatchImportRejectsAmbiguousFilesBeforeChangingTheSession() async throws {
        let (model, root) = try await makeWorkspace()
        let files = ["first.p12", "second.pfx", "a.ipa", "b.IPA", "library.dylib"].map { root.appendingPathComponent($0) }
        for file in files { try Data("fixture".utf8).write(to: file) }
        model.certificate = files[0]
        model.password = "fixture"
        XCTAssertFalse(model.accept([files[4], files[1], files[0]]))
        XCTAssertFalse(model.accept([files[1], files[3], files[2]]))
        XCTAssertNotNil(model.notice)
        XCTAssertEqual(model.certificate, files[0])
        XCTAssertEqual(model.password, "fixture")
        XCTAssertNil(model.ipa)
        XCTAssertTrue(model.injections.isEmpty)
        XCTAssertFalse(model.isInspectingIPA)

        model.notice = nil
        model.jobMode = .injectOnly
        XCTAssertFalse(model.accept([files[4], files[1]]))
        XCTAssertEqual(model.jobMode, .injectOnly)
        XCTAssertEqual(model.password, "fixture")
        XCTAssertTrue(model.injections.isEmpty)
        XCTAssertNotNil(model.notice)
        model.notice = nil
        model.jobMode = .sign
        XCTAssertTrue(model.accept([files[1], files[1], files[4]]))
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.certificate, files[1])
        XCTAssertTrue(model.password.isEmpty)
        XCTAssertEqual(model.injections, [files[4]])
    }

    @MainActor
    func testFullSigningImportReplacesOldProfilesRegardlessOfFileOrder() async throws {
        let (model, root) = try await makeWorkspace()
        let old = root.appendingPathComponent("old.mobileprovision")
        let certificate = root.appendingPathComponent("new.pfx")
        let main = root.appendingPathComponent("main.mobileprovision")
        let child = root.appendingPathComponent("child.mobileprovision")
        for file in [old, certificate, main, child] { try Data("invalid fixture".utf8).write(to: file) }
        for kind in [WorkspaceModel.InputKind.signingFiles, nil] {
            model.certificate = root.appendingPathComponent("old.p12")
            model.password = "fixture"
            model.profiles = [old]
            await model.waitForProfileInspections()
            XCTAssertTrue(model.accept([child, certificate, main, child], kind: kind))
            await model.waitForProfileInspections()
            XCTAssertEqual(model.certificate, certificate)
            XCTAssertTrue(model.password.isEmpty)
            XCTAssertEqual(model.profiles, [child, main])
            XCTAssertNil(model.profileInspections[old])
            XCTAssertFalse(model.profilesReady)
            XCTAssertTrue(model.accept([old], kind: .profile))
            await model.waitForProfileInspections()
            XCTAssertEqual(model.profiles, [child, main, old])
        }
    }

    @MainActor
    func testBrokenBatchDoesNotReplacePartOfTheWorkspace() async throws {
        let (model, root) = try await makeWorkspace()
        let original = root.appendingPathComponent("original.p12")
        let replacement = root.appendingPathComponent("replacement.p12")
        let folder = root.appendingPathComponent("folder.ipa")
        let missing = root.appendingPathComponent("missing.mobileprovision")
        let unsupported = root.appendingPathComponent("unexpected.txt")
        for file in [original, replacement, unsupported] { try Data("fixture".utf8).write(to: file) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        model.certificate = original
        model.password = "fixture"
        for badFile in [missing, folder, unsupported] {
            model.notice = nil
            XCTAssertFalse(model.accept([replacement, badFile]))
            XCTAssertNotNil(model.notice)
            XCTAssertEqual(model.certificate, original)
            XCTAssertEqual(model.password, "fixture")
            XCTAssertNil(model.ipa)
            XCTAssertTrue(model.profiles.isEmpty)
        }
    }

    @MainActor
    func testSwitchingToOtherFilesClearsTheManagedIdentityAndSessionPassword() async throws {
        let (model, root) = try await makeWorkspace()
        model.applySavedSelection(
            SavedSigningProfileSelection(
                profile: SavedSigningProfile(
                    id: UUID(), name: "Test", createdAt: Date(), profileCount: 1,
                    remembersPassword: false, expiresAt: Date().addingTimeInterval(60)),
                certificate: root.appendingPathComponent("managed.p12"),
                provisioningProfiles: [root.appendingPathComponent("managed.mobileprovision")],
                password: "fixture", passwordNotice: nil))
        await model.waitForProfileInspections()
        await model.selectSigningProfile(nil)
        XCTAssertNil(model.selectedSigningProfileID)
        XCTAssertNil(model.certificate)
        XCTAssertTrue(model.password.isEmpty)
        XCTAssertTrue(model.profiles.isEmpty)
        XCTAssertTrue(model.profileInspections.isEmpty)
    }

    @MainActor
    func testProfileImportReturnsToSigningOnlyWithAcceptedSigningFiles() async throws {
        let (model, root) = try await makeWorkspace()
        let certificate = root.appendingPathComponent("identity.p12")
        let profile = root.appendingPathComponent("fixture.mobileprovision")
        let unexpected = root.appendingPathComponent("fixture.deb")
        for input in [certificate, profile, unexpected] { try Data("invalid fixture".utf8).write(to: input) }
        model.jobMode = .injectOnly
        model.section = .signingProfiles
        XCTAssertFalse(model.accept([unexpected], kind: .signingFiles))
        XCTAssertEqual(model.jobMode, .injectOnly)
        XCTAssertTrue(model.injections.isEmpty)
        XCTAssertEqual(model.section, .signingProfiles)
        model.notice = nil
        XCTAssertTrue(model.accept([certificate, profile, profile], kind: .signingFiles))
        await model.waitForProfileInspections()
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.jobMode, .sign)
        XCTAssertEqual(model.section, .workspace)
        XCTAssertEqual(model.certificate, certificate)
        XCTAssertEqual(model.profiles, [profile])
        XCTAssertFalse(model.profilesReady)
        XCTAssertFalse(model.canSaveSigningProfile)
        XCTAssertFalse(model.canSign)
        XCTAssertTrue(model.savedSigningProfiles.isEmpty)
    }

    @MainActor
    func testEmptyLibraryCannotStartSharing() async throws {
        let (model, _) = try await makeWorkspace()
        let library = model.localLibrary
        XCTAssertFalse(library.canStart)
        for mode in LibrarySharingMode.supported {
            library.sharingMode = mode
            library.port = "invalid"
            library.start()
            XCTAssertFalse(library.needsShutdown)
            XCTAssertNil(library.session)
            XCTAssertNil(library.notice, "Starting an empty library should stop before validating connection settings")
        }
    }

    @MainActor
    func testInvalidIPAPreflightBlocksSigningAndUnsignedExportAndClearsOnRemoval() async throws {
        let (model, root) = try await makeWorkspace()
        let ipa = root.appendingPathComponent("invalid.ipa")
        let original = Data("not-an-archive".utf8)
        try original.write(to: ipa)
        model.injections = [root.appendingPathComponent("fixture.dylib")]
        model.jobMode = .injectOnly

        XCTAssertTrue(model.accept([ipa], kind: .ipa))
        XCTAssertTrue(model.isInspectingIPA)
        XCTAssertFalse(model.canSign)
        XCTAssertEqual(model.missingInputs, "Inspecting the application…")
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while model.isInspectingIPA && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(model.isInspectingIPA, "Invalid archive inspection did not finish before its test deadline")
        XCTAssertNotNil(model.ipaInspectionError)
        XCTAssertNil(model.ipaInspection)
        XCTAssertFalse(model.canSign, "Inject-only export also requires a successfully inspected IPA")
        XCTAssertEqual(model.missingInputs, "Resolve the application inspection error")
        model.jobMode = .sign
        XCTAssertFalse(model.canSign)
        XCTAssertEqual(try Data(contentsOf: ipa), original)

        model.ipa = nil
        XCTAssertNil(model.ipaInspectionError)
        XCTAssertNil(model.ipaInspectionRecovery)
        XCTAssertFalse(model.isInspectingIPA)
        XCTAssertEqual(model.missingInputs, "Add an IPA to begin")
    }

    @MainActor
    func testSavedSelectionInspectsEachProfileOnceAndRechecksReselection() async throws {
        let probe = ProfileInspectionProbe()
        let (model, root) = try await makeWorkspace(profileInspector: { try await probe.inspect($0) })
        let profiles = [root.appendingPathComponent("main.mobileprovision"), root.appendingPathComponent("extension.mobileprovision")]
        let selection = SavedSigningProfileSelection(
            profile: SavedSigningProfile(
                id: UUID(), name: "Synthetic selection", createdAt: Date(), profileCount: 2,
                remembersPassword: false, expiresAt: Date().addingTimeInterval(60)),
            certificate: root.appendingPathComponent("fixture.p12"), provisioningProfiles: profiles,
            password: nil, passwordNotice: nil)

        model.applySavedSelection(selection)
        await model.waitForProfileInspections()
        let firstCounts = await probe.counts()
        XCTAssertEqual(firstCounts, Dictionary(uniqueKeysWithValues: profiles.map { ($0, 1) }))
        XCTAssertEqual(model.selectedSigningProfileID, selection.profile.id)
        XCTAssertFalse(model.profilesReady, "Synthetic invalid profiles must not bypass validation")

        model.applySavedSelection(selection)
        await model.waitForProfileInspections()
        let secondCounts = await probe.counts()
        XCTAssertEqual(secondCounts, Dictionary(uniqueKeysWithValues: profiles.map { ($0, 2) }))
        XCTAssertFalse(model.profilesReady)
    }

    @MainActor
    func testProfileRetryCancelsOldWorkerAndRejectsItsLateResult() async throws {
        let probe = ProfileInspectionProbe(holdResults: true)
        let (model, root) = try await makeWorkspace(profileInspector: { try await probe.inspect($0) })
        addTeardownBlock { await probe.finishAll() }
        let url = root.appendingPathComponent("fixture.mobileprovision")
        model.profiles = [url]
        // Replace the automatically scheduled check before it starts, retaining a
        // handle so the obsolete worker can be awaited without scheduler assumptions.
        let obsolete = model.inspectProfile(url)
        try await waitForProbe { await probe.requestCount == 1 }

        let replacement = model.inspectProfile(url)
        try await waitForProbe {
            let count = await probe.requestCount
            let cancelled = await probe.wasCancelled(0)
            return count == 2 && cancelled
        }
        await probe.finish(1, message: "Current inspection")
        await replacement.value
        assertInvalidInspection(model, url: url, message: "Current inspection")

        await probe.finish(0, message: "Obsolete inspection")
        await obsolete.value
        assertInvalidInspection(model, url: url, message: "Current inspection")
        XCTAssertFalse(model.profilesReady)
    }

    @MainActor
    func testRemovingProfileCancelsWorkerAndDoesNotRestoreItsResult() async throws {
        let probe = ProfileInspectionProbe(holdResults: true)
        let (model, root) = try await makeWorkspace(profileInspector: { try await probe.inspect($0) })
        addTeardownBlock { await probe.finishAll() }
        let url = root.appendingPathComponent("fixture.mobileprovision")
        model.profiles = [url]
        let removed = model.inspectProfile(url)
        try await waitForProbe { await probe.requestCount == 1 }

        model.profiles = []
        try await waitForProbe { await probe.wasCancelled(0) }
        await probe.finish(0, message: "Removed inspection")
        await removed.value

        XCTAssertTrue(model.profileInspections.isEmpty)
        XCTAssertFalse(model.profilesReady)
        XCTAssertFalse(model.canSign)
    }

    @MainActor
    private func assertInvalidInspection(
        _ model: WorkspaceModel, url: URL, message: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        guard case .invalid(let actual, _) = model.profileInspections[url] else {
            XCTFail("Expected an invalid profile inspection", file: file, line: line)
            return
        }
        XCTAssertEqual(actual, message, file: file, line: line)
    }

    @MainActor
    private func waitForProbe(_ condition: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !(await condition()) {
            guard ContinuousClock.now < deadline else {
                XCTFail("Profile inspection did not reach the expected state before its test deadline")
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor
    private func makeWorkspace(
        profileInspector: @escaping WorkspaceModel.ProfileInspector = { try ProvisioningProfile.inspect($0) }
    ) async throws -> (WorkspaceModel, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("LoadSide-WorkspaceTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let preferencesSuite = "LoadSide-WorkspacePreferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: preferencesSuite))
        let model = WorkspaceModel(
            historyStore: JobHistoryStore(url: root.appendingPathComponent("history.json")),
            savedProfileStore: SavedSigningProfileStore(
                directory: root.appendingPathComponent("profiles"), passwords: WorkspaceTestPasswords()),
            localLibrary: LocalLibraryModel(
                store: LocalAppLibrary(directory: root.appendingPathComponent("library")),
                installer: CloudflaredInstaller(directory: root.appendingPathComponent("tools"))),
            disclosurePreferences: DisclosurePreferences(defaults: defaults),
            profileInspector: profileInspector)
        addTeardownBlock {
            UserDefaults(suiteName: preferencesSuite)?.removePersistentDomain(forName: preferencesSuite)
            await model.waitForInitialLoad()
            try FileManager.default.removeItem(at: root)
        }
        await model.waitForInitialLoad()
        return (model, root)
    }
}

private actor ProfileInspectionProbe {
    private var holdResults: Bool
    private var requests: [URL] = []
    private var cancelled: Set<Int> = []
    private var pending: [Int: CheckedContinuation<ProvisioningProfile, any Error>] = [:]

    init(holdResults: Bool = false) { self.holdResults = holdResults }

    var requestCount: Int { requests.count }
    func wasCancelled(_ index: Int) -> Bool { cancelled.contains(index) }
    func counts() -> [URL: Int] { Dictionary(requests.map { ($0, 1) }, uniquingKeysWith: +) }

    func inspect(_ url: URL) async throws -> ProvisioningProfile {
        let index = requests.count
        requests.append(url)
        guard holdResults else { throw LoadSideError("fixture.invalid", "Synthetic invalid profile") }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { pending[index] = $0 }
        } onCancel: {
            Task { await self.recordCancellation(index) }
        }
    }

    func finish(_ index: Int, message: String) {
        // Deliberately ignore cancellation until explicitly released, as a synchronous
        // Security operation may still finish after the user changes the selection.
        pending.removeValue(forKey: index)?.resume(throwing: LoadSideError("fixture.invalid", message))
    }

    func finishAll() {
        holdResults = false
        let continuations = Array(pending.values)
        pending.removeAll()
        for continuation in continuations { continuation.resume(throwing: CancellationError()) }
    }

    private func recordCancellation(_ index: Int) { cancelled.insert(index) }
}

private final class WorkspaceTestPasswords: SigningProfilePasswordStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UUID: String] = [:]

    func save(_ password: String, for id: UUID) { lock.withLock { values[id] = password } }
    func load(for id: UUID) -> String? { lock.withLock { values[id] } }
    func delete(for id: UUID) { lock.withLock { values[id] = nil } }
}
