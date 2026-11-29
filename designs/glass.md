# Liquid Glass (`glass`)

**Pitch:** Mission Control as Apple might ship it in macOS 26: glass slabs over your own wallpaper, sized by what's in them.

Open `glass.html`. The corner panels hold mockup-only toggles (today/busy, dark/light wallpaper, live/icon thumbnails) and an
inset of the built-in display (click to enlarge). Deep link for review: `glass.html#busy,light,icons`.

## Concept
- **Material:** translucent cards with a 1 px specular rim, a stronger "lens" band around the edge, and continuous
  corners (`corner-shape: squircle` where the browser supports it). The wallpaper's color shows through. The two
  wallpapers are original abstract art, not Apple's.
- **Sizing:** card area grows with window count (1 → 1.0, 2 → 1.7, 3 → 2.3, 4 → 2.8, 5 → 3.3). Rows are balanced and
  keep workspace order, so cards of different sizes form a loose masonry. A solver picks the largest scale that fits.
- **Tiles:** each mini-screen has its monitor's aspect ratio (16:9 or 1512×982), with windows placed as tiles. The
  mockup's tile arrangement is assumed, because `data.json` has no window geometry.
- **Selection:** one glowing glass ring that springs between cards, pills and individual windows.

## Gestures & navigation (v2)

| View | Four fingers up | Four fingers left or right | Four-finger tap | Four fingers down |
|---|---|---|---|---|
| Desktop | Open the overview | Keep the current workspace | Keep the current workspace | Stay on the desktop |
| Overview (L1) | Expand the selected card | Scrub through workspace cards and empty pills | Switch to the selected workspace | Return to the desktop where you started |
| Workspace detail (L2) | Stay in detail | Scrub through windows | Switch to the workspace and focus that window | Return to the overview with the same card selected |

The leading edge of the glass ring stretches toward the next item as your fingers move. Lift to snap to the nearest item, or flick to advance one more. At either end the rim stretches and springs back. A short vertical swipe returns to its starting level when you release it before halfway.

In detail, the card expands around its windows. App icons in the header show the count for each app. Floating windows sit above the tiles and carry a badge. The action bar shows the selected window’s app, bundle ID, title, and layout.

| Detail action | Keys |
|---|---|
| Focus the selected window, or switch back to the previous workspace | `Return` to focus, `Tab` to switch back |
| Move or join left, down, up, or right | `⇧H/J/K/L` to move, `⌃H/J/K/L` to join |
| Send to another workspace | `⇧` + workspace key, or drag to its card in the top row |
| Send to the other display’s visible workspace | `⇧Tab` |
| Change the layout | `/` toggles tiles and accordion. `,` selects accordion and changes its orientation on subsequent presses. |
| Toggle floating or fullscreen | `F` to float or tile, `⇧F` for fullscreen |
| Resize the window | `−` to shrink, `=` to grow |
| Close the window | Press `⌫` twice |
| Browse this app across workspaces | Press `A`, then `←` or `→`. Press `A` again to return. |

The browser accepts four-contact touch input when the device exposes it. A horizontal or vertical scroll also drives the same motion. Use a click or `Return` for tap. With a keyboard, arrows or `H/J/K/L` move the ring, a workspace key selects a workspace, and `Space` moves between the overview and detail. `Esc` dismisses an active prompt or closes the overview. To send to F, click **Send to…** and press `F`, since `⇧F` toggles fullscreen.

## 31 mostly empty workspaces
Only occupied workspaces become cards. Empty ones become small glass pills in one tray per monitor ("Empty · 19"), still
in their usual order, and each is a click, keyboard and drop target. A pill under the pointer swells during a drag. Moving
a window onto a pill turns it into a card; emptying a card turns it back, both with a spring. A dot marks an empty
workspace that is on screen, and a focused one is tinted blue.

