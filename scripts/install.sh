#!/usr/bin/env bash
# Build and install AeroOverview in ~/Applications, then start it.
#
#   scripts/install.sh                    build and install
#   scripts/install.sh --no-build         install build/AeroOverview.app
#   scripts/install.sh --dry-run-actions   log AeroSpace actions without running them
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_SRC="$ROOT/build/AeroOverview.app"
APP_DST="$HOME/Applications/AeroOverview.app"
LEGACY_BIN="$HOME/.local/bin/aero-swipe"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

BUILD=1
DRY_RUN_ACTIONS=0
for arg in "$@"; do
  case "$arg" in
    --no-build) BUILD=0 ;;
    --dry-run-actions) DRY_RUN_ACTIONS=1 ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "Unknown argument $arg" >&2; exit 64 ;;
  esac
done

log() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

if [[ $BUILD == 1 ]]; then "$ROOT/scripts/build.sh"; fi
[[ -x "$APP_SRC/Contents/MacOS/aero-swipe" ]] || die "The app is missing its embedded helper. Run scripts/build.sh."
codesign --verify --deep --strict "$APP_SRC"

mkdir -p "$(dirname "$APP_DST")"
staging="$(mktemp -d "$(dirname "$APP_DST")/.aerooverview-install.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
ditto "$APP_SRC" "$staging/AeroOverview.app"
codesign --verify --deep --strict "$staging/AeroOverview.app"

if pgrep -u "$(id -u)" -x AeroOverview >/dev/null; then
  log "Quitting AeroOverview"
  pkill -TERM -u "$(id -u)" -x AeroOverview || true
  for _ in {1..50}; do pgrep -u "$(id -u)" -x AeroOverview >/dev/null || break; sleep 0.1; done
  if pgrep -u "$(id -u)" -x AeroOverview >/dev/null; then die "AeroOverview did not quit."; fi
fi

log "Installing $APP_DST"
if [[ -e "$APP_DST" ]]; then mv "$APP_DST" "$staging/previous.app"; fi
if ! mv "$staging/AeroOverview.app" "$APP_DST"; then
  if [[ -e "$staging/previous.app" ]]; then mv "$staging/previous.app" "$APP_DST"; fi
  die "Could not move the new app into place."
fi

"$APP_DST/Contents/MacOS/AeroOverview" --migrate-legacy-helper
rm -f "$LEGACY_BIN"

"$LSREGISTER" -u "$APP_SRC" >/dev/null 2>&1 || true
"$LSREGISTER" -f "$APP_DST"
log "Launching AeroOverview to register the embedded helper"
if [[ $DRY_RUN_ACTIONS == 1 ]]; then
  open -g "$APP_DST" --args --dry-run-actions
else
  open -g "$APP_DST"
fi
log "See the AeroOverview menu for the background helper status and setup controls."
