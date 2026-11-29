# Keyboard

Every workspace sits on its QWERTY key. The key you press to go there is the spot you look at.

## Concept

- The number row and three QWERTY rows keep their real stagger. Occupied keys show a miniature window layout, app icons, and an app name or count. Empty keys are recessed and stay available for switching and dropping.
- Cyan marks workspaces on the external display. Amber marks workspaces on the built-in display. A coloured outline marks the workspace on screen, a brighter outline marks focus, and white brackets mark the selection.
- The right pane previews the selected workspace in the overview. In workspace detail, it shows larger windows, app groups with icons and counts, and an action bar. Floating windows sit above the tiled layout and carry a **Floating** badge.
- The footer shows the AeroSpace command for the last action.

## Gestures & navigation (v2)

| Level | Four-finger up | Four-finger down | Four-finger left or right | Four-finger tap |
|---|---|---|---|---|
| Closed | Open the overview | | Off by default | |
| L1 overview | Open the selected workspace's detail | Cancel and return to the desktop | Scrub workspace keys in reading order, starting with the monitor under the pointer | Go to the selected workspace |
| L2 workspace detail | | Return to L1 with the same workspace selected | Scrub windows in layout order, or browse the same app across workspaces | Go to the window and focus it |

The brackets follow the swipe and snap to the nearest item on release. The selection can advance one more item on a flick. The hint at the bottom shows where a tap goes and what a downward swipe does.

In the browser, **Space** opens the overview or workspace detail. The pane has **Open detail** and **Back** buttons. Arrows or **H J K L** move the selection. Typing a workspace key jumps to it. **Return** commits the selection, and **Esc** cancels. You can also click a key to switch workspaces or click a thumbnail to focus its window.

| Workspace detail action | Keys |
|---|---|
| Focus and go | **Return** |
| Move within the layout | **⇧H ⇧J ⇧K ⇧L** |
| Join with a neighbour | **⌃H ⌃J ⌃K ⌃L** |
| Send to a workspace | **⇧** + workspace key, or drag a thumbnail to a key |
| Send to the other monitor | **⇧Tab** |
| Toggle tiles and accordion, or choose accordion | **/** or **,** |
| Float or tile | **F** |
| Fullscreen | **⇧F** |
| Shrink or grow | **−** or **=** |
| Close the window | **Backspace**, then **Backspace** again to confirm |
| Browse this app's windows across workspaces | **A**, then **←** or **→** |
| Go back and forth between workspaces | **Tab** |

The action bar also works with a pointer. It shows the selected window's app, bundle ID, and layout state. **⇧F** opens fullscreen in L2. To send a window to F from L2, either drag it to F or click **Send to workspace** and press **F**.

## Mostly empty workspaces

All 31 workspaces stay in place as windows come and go. The raised keys show which workspaces have windows. Empty keys still accept drops and remain part of the scrub order.

## Two monitors

Both displays use the same map. The main monitor puts the pane beside the keyboard. The built-in 14-inch display folds it under the keyboard. The inset shows the built-in display with its amber keys lit. Click either monitor chip to dim the other monitor's keys.

## Pros

- The key position reinforces the AeroSpace workspace binding.
- Window moves leave the workspace map in place, and the command remains visible during the walkthrough.
- The same brackets follow both workspace and window selection.

## Cons

- Other keyboard layouts and named workspaces such as `web` need a layout table or a fallback grid.
- The keyboard's thumbnails are schematic. Workspace detail gives the window contents and actions more room.

## Native implementation cost

**M.** A static keyboard layout can use a SwiftUI canvas or a stack of key views. Miniatures can reuse the window thumbnail pipeline. The extra work is gesture progress and selection across levels, per-display pane placement, and mapping the action bar to AeroSpace commands.

## Demo

The shared DemoKit plays a nine-chapter loop of about 49 seconds. It starts in T3 Code on workspace F and uses the **busy** snapshot so the same-app action can show iTerm2 windows on two workspaces.

1. **Desktop.** Start in T3 Code on F.
2. **Swipe up.** The keyboard map rises with the four-finger swipe and springs open on release.
3. **Scrub workspaces.** Swipe right twice and left once. The brackets follow the fingers to workspace 2.
4. **Dig in.** Swipe up on 2 to open workspace detail. Two iTerm2 windows float above Cursor.
5. **Scrub windows & act.** Swipe right to select the second iTerm2 window and press **⇧F**. Press **A** and swipe to the iTerm2 window on F.
6. **Send a window.** Press **⇧4**. Workspace 4 gains the selected iTerm2 window beside Figma.
7. **Back out.** Swipe down to return to the map with 2 selected.
8. **Go.** Scrub to 3 and tap with four fingers to switch to Chrome.
9. **Peek & cancel.** Swipe up about 30 percent and release. The map springs closed with Chrome still in front.

Click a chapter mark to jump to it. The play button pauses or resumes the walkthrough. A real click or key press on the mockup hands over control. Play from interactive mode to restart on F and restore the original windows.
