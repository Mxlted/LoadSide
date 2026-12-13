import LoadSideCore
import SwiftUI

struct SigningProfilesView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var showSave = false
    @State private var renaming: SavedSigningProfile?
    @State private var deleting: SavedSigningProfile?
    @State private var targeted = false
    @State private var search = ""

    private var profiles: [SavedSigningProfile] {
        model.savedSigningProfiles.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                PageHeading(title: "Signing Profiles")
                Spacer()
                if model.isManagingSigningProfiles {
                    ProgressView().controlSize(.small).accessibilityLabel("Updating profiles")
                }
                if model.canSaveSigningProfile && model.selectedSigningProfileID == nil {
                    Button("Save Current Identity…") { showSave = true }.buttonStyle(ActionStyle(kind: .primary))
                }
                Button(action: model.chooseSigningFiles) {
                    Label("Import signing files…", systemImage: "plus")
                }
                .help("Importing a certificate here replaces the current signing files. Saved profiles stay intact.")
                .disabled(model.inputsLocked)
            }
            .padding(.top, AppMetrics.pagePadding)
            if !model.savedSigningProfiles.isEmpty {
                HStack {
                    Text("\(model.savedSigningProfiles.count) saved").smallLabel()
                    Spacer()
                    FilterField(prompt: "Find a profile", text: $search).frame(maxWidth: 240)
                }
            }
            if let notice = model.savedProfileNotice {
                HStack(alignment: .top) {
                    InlineNotice(message: notice, color: Palette.accent, symbol: "info.circle")
                    RemoveButton(label: "Dismiss profile notice") { model.savedProfileNotice = nil }
                }
            }
            if model.savedSigningProfiles.isEmpty {
                EmptyState(
                    symbol: "person.text.rectangle", title: "No saved signing profiles",
                    description: model.canSaveSigningProfile
                        ? "Save the current identity to reuse it with your next IPA."
                        : "Drop a P12 and its provisioning profiles here. Enter the password in Workspace, then choose Save profile.",
                    actionTitle: "Open Workspace",
                    action: {
                        model.jobMode = .sign
                        model.section = .workspace
                    }
                )
                .disabled(model.inputsLocked)
            } else if profiles.isEmpty {
                EmptyState(
                    symbol: "magnifyingglass", title: "No matching profiles", description: "Try another profile name.",
                    actionTitle: "Clear search", action: { search = "" })
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Rule()
                        ForEach(profiles) { profile in
                            profileRow(profile)
                            Rule()
                        }
                    }
                }
            }
            Label("Copies stay on this Mac. Passwords are saved in Keychain only if you choose.", systemImage: "lock")
                .helperText().padding(.bottom, 22)
        }
        .padding(.horizontal, AppMetrics.pagePadding)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            model.accept(urls, kind: .signingFiles)
        } isTargeted: {
            targeted = $0
        }
        .overlay {
            if targeted && !model.inputsLocked {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.accent, lineWidth: 2)
                    .padding(6).allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showSave) { SaveSigningProfileSheet(model: model) }
        .sheet(item: $renaming) { profile in RenameSigningProfileSheet(model: model, profile: profile) }
        .alert("Delete signing profile?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Cancel", role: .cancel) { deleting = nil }
            Button("Delete", role: .destructive) {
                if let profile = deleting { Task { await model.deleteSigningProfile(profile.id) } }
                deleting = nil
            }
        } message: {
            Text(
                "Delete “\(deleting?.name ?? "")”, its copies and its remembered password. Original files stay intact. Deleting the selected profile clears the signing inputs."
            )
        }
    }

    private func profileRow(_ profile: SavedSigningProfile) -> some View {
        let selected = model.selectedSigningProfileID == profile.id
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 18) {
                Image(systemName: selected ? "checkmark.seal.fill" : "person.text.rectangle")
                    .font(.system(size: 26)).foregroundStyle(selected ? Palette.success : Palette.muted)
                    .frame(width: 39).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(profile.name).font(.system(size: 16, weight: .semibold)).lineLimit(2).help(profile.name)
                    if profile.issue == nil {
                        Text(
                            "\(profile.profileCount) provisioning profile\(profile.profileCount == 1 ? "" : "s") · \(profile.remembersPassword ? "Password in Keychain" : "Password not saved")"
                        )
                        .helperText()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                // Unreadable records use sentinel dates, never present them as real metadata.
                VStack(alignment: .leading, spacing: 5) {
                    if profile.expiresAt != .distantPast {
                        let expired = profile.expiresAt <= Date()
                        Text(
                            "\(expired ? "Expired" : "Earliest expiry") \(profile.expiresAt.formatted(date: .abbreviated, time: .omitted))"
                        )
                        .foregroundStyle(expired ? Palette.warning : Palette.ink)
                    }
                    if profile.createdAt != .distantPast {
                        Text("Saved \(profile.createdAt.formatted(date: .abbreviated, time: .omitted))").foregroundStyle(Palette.muted)
                    }
                }.font(.system(size: 13)).frame(width: 193, alignment: .leading)
                if selected {
                    Text("Selected").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.success)
                }
                Button(selected ? "Open" : "Use Profile") {
                    Task {
                        await model.selectSigningProfile(profile.id)
                        if model.selectedSigningProfileID == profile.id {
                            model.jobMode = .sign
                            model.section = .workspace
                        }
                    }
                }.disabled(model.inputsLocked || profile.issue != nil)
                Menu {
                    Button("Rename…") { renaming = profile }.disabled(profile.issue != nil)
                    Button("Delete…", role: .destructive) { deleting = profile }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Actions for \(profile.name)")
                .disabled(model.inputsLocked)
            }
            if let issue = profile.issue, issue != model.savedProfileNotice { InlineNotice(message: issue, color: Palette.error) }
        }.padding(.vertical, 18)
    }
}

