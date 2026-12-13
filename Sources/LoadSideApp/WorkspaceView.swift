import LoadSideCore
import SwiftUI

struct WorkspaceView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var targeted = false
    @State private var showingSaveProfile = false

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                inputs(height: geometry.size.height)
                    .frame(maxWidth: .infinity)
                    .disabled(model.inputsLocked)
                    .dropDestination(for: URL.self) { urls, _ in
                        model.accept(urls)
                    } isTargeted: {
                        targeted = $0
                    }
                Rule(vertical: true)
                ExportInspector(model: model)
                    .frame(width: AppMetrics.inspectorWidth(geometry.size.width))
                    .background(Palette.paper)
            }
        }
        .sheet(isPresented: $showingSaveProfile) { SaveSigningProfileSheet(model: model) }
    }

    private func inputs(height: CGFloat) -> some View {
        let compact = height < 610
        let spacing: CGFloat = compact ? 18 : 24
        let inset: CGFloat = compact ? 22 : AppMetrics.pagePadding
        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                PageHeading(title: model.isRunning ? "Exporting" : "New export")
                Spacer(minLength: 0)
                Picker("Workflow", selection: $model.jobMode) {
                    ForEach(JobMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
                }
                .pickerStyle(.segmented).labelsHidden().tint(Palette.selection).frame(width: 237)
                .accessibilityIdentifier("workspace.workflow")
                .help("Inject only exports an unsigned IPA. Sign it before installation.")
            }
            .padding(.horizontal, inset).padding(.top, inset).padding(.bottom, spacing)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: spacing) {
                        if let ipa = model.ipa {
                            SelectedArchive(model: model, url: ipa, targeted: targeted)
                        } else {
                            ArchiveDropButton(targeted: targeted, compact: compact, action: model.chooseIPA)
                                .frame(height: max(176, min(315, height - (compact ? 375 : 413))))
                        }
                        if model.jobMode == .sign {
                            SigningFiles(model: model, showingSaveProfile: $showingSaveProfile)
                        }
                        libraries
                        if let notice = model.storageNotice { InlineNotice(message: notice) }
                    }
                    .padding(.horizontal, inset).padding(.bottom, inset)
                    .frame(maxWidth: 830, alignment: .topLeading)
                    .frame(maxWidth: .infinity).id("files")
                }
                .onChange(of: model.ipa) { _, _ in proxy.scrollTo("files", anchor: .top) }
                .onChange(of: model.jobMode) { _, _ in proxy.scrollTo("files", anchor: .top) }
            }
        }
        .overlay {
            if targeted && !model.inputsLocked {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.accent, lineWidth: 2)
                    .padding(6).allowsHitTesting(false)
            }
        }
    }

    private var libraries: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                SectionHeading(title: "Injected libraries")
                if model.jobMode == .sign { Text("Optional").font(.system(size: 12)).foregroundStyle(Palette.muted) }
                Spacer()
                if !model.injections.isEmpty {
                    Button("Add…", action: model.chooseInjections).accessibilityLabel("Add injected libraries")
                }
            }
            if model.injections.isEmpty {
                Button(action: model.chooseInjections) {
                    HStack(spacing: 11) {
                        Image(systemName: "puzzlepiece.extension").font(.system(size: 17)).accessibilityHidden(true)
                        Text("Drop a DEB, dylib or framework").font(.system(size: 13))
                        Spacer()
                        Image(systemName: "plus").fontWeight(.medium)
                    }
                    .foregroundStyle(Palette.muted).padding(.horizontal, 16).frame(height: model.jobMode == .sign ? 50 : 86)
                    .background(Palette.paper.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.edge, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add injected libraries").accessibilityIdentifier("workspace.injections")
                .accessibilityHint("Choose DEB packages, dynamic libraries, or frameworks.")
                .help("Choose libraries or packages. DEB install scripts never run.")
            } else {
                ForEach(model.injections, id: \.self) { url in
                    Rule()
                    FileRow(url: url, symbol: url.pathExtension.lowercased() == "deb" ? "shippingbox" : "puzzlepiece.extension") {
                        model.injections.removeAll { $0 == url }
                    }
                }
            }
            if model.jobMode == .injectOnly {
                Text("Only add libraries you trust. LoadSide never runs DEB install scripts.").helperText()
            }
        }
    }
}

