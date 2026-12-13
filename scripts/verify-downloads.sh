#!/bin/bash
# Verify a fresh download using hashes from the trusted release Mac.
set -euo pipefail
if [[ $# == 1 && "$1" == --help ]]; then
  echo 'Usage: scripts/verify-downloads.sh DIRECTORY EXPECTED_DMG_SHA256 EXPECTED_ZIP_SHA256'
  echo 'Run from the release checkout. Supply hashes from the release Mac independently of the downloaded files.'
  exit 0
fi
[[ $# == 3 && -d "$1" ]] || { echo 'Expected a download directory and two trusted hashes. Use --help for usage.' >&2; exit 2; }
DOWNLOADS="$(cd "$1" && pwd -P)"
cd "$(dirname "$0")/.."
source scripts/build-support.sh
loadside_require_supported_host
loadside_validate_git_history "$(git rev-parse --is-shallow-repository)"
VERSION="$(cat VERSION)"
loadside_validate_release_version "$VERSION"
COMMIT="$(git rev-parse HEAD)"
BUILD="$(git rev-list --count HEAD)"
BASENAME="LoadSide-$VERSION-macOS-arm64"
LOADSIDE_MINIMUM_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Assets/Info.plist)"

fail() { echo "Verification failed. $*" >&2; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp/}/loadside-downloads.XXXXXXXX")"
MOUNT="$WORK/volume"
cleanup() {
  if [[ -d "$MOUNT" ]] && python3 -c 'import os, sys; sys.exit(not os.path.ismount(sys.argv[1]))' "$MOUNT"; then
    /usr/bin/hdiutil detach "$MOUNT" || { echo "Detach failed. Preserving $WORK." >&2; exit 1; }
  fi
  # Never recurse into a mount point, even when an attach or detach failed.
  if [[ -d "$MOUNT" ]]; then rmdir "$MOUNT" || exit 1; fi
  rm -rf "$WORK"
}
trap cleanup EXIT

check_download() {
  local name="$BASENAME.$1" hash="$2" actual
  [[ "$hash" =~ ^[0-9a-f]{64}$ ]] || fail "Invalid trusted SHA-256 for $name."
  local file
  for file in "$DOWNLOADS/$name" "$DOWNLOADS/$name.sha256"; do
    [[ -f "$file" && ! -L "$file" ]] || fail "Expected a regular file for $name and its checksum."
  done
  # Never take a filename or an expected hash from an untrusted checksum file.
  printf '%s  %s\n' "$hash" "$name" | cmp -s - "$DOWNLOADS/$name.sha256" || fail "Unexpected checksum file for $name."
  # Stage before hashing so extraction always reads the bytes we checked.
  cp "$DOWNLOADS/$name" "$WORK/$name"
  actual="$(shasum -a 256 < "$WORK/$name")"
  [[ "$actual" == "$hash  -" ]] || fail "Downloaded bytes differ for $name."
  echo "$name SHA-256 verified"
}
check_download dmg "$2"
check_download zip "$3"

verify_app() {
  local app="$1" info="$1/Contents/Info.plist" record="$1/Contents/Resources/BuildInfo.txt" cli="$1/Contents/Helpers/loadside"
  local exe meta
  [[ -d "$app" && ! -L "$app" && -f "$cli" && ! -L "$cli" ]] || fail 'Unexpected app layout.'
  /usr/bin/codesign --verify --strict --deep "$app"
  /usr/bin/codesign --verify --strict "$cli"
  /usr/bin/xcrun stapler validate "$app"
  /usr/sbin/spctl --assess --type execute "$app"
  for exe in "$app" "$cli"; do
    meta="$(/usr/bin/codesign --display --verbose=4 "$exe" 2>&1)"
    [[ "$meta" == *'Authority=Developer ID Application:'* && "$meta" == *'(runtime)'* && "$meta" == *'Timestamp='* ]] || fail 'Missing Developer ID, hardened runtime or trusted timestamp.'
    grep -Fxq "TeamIdentifier=$TEAM" <<< "$meta" || fail 'Different signing teams in one distribution.'
  done
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info")" == app.loadside.mac ]]
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :LoadSideVersion' "$info")" == "$VERSION" ]]
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :LoadSideCommit' "$info")" == "$COMMIT" ]]
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$info")" == "$BUILD" ]]
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :LoadSideBuildType' "$info")" == production ]]
  for expected in "Source commit: $COMMIT" "Source tree: clean" "LoadSide: $VERSION" "Build type: production" "Architecture: arm64" "Minimum macOS: $LOADSIDE_MINIMUM_MACOS"; do
    grep -Fxq "$expected" "$record" || fail "Missing build provenance for $expected."
  done
  # The verifying Mac can have a different Xcode. Use the signed build record.
  LOADSIDE_MACOS_SDK_VERSION="$(sed -n 's/^Build SDK: //p' "$record")"
  loadside_verify_bundle_binaries "$app"
  "$cli" --help >/dev/null
  [[ "$("$cli" version)" == "LoadSide $VERSION" ]] || fail 'Unexpected CLI version.'
  "$cli" doctor
}

DMG="$WORK/$BASENAME.dmg"
ZIP="$WORK/$BASENAME.zip"
/usr/bin/hdiutil verify "$DMG" >/dev/null
/usr/bin/codesign --verify --strict "$DMG"
/usr/bin/xcrun stapler validate "$DMG"
/usr/sbin/spctl --assess --type open --context context:primary-signature "$DMG"
TEAM="$(/usr/bin/codesign --display --verbose=4 "$DMG" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
[[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || fail 'Invalid disk image signing team.'
/usr/bin/unzip -tq "$ZIP"
/usr/bin/ditto -x -k "$ZIP" "$WORK/unpacked"
verify_app "$WORK/unpacked/LoadSide.app"
mkdir "$MOUNT"
/usr/bin/hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$MOUNT" "$DMG" >/dev/null
python3 - "$MOUNT" <<'PY'
import os, sys
volume = sys.argv[1]
if not os.path.ismount(volume) or not os.statvfs(volume).f_flag & os.ST_RDONLY or os.readlink(volume + '/Applications') != '/Applications':
    sys.exit('Expected a read-only DMG with an Applications shortcut.')
PY
verify_app "$MOUNT/LoadSide.app"
diff -qr "$WORK/unpacked/LoadSide.app" "$MOUNT/LoadSide.app"
echo "Verified LoadSide $VERSION build $BUILD ($COMMIT) in both downloads."