struct SaveSigningProfileSheet: View {
    @ObservedObject var model: WorkspaceModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var rememberPassword = false
    @State private var enteredPassword = ""
    @State private var attemptedSave = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Save signing profile").font(.system(size: 20, weight: .semibold))
                Text("Reuse this certificate and its provisioning profiles.").font(.system(size: 13)).foregroundStyle(Palette.muted)
            }
            VStack(alignment: .leading, spacing: 10) {
                TextField("Profile name", text: $name).inputField().focused($nameFocused).accessibilityLabel("Signing profile name")
                SecureField("P12 password", text: $enteredPassword).inputField().accessibilityLabel("Certificate password")
            }.disabled(model.isManagingSigningProfiles)
            Panel(padding: 13) {
                VStack(alignment: .leading, spacing: 9) {
                    if let certificate = model.certificate { FileRow(url: certificate, symbol: "key.horizontal") }
                    Text(
                        "\(model.profiles.count) provisioning profile\(model.profiles.count == 1 ? "" : "s") will be copied with the certificate."
                    ).font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Remember P12 password in Keychain", isOn: $rememberPassword).disabled(model.isManagingSigningProfiles).toggleStyle(
                    .checkbox
                ).tint(Palette.selection).font(.system(size: 13))
                Text(
                    rememberPassword
                        ? "The current password will be stored as a local Keychain password item. The signing identity is never imported into your login keychain."
                        : "The password will not be saved. Enter it again when you use this signing profile."
                )
                .font(.system(size: 12)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            if attemptedSave, let notice = model.savedProfileNotice { InlineNotice(message: notice, color: Palette.error) }
            Rule()
            HStack {
                if model.isManagingSigningProfiles { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(model.isManagingSigningProfiles)
                Button("Save Profile") {
                    attemptedSave = true
                    let previousIDs = Set(model.savedSigningProfiles.map(\.id))
                    Task {
                        await model.saveSigningProfile(name: name, rememberPassword: rememberPassword, enteredPassword: enteredPassword)
                        if model.savedSigningProfiles.contains(where: { !previousIDs.contains($0.id) }) { dismiss() }
                    }
                }.keyboardShortcut(.defaultAction).buttonStyle(ActionStyle(kind: .primary))
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !model.canSaveSigningProfile)
            }
        }.padding(28).frame(width: 472).background(Palette.background).buttonStyle(ActionStyle())
            .interactiveDismissDisabled(model.isManagingSigningProfiles)
            .onAppear {
                enteredPassword = model.password
                nameFocused = true
            }
            .onChange(of: model.certificate) { _, _ in
                enteredPassword = ""
                if !model.isManagingSigningProfiles { dismiss() }
            }
    }
}

private struct RenameSigningProfileSheet: View {
    @ObservedObject var model: WorkspaceModel
    let profile: SavedSigningProfile
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var attemptedSave = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Rename signing profile").font(.system(size: 20, weight: .semibold))
            TextField("Profile name", text: $name).inputField().accessibilityLabel("Signing profile name")
            if attemptedSave, let notice = model.savedProfileNotice { InlineNotice(message: notice, color: Palette.error) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(model.isManagingSigningProfiles)
                Button("Rename") {
                    attemptedSave = true
                    Task {
                        await model.renameSigningProfile(profile.id, name: name)
                        if model.savedSigningProfiles.first(where: { $0.id == profile.id })?.name
                            == name.trimmingCharacters(in: .whitespacesAndNewlines)
                        {
                            dismiss()
                        }
                    }
                }.keyboardShortcut(.defaultAction).buttonStyle(ActionStyle(kind: .primary)).disabled(
                    name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isManagingSigningProfiles)
            }
        }.padding(26).frame(width: 429).background(Palette.background).buttonStyle(ActionStyle()).onAppear { name = profile.name }
            .interactiveDismissDisabled(model.isManagingSigningProfiles)
    }
}
