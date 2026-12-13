import LoadSideCore
import SwiftUI

/// Keep the current plan and the primary action visible independently of
/// long lists of profiles, injected libraries and validation messages.
struct ExportInspector: View {
    @ObservedObject var model: WorkspaceModel
    @State private var editing = false
    private var signing: Bool { model.jobMode == .sign }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionHeading(title: editing ? "Edit options" : model.isRunning ? "Export progress" : "Export plan")
                Spacer()
                if !model.isRunning {
                    Button {
                        editing.toggle()
                    } label: {
                        Label(editing ? "Done" : "Edit", systemImage: editing ? "checkmark" : "slider.horizontal.3")
                    }
                    .accessibilityLabel(editing ? "Done editing" : "Edit export options")
                    .accessibilityIdentifier("plan.edit")
                    .disabled(model.isManagingSigningProfiles)
                }
            }
            .frame(minHeight: 32)
            .padding(.horizontal, 26).padding(.top, 27).padding(.bottom, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if editing {
                        if signing {
                            SigningOptionsView(model: model, disclosures: model.disclosurePreferences)
                        } else {
                            unsignedOptions
                        }
                    } else {
                        if let job = model.currentJob {
                            ExportReport(model: model, job: job)
                        }
                        if !model.isRunning {
                            output
                            ExportPlanSummary(model: model)
                            notes
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26).padding(.bottom, 24)
            }
            .id(editing ? "editing" : model.currentJob?.id.uuidString ?? "plan")
            footer
        }
        .onChange(of: model.jobMode) { _, _ in editing = false }
        .onChange(of: model.isRunning) { _, running in if running { editing = false } }
    }

    private var output: some View {
        HStack(spacing: 13) {
            ArchiveFileIcon()
            VStack(alignment: .leading, spacing: 4) {
                let name = model.suggestedExportName ?? (signing ? "Signed IPA" : "Unsigned IPA")
                Text(name).font(.system(size: 15, weight: .semibold)).lineLimit(2).truncationMode(.middle).help(name)
                Text(signing ? "LoadSide verifies a copy on this Mac" : "No signing files required")
                    .font(.system(size: 12)).foregroundStyle(signing ? Palette.muted : Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var notes: some View {
        VStack(alignment: .leading, spacing: 12) {
            if signing {
                if let error = model.identifierSuggestionError {
                    InlineNotice(
                        message: [error, model.identifierSuggestionRecovery].compactMap { $0 }.joined(separator: " "), color: Palette.error)
                }
                if let suggestion = model.identifierSuggestion {
                    if suggestion.usesProfileIdentity {
                        InlineNotice(
                            message:
                                "The signature uses \(suggestion.profileBundleIdentifier) while the app keeps \(suggestion.originalIdentifier). Keychain access and services may change. Device behavior is unverified."
                        )
                    } else if suggestion.changesIdentifier {
                        InlineNotice(
                            message:
                                "Bundle ID changes from \(suggestion.originalIdentifier) to \(suggestion.effectiveIdentifier). Child IDs follow this change.",
                            color: Palette.accent, symbol: "arrow.triangle.2.circlepath")
                    }
                }
                if !model.unmatchedNestedAppIdentifiers.isEmpty {
                    InlineNotice(
                        message:
                            "Nested apps always need matching profiles. Add profiles for \(model.unmatchedNestedAppIdentifiers.joined(separator: ", "))."
                    )
                }
                if !model.removeExtensions {
                    if !model.blockingExtensionIdentifiers.isEmpty {
                        InlineNotice(
                            message:
                                "Add profiles for \(model.blockingExtensionIdentifiers.joined(separator: ", ")) or edit extension options.")
                    }
                    if !model.compatibilityExtensionIdentifiers.isEmpty {
                        InlineNotice(
                            message:
                                "These extensions keep their IDs but share the main signing identity and may share Keychain access. Device behavior is unverified.\n\(model.compatibilityExtensionIdentifiers.joined(separator: "\n"))"
                        )
                    } else if model.extensionProfilePolicy == .reuseMain && model.ipaInspection?.extensionCount != 0 {
                        Label("Extension profile reuse is experimental. Matching profiles take priority.", systemImage: "info.circle")
                            .helperText()
                    }
                }
                if model.policy == .compatible {
                    InlineNotice(message: "Compatible can remove capabilities and disable app features.")
                }
                if model.identifierSuggestion != nil {
                    Text("The plan uses profile data. LoadSide checks certificate authorization when signing starts.").helperText()
                }
            } else {
                InlineNotice(message: "Unsigned output · Sign before installation", symbol: "signature")
                Text("Injection removes existing signatures and embedded profiles.")
                    .helperText()
            }
            if model.removeExtensions {
                InlineNotice(message: "Removing extensions disables widgets, share actions and other extension features.")
            }
        }
    }

    private var unsignedOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Display name").fontWeight(.medium)
            TextField("Keep original", text: $model.displayName).inputField().accessibilityLabel("App display name override")
            Text("The bundle ID stays unchanged.").helperText()
            Rule()
            Toggle("Remove app extensions", isOn: $model.removeExtensions).toggleStyle(.checkbox).tint(Palette.selection)
            if model.removeExtensions {
                InlineNotice(message: "This removes widgets, share actions and other extension features.")
            }
        }.disabled(model.inputsLocked)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Rule()
            if signing { SharingNotice(library: model.localLibrary) }
            if model.isRunning {
                Text("Keep LoadSide open until cleanup finishes.").helperText()
                Button(action: model.cancel) {
                    Text(model.isCancelling ? "Cancelling…" : "Cancel").frame(maxWidth: .infinity)
                }
                .buttonStyle(ActionStyle(large: true)).accessibilityIdentifier("workspace.cancel").disabled(model.isCancelling)
            } else {
                Label(model.missingInputs, systemImage: model.canSign ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(model.canSign ? Palette.success : Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: model.beginSigning) {
                    HStack(spacing: 10) {
                        Text(signing ? "Sign & Export…" : "Inject & Export…")
                        Spacer()
                        Text("⌘R").font(.system(size: 12, weight: .medium)).accessibilityHidden(true)
                    }.frame(minHeight: 44)
                }
                .buttonStyle(ActionStyle(kind: .primary, large: true)).disabled(!model.canSign)
                .accessibilityLabel(signing ? "Sign & Export…" : "Inject & Export…")
                .accessibilityIdentifier("export")
                .help(model.canSign ? "Choose a new output location (⌘R)" : model.missingInputs)
            }
        }
        .padding(.horizontal, 26).padding(.bottom, 25)
    }
}

struct ExportPlanSummary: View {
    @ObservedObject var model: WorkspaceModel
    private var signing: Bool { model.jobMode == .sign }

    var body: some View {
        VStack(spacing: 0) {
            Rule()
            summaryRow("Display name", value: displayName)
            summaryRow("Bundle ID", value: bundleID)
            summaryRow("Extensions", value: extensions)
            if signing {
                summaryRow("Entitlements", value: model.policy == .strict ? "Strict" : "Compatible")
            }
            summaryRow("Libraries", value: model.injections.isEmpty ? "None" : "\(model.injections.count) added")
        }
    }

    private var displayName: String {
        let value = model.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? model.ipaInspection?.displayName ?? "Original" : value
    }

    private var bundleID: String {
        if signing {
            if let suggestion = model.identifierSuggestion { return suggestion.effectiveIdentifier }
            let override = model.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            if !override.isEmpty { return override }
            if model.identifierPolicy == .automatic { return "Automatic" }
        }
        return model.ipaInspection?.bundleIdentifier ?? "Keep original"
    }

    private var extensions: String {
        if model.removeExtensions { return "Remove all" }
        if model.ipaInspection?.extensionCount == 0 { return "None found" }
        if !signing { return "Keep all" }
        return model.extensionProfilePolicy == .reuseMain ? "Reuse main" : "Matching profiles"
    }

    private func summaryRow(_ title: String, value: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title).foregroundStyle(Palette.muted).fixedSize()
                Spacer(minLength: 0)
                Text(value).fontWeight(.medium).lineLimit(3).truncationMode(.middle).multilineTextAlignment(.trailing).help(value)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 13)).padding(.vertical, 11)
            .accessibilityRepresentation {
                // AppKit can coalesce neighboring static values and omit their
                // separate labels. Keep each field name in the spoken text.
                Text(verbatim: "\(title), \(value)")
            }
            Rule()
        }
        .accessibilityElement(children: .contain)
    }
}

