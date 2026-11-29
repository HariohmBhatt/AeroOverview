# AeroOverview

AeroOverview brings a four-finger workspace overview to [AeroSpace](https://github.com/nikitabobko/AeroSpace) on macOS.

- Swipe up to see your workspaces and their window thumbnails.
- Swipe sideways to scrub across workspaces or windows, then tap with four fingers to go there.
- Swipe up again to open the selected workspace and move, resize, or manage its windows.
- Choose from seven designs. Try **Spatial** first for a layout that groups workspaces by display.

## Install from a DMG

1. Download the latest `AeroOverview-<version>.dmg` from [Releases](https://github.com/HariohmBhatt/AeroOverview/releases).
   Open the disk image and drag **AeroOverview** to **Applications**.
2. Open **AeroOverview** from Applications. The release is ad-hoc signed and macOS may block the first launch
   because it is unnotarized. Open **System Settings → Privacy & Security**, scroll to **Security**,
   and click **Open Anyway** for AeroOverview. Confirm the prompt.
3. In the welcome window, click **Allow Screen Recording**. Enable AeroOverview in
   **Privacy & Security → Screen & System Audio Recording**, then quit and reopen it so thumbnails can load.
4. If the menu shows **Allow in Login Items…**, click it and allow AeroOverview under **Allow in the Background**
   in **System Settings → General → Login Items & Extensions**. This enables the swipe helper.
5. Open **System Settings → Trackpad → More Gestures**. Turn off **Mission Control** and **App Exposé**
   to free three- or four-finger vertical swipes. Turn off **Swipe between full-screen applications**
   to free three- or four-finger horizontal swipes. The welcome window and menu both link to Trackpad settings.

## Requirements

- macOS 14 Sonoma or later, on Apple Silicon or Intel
- A built-in trackpad or Magic Trackpad for gestures
- AeroSpace running, with its `aerospace` CLI on `PATH` or in `/opt/homebrew/bin`, `/usr/local/bin`,
  or `~/.local/bin`

## Usage

Use **Show Overview** in the menu bar to open it without a gesture. **Welcome…** reopens the setup window.

| Four-finger gesture | Desktop | Workspace overview | Workspace detail |
|---|---|---|---|
| Up | Open the overview | Open the selected workspace | |
| Down | | Return to the desktop | Return to the workspace overview |
| Left or right | Switch workspaces if enabled | Scrub workspaces | Scrub windows |
| Tap | | Go to the selected workspace | Focus the selected window |

Swipes follow your fingers. Short vertical swipes spring back. Horizontal swipes move the selection
as you drag, then snap to an item on release. Tap, press Return, or click to go to the selected item.

| Key | Action |
|---|---|
| Arrow keys or `h`, `j`, `k`, `l` | Move the selection |
| Workspace name | Select a workspace |
| Return | Go to the selected workspace or window |
| Esc | Close the overview |
| Tab | Go to the previous AeroSpace workspace |
| `[` or `]` | Switch to the previous or next design |
| Shift + H, J, K, or L | Move a window left, down, up, or right in workspace detail |
| Control + H, J, K, or L | Join the window to its neighbor in that direction |
| Shift + workspace key, or drag to a workspace card | Send the window to that workspace |
| Shift + Tab | Send the window to the next monitor |
| `/` or `,` | Choose tiles or accordion. Press again to change orientation |
| F or Shift + F | Toggle floating or fullscreen |
| `-` or `=` | Resize the window by −50 or +50 |
| Backspace twice within two seconds | Close the selected window |
| A, then Left or Right | Browse windows from the same app. Press A again to leave |

Window actions are available in workspace detail and in its action bar. Use the Send menu or drag
the window to workspace F because Shift + F toggles fullscreen. See [GESTURES.md](GESTURES.md) for the
full gesture and action reference.

### Settings

Choose **Open Settings File** from the menu bar to edit `~/.config/aerooverview/overview.conf`.
AeroOverview creates the file with commented defaults if it is missing. Changes apply the next time
the overview opens, except `menu_bar`, which takes effect when you restart the app.

| Key | Default | Effect |
|---|---|---|
| `design` | `classic` | `classic`, `spatial`, `keyboard`, `filmstrip`, `glass`, `blueprint`, or `canvas` |
| `style` | `zoom` | `zoom`, `rise`, `depth`, or `fade` |
| `travel_mm` | `70` | Millimeters for a full vertical transition |
| `commit_progress` | `0.35` | Fraction of vertical travel that completes the transition on release |
| `fling_mm_per_second` | `180` | Speed that commits a quick swipe |
| `scrub_mm` | `18` | Millimeters of horizontal travel per workspace or window |
| `closed_horizontal` | `off` | Set to `workspace` so a four-finger swipe left/right on the desktop (overview closed) goes to the previous/next workspace on that monitor that has windows, wrapping around. Turn off macOS's own four-finger left/right swipe first. |
| `design_switcher` | `off` | Set to `on` to show the design selector in the overlay |
| `menu_bar` | `on` | Set to `off` to hide the menu bar icon |
| `debug_latency` | `false` | Set to `true` to log gesture latency |

The menu’s **Design** submenu, the bracket keys, and `--design` all save your choice to the file.
For example, `open -n -b local.aerooverview --args --design spatial --show` selects Spatial and shows
the overview.

For a keyboard shortcut, add this binding under `[mode.main.binding]` in your AeroSpace config.

```toml
alt-tab = 'exec-and-forget open -n -b local.aerooverview --args --toggle'
```

The `-n` flag starts a short-lived second instance that forwards the command to the running app.

## Build from source

Use Xcode with Swift 6 or later. The DMG script makes a universal release, verifies it from the
mounted image, and prints its SHA-256.

```sh
scripts/build.sh
scripts/install.sh
scripts/make-dmg.sh
```

## Uninstall

Choose **Uninstall Helper & Quit** from the AeroOverview menu, then move the app to the Trash.
If you hid the menu, run `/Applications/AeroOverview.app/Contents/MacOS/AeroOverview --uninstall-helper`,
then quit the app before trashing it.

If you installed with `scripts/install.sh`, use `scripts/uninstall.sh`. Add `--purge` to remove
`~/.config/aerooverview` and `~/Library/Logs/AeroOverview` too. You can restore your preferred
trackpad gestures and remove any AeroSpace keybinding you added.

## Privacy

AeroOverview makes no network requests. Thumbnail images stay in memory. The helper uses raw
trackpad touches to recognize gestures and sends progress to the app over a local socket. Its local
log contains diagnostics such as startup, detected trackpads, and app launches.

## License

[MIT](LICENSE)

## Developer notes

AeroOverview reads workspace and window state through the `aerospace` CLI and draws a native overlay.
The bundled `aero-swipe` LaunchAgent reads trackpad touches using Apple's private MultitouchSupport
framework. It streams gesture progress over a Unix socket. When the app is closed, the helper can
launch it through LaunchServices. See [CONTRACT.md](CONTRACT.md) for the component contract and the
[native design contract](Sources/AeroOverview/Designs/DESIGN_CONTRACT.md) for adding a design.

```sh
swift build
swift test
scripts/build.sh --swipe-only
```

`scripts/install.sh` installs the app in `~/Applications` and opens it so it can register the embedded
helper. On upgrade from a standalone install, the app removes the old LaunchAgent and binary. If macOS
still has the legacy item cached, the app retries once after about a minute. Use **Retry Background
Helper** in the menu to retry manually.

`scripts/build.sh` signs both executables with the hardened runtime. Set `CODESIGN_IDENTITY` in the
environment or in gitignored `scripts/local.env` to keep a stable signing identity for local rebuilds.
Set `CODESIGN_IDENTITY=-` to sign ad-hoc or `HARDENED_RUNTIME=0` to omit the hardened runtime.
The release DMG uses ad-hoc signatures by default, even when a local identity is configured. Use
`scripts/make-dmg.sh --use-local-identity` to build a private DMG with the configured identity.

### How permissions work

| Who | Permission | Why |
|---|---|---|
| AeroOverview.app | **Screen Recording** | Window thumbnails (ScreenCaptureKit). AeroSpace parks windows of hidden workspaces off-screen, so they are captured per-window. |
| AeroOverview.app | none else | Focusing/moving windows goes through the `aerospace` CLI, which uses AeroSpace's own Accessibility grant. |
| `aero-swipe` | Background item approval | macOS runs the swipe helper as a LaunchAgent. MultitouchSupport reads trackpad touches without Accessibility or Input Monitoring access. |

**Why the daemon launches the app through LaunchServices** (`NSWorkspace.openApplication`, falling back to
`open -b`): macOS attributes privacy permissions to the *responsible* process. If `aero-swipe` spawned the app as a
child, the Screen Recording request would be attributed to `aero-swipe` (or to launchd's job) rather than to
AeroOverview.app. Launched via LaunchServices, the app is its own responsible process.

### Animation styles

Vertical motion starts at 2.5 mm by default. Release past 35% of the 70 mm transition, or flick at
180 mm/s, to complete the step. A four-finger tap lasts up to 250 ms and stays within about 3 mm of
its starting point. A horizontal flick advances one more item in the release direction.

The key immediately left of `1` also cycles designs on ANSI and ISO layouts. Hold Shift to cycle
backward. The overlay keeps your selection and briefly shows the design name.

| Style | Motion |
|---|---|
| `zoom` (default) | Windows from each display's visible workspace move from their desktop frames into their thumbnail slots as the other cards appear. Screen Recording provides the window images. |
| `rise` | The whole overview slides up with finger travel while the desktop dims. |
| `depth` | Cards scale forward from 85%. Cards farther from the focused or visible workspace start a little later. |
| `fade` | The overview fades in with a small scale change. |

macOS Reduce Motion selects `fade` for any style. To try a style for the current app process, run:

```sh
open -n -b local.aerooverview --args --style rise --show
open -n -b local.aerooverview --args --hide
open -n -b local.aerooverview --args --style config
```

Leave off `--show` to choose a style for the next swipe. Use `--style config` to clear the temporary override.

### Trackpad tuning

The daemon reads `~/.config/aerooverview/swipe.conf` or the file named by `AERO_SWIPE_CONFIG`. An
`AERO_SWIPE_<KEY>` environment variable overrides a file setting. Keep `fingers = 4` to enable the tap gesture.

```ini
fingers = 4              # contact count, 2 to 5
start_slop = 2.5         # mm before the overview starts following
vertical_ratio = 2.0     # initial |dy| must be at least this multiple of |dx| to lock vertically
max_duration = 0.6       # s of recent travel to check before starting
horizontal_cancel = 15   # mm of dominant sideways travel that cancels a vertical swipe
finger_tolerance = 0.08  # s for all remaining fingers to lift after the first
lift_gap = 0.25          # s without callbacks treated as a lift
min_travel = 12          # mm needed for the discrete fallback if the socket is unavailable
debounce = 0.4           # s between identical discrete fallbacks
invert_y = false         # flip the device's Y axis
```

Apply daemon tuning with `launchctl kickstart -k gui/$UID/local.aerooverview.swipe`.
`aero-swipe --print-config` prints the effective settings. `aero-swipe --list` lists the devices.
For a touch trace without triggering the overview, run `build/aero-swipe --verbose --dry-run`.

### Replay and measure

With the installed app running, replay synthetic touch frames through the same recognizer and socket used by the daemon.

```sh
open -n -b local.aerooverview --args --style zoom --debug-latency
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate up
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate right
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate left
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate up
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate down
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate cancel
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate short
open -n -b local.aerooverview --args --hide --style config --no-debug-latency
log show --last 2m --style compact --predicate 'subsystem == "local.aerooverview" AND eventMessage BEGINSWITH "Gesture"'
```

Allow the spring to settle between commands. Each replay prints its gesture ID. Match that ID to the log for the
first render latency, median, 95th percentile, and maximum. These values measure input callback to Core Animation
layer transaction commit. The synthetic replay does not measure trackpad hardware or display scanout.

To test the action bar and GO without changing AeroSpace state, install the app in dry-run mode.

```sh
scripts/install.sh --dry-run-actions
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate up
# If needed, use left and right to select a workspace that has windows.
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate up
open -n -g -b local.aerooverview --args --replay-key /
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate down
~/Applications/AeroOverview.app/Contents/MacOS/aero-swipe --simulate tap
log show --last 2m --style compact --predicate 'subsystem == "local.aerooverview" AND eventMessage BEGINSWITH "Dry run:"'
scripts/install.sh --no-build
```

The resident app accepts `--replay-key` only in dry-run mode. Leave time for each spring to settle before replaying
the next step. The final install starts the app with real AeroSpace actions.

### Troubleshooting

- **Check the helper.** Run `launchctl print gui/$(id -u)/local.aerooverview.swipe` for its state
  and PID. Read startup and device detection in `~/Library/Logs/AeroOverview/aero-swipe.log`.
  To restart it, use `launchctl kickstart -k gui/$(id -u)/local.aerooverview.swipe`.
- **The menu asks for approval.** Click **Allow in Login Items…** and enable AeroOverview in
  **Allow in the Background**.
- **A swipe also opens Mission Control or switches Spaces.** Check the Trackpad gestures in
  [Install from a DMG](#install-from-a-dmg).
- **Thumbnails are blank.** Grant Screen Recording, then quit and reopen the app.
- **No trackpad is listed.** Run `build/aero-swipe --list` to check which devices are visible.
  The helper checks for new trackpads after a device change or a system wake.
- **The overview fails to open from a swipe.** Try **Show Overview** or run
  `open -n -b local.aerooverview --args --show`. Use `--hide` to close it.
