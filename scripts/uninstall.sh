#!/usr/bin/env bash
# Uninstall the copy in ~/Applications installed by scripts/install.sh.
#
#   scripts/uninstall.sh          remove the app and its background helper
#   scripts/uninstall.sh --purge  also remove logs and ~/.config/aerooverview
set -euo pipefail

LABEL="local.aerooverview.swipe"
DOMAIN="gui/$(id -u)"
APP="$HOME/Applications/AeroOverview.app"
LEGACY_BIN="$HOME/.local/bin/aero-swipe"
LEGACY_PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

PURGE=0
for arg in "$@"; do
  case "$arg" in
    --purge) PURGE=1 ;;
    -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
    *) echo "Unknown argument $arg" >&2; exit 64 ;;
  esac
done

if [[ -f "$APP/Contents/Library/LaunchAgents/$LABEL.plist" ]]; then
  "$APP/Contents/MacOS/AeroOverview" --uninstall-helper
elif [[ -f "$LEGACY_PLIST" ]]; then
  if launchctl print "$DOMAIN/$LABEL" 2>/dev/null | grep -F -- "path = $LEGACY_PLIST" >/dev/null; then
    launchctl bootout "$DOMAIN/$LABEL"
  fi
  rm -f "$LEGACY_PLIST"
fi
rm -f "$LEGACY_BIN"

if [[ -d "$APP" ]]; then
  # Stop the resident app after unregistering the helper, so a swipe cannot launch it again.
  pkill -TERM -u "$(id -u)" -x AeroOverview || true
  for _ in {1..50}; do pgrep -u "$(id -u)" -x AeroOverview >/dev/null || break; sleep 0.1; done
  if pgrep -u "$(id -u)" -x AeroOverview >/dev/null; then
    echo "AeroOverview did not quit." >&2
    exit 1
  fi
  "$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true
  rm -rf "$APP"
fi

if [[ $PURGE == 1 ]]; then
  rm -rf "$HOME/Library/Logs/AeroOverview" "$HOME/.config/aerooverview"
fi