private struct ExportReport: View {
    @ObservedObject var model: WorkspaceModel
    let job: JobRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                JobStatusLabel(status: job.status)
                Spacer()
                Button("Details") {
                    model.selectedJobID = job.id
                    model.section = .activity
                }.accessibilityIdentifier("workspace.exportDetails")
                if job.status != .running {
                    RemoveButton(label: "Dismiss export report") { model.activeJobID = nil }
                }
            }
            if job.status == .running {
                ProgressView(value: job.events.map(\.fraction).max() ?? 0).accessibilityLabel("Export progress")
                Text(model.isCancelling ? "Stopping safely…" : job.events.last?.stage.title ?? "Preparing export").font(.headline)
                if let event = job.events.last { Text(event.message).helperText().textSelection(.enabled) }
            } else if job.status == .completed {
                Text(job.output.lastPathComponent).font(.headline).textSelection(.enabled).help(job.output.path)
                if let result = job.result {
                    Text("\(result.signedCodeCount) code objects verified locally · \(result.injectedLibraryCount) libraries injected")
                        .helperText()
                } else if let result = job.injectionResult {
                    Text("\(result.injectedLibraryCount) libraries injected. Sign this IPA before installation.").helperText()
                }
                let count = (job.result?.warnings ?? job.injectionResult?.warnings ?? []).count
                if count > 0 {
                    InlineNotice(message: "Review \(count) \(count == 1 ? "warning" : "warnings") in Details before installing.")
                }
                if FileManager.default.fileExists(atPath: job.output.path) {
                    Button("Show in Finder") { model.reveal(job.output) }
                } else {
                    Text("The export has moved or is no longer available.").helperText()
                }
            }
            if let failure = job.failure { InlineNotice(message: failure, color: job.status == .failed ? Palette.error : Palette.warning) }
            if let recovery = job.recovery { Text(recovery).helperText().textSelection(.enabled) }
            if job.jobMode != .injectOnly && (job.status == .failed || job.status == .cancelled) {
                Text("Re-enter the P12 password if needed before retrying.").helperText()
            }
            Rule()
        }
    }
}

private struct SharingNotice: View {
    @ObservedObject var library: LocalLibraryModel

    var body: some View {
        if library.session != nil {
            Label("Library sharing is on. New signed exports will be shared.", systemImage: "antenna.radiowaves.left.and.right")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
