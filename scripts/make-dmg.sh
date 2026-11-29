#!/usr/bin/env bash
# Build, sign, and verify build/AeroOverview-<version>.dmg.
#
#   scripts/make-dmg.sh                      public build with ad-hoc signing
#   scripts/make-dmg.sh --use-local-identity use the configured signing identity
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/AeroOverview.app"
LABEL="local.aerooverview.swipe"

use_local_identity=0
if (( $# > 1 )); then echo "Expected at most one argument." >&2; exit 64; fi
case "${1:-}" in
  "") CODESIGN_IDENTITY=- "$ROOT/scripts/build.sh" --universal --ignore-local-env ;;
  --use-local-identity)
    use_local_identity=1
    "$ROOT/scripts/build.sh" --universal
    ;;
  -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
  *) echo "Unknown argument $1" >&2; exit 64 ;;
esac

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
output="$ROOT/build/AeroOverview-$version.dmg"
tmp="$(mktemp -d "$ROOT/build/.dmg.XXXXXX")"
mount="$tmp/mounted"
mounted=0
cleanup() {
  if [[ $mounted == 1 ]]; then
    hdiutil detach "$mount" || hdiutil detach -force "$mount" || return
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

verify_app() {
  local bundle="$1"
  local plist="$bundle/Contents/Library/LaunchAgents/$LABEL.plist"
  local program binary arch
  codesign --verify --deep --strict "$bundle"
  plutil -lint -s "$plist"
  program="$(/usr/libexec/PlistBuddy -c 'Print :BundleProgram' "$plist")"
  [[ "$program" == "Contents/MacOS/aero-swipe" && -x "$bundle/$program" ]]
  codesign --verify --strict "$bundle/$program"
  for binary in "$bundle/Contents/MacOS/AeroOverview" "$bundle/$program"; do
    lipo "$binary" -verify_arch arm64 x86_64
    if [[ $use_local_identity == 0 ]]; then
      for arch in arm64 x86_64; do
        codesign -dvv --architecture "$arch" "$binary" 2>&1 | grep -Fx 'Signature=adhoc' >/dev/null
      done
    fi
  done
}

verify_app "$APP"
mkdir "$tmp/staging" "$mount"
ditto "$APP" "$tmp/staging/AeroOverview.app"
ln -s /Applications "$tmp/staging/Applications"
hdiutil create -volname AeroOverview -srcfolder "$tmp/staging" -format UDZO "$tmp/AeroOverview.dmg"

hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$tmp/AeroOverview.dmg"
mounted=1
verify_app "$mount/AeroOverview.app"
[[ "$(readlink "$mount/Applications")" == "/Applications" ]]
hdiutil detach "$mount"
mounted=0

mv -f "$tmp/AeroOverview.dmg" "$output"
shasum -a 256 "$output"
stat -f 'Size: %z bytes' "$output"
