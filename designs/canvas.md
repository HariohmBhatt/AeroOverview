# Canvas — Bold Editorial Spaces

**One-line pitch:** An expressive, magazine-grade workspace spread where every occupied space wears a giant app-colored display glyph beneath a fanned deck of its windows.

## Concept

Instead of uniform grey thumbnails in a rigid grid, **Canvas** treats each occupied AeroSpace workspace as a small editorial poster:

- **Giant Display Glyph as Identity:** The workspace identifier (`1`, `2`, `3`, `F`, `W`, …) is set at massive editorial serif scale (`145–215px`) in an accent color derived from its dominant application (e.g., Vermilion `#FF6B4A` for Zen, Phosphor Mint `#2EE59D` for iTerm2, Cobalt `#4D9BFF` for Chrome, Electric Violet `#B388FF` for T3 Code). You recognize a space by color and silhouette in under a tenth of a second.
- **Fanned Card Deck + Exposé Spread:** Windows sit layered over the right edge of the giant glyph like physical cards (`-7.5°` to `+2.5°` tilt when stacked). Hovering a workspace fans the deck apart Exposé-style so every window title and mini-UI preview is immediately readable.
- **Asymmetric Rhythm & Plain-Language Summary:** Monitor 1 uses a 12-column asymmetric broadsheet grid with generous breathing room and a crisp one-line summary at the bottom of each tile (e.g. `iTerm2 · Cursor · 3 windows`).

## Interaction Model

- **Gesture-Driven Open / Close:** A four-finger swipe up drives `setOpenProgress(p)` 1:1 — the desktop dims and scales slightly back, the masthead drops in, giant glyphs rise with subtle stagger, and stacked cards fan into place before settling with a short spring. Partial swipes (`< 30%`) are interruptible and spring closed if released.
- **Pointer & Drag-and-Drop:** Hovering spreads the window cards; clicking a workspace switches immediately and closes the overview into that workspace's desktop. Dragging any window card onto another workspace tile — or onto an empty glyph in the bottom ticker — moves the window directly. Empty destinations immediately promote into full editorial tiles; newly emptied sources demote cleanly back to the ticker.
- **Keyboard First:**
  - `←` `→` `↑` `↓` move the high-contrast editorial selection frame across occupied workspaces.
  - Typing any workspace key (`1–9`, `A–Z`) jumps selection straight to that workspace (including empty ones in the ticker).
  - `Return` switches to the selected space and closes; `Esc` dismisses back to the active desktop.
- **Dataset Toggle:** A `Today / Busy (Stress)` pill in the masthead switches live between the 6-window real snapshot and the 16-window stress test.

## Handling 31 Mostly-Empty Workspaces

AeroSpace configurations keep ~31 persistent workspace names alive even when only 5–10 hold windows. Canvas separates signal from potential:

- **Occupied spaces** claim the entire main editorial canvas (~82% of vertical area), expanding into an asymmetric grid sized to the current active count (`1` through `many`).
- **Empty spaces** collapse into a compact **Empty Spaces Ticker** at the bottom: outlined serif ghost glyphs grouped by monitor (`M1` and `M2`). They cost almost zero visual weight when scanning, yet remain one click or one drag-drop away from activation.

## Handling Two Monitors

- **Display 01 — External Display (Main 1920×1080):** Occupies the primary ~72% left spread with asymmetric 12-column editorial tiles.
- **Display 02 — Built-in Retina 14" (1512×982, Notch):** Lives in a dedicated right-hand editorial rail separated by a hairline rule. At the top sits a scaled 14" bezel inset — complete with camera notch — showing the built-in monitor's live workspaces, followed directly below by Monitor 2's occupied editorial tiles (`D`, `F`, plus `6`, `7` in `busy` mode). Windows can be dragged freely across the hairline between monitors.

## Pros

- **Instant peripheral recognition:** Giant typography + app-derived color coding beats scanning tiny 16:9 window miniatures.
- **Scales gracefully from 4 to 12+ active spaces:** Asymmetric column spans adapt to `today` without feeling sparse and stay crisp under `busy` stress.
- **Zero clutter for 25 empty workspaces:** The outlined ticker preserves spatial memory and drag-drop targets without wasting screen real estate.
- **Expressive & personal:** Feels bespoke to a tiling WM power user rather than default macOS Mission Control.

## Cons

- **Variable card geometry:** Asymmetric spans and fanned overlaps mean window thumbnails aren't 1:1 true-aspect previews of the tiled layout inside that workspace.
- **Dense workspaces (>3 windows):** Stacked decks show up to 3 fanned cards clearly; 4–5 windows in one workspace require either tighter fan offsets or a "+N more" badge in native implementation.
- **Typography-heavy hierarchy:** Users who strictly prefer uniform rectangular grids may need a short adjustment period.

## Native Implementation Cost: **M** (Medium)

