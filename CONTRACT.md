# AeroOverview — component contract

Mission-Control-style overview of AeroSpace workspaces and windows. See [GESTURES.md](GESTURES.md) for the navigation and action map.

## Components & ownership
| Path | Owner | What |
|---|---|---|
| `Package.swift`, `Sources/OverviewIPC/`, `CONTRACT.md` | integrator | shared; don't edit without saying so in your report |
| `Sources/AeroOverview/`, `Tests/AeroOverviewTests/` | overview agent | the overlay app |
| `Sources/AeroSwipe/`, `Tests/AeroSwipeTests/`, `scripts/`, `Resources/`, `README.md` | gesture/packaging agent | swipe daemon, build/install/sign scripts, Info.plist, LaunchAgent |

If you need a test target, add it to Package.swift (that one edit is allowed) and mention it in your report.

## Runtime model
- `AeroOverview.app` (bundle id `local.aerooverview`, `LSUIElement=true`) is a **resident** background app.
  It owns the Screen Recording permission (window thumbnails), so it must be launched via LaunchServices
  (`open -b local.aerooverview --args --show` / `NSWorkspace.openApplication`) — never as a child process of the daemon,
  otherwise macOS attributes the TCC permission to the parent.
- It listens on `DistributedNotificationCenter` for `local.aerooverview.show|hide|toggle`. A second instance can forward
  `style` and `debugLatency` with those notifications or use `local.aerooverview.configure` for options alone.
- Running the executable with `--show|--hide|--toggle` while another instance is running: post the matching
  notification and exit immediately. When it is the first instance: start resident and perform the action.
  (This lets an AeroSpace keybinding do `exec-and-forget open -n -b local.aerooverview --args --toggle` — `-n` is required, since plain `open -b` drops args when the app is already running.)
- `aero-swipe` runs from `Contents/MacOS/aero-swipe`. The app registers its `Contents/Library/LaunchAgents/local.aerooverview.swipe.plist`
  with `SMAppService` after removing the legacy standalone LaunchAgent, if present. The app interprets up and down as adjacent-level transitions and left and right as
  selection scrubs. If the socket is unavailable at BEGIN, completed vertical swipes use the discrete
  notification path. An up swipe launches the bundle through LaunchServices if the app is absent.
- `--dry-run-actions` applies to the resident process and logs AeroSpace mutations in the `AeroSpace` log category.
  Read-only snapshots still use the CLI. The `configure` notification can carry `replayKey` to exercise the
  AppKit keyboard handler in a dry-run process with an open overlay.
- Install the DMG copy in `/Applications`. The source installer uses `~/Applications/AeroOverview.app`. A stable
  certificate in `scripts/local.env` keeps the Screen Recording grant across local rebuilds. The public DMG uses ad-hoc signatures.

## Gesture stream

Only the resident app instance binds `aerooverview-v1.sock` in the user’s private Darwin temporary directory
(`confstr(_CS_DARWIN_USER_TEMP_DIR)`). The daemon sends nonblocking Unix datagrams. The app replaces a stale
socket path at startup under the instance lock.

Each datagram has five little-endian 64-bit words. The first contains version `0x0a30000000000100` and an event
code in its low byte. The next two are a nonzero random gesture ID and a monotonic uptime timestamp in nanoseconds
(`DispatchTime.now().uptimeNanoseconds`, taken at the input callback). The last two encode the IEEE 754 travel and
velocity values. Travel is signed millimetres on the axis selected at BEGIN. Velocity is instantaneous
millimetres per second. Positive values follow the direction sent at BEGIN.

| Code | Event | Payload |
|---|---|---|
| 1 | BEGIN up | Travel and velocity at the first qualifying sample |
| 2 | BEGIN down | Travel and velocity at the first qualifying sample |
| 3 | PROGRESS | Latest travel and velocity |
| 4 | END | Release velocity |
| 5 | CANCEL | No payload |
| 6 | BEGIN left | X-axis travel and velocity at the first qualifying sample |
| 7 | BEGIN right | X-axis travel and velocity at the first qualifying sample |
| 8 | TAP | No payload. A standalone event with its own gesture ID |

A swipe sends one BEGIN, PROGRESS for eligible touch frames, and one terminal event. The recognizer locks its
axis and direction at BEGIN. Reversal on that axis reports smaller travel or negative velocity. The existing
vertical turn threshold still cancels a vertical gesture. A staggered full lift sends END. An extra finger or
an interrupted lift cancels the swipe. If callbacks stop during a swipe, the daemon ends the stream after
`lift_gap`. The app samples the latest progress on the display link and times out a missing terminal packet
after 750 ms.

A tap requires four simultaneous contacts during a contact sequence that lasts at most 250 ms, stays within
3 mm of its starting point, and never locks a swipe axis. An observed staggered lift can complete on silence.
The app ignores TAP while closed or while a swipe is active.

The app pre-creates a panel per display and keeps the workspace model warm with `aerospace subscribe` and refreshes
after closing. It samples visible-window bounds and starts background ScreenCaptureKit captures on opening. The
transition changes Core Animation layer properties using a screen display link. Its latency log measures callback to
layer transaction commit on the CPU. Display hardware scanout is outside that measurement.

## AeroSpace data (verified on AeroSpace 0.21.3)
- `aerospace list-windows --all --json --format '%{window-id} %{app-name} %{app-bundle-id} %{window-title} %{workspace} %{window-layout} %{window-is-fullscreen}'`
  → array of objects keyed by those names. `window-id` is the CGWindowID.
- `aerospace list-workspaces --all --json --format '%{workspace} %{monitor-id} %{workspace-is-focused} %{workspace-is-visible}'`
- `aerospace list-monitors --json --format '%{monitor-id} %{monitor-appkit-nsscreen-screens-id}'`.
  The AppKit screen ID is a 1-based index into `NSScreen.screens`. AeroOverview uses `aerospace subscribe` for events.
- `window-layout` reports `floating`, `h_tiles`, `v_tiles`, `h_accordion`, or `v_accordion` for conventional windows.
  The CLI sorts by app and title and does not expose a read-only tree index. Detail uses the last visible
  spatial order when available, then CLI order.
- GO uses `workspace -- <ws>`, then `focus --window-id <id>` if a window was selected. Layout and window
  actions pass the window ID without changing AeroSpace focus first. See the action table in GESTURES.md.
- Binary: `/opt/homebrew/bin/aerospace` (also check PATH, `/usr/local/bin`). GUI/launchd processes do not inherit a shell PATH.
- AeroSpace hides windows of inactive workspaces by moving them offscreen to a screen corner; thumbnails must be captured
  per-window (ScreenCaptureKit desktop-independent window filter), not from screen grabs.

## Reference test setup
macOS 26, Apple Silicon, Swift 6 / Xcode. Two monitors: an external display (main) and a built-in Retina display, with
persistent workspaces (1–9 and letters) split across them. macOS's own three- and four-finger swipes must be turned off
or moved so they don't fire alongside AeroOverview's gestures (see README).

## Ground rules for all agents
- This is the user's live desktop. Do NOT: edit `~/.config/aerospace/*`, load/unload LaunchAgents, change `defaults`,
  quit/restart AeroSpace, or run mutating `aerospace` commands (workspace switching, moving windows). Read-only
  `aerospace list-*` is fine. Briefly showing the overlay for a smoke test is OK; always close it again.
- Build must pass: `swift build -c release` from the repo root, with no warnings in your files where practical.
