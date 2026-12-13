import SwiftUI

struct GuideView: View {
    @ObservedObject var disclosures: DisclosurePreferences
    @State private var search = ""

    private var searching: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var sections: [HelpSection] { HelpSection.matching(search) }

    var body: some View {
        ScrollViewReader { proxy in
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        PageHeading(title: "LoadSide Help")
                        Spacer()
                        if searching {
                            let count = sections.reduce(0) { $0 + $1.entries.count }
                            Text("\(count) \(count == 1 ? "result" : "results")").smallLabel()
                        } else {
                            HelpDisclosureControls(disclosures: disclosures)
                        }
                    }
                    FilterField(prompt: "Search topics and answers", text: $search)
                        .accessibilityIdentifier("help.search")
                    if sections.isEmpty {
                        EmptyState(
                            symbol: "magnifyingglass", title: "No topics found",
                            description: "Try a shorter term like “certificate” or “HTTPS”.",
                            actionTitle: "Clear search", action: { search = "" })
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 24) {
                                ForEach(sections) { group in
                                    section(group).id(group.id)
                                }
                            }.frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity)
                        }.id(search)
                    }
                }
                .padding(AppMetrics.pagePadding)
                Rule(vertical: true)
                ScrollView { index(proxy).padding(AppMetrics.pagePadding) }.frame(width: 300).background(Palette.paper)
            }
        }
    }

    private func section(_ group: HelpSection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: group.title).padding(.bottom, 12)
            Rule()
            ForEach(group.entries) { entry in
                let title = Text(entry.title).font(.system(size: 14, weight: .medium))
                let answer = Text(entry.answer).helperText().textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 16)
                if searching {
                    // Searching never overwrites disclosure choices made while browsing.
                    title.padding(.top, 14).padding(.bottom, 7).accessibilityAddTraits(.isHeader)
                    answer
                } else {
                    DisclosureGroup(isExpanded: disclosures.binding(entry.id)) {
                        answer.padding(.leading, 18)
                    } label: {
                        title
                    }
                    .disclosureGroupStyle(FullRowDisclosureStyle(headerVerticalPadding: 12))
                    .accessibilityIdentifier(entry.id.rawValue)
                }
                Rule()
            }
        }
    }

    private func index(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            if !sections.isEmpty {
                Text("Topics").smallLabel()
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(sections) { group in
                        Button {
                            proxy.scrollTo(group.id, anchor: .top)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: group.symbol).frame(width: 18).foregroundStyle(Palette.muted)
                                Text(group.title)
                                Spacer(minLength: 0)
                            }
                        }.buttonStyle(ActionStyle(kind: .quiet))
                    }
                }
                Rule().padding(.vertical, 5)
            }
            Text("Keyboard shortcuts").smallLabel()
            shortcut("New session", keys: "⌘N")
            shortcut("Open IPA", keys: "⌘O")
            shortcut("Export", keys: "⌘R")
            shortcut("Cancel export", keys: "⌘.")
            shortcut("Switch sections", keys: "⌘1–4")
            Rule().padding(.vertical, 5)
            if let version = Bundle.main.infoDictionary?["LoadSideVersion"] as? String {
                Text("LoadSide \(version)").helperText().textSelection(.enabled)
            }
        }
    }

    private func shortcut(_ title: String, keys: String) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            Text(keys).font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(Palette.muted)
        }.accessibilityElement(children: .combine)
    }
}

struct HelpSection: Identifiable {
    let title: String
    let symbol: String
    let entries: [Entry]
    var id: String { title }

    struct Entry: Identifiable {
        let id: DisclosureID
        let title: String
        let answer: String

        init(_ id: DisclosureID, _ title: String, _ answer: String) {
            self.id = id
            self.title = title
            self.answer = answer
        }
    }

