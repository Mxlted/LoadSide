# Application screenshots

Captured on 2026-12-13 with the LoadSide interface at `34606a4` on macOS 27.2.1. Both 1100 × 740 PNGs show the actual SwiftUI `MainView` hosted in a native macOS window with empty, isolated stores. The captures omit system window controls and their reserved space. No images were composited, no credentials or exports were loaded and no sharing session was started.

| README image | Original hosted capture |
| --- | --- |
| [Signing workspace, light](workspace-light.png) | `empty-workspace-sign-desktop-light.png` |
| [Unsigned injection, dark](inject-only-dark.png) | `empty-workspace-injectOnly-desktop-dark.png` |

Run this from the checkout in a macOS WindowServer session to reproduce the captures.

```sh
capture_dir="$(mktemp -d)"
LOADSIDE_UI_SNAPSHOT_DIR="$capture_dir" swift test --filter WorkspacePresentationTests/testExportAndNavigationRemainVisibleAcrossWindowAndAppearanceConfigurations
open "$capture_dir"
```

Review each image for names, paths, credentials and session links. Copy the original empty-state PNGs unchanged. Update this record and the README alt text together. Never present synthetic fixtures as successful exports or start sharing for screenshots. Separately check the packaged app with an isolated temporary home for native window controls and active appearance.
