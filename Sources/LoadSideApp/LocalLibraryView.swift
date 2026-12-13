import AppKit
import CoreImage.CIFilterBuiltins
import LoadSideCore
import SwiftUI

struct LocalLibraryView: View {
    @ObservedObject var model: WorkspaceModel
    @ObservedObject private var library: LocalLibraryModel
    @State private var removing: LocalAppRecord?
    @State private var search = ""

    init(model: WorkspaceModel) {
        self.model = model
        library = model.localLibrary
    }

    private var visibleApps: [LocalAppRecord] {
        library.apps.filter {
            search.isEmpty || $0.displayName.localizedCaseInsensitiveContains(search)
                || $0.bundleIdentifier.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                catalog.frame(maxWidth: .infinity)
                Rule(vertical: true)
                LibrarySharingView(library: library)
                    .frame(width: AppMetrics.inspectorWidth(geometry.size.width))
                    .background(Palette.paper)
            }
        }
        .task { await library.refresh() }
        .alert(
            "Remove library copy?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { app in
            Button("Cancel", role: .cancel) {}
            Button("Remove Copy", role: .destructive) { Task { await library.remove(app) } }
        } message: { app in
            Text(
                "“\(app.displayName)” will no longer be available in your library or through its sharing link. The original export stays on disk."
            )
        }
    }

    private var catalog: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                PageHeading(title: "Local Library")
                Spacer()
                if library.isUpdating { ProgressView().controlSize(.small).accessibilityLabel("Updating library") }
                Button(action: library.revealLibrary) { Label("Show Folder", systemImage: "folder") }
                Menu {
                    Button("Add Completed Exports from Activity") {
                        Task { await library.addPreviousExports(model.history.filter { $0.status == .completed }.compactMap(\.result)) }
                    }.disabled(library.isUpdating || model.history.allSatisfy { $0.result == nil })
                    Button("Refresh Library") { Task { await library.refresh() } }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Library actions")
            }
            if library.apps.isEmpty {
                LibraryEmptyState(model: model)
            } else {
                HStack {
                    Text("\(library.apps.count) signed \(library.apps.count == 1 ? "app" : "apps")").smallLabel()
                    Spacer()
                    FilterField(prompt: "Find app or bundle ID", text: $search).frame(maxWidth: 220)
                }
                if visibleApps.isEmpty {
                    EmptyState(
                        symbol: "magnifyingglass", title: "No matching apps", description: "Try another name or bundle ID.",
                        actionTitle: "Clear search", action: { search = "" })
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            Rule()
                            ForEach(visibleApps) { app in
                                row(app)
                                Rule()
                            }
                        }
                    }
                }
                Label("Removing a copy keeps your original export.", systemImage: "doc.on.doc").helperText()
            }
        }.padding(AppMetrics.pagePadding)
    }

    private func row(_ app: LocalAppRecord) -> some View {
        HStack(spacing: 15) {
            ArchiveFileIcon()
            VStack(alignment: .leading, spacing: 5) {
                Text(app.displayName).font(.system(size: 16, weight: .semibold)).lineLimit(2).help(app.displayName)
                Text(app.bundleIdentifier).font(.system(size: 12, design: .monospaced)).foregroundStyle(Palette.muted)
                    .lineLimit(1).truncationMode(.middle).help(app.bundleIdentifier).textSelection(.enabled)
                if let version = app.bundleVersion {
                    Text("Build \(version) · \(app.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(2)
                } else {
                    Text("Download only · Export again for install metadata").font(.system(size: 12)).foregroundStyle(Palette.warning)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(ByteCountFormatter.string(fromByteCount: app.byteCount, countStyle: .file)).font(.system(size: 12)).foregroundStyle(
                Palette.muted)
            Menu {
                Button("Remove Library Copy…", role: .destructive) { removing = app }
                    .disabled(library.isUpdating)
            } label: {
                Image(systemName: "ellipsis")
            }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Actions for \(app.displayName)")
        }.padding(.vertical, 16)
    }
}

struct LibraryEmptyState: View {
    @ObservedObject var model: WorkspaceModel

    var body: some View {
        EmptyState(
            symbol: "books.vertical", title: "Your next signed app goes here",
            description: "LoadSide keeps a private copy after signing. Add earlier exports from Activity using the library menu.",
            actionTitle: "Open Workspace",
            action: {
                model.jobMode = .sign
                model.section = .workspace
            }
        ).disabled(model.inputsLocked)
    }
}

private struct LibrarySharingView: View {
    @ObservedObject var library: LocalLibraryModel
    @State private var showAddresses = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionHeading(title: "Share library")
                Spacer()
                if library.isChangingServer {
                    ProgressView().controlSize(.small)
                } else {
                    Label(library.session == nil ? "Off" : "On", systemImage: "antenna.radiowaves.left.and.right")
                        .foregroundStyle(library.session == nil ? Palette.muted : Palette.success)
                        .font(.system(size: 13, weight: .medium))
                }
            }.frame(minHeight: 32)
            Rule()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let notice = library.notice {
                        HStack(alignment: .top) {
                            InlineNotice(message: notice)
                            RemoveButton(label: "Dismiss notice") { library.notice = nil }
                        }
                    }
                    if let session = library.session {
                        activeSession(session)
                    } else {
                        settings
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if library.isChangingServer {
                Text(library.serverStatus).helperText()
                Button(library.isStopping ? "Stopping…" : "Cancel Setup") { Task { await library.stop() } }.disabled(library.isStopping)
            } else if library.session != nil {
                Button(role: .destructive) {
                    Task { await library.stop() }
                } label: {
                    Label("Stop Sharing", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }.buttonStyle(ActionStyle(kind: .primary, large: true))
            } else {
                if library.apps.isEmpty {
                    Text("Add a signed app to enable sharing.").helperText()
                } else {
                    Text(
                        library.apps.count == 1
                            ? "Shares this app and future signed exports."
                            : "Shares all \(library.apps.count) apps and future signed exports."
                    )
                    .helperText()
                }
                Button(action: library.start) {
                    Label("Start Sharing", systemImage: "antenna.radiowaves.left.and.right").frame(maxWidth: .infinity)
                }
                .buttonStyle(ActionStyle(kind: .primary, large: true))
                .accessibilityIdentifier("library.start")
                .disabled(!library.canStart)
            }
        }
        .padding(26)
        .onChange(of: library.session?.browserURL) { _, _ in showAddresses = false }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Connection", selection: $library.sharingMode) {
                ForEach(LibrarySharingMode.supported) { mode in Text(mode.rawValue).tag(mode) }
            }.pickerStyle(.menu)
            switch library.sharingMode {
            case .automaticHTTPS:
                Text(
                    "A temporary HTTPS link enables Install in Safari. Library traffic passes through Cloudflare over the internet. Signing files stay on this Mac."
                ).helperText()
                DisclosureGroup("Connection details") {
                    Text(
                        "On first use, LoadSide downloads and verifies Cloudflare’s helper (about 20 MB). The address changes with each session."
                    ).helperText()
                }
            case .localDownloads:
                Text("Devices on your local network can download apps over unencrypted HTTP. Installation links require HTTPS.")
                    .helperText()
            case .customHTTPS:
                TextField("https://apps.example.com", text: $library.httpsBaseURL).inputField().accessibilityLabel("HTTPS server address")
                Text("Forward the entire path to this port on your Mac. Your device must trust the server’s HTTPS certificate.")
                    .helperText()
            }
            if #unavailable(macOS 15) {
                Text("Automatic HTTPS requires macOS 15 or later.").helperText()
            }
            HStack {
                Text("Local port")
                Spacer()
                TextField("8787", text: $library.port).inputField().frame(width: 84).accessibilityLabel("Local sharing port")
            }
            Rule()
            Label(
                "Anyone with the link can download the whole library. Stop sharing or quit LoadSide to invalidate the link.",
                systemImage: "link"
            )
            .helperText()
        }.font(.system(size: 13)).disabled(library.isChangingServer)
    }

    private func activeSession(_ session: LocalAppServerSession) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(
                session.installEnabled
                    ? "Open the link in Safari and tap Install on device. Keep LoadSide open. Device eligibility still applies."
                    : "Download apps on the same network. Keep LoadSide open. Switch to HTTPS for installation links."
            ).helperText()
            ShareQRCode(url: session.browserURL)
            Text(session.browserURL.absoluteString).font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Copy Link", action: library.copyAddress)
                Button("Open") { NSWorkspace.shared.open(session.browserURL) }
            }
            DisclosureGroup("Other addresses", isExpanded: $showAddresses) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("On this Mac · \(session.localURL.absoluteString)")
                    ForEach(session.networkURLs, id: \.self) { url in Text(url.absoluteString) }
                }.font(.system(size: 12, design: .monospaced)).textSelection(.enabled).padding(.top, 8)
            }
            InlineNotice(
                message: "Anyone with this link can download every app, including new exports. Local HTTP links are unencrypted.",
                symbol: "link")
        }
    }
}

private struct ShareQRCode: View {
    let url: URL
    private var image: CGImage? {
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data(url.absoluteString.utf8)
        generator.correctionLevel = "M"
        guard let output = generator.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 4, y: 4))
        return CIContext().createCGImage(scaled, from: scaled.extent)
    }
    var body: some View {
        if let image {
            HStack(spacing: 14) {
                Image(decorative: image, scale: 1).interpolation(.none).resizable()
                    .frame(width: 132, height: 132).padding(9).background(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                Text("Scan with your device’s camera to open the library.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            }.accessibilityLabel("QR code for the sharing address shown above")
        }
    }
}
