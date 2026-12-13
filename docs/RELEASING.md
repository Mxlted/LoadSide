# Release process

An official release distributes the Mac app and its bundled CLI. It requires a verified Developer ID build, Apple notarization and checked downloads. A local build can ship only as an explicitly authorized [experimental prerelease](#publish-an-experimental-prerelease).

## Release notes

Write the GitHub release body in `docs/releases/<version>.md`. For the first stable release or a major redesign, introduce the main workflows with a genuine app screenshot. For routine updates, use short bullets for changes that affect the app or CLI. Highlight breaking changes, migration steps, system requirements and known issues that affect use. Link to a relevant guide when readers need details. Resolve relative links against the release tag before publishing.

Leave routine installation instructions in the [installation guide](INSTALLATION.md). Keep signing and notarization details, checksums, test counts, CI links and untested scenarios in [status](STATUS.md) and the release records. GitHub already lists the downloads.

## Automated gate

Run `scripts/check.sh` on a clean checkout. CI is configured to run tests and CLI checks on an Apple Silicon macOS runner, then package an ARM64 local build. Workflows pin official GitHub Actions to commit hashes; Dependabot tracks updates. Confirm a successful run for the release commit in [GitHub Actions](https://github.com/Mxlted/LoadSide/actions); a local pass does not establish hosted-runner success. A green compile is not evidence of successful device installation. See [delivery status](STATUS.md) for current local test and credential-backed signing evidence.

The version lives in `VERSION`. Keep the CLI version, release notes, `CHANGELOG.md`, and `Assets/Info.plist` consistent. Use `MAJOR.MINOR.PATCH` with an optional prerelease suffix such as `-rc.3`; prereleases must stay marked as prereleases on GitHub. Packaging rejects malformed versions and stale CLI binaries. Full Git history is required because the bundle build number is the commit count; CI uses `fetch-depth: 0`. Commit all source and documentation changes before tagging. Never include customer archives or signing material in a fixture or artifact.

## Production qualification gate

Use the [production checklist](#publish-a-production-release) for each stable Mac release. Stop if a distribution check fails or a known defect makes the release unsafe. Record results for the exact commit. Keep private data out of the record.

## Compatibility testing

Record untested cases in [status](STATUS.md). They may remain open when shipping the Mac app. Mention a limitation in the release notes when it affects how people use that version. Claim device or OS verification only for cases that passed. A notarization ticket for LoadSide says nothing about an exported IPA.

Use the compatibility issue template to record the exact commit, macOS and Xcode versions, applicable device model and OS, distribution type and observed results.

- [ ] Decrypted app without extensions: import P12, sign, export, install, and launch.
- [ ] With a real authorized identity on each qualified macOS version, verify external `codesign` access through the dedicated temporary keychain without changing the user's trust settings, default keychain, or search list. Synthetic key-operation tests do not establish this trust/access boundary.
- [ ] Local Library: fresh Automatic HTTPS helper download, Safari installation through both the HTTPS link and local HTTP catalog, large IPA transfer, cancellation/quit cleanup, interrupted network, and restart link rotation. Verify My HTTPS server and Local downloads only independently. Verify local/custom HTTPS on macOS 14, the Automatic HTTPS compatibility diagnostic on macOS 14, and all sharing modes on macOS 15+ Apple Silicon.
- [ ] App with extension: separate valid profiles, install, launch the app, and exercise the extension.
- [ ] Require matching extension profiles with only a main-app profile: fail with an actionable missing-profile diagnostic and no final export.
- [ ] Default experimental main-profile reuse: preserve child extension IDs, record the exact signing-identity mismatch, install, launch and exercise retained extensions. Verify matching profiles still take priority and nested companion apps cannot use the fallback.
- [ ] Explicitly remove extensions: record each removal, export with matching profiles for all retained apps, verify the source IPA is unchanged, install, and confirm the main app works with extension features absent.
- [ ] Wildcard and explicit profiles; team/app-prefix handling and keychain groups.
- [ ] Preserve app-ID default and explicit Automatic policy: keep original metadata IDs with an exact profile's separate signing identity, record mismatches, reject ambiguous/wrong-certificate profiles, verify matching wildcards and explicit overrides, and check nested identifiers. Install and exercise the preserved-ID output; Automatic remains an explicit metadata rewrite.
- [ ] Save identity, relaunch, reuse with and without remembered password, deny Keychain access, rename/delete, corrupt metadata and expired saved material.
- [ ] Nested DEB resource bundles at app root: preserve bytes, reject collisions/hidden executable content, and verify actual tweak resource lookup on device.
- [ ] Compatible DEB with resources and a supplied dependency: inject, sign, install, and exercise its behavior.
- [ ] Unsatisfied tweak dependency and architecture mismatch: actionable failure before export.
- [ ] Entitlement mismatch: strict rejects; compatible produces explicit omissions and expected runtime behavior.
- [ ] Invalid password, expired/revoked certificate, expired profile, wrong team/certificate, wrong app ID, and unregistered device.
- [ ] Cancellation during extraction, signing, and export: no final partial file, private keychain removed, original inputs unchanged.
- [ ] Repeated jobs, large IPA, disk full, unreadable input, export collision, and retry after correction.
- [ ] macOS 14 minimum-version launch and current macOS launch on Apple Silicon.
- [ ] VoiceOver, keyboard-only workflow, minimum window size, light/dark preference, Reduce Transparency, Reduce Motion, and long file/error names. Check navigation, export and cancellation controls, policy editing, and Stop Sharing at the minimum window size on each supported macOS version.
- [ ] Extension policy checkboxes: exactly one selected on launch, session reset, restored jobs and before signing; selection cannot be cleared by clicking the active checkbox.

Device tests require authorized archives, signing credentials and devices. Synthetic fixtures exercise individual operations. Store sensitive test data outside this repository.

## Local evaluation build

```sh
scripts/package.sh --local
open dist/LoadSide.app
dist/loadside version
```

This maintains one ad-hoc signed ARM64 app at `dist/LoadSide.app`. `dist/loadside` links to the CLI inside that app, so the two entry points always refer to the same build. A verified new package replaces the previous local app. Packaging does not produce distributables by default.

Use `scripts/package.sh --local --dmg` for a drag-to-Applications disk image, `--archive` for a ZIP, or `--archive --dmg` for both. Files are named `LoadSide-<version>-macOS-arm64-local` with `.dmg` or `.zip` and a matching `.sha256` checksum for each. Packaging extracts the ZIP and mounts the DMG read-only, checks every Mach-O and signature, and smoke-tests the bundled CLI. It verifies the DMG Applications shortcut and detaches the image before publication. Existing artifacts and checksums are never overwritten; a failed publication removes only files created by that attempt.

`--skip-build` updates only the local app and cannot be combined with `--archive` or `--dmg`. It still verifies SDK metadata, signatures, and version consistency, but those checks cannot establish which source commit produced existing binaries. The app's `LoadSideCommit` is therefore `unverified`; `BuildInfo.txt` records the current packaging checkout separately and labels the binary source and original compiler as unverified. Use normal packaging for any candidate requiring exact source provenance.

The bundled `Contents/Resources/BuildInfo.txt` records the version, commit, clean/modified source state, build type, architecture, SDK, minimum macOS, and compiler. This is build provenance, not a claim of bit-for-bit reproducibility: timestamps, signatures, notarization, and ZIP metadata can differ across builds. Python 3 is required for offline documentation checks and exclusive artifact publication; the selected Xcode command-line tools provide it.

Both `check.sh` and `package.sh` use the same warning-as-error flags, avoiding a redundant release rebuild after checks. They use the selected Xcode macOS SDK for compilation and explicitly pass its root to clang's link driver. This works around [Swift's SDK forwarding issue](https://github.com/swiftlang/swift-package-manager/issues/8886), which can stamp the deployment target as the linked SDK and suppress the current native control appearance. Every packaged Mach-O executable must contain only ARM64 and report macOS 14 as its minimum and the actual selected SDK as its build SDK. Binaries with stale SDK metadata are rejected even with `--skip-build`; rebuild normally after changing Xcode. This does not raise the app's minimum macOS version.

The build is not notarized and should not be presented as a production download. Gatekeeper may require explicit local approval if the artifact has quarantine metadata.

Automatic HTTPS downloads its optional cloudflared helper on demand. When changing the pinned release in `CloudflaredInstaller`, verify official archive checksums and independently hash the extracted ARM64 executable; inspect its architecture and declared deployment target, and update sizes, third-party notices, and pins together. Keep the declared helper minimum and early compatibility diagnostic accurate: the current official helper requires macOS 15; LoadSide remains macOS 14-compatible. Do not patch binary load commands or downgrade to an unsupported helper to claim older-OS support. Test a fresh install and cached reuse, tunnel readiness, stop/cancel/quit, and real HTTPS catalog/manifest/IPA transfer. Report tunnel readiness and Safari installation results separately.

### Generated output cleanup

Run `scripts/clean.sh --dry-run` to inspect cleanup targets, then `scripts/clean.sh` to remove `.build/` and `build/`, including compiler caches and development QA scratch work. It preserves the current `dist/` app, source documentation, historical qualification records and private `test_materials/` inputs/exports. Move any temporary evidence worth retaining out of `build/` first. The next build regenerates its cache.

Use `scripts/clean.sh --include-dist` only when intentionally removing all generated output, including current packages and release archives. Keep published releases in the release archive, not in a developer checkout.

## Production build

Use a trusted Apple Silicon release Mac running a native ARM64 toolchain, a Developer ID Application identity already installed in its keychain, and a configured `notarytool` keychain profile. Do not put Apple passwords or private keys in CI YAML. Build in a clean, full clone outside a personal home directory. Confirm that binaries and packaged resources contain no private paths or signing material.

```sh
export LOADSIDE_SIGNING_IDENTITY='Developer ID Application: Your Organization (TEAMID)'
export LOADSIDE_NOTARY_PROFILE='loadside-release'
scripts/check.sh
scripts/package.sh --production
```

Production packaging always rebuilds the ARM64 app and CLI, signs the helper and app with hardened runtime and a secure timestamp, verifies them, submits to Apple, requires an Accepted notarization status, staples and validates the ticket, and checks Gatekeeper before emitting the final ZIP and DMG. The DMG is also Developer ID signed, notarized, stapled, and checked with Gatekeeper before read-only mounting and verification of its app. Production mode does not accept local options. Existing artifacts and checksums are not overwritten.

### GitHub candidate verification

The optional **Verify release candidate** workflow runs on an ephemeral GitHub-hosted ARM64 Mac. Supply the full SHA of the selected ref as `qualification_commit`. If available, pass a compatibility issue URL from this repository as `device_qualification`. The workflow checks the exact commit, tag and any supplied URL, runs the verification suite and builds local evaluation archives. For a tag, the name must equal `v<VERSION>`.

Review any linked evidence separately. The hosted candidate workflow has no signing credentials and cannot publish a release.

Keep Developer ID and notarytool credentials on the trusted release Mac. Do not register a signing Mac as an unrestricted runner for this public repository: [GitHub warns that self-hosted runners can be persistently compromised by untrusted workflow code](https://docs.github.com/en/actions/reference/security/secure-use#hardening-for-self-hosted-runners). If signing is automated later, review runner isolation, restricted workflow access, ephemeral credentials, and protected environments before enabling it.

## Publish an experimental prerelease

A maintainer must explicitly authorize this path. The production packaging checks still apply to every official release.

1. Merge a reviewed pull request with passing `verify` checks into protected `main`. Confirm successful CI for the exact commit, a clean checkout, and complete Git history.
2. Run `scripts/check.sh` and `scripts/package.sh --local --archive --dmg`. Verify both checksums, the extracted ZIP, and the read-only DMG contents. Confirm the embedded source commit and clean state. Preserve prior artifacts separately rather than overwriting them.
3. Create an annotated `v<VERSION>` tag at that commit and push it without replacing existing tags. Upload both verified artifacts and their checksums to a draft release. Download them again and verify their checksums and usability before publishing.
4. Follow the [release notes guidance](#release-notes). If macOS may block the prerelease, link to first-launch help. Document its ad-hoc signature, missing notarization and open tests in [status](STATUS.md).
5. Publish as a **prerelease**, with **Set as latest release** disabled. Do not describe this build as production-qualified or notarized. Verify the public asset links and retain the exact artifacts.

The `-local` filenames intentionally preserve the build classification. A public experimental download is not evidence that any production gate has passed.

## Publish a production release

1. Set a stable `MAJOR.MINOR.PATCH` version. Update the changelog, installation guide, notes in `docs/releases/` and [status](STATUS.md). Follow the [release notes guidance](#release-notes).
2. Pass the required `verify` check, resolve conversations and squash merge through protected `main`. Confirm successful hosted CI for the exact merged SHA. Run `scripts/check.sh` on that commit in a clean, fully fetched checkout on the release Mac.
3. Run the [production build](#production-build). Require Developer ID signatures, hardened runtime, timestamps, two Accepted submissions (app and DMG), valid stapled tickets and successful Gatekeeper checks. Launch the packaged app and test its bundled CLI. Keep the Apple records privately.
4. Record SHA-256 hashes of the finished DMG and ZIP on the release Mac. Create a signed annotated `v<VERSION>` tag at that exact commit. Verify the remote tag resolves to it. Never replace a tag or publish a prerelease version as stable.
5. Upload the two production archives and their matching checksum files to a draft GitHub release. Use the reviewed release notes. Download all four assets to a fresh directory. Run the following from the tagged checkout, supplying the original hashes from the release Mac.

```sh
scripts/verify-downloads.sh /path/to/downloads "$DMG_SHA256" "$ZIP_SHA256"
```

The verifier checks trusted hashes before opening either file. It extracts the ZIP, mounts the DMG read-only, compares the apps and verifies their signatures, tickets, Gatekeeper assessments, build records, ARM64 binaries and CLI.

6. After the draft passes, publish as the latest stable release. Repeat the checks on fresh public downloads. Record the commit, CI run, verification results and test coverage in [status](STATUS.md). Retain the previous release for rollback. Investigate any failure immediately and withdraw affected downloads if necessary.
7. For independent evidence, dispatch **Verify published downloads** on the exact tag with the original `dmg_sha256` and `zip_sha256` values. This read-only workflow downloads public files on a separate Apple Silicon Mac. Record the run separately from manual installation and device tests.

Keep signing on the trusted release Mac. See [Apple’s notarization requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
