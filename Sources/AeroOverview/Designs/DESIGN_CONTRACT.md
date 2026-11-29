# Native design contract

Implement your design in its existing `<Name>Design.swift` file. The matching HTML and notes in
[`designs/`](../../../designs/) describe the visual design. Keep the input and action behavior in
[`GESTURES.md`](../../../GESTURES.md).

## Views and panel chrome

Conform to `OverviewSkin`. The controller gives `overview(_:)` and `detail(_:)` the same
`OverviewDesignContext` for each screen. Return SwiftUI views. The panel hosts both views and chooses which
one to display. It swaps them when the design changes and supplies a fresh `TransitionGeometry`. Local
SwiftUI state starts over. The controller retains the current level, workspace, selected window, and app filter.

- Use `screenIndex` to match an `OverviewMonitor.screenIndex` in `model.snapshot`. It is a zero-based AppKit
  screen index. `screenName`, `screenSize`, `topInset`, and `bottomInset` describe that panel. Account for
  the insets when placing content. L2 is visible on the selected workspace's display. Other displays keep L1.
- Keep the primary L1 card and its registered previews on the screen assigned to that workspace. You can show
  a copy on another screen. Register only the primary card and previews.
- Set `chrome` with `OverviewChrome`. `backdropMaterial` controls AppKit blur and `nil` disables it.
  `backdropBlurOpacity` scales the blur's opacity. `backdropTint` includes the dim layer's alpha.
  The `rise` animation style keeps blur off. `scrubRingColor`, `scrubRingWidth`, `scrubRingCornerRadius`,
  and `scrubRingGlowRadius` style the panel's ring. The ring uses its stroke color for glow, and a radius of
  zero disables it. `transitionCardCornerRadius` is the corner radius of the zoom previews at the end of
  their travel. SwiftUI controls the resting card shapes.
- If your L2 surface differs from Classic's, override `detailFrame(_:)` with its resting bounds. Use points
  relative to the bottom-left of the panel. Match the frame your L2 view draws, and return a positive width
  and height. For a full-panel L2 surface, use `CGRect(origin: .zero, size: context.screenSize)`.

You can change layout, typography, colors, materials, information density, app grouping presentation,
and the look and placement of the action bar. Keep the available actions and the hints for the current level.

## Register transition and selection geometry

Register the actual visual bounds with stable workspace and window IDs. Maps hold weak references, so
keep the views mounted while their items are visible. Register each ID once per map per panel.

| View | Registration | Effect of a missing anchor |
|---|---|---|
| Primary L1 workspace card | Wrap the card in `HostedWorkspaceCard(geometry: context.geometry, workspaceID: workspace.id) { … }` and give the host the card's size. For a geometry-only anchor, use a `TransitionAnchor` and `geometry.cards.setObject(view, forKey: workspace.id as NSString)`. | The scrub ring has no frame for that card. For a custom navigation order, spatial arrows skip the card as a destination. L2 fades into place when its source card has no anchor. The `depth` style needs the layer-backed card host to scale and fade the actual card. |
| L1 window preview | Put a `TransitionAnchor` on the image area and register it in `geometry.previews` with `NSNumber(value: window.id)`. | The `zoom` style skips the desktop-to-preview animation for that window. The overview still animates. |
| L2 window | Put a `TransitionAnchor` on the interactive window bounds and register it in `geometry.detailWindows` with `NSNumber(value: entry.id)`. | The scrub ring has no frame for that window. Spatial L2 arrows need a frame for the current window and its destination. App cycling and gesture selection still use the model's order. |
| L1 header, if present | Attach `TransitionAnchor { context.geometry.header = $0 }`. | The `rise` style travels the full height of the display. |

Use `.background { TransitionAnchor { view in … } }` after sizing a view to measure its bounds. The panel
interpolates between two ring frames when both exist, uses the available frame when only one exists, and hides
the ring when neither exists. Drop-only workspace targets leave `geometry.cards` alone.

## Follow controller selection and navigation

Observe `context.model` with `@ObservedObject`. Read L1 selection from `model.selection`, and L2 workspace,
window, and same-app filter from `model.detail`. Build L2 from `model.detailWorkspace` and `model.detailWindows`.
In same-app mode, each `WorkspaceWindow.workspace` is its actual workspace, which can differ from the workspace
shown in the L2 header. Use `model.closeConfirmation` to label the second close press.
`model.snapshot` can be nil during loading, and workspaces can be empty.

While `model.scrubbing` is true, hide the resting selection outline and let the panel draw the moving ring.
The selected ID updates on release. For scrollable L1 designs, reveal the ID in `model.scrubScroll` during a
scrub and reveal `model.selection` when the view mounts or selection changes outside a scrub. Give the
scroll targets the workspace IDs. If an empty-workspace tray can collapse, open it when asked to reveal one
of its entries. Keep empty workspaces reachable by workspace key and as send targets.

For a custom L1 layout, return that display's workspace IDs in visual reading order from `workspaceOrder(_:)`.
The controller begins with the pointer's display and appends any omitted items on each display in Classic order.
A custom order also enables spatial arrow navigation from the measured card centers. The default `nil` uses the
Classic rows for both. If the selected card has no frame, arrows fall back to the Classic rows.
L2 scrub order comes from `model.detailWindows` and L2 spatial arrows use the window anchors.

The controller handles four-finger gestures, input thresholds, transitions, keys, and the design switcher.
Use the existing callbacks for clicks and drops. Keep key monitors and competing gesture recognizers out of
design files.

## Call the existing actions

| Interaction | Callback |
|---|---|
| Click an L1 workspace card or window preview | `context.open(.workspace(id))` or `context.open(.focus(workspace: id, window: window.id))` |
| Click an L2 window or its Go button | `context.go(entry)` using the original `WorkspaceWindow` |
| Action bar controls | `context.act(action)`. Preserve move, join, send, send to the other monitor, layout, float, fullscreen, resize, and close. Use `.close` for both close presses so the controller can confirm and time them. |
| App browsing and workspace back-and-forth | `context.cycleApp()` and `context.backAndForth()` |
| Cancel from either level | `context.close()` |
| Drag a window and send it to a workspace | Publish with `windowDragProvider(window.id)` and receive `windowDragType` as shown below. |

```swift
.onDrop(of: [windowDragType], isTargeted: $dropTarget) { providers in
    receiveWindowDrop(providers, model: context.model) { id in
        context.move(id, workspace.id)
    }
}
```

Use `context.act(.send(workspace.id))` for a Send menu. It sends the selected window. The drop callback sends
the dragged window by ID. Include workspace destinations on other monitors even though L2 runs on one panel.

## Rendering constraints

Use `model.thumbnail(for:)` for cached window images and `model.icon(for:)` with `window.displayTitle` when
an image is missing. Capture, AeroSpace reads, and command execution stay in the controller and its existing
services. Keep layout and drawing inexpensive as thumbnails and selection change. Avoid per-frame image
processing, file or process I/O, and heavy layout work. Use local SwiftUI and AppKit. The designs require
no network access or new dependencies.
