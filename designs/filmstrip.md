# Stage filmstrip HUD

Pull up a strip of workspace previews while the desktop stays in view. The centered card shows its workspace key, apps and window count. Neighboring cards tilt toward it. The built-in display has its own strip in the inset.

## Gestures & navigation (v2)

| Four-finger gesture | Desktop | L1 · Workspaces | L2 · Windows |
| --- | --- | --- | --- |
| Up | Open the strip | Expand the centered card into its window strip | Stay in detail |
| Down | Stay on the desktop | Cancel and return to the original desktop | Return to the same workspace card |
| Left or right | Optional workspace switching | Scrub workspace cards | Scrub windows in tree order |
| Tap | Stay on the desktop | Switch to the centered workspace | Switch and focus the selected window |

On release, the strip snaps to the nearest card. A quick flick advances one extra card. The ends resist further travel. Browsing starts on the display under the pointer and continues onto the other display. Occupied workspaces come first. The empty keys also form a compact row of drag targets. Closed-desktop horizontal switching is off by default. Add `?closed_horizontal=workspace` to try it.

The detail header groups windows by app icon and count. The selected window shows its title and workspace. A floating iTerm2 window sits above its preview frame with a Floating badge. The action bar identifies the app, bundle and layout. Its controls accept clicks and the displayed keys. Shift plus a workspace key sends the window there. Dragging a detail preview or clicking the send row's ellipsis opens all destination keys. A cycles through the same app's windows across displays. The first Backspace asks for confirmation and the second closes the window.

In the browser, drag the bottom handle vertically or use the wheel to move between levels. Drag sideways on the wallpaper to scrub. Clicking the handle also opens the strip, enters detail or backs out. The arrow keys and H, J, K, L browse the strip. Type a workspace key in L1 to select it. Return and card clicks commit the selection. Esc cancels from either level. In L1, drag a window onto a workspace card or empty key to send it.

## Tradeoffs

Large previews make similarly titled windows easier to distinguish. A long strip takes time to traverse on a busy day. Typing a workspace key skips that travel. The empty keys make light use of screen space but require more pointer precision.

Native implementation cost is medium. Each display needs an overlay, reusable window captures and a layer transform per visible card. Gesture travel drives the strip position and depth. Cross-display dragging needs a shared window identifier and coordinate conversion.

## Demo

The nine-chapter walkthrough lasts about 52 seconds. It uses the Busy snapshot so workspace 2 has two iTerm2 windows and Cursor. A third terminal on F makes cross-workspace app cycling visible. Today remains available from the snapshot control.

1. **Desktop.** T3 Code is open on F.
2. **Swipe up.** Lift the workspace strip into view.
3. **Scrub workspaces.** Slide right twice, then left to center workspace 2.
4. **Dig in.** Swipe up to inspect its three windows and their actions.
5. **Scrub windows & act.** Select htop, press / for accordion, then A to select the build terminal on F.
6. **Send a window.** Shift+4 sends the build terminal to workspace 4 beside Figma.
7. **Back out.** Swipe down to the centered workspace 2 card.
8. **Go.** Slide to workspace 3 and tap to switch to Chrome.
9. **Peek & cancel.** Lift the strip partway and release to stay in Chrome.

Click a chapter marker to jump there. Click the desktop or press a key to take control. The play button restarts the walkthrough after takeover. Restart and chapter jumps restore the snapshot before replaying earlier actions.
