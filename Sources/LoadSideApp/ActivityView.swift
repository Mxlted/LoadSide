import LoadSideCore
import SwiftUI

struct ActivityView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var confirmClear = false
    @State private var search = ""

    private var matches: [JobRecord] {
        model.history.filter { $0.matches(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                PageHeading(title: "Activity")
                Spacer()
                if !model.history.isEmpty {
                    FilterField(prompt: "Find app, status or error code", text: $search).frame(width: 256)
                    Button("Clear History…") { confirmClear = true }
                }
            }.padding(AppMetrics.pagePadding)
            if let notice = model.storageNotice { InlineNotice(message: notice).padding(.horizontal, 30).padding(.bottom, 16) }
            Rule()
            if model.history.isEmpty {
                EmptyState(
                    symbol: "clock.arrow.circlepath", title: "No export activity",
                    description: "Each export leaves a local record of checks, warnings and errors. The last 50 sessions appear here.",
                    actionTitle: "Open Workspace", action: { model.section = .workspace })
            } else if matches.isEmpty {
                EmptyState(
                    symbol: "magnifyingglass", title: "No matching exports", description: "Try another app name or status.",
                    actionTitle: "Clear search", action: { search = "" })
            } else {
                let jobs = matches
                let selection = jobs.first { $0.id == model.selectedJobID } ?? jobs.first
                HSplitView {
                    List(selection: Binding<UUID?>(get: { selection?.id }, set: { model.selectedJobID = $0 })) {
                        ForEach(jobs) { job in
                            VStack(alignment: .leading, spacing: 7) {
                                Text(job.sourceName).font(.system(size: 14, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                                    .help(job.sourceName)
                                HStack {
                                    JobStatusLabel(status: job.status)
                                    Spacer()
                                    if job.jobMode == .injectOnly {
                                        Text("Inject only").font(.system(size: 12)).foregroundStyle(Palette.muted)
                                    }
                                }
                                Text(job.startedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                            }.padding(.vertical, 10).tag(job.id).accessibilityElement(children: .combine)
                        }
                    }
                    .listStyle(.inset).scrollContentBackground(.hidden).background(Palette.paper)
                    .frame(minWidth: 246, idealWidth: 299, maxWidth: 350)
                    if let selection {
                        ScrollView {
                            JobDetailView(model: model, job: selection)
                                .padding(AppMetrics.pagePadding).frame(maxWidth: 860)
                        }
                        .frame(minWidth: 500, maxWidth: .infinity)
                        .id(selection.id)
                    }
                }
            }
        }
        .alert("Clear local export history?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Clear History", role: .destructive) {
                model.clearHistory()
                search = ""
            }
        } message: {
            Text(
                "This clears all saved logs and verification records, including hidden search results. Exported files and any running session stay intact."
            )
        }
    }
}

struct JobDetailView: View {
    @ObservedObject var model: WorkspaceModel
    let job: JobRecord
    @State private var showDetails = true
    @State private var issuesOnly = false
    private var outputExists: Bool { FileManager.default.fileExists(atPath: job.output.path) }
    private var issues: [SigningEvent] { job.events.filter { $0.level != .info } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(job.result?.displayName ?? job.injectionResult?.displayName ?? job.sourceName)
                        .font(.system(size: 22, weight: .semibold)).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                    Text(job.startedAt.formatted(date: .abbreviated, time: .standard)).helperText()
                }
                Spacer()
                JobStatusLabel(status: job.status).fixedSize()
            }
            if job.status == .running {
                ProgressView(value: job.events.map(\.fraction).max() ?? 0).accessibilityLabel("Export progress")
                Text(model.isCancelling ? "Stopping safely…" : job.events.last?.message ?? "Preparing export…").helperText()
            }
            if let failure = job.failure {
                InlineNotice(message: failure, color: job.status == .failed ? Palette.error : Palette.warning)
            }
            if let code = job.errorCode {
                Text(code).font(.system(size: 12, design: .monospaced)).foregroundStyle(Palette.muted).textSelection(.enabled)
            }
            if let recovery = job.recovery { Text(recovery).helperText().textSelection(.enabled) }
            if job.status == .completed, !outputExists {
                Text("The IPA moved or was deleted. Its verification record is still available.").helperText()
            }
            if job.injectionResult != nil {
                InlineNotice(message: "Injection and archive checks completed. Sign this IPA before installation.", symbol: "signature")
            }
            if let warnings = job.result?.warnings ?? job.injectionResult?.warnings {
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in InlineNotice(message: warning) }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { actions }
                VStack(alignment: .leading, spacing: 10) { actions }
            }
            Rule()
            DisclosureGroup(isExpanded: $showDetails) {
                details.padding(.top, 10)
            } label: {
                SectionHeading(title: job.status == .completed ? "Export details" : "Session details")
            }
            Rule()
            log
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 11) {
            MetadataRow(label: "Workflow", value: job.jobMode == .injectOnly ? "Inject only · unsigned export" : "Sign and export")
            if let result = job.result {
                MetadataRow(label: "Bundle ID", value: result.bundleIdentifier, monospaced: true)
                MetadataRow(label: "Certificate", value: result.certificateName)
                MetadataRow(label: "Team", value: result.teamIdentifier, monospaced: true)
                MetadataRow(label: "Verified code", value: "\(result.signedCodeCount) objects")
                MetadataRow(label: "Injected", value: "\(result.injectedLibraryCount) libraries")
            } else if let result = job.injectionResult {
                MetadataRow(label: "Bundle ID", value: result.bundleIdentifier, monospaced: true)
                MetadataRow(label: "Injected", value: "\(result.injectedLibraryCount) libraries")
            }
            if let checksum = job.result?.sha256 ?? job.injectionResult?.sha256 {
                MetadataRow(label: "Output", value: job.output.path)
                MetadataRow(label: "SHA-256", value: checksum, monospaced: true)
            }
            if job.jobMode != .injectOnly {
                MetadataRow(label: "Entitlements", value: job.entitlementPolicy == .strict ? "Strict" : "Compatible (removals allowed)")
                if let policy = job.extensionProfilePolicy, job.removeExtensions != true {
                    MetadataRow(
                        label: "Extension profiles",
                        value: policy == .reuseMain
                            ? "Reuse main identity (experimental)" : "Require matching profiles")
                }
            }
            if let remove = job.removeExtensions {
                MetadataRow(label: "Extensions", value: remove ? "Removal requested" : "Keep extensions")
            }
            if let finished = job.finishedAt {
                MetadataRow(label: "Duration", value: "\(String(format: "%.1f", finished.timeIntervalSince(job.startedAt))) seconds")
            }
            MetadataRow(label: "Session", value: job.id.uuidString, monospaced: true)
        }
    }

    private var log: some View {
        let events = issuesOnly ? issues : job.events
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeading(title: "Event log")
                Text("\(events.count)").font(.system(size: 12, design: .monospaced)).foregroundStyle(Palette.muted)
                Spacer()
                if !issues.isEmpty || issuesOnly {
                    Toggle("Warnings and errors", isOn: $issuesOnly).toggleStyle(.checkbox).tint(Palette.selection)
                        .font(.system(size: 13)).accessibilityIdentifier("activity.issues")
                }
            }
            if job.events.isEmpty {
                Text(job.status == .running ? "Waiting for the export engine…" : "No events were recorded.").helperText()
            } else if events.isEmpty {
                Text("No warnings or errors in the current log.").helperText()
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(events) { event in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(event.date.formatted(date: .omitted, time: .standard))
                                .font(.system(size: 11, design: .monospaced)).foregroundStyle(Palette.muted)
                                .frame(width: 91, alignment: .leading)
                            Image(
                                systemName: event.level == .error
                                    ? "xmark.octagon" : event.level == .warning ? "exclamationmark.triangle" : "info.circle"
                            )
                            .foregroundStyle(event.level == .info ? Palette.muted : eventColor(event)).font(.system(size: 12))
                            .frame(width: 14).accessibilityLabel(event.level.rawValue)
                            Text(event.message).font(.system(size: 12, design: .monospaced)).foregroundStyle(eventColor(event))
                                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }.padding(.vertical, 11)
                        Rule()
                    }
                }
            }
        }
    }

    @ViewBuilder private var actions: some View {
        if job.status == .completed {
            Button {
                model.reveal(job.output)
            } label: {
                Label("Show in Finder", systemImage: "folder")
            }
            .disabled(!outputExists)
            .help(outputExists ? "Reveal exported IPA" : "This export has been moved or deleted")
        } else if job.status == .running && job.id == model.activeJobID {
            Button(model.isCancelling ? "Cancelling…" : "Cancel Export", action: model.cancel).disabled(model.isCancelling)
        } else if job.id == model.activeJobID {
            Button("Review inputs") { model.section = .workspace }
        }
        Button {
            model.exportDiagnostics(job)
        } label: {
            Label("Save Diagnostics…", systemImage: "square.and.arrow.up")
        }
    }

    private func eventColor(_ event: SigningEvent) -> Color {
        switch event.level {
        case .info: Palette.ink
        case .warning: Palette.warning
        case .error: Palette.error
        }
    }
}
