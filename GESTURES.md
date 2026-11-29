# AeroOverview — gesture & navigation spec (v2)

The single source of truth for the native app **and** every design mockup/video. All gestures are **four-finger**,
finger-following (progress tracks the fingers 1:1, springs on release), and interruptible.

## Mental model: one zoom axis + one scrub axis + tap to go

```
            Closed  (normal desktop)
              │  ▲
     4F up    │  │  4F down  (cancel → back where you were)
              ▼  │
   ┌───────── L1  Overview — all workspaces ─────────┐
   │  4F ← →  scrub the selection across workspaces   │
   │  4F tap  GO: switch to the selected workspace    │
   └───────────────────────────────────────────────────┘
              │  ▲
     4F up    │  │  4F down  (back to all workspaces)
              ▼  │
   ┌───────── L2  Workspace detail — its windows & apps ─────────┐
   │  4F ← →  scrub the selection across that workspace's windows │
   │  4F tap  GO: switch to the workspace and focus that window   │
   │  action bar: app/window actions (below), keys + click         │
   └──────────────────────────────────────────────────────────────┘
```

- **Up = zoom out / dig deeper into the selection**, **down = back one level** (from L1 it closes and returns to the
  original workspace/window — a cancel), **left/right = move the selection**, **four-finger tap = go**.
- Scrub is finger-following: the selection ring glides continuously between items (≈18 mm of travel per item,
  tunable), snaps to the nearest item on release; a flick advances one extra item. Order = visual reading order of the
  current level (L1: cards of the monitor under the pointer, then the other monitor; L2: AeroSpace tree order).
- Selection changes never switch workspaces by themselves; only **tap**, **Return**, or **click** commits.
- Closed state, **4F left/right** = previous/next **non-empty** workspace on the focused monitor (wrapping; resolved from `list-workspaces --empty no`, then `workspace <name>`) —
  **opt-in** (`closed_horizontal = workspace` in config), off by default because macOS uses four-finger horizontal
  swipes for Spaces unless the user turns that off.

## L2 action bar — AeroSpace window/app actions (all support `--window-id`, so no focus change until GO)

| Action | Key in overview | AeroSpace command | Mirrors user's binding |
|---|---|---|---|
| Focus window (GO) | Return / 4F tap / click | `workspace <ws>` + `focus --window-id <id>` | — |
| Move within layout | ⇧H ⇧J ⇧K ⇧L | `move --window-id <id> left\|down\|up\|right` | alt-shift-hjkl |
| Join with neighbour | ⌃H ⌃J ⌃K ⌃L | `join-with --window-id <id> <dir>` | service alt-shift-hjkl |
| Send to workspace | ⇧ + workspace key (e.g. ⇧4, ⇧W) or drag to a card | `move-node-to-workspace --window-id <id> <ws>` | alt-shift-<ws> |
| Send to other monitor | ⇧Tab | `move-node-to-monitor --window-id <id> next --wrap-around` | alt-ctrl-h/l |
| Tiles ↔ accordion | `/`  `,` | `layout --window-id <id> tiles horizontal vertical` / `accordion horizontal vertical` | alt-slash / alt-comma |
| Float ↔ tile | F | `layout --window-id <id> floating tiling` | service f |
| Fullscreen | ⇧F | `fullscreen --window-id <id>` | — |
| Resize | − = | `resize --window-id <id> smart -50\|+50` | alt-minus / alt-equal |
| Close window | ⌫ (confirm on second press) | `close --window-id <id>` | — |
| Cycle this app's windows | A (then ← →) | windows with same `app-bundle-id` across all workspaces, scrubbed in L2 | generalises `cycle-workspace-2.zsh` |
| Back-and-forth | Tab | `workspace-back-and-forth` (GO) | alt-tab |

Inside the overview, **h j k l** (+ arrows) move the selection spatially (workspace names deliberately skip H J K L in
this setup), any other workspace key jumps to it, Esc = cancel/close, Return = go.

**App-aware L2:** windows are grouped by app (icon + count); floating windows (per the user's `on-window-detected`
float rules: Finder, iTerm2, Spotify, Postman, Zed, Excel, Numbers, Word, Chrome DevTools…) are badged "floating" and
drawn above the tiled layout; the action bar shows the selected window's app name, bundle, and layout state.

## Feedback while gesturing
- A small HUD chip near the bottom shows the current level and what release/tap will do
  ("← → workspaces · tap to go · ↓ close").
- Rubber-band at the ends of a scrub; a subtle haptic-like bump (scale pulse) when the selection crosses an item.

## Storyboard for design videos (v2, ~45–55 s, same for all designs)
1. **Desktop** — working in F.
2. **Swipe up** — 4F up, overview follows fingers, settles open (L1).
3. **Scrub workspaces** — 4F right ×2 (selection glides card to card, finger-following), 4F left ×1.
4. **Dig in** — 4F up again on workspace 2 → L2: its windows large, grouped by app, action bar visible.
5. **Scrub windows & act** — 4F right to the next window; show one app action (e.g. press `/` to toggle tiles↔accordion
   or ⇧F fullscreen badge), then **A** to cycle the same app's windows across workspaces.
6. **Send a window** — ⇧4 (or drag) sends the selected window to workspace 4; the card updates.
7. **Back out** — 4F down → back to L1 with the selection preserved.
8. **Go** — scrub to workspace 3, **4F tap** → overview closes into workspace 3 (Chrome).
9. **Peek & cancel** — partial 4F up (~30%) then release → springs back closed.