private struct ArchiveDropButton: View {
    let targeted: Bool
    let compact: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: compact ? 10 : 14) {
                ArchiveMark(detailed: true)
                    .frame(width: compact ? 70 : 92, height: compact ? 70 : 92)
                    .offset(y: targeted ? 4 : hovering ? -3 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovering || targeted)
                Text(targeted ? "Release to add files" : "Drop a decrypted IPA here")
                    .font(.system(size: compact ? 19 : 21, weight: .semibold)).tracking(-0.4)
                HStack(spacing: 14) {
                    Text("Choose IPA…").font(.system(size: 13, weight: .semibold))
                    Text("⌘O").font(.system(size: 12, weight: .medium)).opacity(0.83)
                }
                .padding(.horizontal, 16).frame(height: 34)
                .foregroundStyle(Palette.onAccent)
                .background(Palette.accent, in: RoundedRectangle(cornerRadius: 8))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DropSurface(targeted: targeted))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityLabel("Add an IPA").accessibilityIdentifier("workspace.ipa")
        .accessibilityHint("Choose a decrypted IPA, or drop it together with your signing files.")
        .help("Choose a decrypted IPA (⌘O) or drop your IPA, signing files and libraries together")
    }
}

private struct SelectedArchive: View {
    @ObservedObject var model: WorkspaceModel
    let url: URL
    let targeted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 13) {
                    ArchiveMark(detailed: true).frame(width: 55, height: 55)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(model.ipaInspection?.displayName ?? url.deletingPathExtension().lastPathComponent)
                            .font(.system(size: 18, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                        Text(url.lastPathComponent).font(.system(size: 12)).foregroundStyle(Palette.muted)
                            .lineLimit(1).truncationMode(.middle).help(url.path)
                    }
                    Spacer(minLength: 0)
                    Button("Change…", action: model.chooseIPA)
                        .accessibilityLabel("Change IPA").accessibilityIdentifier("workspace.ipa")
                    RemoveButton(label: "Remove IPA") { model.ipa = nil }
                }
                if let app = model.ipaInspection {
                    Rule()
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(app.bundleIdentifier).font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Text("\(app.extensionCount) \(app.extensionCount == 1 ? "extension" : "extensions")")
                            .font(.system(size: 12)).foregroundStyle(Palette.muted).fixedSize()
                    }
                } else if model.isInspectingIPA {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Inspecting app and extensions…").helperText()
                    }
                }
            }.padding(23).background(DropSurface(targeted: targeted))
            if let error = model.ipaInspectionError {
                InlineNotice(message: [error, model.ipaInspectionRecovery].compactMap { $0 }.joined(separator: " "), color: Palette.error)
                Button("Inspect again") { model.ipa = url }
            }
        }
    }
}

