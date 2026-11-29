# Spatial Mission Control

**Pitch**  
Zoom out to see both displays in their desk arrangement, with each display's other workspaces directly above it.

## Concept

Each display keeps its visible workspace large, with inactive occupied workspaces in a filmstrip above it. Window previews preserve side-by-side and nested splits. The focused display and the keyboard selection have separate indicators, so navigating does not shift focus until the user commits.

The opening swipe starts with the focused display at desktop scale. The map follows the gesture as it pulls back to reveal both displays and their filmstrips. Closing returns to desktop scale. With Reduce Motion on, the map and workspace detail change at release.

## Gestures & navigation (v2)

In the L1 overview, a four-finger horizontal swipe moves the cyan selection ring along a display's filmstrip and then the other display's filmstrip. Each card takes about 18 mm of finger travel. The ring slows past the ends and snaps to a card when you lift your fingers.

Swipe up again to open L2 from the selected workspace card. Windows have large previews grouped by app with icons and counts. Floating windows sit above tiles where they overlap and carry a Floating badge. Four-finger horizontal swipes now scrub through windows in layout order. The action bar shows the selected app, bundle ID, and layout. Use a button or its shortcut to change the layout, move, resize, or close a window. Press `A` to browse the same app's windows across workspaces. To send a window, drag it to a workspace or press Shift and the workspace key. The destination updates immediately.

Four-finger tap, Return, and click commit a workspace or window selection. Four-finger down returns from L2 to the same L1 card. From L1, down closes the overview and keeps the original workspace in front. The HUD shows what tap and down will do at each level. In the browser, Page Up and Page Down also move between levels. Arrow keys or `H`, `J`, `K`, and `L` move the selection, workspace keys select directly, and Esc closes.

## Workspaces and displays

The filmstrips show occupied workspaces and mark the visible card on each display. One chip opens the inactive empty workspaces, grouped by display, on hover, click, or keyboard activation. It shows 25 empty workspaces in Today and 20 in Busy. The workspace keys reach those destinations while the chip is collapsed.

The external display and MacBook use a common points scale. The MacBook sits below the external display and 176 points to its right, as reported by AppKit on the current machine. The gap makes room for the MacBook's filmstrip. The native app would read the display arrangement from `NSScreen` and fit the map to each panel's safe area.

## Trade-offs and cost

- **Pros.** Familiar screen positions carry through the animation. The active workspaces stay large, and filling more workspaces adds previews without reshuffling the map.
- **Cons.** In a vertically stacked setup, the map has to shrink to fit both displays. Window titles in the filmstrips get small, especially when several windows share a preview. Changing display arrangements changes the path between workspaces.
- **Native implementation cost is L.** Reuse the existing overlay panels, workspace snapshot and ScreenCaptureKit thumbnails. Render the split tree when available and use app icon plus title when capture fails. Coordinate the animation, selection and drag targets across panels, and handle display changes while the overview is open.

## Demo

The nine chapters run for about 50 seconds. The walkthrough starts in T3 Code on F with the Busy snapshot. It scrubs to workspace 2, shows iTerm2's floating windows, and uses fullscreen and same-app browsing before sending the iTerm2 window on F to workspace 4. It backs out to the same card, taps into Chrome on workspace 3, and ends with a partial swipe that closes on release.

Click the timeline to jump to a chapter. Click or press a key in the mockup to take control. Click ▶ to reset the sample windows and replay from F.
