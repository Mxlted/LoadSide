# Delivery status

[LoadSide 0.1.0](https://github.com/Mxlted/LoadSide/releases/tag/v0.1.0) targets Apple Silicon and macOS 14+. Automatic HTTPS requires macOS 15+. See [what changed](releases/0.1.0.md) and [open compatibility tests](#compatibility-coverage).

## Mac release verification

[LoadSide 0.1.0](https://github.com/Mxlted/LoadSide/releases/tag/v0.1.0) shipped on 2026-12-13 as build 40 from [`b4a4f648`](https://github.com/Mxlted/LoadSide/commit/b4a4f648ae00a322331e54e5a51f19b7bc1dcc95). All 206 tests passed on the release Mac and [CI passed on the same commit](https://github.com/Mxlted/LoadSide/actions/runs/49077318494). The packaged app opened all five sections and reported the correct version on macOS 27.2.1.

Apple accepted the Developer ID signed app and DMG with zero reported issues. Both passed stapled ticket validation and Gatekeeper assessment. The public DMG and ZIP matched the original SHA-256 hashes and passed the signature, ticket and CLI checks on macOS 27.2.1 and [a separate Mac running macOS 15.8.3](https://github.com/Mxlted/LoadSide/actions/runs/49077609092). See the [release checklist](RELEASING.md#publish-a-production-release) for the procedure.

A private rehearsal on the RC.4 source also passed notarization, stapling and Gatekeeper on 2026-12-13. The public RC.4 downloads remain ad-hoc signed and unnotarized.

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