## Two monitors
Each overlay shows **all** workspaces in two headed sections with display or notched-laptop glyphs. The display you're
looking at comes first, at full size, tagged "This display"; the other sits below at 76% of that base scale. So you can
switch or drag across monitors without moving the pointer to the other screen. The built-in overlay swaps the order and
starts its top capsule below the notch. In the mockup, the lower section is narrowed to leave room for the corner panels;
the native version doesn't need that.

Native rule to settle: both overlays should share one selection and one drag state, with keys going to the overlay on the
focused monitor.

## Pros
- Looks at home on macOS 26, and the first frame is readable: big thumbnails where the windows are, little noise elsewhere.
- With today's data (6 windows), cards are large. The busy set (16 windows) still fits without scrolling.
- Every workspace is visible and reachable from either screen.

## Cons
- **Positions shift:** cards resize and reflow as windows move, and a workspace jumps between tray and cards. Order is
  kept, but exact position is weaker spatial memory than a fixed grid.
- **Legibility depends on the wallpaper:** busy or mid-tone images can weaken secondary text. This needs an adaptive tint,
  checked on real wallpapers. No contrast audit has been done.
- The other monitor's thumbnails get small on heavy days, and narrow tiles fall back to an icon with no title.
- At the stress limit (many 3–5 window workspaces) all cards shrink. There is no scrolling or paging fallback yet.

## Native implementation cost: **M**
- **Material:** on macOS 26, SwiftUI `glassEffect` with `GlassEffectContainer`, or AppKit `NSGlassEffectView`. The system
  then supplies refraction and highlights that the HTML only imitates. The project supports macOS 14+, so older systems
  need an `NSVisualEffectView` fallback with a gradient stroke. Prototype first how the glass samples the desktop through
  a transparent overlay window, and what it costs with about 15 cards on two displays. Keep pills as plain fills inside
  one glass tray.
- **Layout:** a custom SwiftUI `Layout` (balanced rows plus a binary search on scale), straightforward.
- **Motion:** `matchedGeometryEffect` or `glassEffectID` for card ↔ pill and the ring, with standard springs.
- **Main risk, tile geometry:** AeroSpace parks hidden windows off-screen, and the `list-windows` fields in `CONTRACT.md`
  include no layout. Window sizes may be enough to infer proportions, but arrangement may need frames cached while a
  workspace is visible, with equal splits as the fallback. This is unverified.
- **Input:** drag across the two overlay windows and shared selection state account for much of the work.
- Respect Reduce Transparency and Reduce Motion (the mockup has basic CSS fallbacks for both; not tested).

## Demo

Open `glass.html` to play the nine-chapter walkthrough. One loop takes about 53 seconds. The walkthrough uses the busy snapshot so workspace 2 has two floating iTerm2 windows over a tiled Cursor window.

1. **Desktop.** T3 Code and iTerm2 share workspace F.
2. **Swipe up.** F’s windows shrink into their card. The ring starts on workspace 1 on the main display.
3. **Scrub workspaces.** Two swipes right reach 3. One swipe left returns to 2.
4. **Dig in.** Workspace 2 expands to show its windows, app counts, and action bar.
5. **Scrub windows & act.** A swipe selects `htop`. `⇧F` enters and exits fullscreen. `A` shows every iTerm2 window, and another swipe selects `swift build` on F.
6. **Send a window.** `⇧4` sends `swift build` to 4. Its workspace label and the destination card update.
7. **Back out.** A swipe down returns to the overview. The ring stays on 2.
8. **Go.** A swipe selects 3. A four-finger tap opens its Chrome desktop.
9. **Peek & cancel.** A 30% swipe reveals part of the overview, then springs back to Chrome.

Click a chapter marker to jump to it. The pause button freezes playback. Clicking the mockup, pressing a key, or scrolling hands control to you. Replay restores the busy snapshot, dark wallpaper, thumbnails, and desktop F. Open `glass.html#busy,light,icons` for a still, interactive overview.

The opening desktop follows F so the walkthrough can show T3 Code. The overview places F on the built-in display as recorded in `data.json`.
