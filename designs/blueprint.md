# Tiling Blueprint (`blueprint`)

**One-line pitch:** An architectural CAD-style Mission Control overlay that renders AeroSpace's real tiling tree (`h_tiles`, `v_tiles`, `accordion`) and floating layer as live, gesture-driven proportional wireframes over a dimmed macOS desktop.

## Concept

Most window overviews flatten tiled workspaces into uniform card grids, hiding the split hierarchy that AeroSpace users actively think in. **Tiling Blueprint** exposes AeroSpace's actual container tree directly:

- Every populated workspace is drawn as a proportional drafting frame matching its monitor's aspect ratio (`1920×1080` on M1, `1512×982` with notch cutout on M2).
- Container nodes (`h_tiles`, `v_tiles`, `accordion`) appear as labeled wireframe regions with split weights (`42:58`, `58:42`), measurement dividers, and clickable accordion tab rails.
- Floating windows (per the user's `on-window-detected` float rules — e.g. `iTerm2`, `Spotify`) are badged `FLOAT` / `FLOATING` and elevated onto a dedicated `Z+1 // FLOATING LAYER` drafting overlay above the tiled tree.
- Window thumbnails fill the leaf nodes with crisp app/title captions, and a live **Tree-Path Breadcrumb Inspector** in the title block (`L2 › M1 › WS[2] › root:h_tiles(42:58)[0] › iTerm2 — zsh — ~/code/api (#201)`) reflects whichever leaf or floating window is selected, hovered, or targeted during a drag.
- The visual language uses deep translucent blueprint navy (`backdrop-filter` vibrancy over the dimmed macOS desktop), fine architectural major/minor grid lines, perimeter pixel rulers, cyan/white drafting linework, and warm amber focus/floating badges so hierarchy stays calm and legible on the very first frame.

## Gestures & navigation (v2)

Built directly on the v2 four-finger gesture spec (**one zoom axis + one scrub axis + tap to go**), with every transition driven 1:1 by finger progress and settled by damped springs:

- **Three continuous levels (`Closed ↔ L1 ↔ L2`):**
  - **4F Swipe Up** opens **L1 Overview** from the desktop (`overviewProgress 0 → 1`), drawing the blueprint SVG borders, rulers, and cards with your fingers; swiping up again on a selected workspace zooms seamlessly into **L2 Workspace Detail** (`detailProgress 0 → 1`) while L1 recedes behind it.
  - **4F Swipe Down** steps back one level: from L2 back to L1 with the workspace selection preserved, or from L1 back to the original desktop (cancel). Partial swipes below threshold spring smoothly back closed.
  - **4F Swipe Left / Right (finger-following scrub):** glides a CAD **crosshair selection frame** (with corner reticles, `X/Y` coordinates, and bottom measurement ticks) continuously from sheet-to-sheet in L1 or window-to-window in L2, snapping to the nearest item on release with a subtle haptic-like scale pulse as boundaries are crossed. Selection changes never switch workspaces until you commit.
  - **4F Tap / `Return` / Click (GO):** commits immediately — from L1 switches to the selected workspace, and from L2 switches to that workspace and focuses the selected window before closing.
- **L2 Workspace Detail & Action Bar:**
  - Draws the selected workspace's tiling tree **large** with proportional point/percentage dimension callouts (`42% · 806pt`), pairs it with an **App Groups** sidebar (grouped by bundle with icon, count, floating badges, and cross-workspace counts), a **Send to WS** mini-schedule, and a separate **`Z+1 // FLOATING LAYER`** overlay for floating windows.
  - The bottom **Action Bar** lists every `GESTURES.md` AeroSpace window/app action alongside its live `aerospace … --window-id N` CLI command (updating on hover and execution, with no focus switch until GO):
    - `/` or `,` (`layout --window-id N tiles/accordion`) re-draws the container between `h_tiles` and stacked `accordion` tabs in place.
    - `⇧H J K L` (`move --window-id N <dir>`) relocates the leaf within its container with a directional callout.
    - `⌃H J K L` (`join-with --window-id N <dir>`) wraps the leaf and neighbour into a highlighted new sub-container.
    - `F` (`layout --window-id N floating tiling`) moves a window live between the tiled tree and the floating layer.
    - `⇧F` (`fullscreen --window-id N`) previews the fullscreen expansion frame + badge.
    - `−` / `=` (`resize --window-id N smart -50|+50`) adjusts split ratios live.
    - `⇧<ws>` (e.g. `⇧4`) or dragging sends a window to another workspace with a tree drop-zone preview; `⇧Tab` sends to the other monitor; `Tab` triggers `workspace-back-and-forth`.
    - `A` opens **Same-App Cycle** inside L2, scrubbing across all windows sharing the same `app-bundle-id` across every workspace (`← →` / 4F swipe).
    - `⌫` arms and confirms `close --window-id N` on second press.
- **Gesture HUD & Keyboard:** A translucent HUD chip announces the current level and what scrub/tap/down will do (via `DemoKit`'s `k.hud` during playback, and a matching persistent blueprint hint chip in Interactive mode). Inside the overview, `h j k l` and arrow keys navigate spatially, workspace keys (`1`–`9`, `A`–`Z` excluding `H J K L`) jump directly in L1, and `Esc` cancels/closes.

## Interaction Model

- **Pointer & Tree-Aware Drag-and-Drop (L1):**
  - Dragging a window leaf over any other leaf highlights directional tree-insertion drop zones (**Left / Right** → `h_tiles`, **Top / Bottom** → `v_tiles`, **Center** → `accordion` stack) and previews the resulting tree path in the top breadcrumb bar.
  - Dropping executes AeroSpace-style tree normalization (unwrapping single-child nested containers and demoting emptied workspaces back to the empty index).
  - Clicking a container's layout badge cycles `h_tiles` → `v_tiles` → `accordion` in place; clicking `↑ L2` (or double-clicking a leaf) zooms directly into L2 Workspace Detail.

## Handling 31 Mostly-Empty Workspaces

Instead of wasting screen real estate on 20–25 blank rectangles, empty workspaces are consolidated into a compact architectural **Empty Workspaces Index Table** ("Sheet Schedule") pinned neatly below each monitor's drafting sheet. Every persistent workspace remains one keystroke or one drag-and-drop away: dropping a window onto an empty index cell materializes it into a live blueprint card, and emptying a workspace cleanly returns it to the index.

## Two Monitors

The overlay presents **Sheet 01 (`External Display`, 1920×1080 pt)** as the primary left canvas (~70% width) and **Sheet 02 (`Built-in Retina Display`, 1512×982 pt, with MacBook notch geometry)** as a dedicated right schematic panel (~30% width), each paired with its own aligned empty-workspace index beneath it. On the physical built-in display, the same layout naturally inverts to show Sheet 02 full-screen with an optional Sheet 01 inset. Windows can be sent or dragged freely across monitor boundaries (`⇧Tab` or drag).

## Pros

- **Honest mental model:** Matches how AeroSpace actually organizes windows (nested splits + accordion + floating layer), making layout mutations (`/` / `⇧hjkl` / `⌃hjkl`) and drag-to-retile completely predictable.
- **Zero wasted space at 31 workspaces:** Active workspaces get generous proportional geometry in L1, L2 gives full-screen inspection + `--window-id` actions to a single workspace, and all 20+ empty workspaces stay scannable in the index schedule.
- **Distinctive, high-legibility craft:** Blueprint contrast (cyan/white/amber on deep navy) makes structure, floating status, scrub crosshairs, and CLI telemetry pop immediately after a swipe.

## Cons

- **Higher information density in L1 when busy:** Workspaces with 4–5 nested splits become compact at L1 when 10+ workspaces are active simultaneously, making L2 the primary place for fine-grained tree edits.
- **AeroSpace CLI coupling for exact tree splits:** Rendering true nested `h_tiles`/`v_tiles`/`accordion` geometry and weights requires reading AeroSpace's tree state alongside `list-windows` (though all L2 actions map 1:1 to native `aerospace … --window-id N` CLI commands).

## Native Implementation Cost

**M (Medium)** — In AppKit/SwiftUI, the backdrop vibrancy (`NSVisualEffectView`), grid/ruler canvas (`Canvas`), recursive `HStack`/`VStack` proportional tree renderer, `ScreenCaptureKit` leaf thumbnails, floating layer overlay, and continuous scrub crosshair are straightforward (~4–6 days). The main engineering effort is syncing AeroSpace's container tree state and wiring four-finger continuous gesture deltas into the L1/L2 spring state machine.

## Demo

`designs/blueprint.html` embeds the current `designs/demo-kit.js` verbatim and autoplays a **~48 s looping 9-chapter walkthrough (Storyboard v2)** using the `busy` dataset (with full interactive `TODAY (6)` / `BUSY (16)` switching available anytime), starting from a plain macOS desktop on workspace `F` (**T3 Code**):

1. **Desktop** — plain macOS desktop on workspace `F` (`T3 Code`), overview hidden.
2. **Swipe up** — 4F swipe up drives `setOverviewProgress(p)` 1:1 as blueprint SVG drafting borders, perimeter rulers, and workspace trees draw in and spring-settle into **L1 Overview** (HUD chip announces available gestures).
3. **Scrub workspaces** — `k.swipe('right')` ×2 (`WS 1 → 2 → 3`) and `k.swipe('left')` ×1 (`WS 3 → 2`) glide the blueprint crosshair frame card-to-card under the fingers with measurement ticks and haptic scale pulses.
4. **Dig in** — 4F swipe up on workspace `2` drives `setDetailProgress(p)` into **L2 Workspace Detail**, enlarging WS 2's `h_tiles` tree (`iTerm2 zsh` + `Cursor`), showing app groups (`Cursor [1]`, `iTerm2 [2 · 1 FLOAT]`), the separate `Z+1 // FLOATING LAYER` (`iTerm2 · htop`), and the full AeroSpace action bar.
5. **Scrub windows & act** — 4F swipe right scrubs from the floating `iTerm2 · htop` layer into tiled `iTerm2 · zsh (#201)`; `/` toggles `h_tiles ↔ accordion` with live container redraw + CLI command; `⇧L` moves the leaf right inside `h_tiles`; `A` opens **Same-App Cycle** across all 3 `iTerm2` windows (`WS 2` + `WS F`) and scrubs through them before returning.
6. **Send a window** — previews the `h_tiles 50:50` drop zone on workspace `4`, then `⇧4` executes `aerospace move-node-to-workspace --window-id 201 4`, updating workspace `4` (Figma + iTerm2) and normalizing workspace `2` around Cursor.
7. **Back out** — 4F swipe down zooms smoothly back to **L1** with workspace `2` selection preserved and workspace `4`'s updated split visible on Sheet 01.
8. **Go** — scrubs right to workspace `3` (**Google Chrome**) and performs a **4F tap (`k.tap`)** with press ripple to commit and close straight into Chrome's desktop.
9. **Peek & cancel** — partial 4F swipe up (~30%) previews the blueprint over Chrome, then releases before threshold so it springs cleanly back closed.

Any real click, keypress, or scroll immediately pauses the demo into **Interactive** mode (showing the persistent blueprint gesture HUD chip and preserving full L1/L2 navigation, all L2 `--window-id` actions, drag-to-split, and `TODAY`/`BUSY` toggling); clicking **▶**, **↺**, or timeline chapter markers resumes playback and restores all tree mutations via `reset()`.