    static func matching(_ query: String) -> [Self] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return all }
        return all.compactMap { group in
            if group.title.localizedCaseInsensitiveContains(term) { return group }
            let matches = group.entries.filter {
                $0.title.localizedCaseInsensitiveContains(term) || $0.answer.localizedCaseInsensitiveContains(term)
            }
            return matches.isEmpty ? nil : Self(title: group.title, symbol: group.symbol, entries: matches)
        }
    }

    private static let all = [
        Self(
            title: "Sign an app", symbol: "signature",
            entries: [
                Entry(
                    .chooseIPA, "Which IPA can I use?",
                    "Use a decrypted IPA you’re authorized to modify. Drop it in Workspace or press ⌘O. LoadSide inspects its bundle ID and extensions. It can’t remove FairPlay encryption."
                ),
                Entry(
                    .chooseIdentity, "What signing files do I need?",
                    "Add an Apple signing certificate and private key in a P12 or PFX file. Enter its password, if any. Add a .mobileprovision for the app and matching profiles for extensions and nested apps. Drop the files together or choose a saved profile."
                ),
                Entry(
                    .reviewPlan, "What should I review?",
                    "Check Export plan for the output name, bundle ID, extensions and libraries. Choose Edit to change options. App overrides take priority over automatic choices. A warning means the app’s identity or capabilities may change."
                ),
                Entry(
                    .signAndExport, "Where does my export go?",
                    "Press ⌘R and choose a new path. LoadSide checks credentials and entitlements, signs nested code first and verifies local signatures before writing the IPA. Your source files stay unchanged."
                )
            ]),
        Self(
            title: "Signing profiles", symbol: "person.text.rectangle",
            entries: [
                Entry(
                    .saveProfile, "Save an identity",
                    "Drop a P12 and its provisioning files in Profiles to replace the current signing inputs. In Workspace, enter the password and choose Save profile. LoadSide validates the files and keeps private copies on this Mac."
                ),
                Entry(
                    .rememberPassword, "How are passwords stored?",
                    "Remembering a password is optional and off by default. Only the password goes into macOS Keychain. LoadSide requests it when signing starts. Signing identities use a separate temporary keychain. Passwords stay out of history and diagnostics."
                ),
                Entry(
                    .manageProfiles, "Use, rename or delete a profile",
                    "Use Profile loads the saved files and checks them again. Choose Use other files in Workspace to clear the selection. In Profiles, use the actions menu to rename or delete. Deleting removes the managed copies and remembered password. Original files stay intact."
                )
            ]),
        Self(
            title: "IDs and capabilities", symbol: "checkmark.seal",
            entries: [
                Entry(
                    .bundleIdentity, "Why do the bundle ID and signing ID differ?",
                    "Keep original preserves the metadata ID. Without a match, one unambiguous exact profile identity can supply the signed application-identifier. A mismatch can affect Keychain access and services. Device behavior is unverified. Automatic may change metadata to match a profile. An explicit ID must be authorized."
                ),
                Entry(
                    .keepExtensions, "Which extensions need a profile?",
                    "Matching profiles always take priority. A matching wildcard may cover several bundles. Require matching profiles disables reuse. Nested apps always need matching profiles. Removing extensions loses features such as widgets and share actions."
                ),
                Entry(
                    .extensionCompatibility, "How does experimental reuse work?",
                    "By default, eligible unmatched child extensions keep their bundle IDs and use the main profile’s exact signing identity. They may share Keychain access and lose features such as app groups or file imports. Device behavior is unverified. Certificate, platform, device, validity and entitlement checks still apply."
                ),
                Entry(
                    .strictPolicy, "Strict or Compatible entitlements?",
                    "Both policies omit and log documented Apple-approval entitlements when unauthorized. Strict stops on other unsupported capabilities. Compatible allows their removal and logs each change. Push notifications or other features may stop working."
                ),
                Entry(
                    .profileEligibility, "Can I install a locally verified app?",
                    "Your profile must authorize the signing certificate, app, capabilities, distribution and device. App Store profiles don’t support direct installation. Offline checks cannot establish revocation status, installation or launch."
                )
            ]),
        Self(
            title: "Inject libraries", symbol: "puzzlepiece.extension",
            entries: [
                Entry(
                    .injectUnsigned, "Export without a certificate",
                    "Choose Inject only, add a decrypted IPA and one or more libraries, then export. The unsigned IPA has no embedded profiles or original signatures. Signature-only entitlements are lost. Sign before installation. Unsigned files stay out of Library."
                ),
                Entry(
                    .supportedInputs, "Which files can I add?",
                    "Add supported DEB packages, dylibs and frameworks. Sign & export also signs the injected code. LoadSide never runs DEB maintainer scripts. Only use libraries you trust."
                ),
                Entry(
                    .debLayout, "DEB layouts and filters",
                    "MobileSubstrate entry-point filters must target this app. Rootful and /var/jb layouts can include usr/lib dependencies, Library/Frameworks and adjacent resource bundles. Runtime class filters and library-only DEBs need explicit supported libraries."
                ),
                Entry(
                    .runtimeCompatibility, "Why might an injection fail?",
                    "Check for missing dependencies, incompatible architectures and insufficient Mach-O header space. A tweak that needs privileged APIs, a hooking framework or jailbreak paths may fail on a stock device even after signing."
                )
            ]),
        Self(
            title: "Library and sharing", symbol: "books.vertical",
            entries: [
                Entry(
                    .findExports, "Find a signed export",
                    "Library keeps private copies of signed exports. Show Folder reveals them. Add earlier completed exports from Activity using the library menu. Removing a copy preserves the original export."
                ),
                Entry(
                    .shareNetwork, "Who can download my apps?",
                    "Anyone with the sharing link can download the whole library, including new signed exports. Local downloads only uses unencrypted HTTP on your network. Stop Sharing or quit LoadSide to invalidate the links."
                ),
                Entry(
                    .installationLinks, "Enable installation links",
                    "Choose Automatic HTTPS on macOS 15 or later, then Start Sharing. LoadSide verifies a downloaded helper and routes library traffic through Cloudflare. The temporary link is internet-accessible. You can also use your own HTTPS proxy. Open the link in Safari on an eligible device and keep LoadSide open."
                )
            ]),
        Self(
            title: "Troubleshooting", symbol: "stethoscope",
            entries: [
                Entry(
                    .cancelRetry, "Cancel or retry an export",
                    "Press ⌘. to cancel and wait for cleanup. After a failure, correct the indicated input in Workspace, re-enter the P12 password if needed and choose a new output path."
                ),
                Entry(
                    .inspectActivity, "Find an error or save diagnostics",
                    "Search Activity by app name, status or error code. Filter the event log to warnings and errors. Save Diagnostics includes paths, profile details and certificate names. Review the report before sharing it."
                ),
                Entry(
                    .installationRequirements, "Why can’t I install?",
                    "Sign unsigned IPAs first. Check the certificate, device eligibility, expiry and HTTPS connection. LoadSide doesn’t provision Apple IDs, renew certificates or decrypt apps."
                )
            ])
    ]
}

struct HelpDisclosureControls: View {
    @ObservedObject var disclosures: DisclosurePreferences

    var body: some View {
        HStack(spacing: 12) {
            Button("Open all") { disclosures.setAllHelpExpanded(true) }
                .accessibilityIdentifier("help.openAll")
            Button("Collapse all") { disclosures.setAllHelpExpanded(false) }
                .accessibilityIdentifier("help.collapseAll")
        }
    }
}
