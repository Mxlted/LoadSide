<div align="center">

# LoadSide

**Sign iOS apps. Keep the workflow on your Mac.**

A native macOS app and CLI for signing decrypted IPAs with your own certificate and provisioning profiles.

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-333333)](docs/INSTALLATION.md)
[![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-ARM64-333333)](docs/INSTALLATION.md)
[![MIT license](https://img.shields.io/badge/license-MIT-3478F6)](LICENSE)
[![Build and test](https://github.com/Mxlted/LoadSide/actions/workflows/ci.yml/badge.svg)](https://github.com/Mxlted/LoadSide/actions/workflows/ci.yml)

[Get started](docs/GETTING_STARTED.md) · [Documentation](docs/README.md) · [Releases](https://github.com/Mxlted/LoadSide/releases) · [Report a bug](https://github.com/Mxlted/LoadSide/issues)

</div>

![LoadSide in light appearance with the IPA drop area and signing files beside the export plan](docs/assets/workspace-light.png)

## Your signing workspace

Drop your IPA, certificate and profiles together. The export plan shows the suggested filename, bundle ID, extensions, entitlements policy and added libraries. LoadSide verifies the signed copy on your Mac before saving it. The originals stay untouched.

- **Reuse a signing profile.** Store private copies of signing files on this Mac. Remembering a password in macOS Keychain is optional.
- **Add libraries.** Include supported DEBs, dylibs and frameworks, or choose **Inject only** to prepare an unsigned IPA.
- **Review an export.** Search Activity by app, status or error code and filter the event log to show warnings and errors.
- **Share from Library.** Offer local downloads, or use HTTPS for eligible OTA installs. Sharing starts only when requested.
- **Automate with the CLI.** Use the same engine with structured output and keep passwords out of command-line arguments.

<details>
<summary>See the unsigned injection workflow</summary>

![Inject only in dark appearance with the library drop area and an unsigned output warning](docs/assets/inject-only-dark.png)

</details>

## Get LoadSide

**[Download LoadSide 0.1.0 for Apple Silicon](https://github.com/Mxlted/LoadSide/releases/download/v0.1.0/LoadSide-0.1.0-macOS-arm64.dmg)** · [ZIP and checksums](https://github.com/Mxlted/LoadSide/releases/tag/v0.1.0)

Open the DMG, drag **LoadSide** to **Applications** and launch it. Both downloads include the Developer ID signed, Apple-notarized app and its CLI.

Requires macOS 14+ on Apple Silicon. Automatic HTTPS needs macOS 15+. See [installation](docs/INSTALLATION.md) and [test coverage](docs/STATUS.md#compatibility-coverage) for macOS 14 and device limitations.

## Your first export

1. In **Workspace**, choose **Sign & export** and open a decrypted `.ipa`.
2. Select a saved profile or add your `.p12` and `.mobileprovision` files. Enter the certificate password if required.
3. Review the **Export plan** and any warnings. Choose **Edit** to change signing options.
4. Choose **Sign & Export** (⌘R) and a new filename. Find the signed copy in **Library** and the checks in **Activity**.

The [getting-started guide](docs/GETTING_STARTED.md) explains the policies and the unsigned injection workflow. The app also includes built-in Help.

## Know the boundaries

LoadSide works with decrypted apps you are authorized to modify. It does not decrypt App Store apps, create Apple credentials, bypass device provisioning, or make arbitrary jailbreak tweaks compatible with stock iOS.

**Keep original** preserves metadata bundle IDs by default. The default experimental extension policy may reuse the main profile's signing identity. Both can produce identity mismatches with unverified device behavior. Matching profiles are preferred, and Strict entitlements remains the default. A verified local signature is not proof that an app installs or works on a device. Read [compatibility](docs/COMPATIBILITY.md) before choosing a policy.

Signing stays local. Automatic HTTPS routes library traffic through Cloudflare. Anyone with the sharing link can download the entire library, including new signed exports. See [sharing](docs/SHARING.md) and [security](SECURITY.md).

## Contribute

Start with [Contributing](CONTRIBUTING.md) for the development workflow, tests, and source map. [Architecture](docs/ARCHITECTURE.md) covers the shared engine and its safety boundaries.

[MIT licensed](LICENSE). Built with SwiftUI, Foundation, Security, and the system libarchive. The optional HTTPS helper is cloudflared; see [third-party notices](THIRD_PARTY_NOTICES.md) for licenses and acknowledgments.
