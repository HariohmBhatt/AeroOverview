#!/usr/bin/env bash
# Build and sign AeroOverview.app and the standalone developer copy of aero-swipe.
#
#   scripts/build.sh                    release build of the app and helper
#   scripts/build.sh --swipe-only       build just the standalone helper
#   scripts/build.sh --universal        build for Apple Silicon and Intel
#   scripts/build.sh --ignore-local-env ignore scripts/local.env
#
# CODESIGN_IDENTITY defaults to "-" (ad-hoc). Set it in the environment or
# in gitignored scripts/local.env. Set HARDENED_RUNTIME=0 to omit the hardened runtime.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
BUILD_DIR="$ROOT/build"
APP="$BUILD_DIR/AeroOverview.app"
LABEL="local.aerooverview.swipe"
SWIPE_ONLY=0
USE_LOCAL_ENV=1
BUILD_OPTIONS=(-c release)
for arg in "$@"; do
  case "$arg" in
    --swipe-only) SWIPE_ONLY=1 ;;
    --universal) BUILD_OPTIONS+=(--arch arm64 --arch x86_64) ;;
    --ignore-local-env) USE_LOCAL_ENV=0 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "Unknown argument $arg" >&2; exit 64 ;;
  esac
done

ENV_IDENTITY="${CODESIGN_IDENTITY:-}"
ENV_RUNTIME="${HARDENED_RUNTIME:-}"
if [[ $USE_LOCAL_ENV == 1 && -f "$ROOT/scripts/local.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT/scripts/local.env"
fi
IDENTITY="${ENV_IDENTITY:-${CODESIGN_IDENTITY:--}}"
HARDENED="${ENV_RUNTIME:-${HARDENED_RUNTIME:-1}}"

log() { printf '==> %s\n' "$*"; }

if [[ $SWIPE_ONLY == 1 ]]; then
  swift build "${BUILD_OPTIONS[@]}" --product aero-swipe
else
  swift build "${BUILD_OPTIONS[@]}"
fi
BIN_DIR="$(swift build "${BUILD_OPTIONS[@]}" --show-bin-path)"

if [[ "$IDENTITY" != "-" ]]; then
  identities="$(security find-identity -v -p codesigning 2>/dev/null)"
  if ! grep -Fq -- "$IDENTITY" <<< "$identities"; then
    printf 'warning: the configured signing identity is unavailable. Signing ad-hoc.\n' >&2
    IDENTITY="-"
  fi
fi

sign() {
  local opts=(--force --timestamp=none --sign "$IDENTITY")
  if [[ $HARDENED == 1 ]]; then opts+=(--options runtime); fi
  codesign "${opts[@]}" "$@"
}

mkdir -p "$BUILD_DIR"
log "Assembling build/aero-swipe"
rm -f "$BUILD_DIR/aero-swipe"
cp "$BIN_DIR/aero-swipe" "$BUILD_DIR/aero-swipe"
sign --identifier "$LABEL" "$BUILD_DIR/aero-swipe"
codesign --verify --strict "$BUILD_DIR/aero-swipe"

if [[ $SWIPE_ONLY == 0 ]]; then
  log "Assembling build/AeroOverview.app"
  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchAgents"
  cp "$BIN_DIR/AeroOverview" "$APP/Contents/MacOS/AeroOverview"
  cp "$BUILD_DIR/aero-swipe" "$APP/Contents/MacOS/aero-swipe"
  cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
  cp "$ROOT/Resources/$LABEL.plist" "$APP/Contents/Library/LaunchAgents/$LABEL.plist"
  printf 'APPL????' > "$APP/Contents/PkgInfo"
  shopt -s nullglob
  for bundle in "$BIN_DIR"/AeroOverview_*.bundle "$BIN_DIR"/AeroOverview_*.resources; do
    cp -R "$bundle" "$APP/Contents/Resources/"
  done
  shopt -u nullglob
  if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
  fi
  plutil -lint -s "$APP/Contents/Info.plist" "$APP/Contents/Library/LaunchAgents/$LABEL.plist"
  sign "$APP"
  codesign --verify --deep --strict "$APP"
fi
if [[ "$IDENTITY" == "-" ]]; then
  log "Verified ad-hoc signatures"
else
  log "Verified signatures with the configured identity"
fi