private struct SigningFiles: View {
    @ObservedObject var model: WorkspaceModel
    @Binding var showingSaveProfile: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionHeading(title: "Signing files")
                Spacer(minLength: 8)
                if model.isManagingSigningProfiles {
                    ProgressView().controlSize(.small).accessibilityLabel("Updating signing profile")
                } else {
                    if model.canSaveSigningProfile && model.selectedSigningProfileID == nil {
                        Button("Save profile…") { showingSaveProfile = true }
                            .buttonStyle(ActionStyle(kind: .quiet))
                    }
                    if !model.savedSigningProfiles.isEmpty { savedProfiles }
                }
            }.frame(minHeight: 28).padding(.bottom, 7)
            Rule()
            fileInput(
                "Certificate", detail: model.certificate?.lastPathComponent ?? "PKCS#12 file (.p12 or .pfx)",
                symbol: "key.horizontal", actionTitle: model.certificate == nil ? "Import P12…" : "Replace…",
                action: model.chooseCertificate
            )
            if model.certificate != nil {
                HStack(spacing: 10) {
                    SecureField(
                        model.selectedSigningProfile?.remembersPassword == true ? "Use password from Keychain" : "P12 password",
                        text: $model.password
                    )
                    .inputField().accessibilityLabel("Certificate password")
                    .help("Leave blank for a passwordless certificate or to use a remembered password.")
                    RemoveButton(label: "Remove certificate") { model.certificate = nil }
                }.padding(.leading, 36).padding(.bottom, 14)
                if model.selectedSigningProfile?.remembersPassword == true && model.password.isEmpty {
                    Text("Keychain is accessed when signing starts.").helperText().padding(.leading, 36).padding(.bottom, 12)
                }
            }
            Rule()
            fileInput(
                "Provisioning profiles", detail: model.profiles.isEmpty ? ".mobileprovision for the app and its extensions" : nil,
                symbol: "doc.text", actionTitle: "Add…", action: model.chooseProfiles)
            ForEach(model.profiles, id: \.self) { url in
                profileRow(url).padding(.leading, 36).padding(.bottom, 14)
            }
            Rule()
            if let notice = model.savedProfileNotice {
                HStack(alignment: .top) {
                    InlineNotice(message: notice, color: Palette.accent, symbol: "info.circle")
                    RemoveButton(label: "Dismiss profile notice") { model.savedProfileNotice = nil }
                }.padding(.top, 12)
            }
        }
    }

    private var savedProfiles: some View {
        Menu {
            if model.selectedSigningProfileID != nil {
                Button("Use other files") { Task { await model.selectSigningProfile(nil) } }
                Divider()
            }
            ForEach(model.savedSigningProfiles) { profile in
                Button(profile.name) { Task { await model.selectSigningProfile(profile.id) } }
                    .disabled(profile.issue != nil)
            }
            Divider()
            Button("Manage Profiles…") { model.section = .signingProfiles }
        } label: {
            Text(model.selectedSigningProfile?.name ?? "Use saved profile").lineLimit(1).truncationMode(.middle)
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 174).accessibilityLabel("Saved signing profile")
    }

    private func fileInput(_ title: String, detail: String?, symbol: String, actionTitle: String, action: @escaping () -> Void) -> some View
    {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 18)).frame(width: 24).foregroundStyle(Palette.muted).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .medium))
                if let detail {
                    Text(detail).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(2).truncationMode(.middle).help(detail)
                }
            }
            Spacer(minLength: 2)
            Button(actionTitle, action: action).accessibilityLabel("\(actionTitle) \(title)")
        }.padding(.vertical, 13)
    }

    private func profileRow(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            FileRow(url: url, symbol: "doc") { model.profiles.removeAll { $0 == url } }
            switch model.profileInspections[url] {
            case .valid(let profile):
                Text(profile.name).font(.system(size: 13, weight: .semibold))
                Text(profile.applicationIdentifier).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                Text(
                    "\(profile.distribution) · \(profile.deviceCount) devices · Expires \(profile.expiresAt.formatted(date: .abbreviated, time: .omitted))"
                )
                .helperText()
                if profile.distribution == "App Store" {
                    InlineNotice(message: "For direct installation, replace the App Store profile with Ad Hoc, Development or Enterprise.")
                }
            case .invalid(let message, let recovery):
                InlineNotice(message: message + " " + recovery, color: Palette.error)
                Button("Check again") { model.inspectProfile(url) }
            case .inspecting, .none:
                HStack {
                    ProgressView().controlSize(.mini)
                    Text("Validating profile…").helperText()
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}
