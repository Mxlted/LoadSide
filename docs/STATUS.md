# Delivery status

[LoadSide 0.1.0](https://github.com/Mxlted/LoadSide/releases/tag/v0.1.0) targets Apple Silicon and macOS 14+. Automatic HTTPS requires macOS 15+. See [what changed](releases/0.1.0.md) and [open compatibility tests](#compatibility-coverage).

## Mac release verification

The [official release](https://github.com/Mxlted/LoadSide/releases/tag/v0.1.0) records the source commit, CI run, Apple notarization results and SHA-256 files for the DMG and ZIP. Both contain the same app and CLI. Check `Contents/Resources/BuildInfo.txt` for the exact commit, build type and toolchain.

The [release checklist](RELEASING.md#publish-a-production-release) requires local and hosted checks on the merged commit, Developer ID signing and notarization on a trusted Mac, and verification of both draft downloads. The [public download workflow](https://github.com/Mxlted/LoadSide/actions/workflows/downloads.yml) repeats the checks on a separate Mac using hashes from the release machine.

On 2026-12-13, a private production build of the RC.4 source passed Apple notarization for both app and DMG with zero issues. Both passed stapling and Gatekeeper. This rehearsal did not replace the public, ad-hoc RC.4 downloads. The stable version requires its own submissions.

## RC.4 verification

RC.4 introduces the redesigned Workspace, Profiles, Library, Activity, Help, app icon and browser catalog. See the [release notes](releases/0.1.0-rc.4.md) and [workspace captures](assets/README.md). RC.3 remains available with its earlier interface.

On 2026-12-13, `scripts/check.sh` passed on native Apple Silicon with macOS 27.2.1, Swift 6.4.2 and SDK 27.2. All **206 tests** passed without skips (161 core, 9 CLI, 36 app). The check also covered formatting, documentation links, packaging guards, the optimized ARM64 build, deployment and SDK metadata, CLI smoke and error paths, and tracked-file hygiene.

Hosted checks covered both workflows, the 940 × 610 minimum and 1100 × 740 default sizes, light, dark and increased contrast, navigation, editing, accessibility labels for export plan values, import failures and isolated populated fixtures. An isolated local app launch exercised the five destinations, keyboard shortcuts, signing policies, unsigned options, reset and search. The local build uses an ad-hoc signature and has no notarization.

An offline WebKit check rendered the catalog with synthetic metadata at 320, 390 and 820 points. All three widths fit without horizontal scrolling. Only the eligible entry offered installation. No live sharing link or device install was used for that check.

## Published RC.3 verification

The release-preparation review adds archive path-namespace checks, type-safe entitlement reconciliation, bounded reads of untrusted files, session-password isolation when changing certificates, and coordinated listener shutdown before restarting local sharing. It preserves the shared engine, persisted data, CLI contracts, and existing signing policies.

The repository now has a product-focused README with genuine empty-state application captures and separate end-user guides. Release tooling verifies ZIP extraction and read-only DMG mounting, source provenance, version consistency, signatures, bundled CLI execution, and non-overwriting publication. Both formats include SHA-256 checksums. The GitHub workflows use hosted ARM64 runners for verification; production signing stays on a trusted release Mac.

On 2026-10-13, native builds and `scripts/check.sh` passed with **196 tests** (161 core, 9 CLI, 26 app), zero failures or skips; formatting, documentation links, shell syntax, packaging guards, optimized ARM64 build, deployment/SDK metadata, CLI smoke/error paths, and tracked-file hygiene. The local host was macOS 27.0.1 with Swift 6.4. [Initial RC.3 hosted CI](https://github.com/Mxlted/LoadSide/actions/runs/38422518763) also passed the full check, packaging, and artifact upload on macOS 15 with Xcode 26.3. Independent review found no remaining blocking code findings.

The [RC.3 qualification record](QUALIFICATION-0.1.0-rc.3.md) preserves the initial evaluation snapshot and the release requirements at that time. Published artifacts carry their exact source and toolchain in `Contents/Resources/BuildInfo.txt`, with a matching SHA-256 asset on the release page. [CI runs](https://github.com/Mxlted/LoadSide/actions/workflows/ci.yml) record checks for each commit. Historical evidence remains in the [development verification log](history/2026-10.md) and [RC.1](QUALIFICATION-0.1.0-rc.1.md) / [RC.2](QUALIFICATION-0.1.0-rc.2.md) records. Those earlier records do not qualify RC.3.

## Compatibility coverage

The following checks remain open. Mac distribution checks and automated fixtures cannot establish these results.

- Signing an IPA with an authorized iOS identity and verifying external `codesign` access through the temporary keychain.
- Installing and launching on physical devices, including extensions, injected code, preserved identifiers and over-the-air installation.
- Running on macOS 14 and completing end-to-end accessibility testing with VoiceOver, keyboard navigation and system accessibility settings.

Record results against the [compatibility checklist](RELEASING.md#compatibility-testing) for the tested commit and devices.

## Evaluation artifacts

Downloads with `macOS-arm64-local` in the name are ad-hoc signed evaluation builds without notarization. Local packaging maintains `dist/LoadSide.app` and its bundled CLI link, `dist/loadside`. Source IPAs, signing material and private logs stay outside the public repository and distributables.
