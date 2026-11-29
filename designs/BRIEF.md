# Design brief — AeroOverview UI/UX direction

AeroOverview is a Mission-Control-style overview for AeroSpace (an i3-like tiling window manager on macOS).
It opens on a **four-finger trackpad swipe up** and closes on swipe down / Esc. It covers each monitor with an overlay.
A working v1 exists (cards grid per monitor with window thumbnails). We want **distinct alternative design directions** to choose from.

## Facts the design must respect
- Two monitors: external 24" 4K (1920×1080 pt, main) and built-in MacBook 14" (1512×982 pt, has a notch).
- ~31 **persistent** workspaces (1–9 and many letters), most of them **empty** at any time. Only ~5–10 have windows.
  Each workspace belongs to one monitor. One workspace per monitor is visible; one is focused.
- Workspaces hold 0–5 tiled windows. Real data in `designs/data.json` (`today` = real, `busy` = stress test). Use it.
- Actions the UI must offer: switch to workspace, focus a window, move a window to another workspace (drag or keys),
  close overview. Keyboard: arrows, Return, typing a workspace name (`3`, `A`) jumps, Esc closes.
  Gesture-opened, so the first frame must be instantly legible and pointer-friendly too.
- Thumbnails come from ScreenCaptureKit; when unavailable, app icon + title. In mockups, draw thumbnails as stylized
  fake window content (CSS shapes / mini UI suggesting browser, terminal, editor, chat, notes) — no external images.
- It will be rebuilt natively in AppKit/SwiftUI, so the design should be realistic to implement (blur, vibrancy, shadows,
  springs are fine).

## Deliverable (each design agent)
1. `designs/<slug>.html` — ONE self-contained file (inline CSS/JS, no network, no external fonts/images; system font stack).
   Render a full-screen mockup of the overview **as it appears on the main 1920×1080 monitor**, scaled to fit any viewport
   (it will be shown inside an iframe ~1200–1600px wide; use a fixed 16:9 stage scaled with CSS transform or vw units).
   Show a believable macOS desktop dimmed behind it. Include a small inset or second panel showing how the built-in
   monitor (or the other monitor's workspaces) appears, if your concept handles monitors differently.
   Make it **interactive**: hover states, a visible keyboard selection, arrow keys move it, Return "switches"
   (just animate/flash), typing a workspace letter jumps, drag a window to another workspace (move it in the DOM),
   and a toggle between `today` and `busy` data (embed the data inline in the file).
2. `designs/<slug>.md` — short: name, one-line pitch, concept, interaction model, how it handles 31 mostly-empty
   workspaces, two monitors, pros, cons, native implementation cost (S/M/L).
Do not touch any other files in the repo. No git commits (the integrator commits).
