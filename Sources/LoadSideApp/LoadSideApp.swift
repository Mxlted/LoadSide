import AppKit
import SwiftUI

enum AppSection: String, CaseIterable, Identifiable {
    case workspace = "Workspace", signingProfiles = "Signing Profiles", library = "Local Library", activity = "Activity", guide = "Help"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .workspace: "rectangle.split.2x1"
        case .library: "books.vertical"
        case .signingProfiles: "person.text.rectangle"
        case .activity: "clock.arrow.circlepath"
        case .guide: "questionmark.circle"
        }
    }
}

@main
struct LoadSideApp: App {
    @StateObject private var model = WorkspaceModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup("LoadSide") {
            MainView(model: model, reserveTrafficLights: true)
                .ignoresSafeArea(.container, edges: .top)
                .tint(Palette.accent)
                .font(.system(size: 14))
                .controlSize(.regular)
                .frame(minWidth: AppMetrics.minimumWindowSize.width, minHeight: AppMetrics.minimumWindowSize.height)
                .onOpenURL { model.accept([$0]) }
                .onAppear { delegate.model = model }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: AppMetrics.defaultWindowSize.width, height: AppMetrics.defaultWindowSize.height)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open IPA…", action: model.chooseIPA).keyboardShortcut("o").disabled(model.inputsLocked)
                Button("New Session", action: model.reset).keyboardShortcut("n").disabled(
                    model.isRunning || model.isManagingSigningProfiles)
            }
            CommandMenu("Workflow") {
                Button(model.jobMode == .sign ? "Sign & Export…" : "Inject & Export…", action: model.beginSigning).keyboardShortcut("r")
                    .disabled(!model.canSign)
                Button("Cancel Export", action: model.cancel).keyboardShortcut(".").disabled(!model.isRunning || model.isCancelling)
                Divider()
                Button("Import Certificate…", action: model.chooseCertificate).disabled(model.inputsLocked || model.jobMode == .injectOnly)
                Button("Add Provisioning Profiles…", action: model.chooseProfiles).disabled(
                    model.inputsLocked || model.jobMode == .injectOnly)
                Button("Add Injection…", action: model.chooseInjections).disabled(model.inputsLocked)
                Divider()
                Button("Workspace") { model.section = .workspace }.keyboardShortcut("1")
                Button("Signing Profiles") { model.section = .signingProfiles }.keyboardShortcut("2")
                Button("Local Library") { model.section = .library }.keyboardShortcut("3")
                Button("Activity") { model.section = .activity }.keyboardShortcut("4")
            }
            CommandGroup(replacing: .help) {
                Button("LoadSide Help") { model.section = .guide }.keyboardShortcut("?", modifiers: .command)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: WorkspaceModel?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model?.isRunning == true else {
            guard let library = model?.localLibrary, library.needsShutdown else { return .terminateNow }
            Task {
                await library.stop()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        let alert = NSAlert()
        alert.messageText = "An export is still running"
        alert.informativeText = "Keep LoadSide open while it finishes, or cancel the operation before quitting."
        alert.addButton(withTitle: "Keep Exporting")
        alert.addButton(withTitle: "Cancel Operation")
        if alert.runModal() == .alertSecondButtonReturn { model?.cancel() }
        return .terminateCancel
    }
}

struct MainView: View {
    @ObservedObject var model: WorkspaceModel
    var reserveTrafficLights = false

    var body: some View {
        VStack(spacing: 0) {
            NavigationBar(model: model, library: model.localLibrary)
                .padding(.leading, reserveTrafficLights ? 82 : 24)
                .padding(.trailing, 20)
            Rule()
            GeometryReader { viewport in
                destination.frame(width: viewport.size.width, height: viewport.size.height, alignment: .topLeading)
            }
        }
        .background(Palette.background)
        .foregroundStyle(Palette.ink)
        .buttonStyle(ActionStyle())
        .disclosureGroupStyle(FullRowDisclosureStyle())
        .alert("Unable to complete action", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK") { model.notice = nil }
        } message: {
            Text(model.notice ?? "")
        }
    }

    @ViewBuilder private var destination: some View {
        switch model.section {
        case .workspace: WorkspaceView(model: model)
        case .signingProfiles: SigningProfilesView(model: model)
        case .library: LocalLibraryView(model: model)
        case .activity: ActivityView(model: model)
        case .guide: GuideView(disclosures: model.disclosurePreferences)
        }
    }
}

private struct NavigationBar: View {
    @ObservedObject var model: WorkspaceModel
    @ObservedObject var library: LocalLibraryModel
    @State private var hovered: AppSection?

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                ArchiveMark().frame(width: 27, height: 27)
                Text("LoadSide").font(.system(size: 19, weight: .bold)).tracking(-0.7)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                item(.workspace, label: "Workspace")
                item(.signingProfiles, label: "Profiles")
                item(.library, label: library.session == nil ? "Library" : "Sharing")
                item(.activity, label: "Activity")
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Button(action: model.reset) {
                    Label("New Session", systemImage: "plus")
                }
                .buttonStyle(ActionStyle(kind: .quiet))
                .help("New session (⌘N)").accessibilityIdentifier("workspace.new")
                .disabled(model.inputsLocked)
                Rule(vertical: true).frame(height: 18)
                item(.guide, label: "Help")
            }
        }
        .lineLimit(1).frame(height: 58)
    }

    private func item(_ section: AppSection, label: String) -> some View {
        let selected = model.section == section
        let sharing = section == .library && library.session != nil
        return Button {
            model.section = section
        } label: {
            HStack(spacing: 7) {
                if section == .activity && model.isRunning || section == .library && library.isChangingServer {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: sharing ? "antenna.radiowaves.left.and.right" : section.symbol)
                        .font(.system(size: section == .guide ? 17 : 14, weight: .medium))
                        .foregroundStyle(sharing ? Palette.success : selected ? Palette.accent : Palette.muted)
                }
                if section != .guide {
                    Text(label).font(.system(size: 13, weight: .semibold))
                }
            }
            .foregroundStyle(selected || hovered == section ? Palette.ink : Palette.muted)
            .padding(.horizontal, 10).frame(height: 36)
            .background(hovered == section ? Palette.ink.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .frame(height: 58)
            .overlay(alignment: .bottom) {
                if selected { Rectangle().fill(Palette.pigment).frame(height: 3) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in hovered = hovering ? section : nil }
        .help(section.rawValue)
        .accessibilityLabel(sharing ? "Local Library, sharing is on" : section.rawValue)
        .accessibilityIdentifier("navigation.\(section)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