- **Layout & Typography (S):** Native SwiftUI `Grid` / `Layout` protocol for the 12-column asymmetric spread + `NSFont` / SF Serif (`fontDesign(.serif)`) for giant glyphs and `NSVisualEffectView` for the dimmed backdrop.
- **App Accent & Thumbnails (S–M):** Dominant app color extracted via `NSRunningApplication` icon average / curated bundle palette; window thumbnails via existing `ScreenCaptureKit` pipeline with rounded `CALayer` shadow and 3D/2D `CGAffineTransform` card fanning.
- **Gesture Scrubbing & Drag-Drop (M):** `NSPanGestureRecognizer` / trackpad event monitor driving a normalized `openProgress` (`0..1`) with `CASpringAnimation` / SwiftUI `spring` settle and cancel, plus standard `NSDraggingSession` between workspace tiles and ticker pills.

## Gestures & navigation (v2)

Canvas implements the full three-level **one zoom axis + one scrub axis + tap to go** model from `GESTURES.md`:

- **Continuous Zoom Axis (`Closed ⇄ L1 ⇄ L2`):**
  - **Closed → L1 Overview (4F up):** `zoomProgress` (`0 → 1`) dims and scales the desktop back while raising the masthead, asymmetric giant-glyph spreads, 14" notch inset, and empty ticker. Partial swipes (`< 30%`) spring back closed.
  - **L1 Overview → L2 Workspace Detail (4F up again):** `zoomProgress` (`1 → 2`) recedes the workspace grid and expands the selected workspace into a full editorial detail canvas.
  - **Back one level (4F down / `Esc`):** Returns from L2 to L1 with the workspace selection preserved, or from L1 to Closed (canceling back to the original focused workspace).
- **Finger-Following Scrub (`4F ← →` / horizontal trackpad wheel):**
  - **L1 Scrub:** An editorial spotlight frame glides continuously tile-to-tile in visual reading order (Monitor 1 spread, then Monitor 2 rail). Each giant display glyph scales up smoothly as the spotlight approaches, emits a subtle scale pulse when crossed, rubber-bands at the ends, and springs to the nearest workspace on release.
  - **L2 Scrub:** The spotlight glides card-to-card across the workspace's un-stacked windows in AeroSpace tree order (with the same scale pulse and rubber-banding).
- **App-Aware L2 Workspace Detail & Action Bar:**
  - Windows un-stack large and group by app with an app monogram icon, bundle identifier (`com.googlecode.iterm2`, etc.), and window count (`×2`).
  - Windows matching the user's `on-window-detected` float rules (such as `iTerm2` and `Spotify`) wear a `FLOATING · ABOVE TILED` badge and sit elevated above tiled windows.
  - A full editorial **L2 Action Bar** displays the selected window's app name, bundle ID, and layout state (`FLOATING` / `TILED`, `TILES` / `ACCORDION`, `FULLSCREEN`), alongside clickable and keyboard-bound AeroSpace `--window-id` actions: `↩ / 4F tap` (Go), `⇧HJKL` (Move), `⌃HJKL` (Join), `⇧WS` (Send to workspace, e.g. `⇧4`), `⇧Tab` (Other monitor), `/ ,` (Tiles ↔ Accordion), `F` (Float ↔ Tile), `⇧F` (Fullscreen), `− =` (Resize ±50), `A` (Cycle same app's windows across all workspaces), `Tab` (Back & Forth), and `⌫` (two-press confirm Close).
- **Keyboard & HUD Hints:**
  - `h j k l` and arrow keys move spatial selection in L1 and L2; typing a workspace key jumps in L1; `Return`, click, or 4-finger tap commits (`GO`).
  - During the demo, `DemoKit.k.hud()` shows what the next release or tap will do; in interactive mode, a matching persistent HUD pill stays pinned above the bottom bar.

## Demo

`designs/canvas.html` inlines `designs/demo-kit.js` verbatim and autoplays the 9-chapter **Storyboard v2** walkthrough (~45–50s loop, `busy` dataset) over a scaled `1920×1080` stage:

1. **Desktop:** Starts closed on workspace `F` with `T3 Code` and `iTerm2` open.
2. **Swipe up:** 4F swipe up drives `setZoomProgress(p)` (`0 → 1`) and springs open to L1.
3. **Scrub workspaces:** `k.swipe('right') ×2` then `k.swipe('left')` glides the spotlight glyph-to-glyph onto workspace `2`.
4. **Dig in:** 4F swipe up on workspace `2` (`1 → 2`) opens L2 with app-grouped windows (`iTerm2 ×2` floating, `Cursor ×1` tiled) and the action bar.
5. **Scrub windows & act:** 4F right scrubs across windows, `/` toggles `tiles ↔ accordion`, `⇧F` toggles the fullscreen badge, and `A` cycles every `iTerm2` window across workspaces `2` and `F`.
6. **Send a window:** `⇧4` sends the selected `iTerm2` window to workspace `4` with an inline transfer banner and live card update.
7. **Back out:** 4F down returns to L1 with workspace `2` still selected and workspace `4` visibly updated.
8. **Go:** Scrubs right to workspace `3` and performs a 4F tap (`k.tap`), closing straight into Google Chrome.
9. **Peek & cancel:** Partial 4F up (~30%) and release springs cleanly back closed.

Any real pointer click, key press, or scroll pauses the demo and hands over live interactive control.
