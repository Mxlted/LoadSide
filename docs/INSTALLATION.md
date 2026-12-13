# Installation

LoadSide targets **macOS 14 or later on Apple Silicon**. Intel Macs and Rosetta sessions are unsupported. Automatic HTTPS requires macOS 15 or later. Testing on macOS 14 and physical iOS devices remains open. See [test coverage](STATUS.md#compatibility-coverage).

## Download and install

1. Download [LoadSide 0.1.0 for Mac](https://github.com/Mxlted/LoadSide/releases/download/v0.1.0/LoadSide-0.1.0-macOS-arm64.dmg).
2. Open the DMG and drag **LoadSide** onto **Applications**.
3. Eject the disk image and open **LoadSide** from Applications.

If you prefer a ZIP, choose `LoadSide-0.1.0-macOS-arm64.zip` on the [release page](https://github.com/Mxlted/LoadSide/releases/tag/v0.1.0). Unzip it and move `LoadSide.app` into Applications. Both formats include the CLI. GitHub's source archives require a separate build.

### First launch

The official app is signed with Developer ID and notarized by Apple. macOS may ask you to confirm opening a downloaded app. If it reports a damaged app, malware or an unverifiable developer, stop and check the download. Keep Gatekeeper enabled.

Earlier `-local` downloads use ad-hoc signatures and lack notarization. Replace them with the official app. See [Apple’s guide to opening apps](https://support.apple.com/en-us/102445) for details.

### Verify a download

Save the matching `.sha256` file next to the downloaded archive. In Terminal, change to that folder and run the following command for the DMG.

```sh
shasum -a 256 -c LoadSide-0.1.0-macOS-arm64.dmg.sha256
```

Look for `OK`. For the ZIP, use its `.zip.sha256` file instead. The CLI is bundled at `/Applications/LoadSide.app/Contents/Helpers/loadside`. Run it with `--help` or follow the [CLI guide](CLI.md).

## Build a local evaluation copy

Install Xcode with Swift 6 or newer, select it as the active developer toolchain, and accept its license. A full native ARM64 toolchain is required. From a checkout:

```sh
git clone https://github.com/Mxlted/LoadSide.git
cd LoadSide
scripts/check.sh
scripts/package.sh --local
open dist/LoadSide.app
```

The scripts select the active macOS SDK and verify ARM64 architecture, the macOS 14 deployment target, and SDK metadata for every packaged executable. The result is ad-hoc signed. If macOS quarantines an evaluation archive, use the system's per-app approval controls only after reviewing its origin; do not disable Gatekeeper globally.

`dist/loadside` points to the CLI inside the current app. Packaging replaces the local app only after verification. Use `scripts/package.sh --local --dmg` for a disk image, `--archive` for a ZIP, or `--archive --dmg` for both. Each includes a checksum and refuses to overwrite existing artifacts. See [release engineering](RELEASING.md) for production packaging and provenance.

The packaged app uses Apple's system tools. Signing does not require Python, Node, Homebrew, or a hosted service. Automatic HTTPS separately downloads an optional verified helper on first use.

## Before your first export

You need a decrypted IPA you are authorized to modify, an Apple-issued identity and private key in a `.p12`, its password (which may be empty), and valid `.mobileprovision` files for the app and any retained extensions. The profiles must authorize the selected certificate, entitlements, and intended device/distribution method.

For **Inject only**, the IPA and compatible injection files are sufficient. Its unsigned output requires later signing before ordinary iOS installation.

Continue with [getting started](GETTING_STARTED.md). Build problems and signing failures are covered in [troubleshooting](TROUBLESHOOTING.md).
