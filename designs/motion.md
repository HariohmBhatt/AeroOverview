# Swipe Motion Lab — how the overview enters and exits

**One-line pitch:** the overview should be *pulled out of the desktop by your fingers*, not shown after the swipe ends. Progress follows the four fingers 1:1, rubber-bands past fully open, and on lift a real spring carries it to open or back to closed, depending on where it is and how fast it is moving. The spring can be grabbed again at any moment.

**Why it "doesn't connect" today:** `aero-swipe` reports a single discrete `.up` once the fingers travel `minTravel`, and AeroOverview then plays a 0.15 s `alphaValue` fade (see `OverviewController.presentPanels`). By the time anything moves, the fingers have already stopped, so nothing on screen tracks them.

## Shared model (every style uses it)

- **Progress `p`**: 0 = desktop, 1 = overview. While the fingers are down, `p = rubber(p₀ + Δy / travel)`. Anything the finger "holds" (the desktop, the sheet) maps **linearly** to `p`. Easing applies only to secondary elements (other cards, the empty strip, labels), so the hand never feels a curve fighting it.
- **Rubber band** past 1 (and below 0): `extra = d · (1 − 1 / (x·c/d + 1))` with `d = 0.22` (maximum extra travel) and `c = 0.55` (initial resistance). It is invertible, so grabbing an overshooting spring causes no jump.
- **Release decision**: velocity comes from the last 80 ms of samples. If `|v| ≥ 0.9 p/s` it is a flick and its direction wins. Otherwise the target is open when `p + v·0.15 ≥ 0.5` (a 150 ms projection). A slow half swipe cancels; a short fast flick commits.
- **Spring**: mass 1, stiffness `k`, damping `c = 2ζ√k`, started from the release velocity. The lab integrates it per frame (semi-implicit Euler, 1 ms substeps), which makes retargeting trivial: a new touch takes over at the current `p`, and the next release starts a new spring from that `p` and the new finger velocity.
- **Interruptible**: any new touch or wheel input during a spring picks it up at the current value (the lab's *Interrupt demo* button does this, and its readout shows `grabbed mid-spring → retarget`).
- **Reduced motion**: cross-fade only, clamped to 0…1, `k = 420, ζ = 1`. Opacity still follows the fingers.

## Recommendation

- **Default: Zoom-through, critically damped, `k = 320, ζ = 1.0` (`c ≈ 35.8`)** for both open and close. It settles within 1% in about 375 ms with no overshoot. A flick arrives sooner because the spring starts with the finger's velocity. If it feels too clinical, try `ζ = 0.9` on **open only** (about 0.2% overshoot, a hint of weight). Keep close at `ζ = 1`, because a bounce at the desktop reads as a glitch.
- Gesture constants: full open at about **55 mm** of four-finger travel (the lab's 420 px), commit at 0.5, flick at 0.9 p/s (about 50 mm/s), rubber band `d = 0.22, c = 0.55`.
- **Runner-up: Peek → expand.** Use it if users often make small, unsure swipes; it gives the strongest feedback in the first 10 mm. It is Zoom-through plus one extra phase, so it can be added later.
- **Cheapest step that already fixes "doesn't connect": Rise sheet.** It needs no window snapshots and about a day of work. It is a good v1.5 if ScreenCaptureKit-at-gesture-start is not ready.
- In SwiftUI terms: `.interpolatingSpring(mass: 1, stiffness: 320, damping: 35.8, initialVelocity: v)`. In Core Animation: `CASpringAnimation` with `mass 1, stiffness 320, damping 35.8`, and `initialVelocity = v / |target − p|`, because CA measures velocity in units of the animated distance.

## The styles

### 1. Zoom-through (Mission Control) — recommended
- **Pitch:** your real windows travel from their on-screen frames into their slot in the visible workspace's card. The overview is the desktop, zoomed out.
- **Feel:** continuous and spatial. The thing you were looking at never disappears. Other cards contract inward toward the current card and fade/scale in (0.86 → 1), staggered by distance. The empty strip rises in last.
- **Shines:** the everyday case. It answers "where am I?" before any reading is needed. It also reverses naturally on close (cards fall away, your desktop grows back).
- **Risks:** a large scale change on the 4K main display. The snapshot must be pixel-exact at p ≈ 0, or the hand-off from real windows to images flickers. Monitor 1 often has a single full-screen window (today: Chrome on 3), so most of the motion is one big shrink, which is fine but less showy.
- **Native:** at gesture begin, capture each visible window (ScreenCaptureKit, per-window image) into a `CALayer` at its exact frame, inside one container layer. Animate only the container's `transform` (translate + uniform scale, since the card's screen area uses the display's aspect). Other cards are layers with `transform` + `opacity`; card chrome (background, header) is a separate sublayer with its own `opacity`. The backdrop is one `NSVisualEffectView` (or a pre-blurred wallpaper snapshot) whose `alphaValue` follows `p`, plus a dim layer's `opacity`. Pre-render: window snapshots, card thumbnails, blurred wallpaper.

### 2. Rise sheet
- **Pitch:** a sheet glued to your fingertips that slides up 1:1 and rubber-bands at the top. The desktop recedes slightly (scale 0.955, shaded).
- **Feel:** direct, predictable, iOS-like. Rows inside the sheet lag slightly for a little depth.
- **Shines:** as a fast first fix. It has the lowest implementation cost and needs no window capture, and even a 2 mm movement visibly moves the sheet.
- **Risks:** the desktop and the overview feel like two places. Your current workspace doesn't "become" its card, so you have to find it again (the accent ring helps). Covering 1080 pt at 1:1 needs a generous `travel` or it feels heavy.
- **Native:** one root layer `transform.translation.y = (1 − p)·screenHeight`. The sheet background is an `NSVisualEffectView` with rounded top corners (`layer.cornerRadius` + `maskedCorners`). The desktop "recede" effect is a captured full-screen image layer (`transform` scale + shade `opacity`), or it can be skipped entirely and only the dim/blur animated, which is cheaper. Pre-render: nothing beyond the existing thumbnails.

### 3. Depth
- **Pitch:** the desktop recedes and blurs while workspace cards surface from behind it, nearest to the visible workspace first.
- **Feel:** calm, "stepping back". Nothing moves sideways, and the blur ramps fast (eased) so the cards are legible early.
- **Shines:** large external displays and users who dislike lateral motion. Close feels like the desktop "coming forward" again.
- **Risks:** z-motion needs perspective, and with many cards the late ones can feel slow. The desktop cross-fades out instead of travelling, so continuity is weaker than Zoom-through.
- **Native:** a container layer with `sublayerTransform.m34 = −1/1500` and card `transform` = `CATransform3DMakeTranslation(0, 0, z)` with z from −900 to 0, plus `opacity`. The desktop snapshot layer animates `transform` scale (1 → 0.86) + `opacity`. Blur comes from the backdrop `NSVisualEffectView.alphaValue`. Do not animate a per-card blur radius (CAFilter is private and expensive). Pre-render: desktop snapshot, thumbnails.

### 4. Exposé spread
- **Pitch:** as the desktop shrinks away, a fanned deck of every other workspace's windows rises from the bottom edge and is dealt into the grid. Card chrome arrives last.
- **Feel:** rich and a little theatrical. It shows the whole window inventory before the structure.
- **Shines:** busy days (the `busy` data with seven occupied workspaces), and users who think in windows rather than workspaces.
- **Risks:** the most motion and the most overdraw. Individual flight paths cross the shrinking desktop. Card labels arrive late, so the first frames are less legible, which matters because the overview is gesture-opened.
- **Native:** each thumbnail is its own layer animating `position`, `transform` (scale + rotation z) and `opacity`, so its frame must be known in screen coordinates (convert from card coordinates once at build). Card chrome is separate layers with `opacity`. Stagger per thumbnail as a progress offset (not a time delay) so it stays scrubbable. Pre-render: all thumbnails at final size.

### 5. Shutter / iris
- **Pitch:** the whole desktop, wallpaper included, becomes a framed screen with growing corner radius and shadow, and shrinks into its card. An iris of darkness opens from that card, and neighbouring cards cascade in from the sides.
- **Feel:** strong "this screen is one of many". Graphic and cinematic.
- **Shines:** explaining the workspace model to new users, and setups with few occupied workspaces, where the side cascade reads clearly.
- **Risks:** many simultaneous effects (radius, shadow, mask, cascade). The iris is mostly hidden under the shrinking desktop on small cards. Lateral cascades over 1100 pt can feel fast at high flick velocities.
- **Native:** the desktop container gets a wallpaper image sublayer, `cornerRadius` (in layer space, divided by the current scale), `masksToBounds`, and a shadow with a fixed `shadowPath` (never an implicit shadow). The iris is a `CAShapeLayer` circle path used as the backdrop's `mask`; update `path` each tick or animate `transform` scale on a circle layer (cheaper). Cards use `transform.translation.x` + `opacity`. Pre-render: wallpaper image, desktop snapshot, thumbnails.

### 6. Elastic switcher (iOS app switcher)
- **Pitch:** your desktop turns into a card under your fingers: it shrinks fast, travels along an arc, and stretches with your speed. The other workspaces slide in from the sides with parallax.
- **Feel:** the most physical and playful option. The velocity stretch (up to about 9%) makes flicks feel thrown.
- **Shines:** trackpad-heavy users who swipe a lot. It also hints at a future horizontal-swipe-to-switch interaction.
- **Risks:** squash-and-stretch on screenshots of real content can look cheap if it is overdone (keep it under 6–9% and fade it out near the end). The arc path is not linear in `p`, so it feels slightly less "held" than Zoom-through, and some users will find it too much for a tool they open 100 times a day.
- **Native:** desktop container `transform` = translation along a quadratic Bézier evaluated at `p` + non-uniform scale (`sx = 1 − 0.45·st`, `sy = 1 + st`, `st ∝ |v|`). Other cards use `transform.translation` with per-card parallax factors + `opacity`. The velocity term needs the per-tick finger velocity, which the display-link model already has. Pre-render: desktop snapshot + wallpaper, thumbnails.

### 7. Peek → expand (two-stage)
- **Pitch:** the first 30% of travel is a cheap "peek": the desktop lifts and shrinks slightly, and the empty-workspace strip appears underneath. Past the peek, the desktop zooms into its card as in Zoom-through.
- **Feel:** very responsive for tiny or unsure swipes, which get a clear "keep going" hint and cancel gracefully.
- **Shines:** when the gesture threshold is tuned short, and for users still learning the gesture. It also allows a future "peek and pick" (release on a chip at the peek stage to jump).
- **Risks:** two phases mean a visible change of direction around p ≈ 0.25. The strip moves twice (up from below, then to its final row), so keep its second move short.
- **Native:** the same layers as Zoom-through. The desktop container's rect is `lerp(liftedRect(p₁), cardRect, p₂)` with `p₁ = seg(p, 0, 0.3)` and `p₂ = seg(p, 0.22, 1)`. Chips are layers with `transform.translation.y` + `opacity`. Pre-render: as Zoom-through.

### 8. Cross-fade (reduced-motion fallback)
- **Pitch:** no movement at all. Opacity follows the swipe 1:1, so it still feels connected.
- **Feel:** quiet. It is automatically used when *Reduce motion* is on.
- **Native:** panel `alphaValue` or root-layer `opacity` = `p` (clamped), plus backdrop alpha. Read `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` and observe `accessibilityDisplayOptionsDidChangeNotification`. Keep the same spring (critically damped, clamped) so release behaviour matches.

## Native implementation plan (AppKit / Core Animation)

1. **Stream the gesture, not a verdict.** Change `SwipeRecognizer` to emit `began` (4 fingers, ≥ 3–4 mm vertical-dominant travel), `changed(Δy mm, t)` every frame, and `ended(velocity)` / `cancelled` (horizontal dominance, or a finger-count change). `DistributedNotificationCenter` is not built for 120 Hz streams and can coalesce. Either move `MultitouchMonitor` + the recognizer into the AeroOverview process (simplest and lowest latency), or use a `CFMessagePort` / Unix datagram socket between the two processes.
2. **Be warm before the fingers move.** Keep the panels created and ordered out (or ordered in at alpha 0 with `ignoresMouseEvents`), and keep the workspace snapshot + thumbnails cached and refreshed by AeroSpace's `exec-on-workspace-change` callback. Never run `aerospace list-*` on the critical path of `began`. The first frame must render within one display refresh.
3. **Snapshot the live windows on `began`.** Other apps' windows cannot be moved, so capture the visible workspace's windows (ScreenCaptureKit per-window images, about 10–30 ms; show the cached thumbnail scaled up until it lands) into image layers at their exact CG frames. At p = 0 the overlay is pixel-identical to the desktop, so the swap is invisible.
4. **Drive layers from a display link.** Use `NSView.displayLink(target:selector:)` (macOS 14+) or `CVDisplayLink`. On each tick: advance the finger or the spring, compute the style's frame description (the same pure `apply(p)` as the lab), and set `transform` / `opacity` inside `CATransaction.setDisableActions(true)`. Avoid re-running SwiftUI body per frame. If the overview stays in SwiftUI, feed `p` through an `@Observable` and use `.visualEffect` / `GeometryEffect` so that only render-time modifiers change.
5. **Only cheap properties per frame:** `transform`, `opacity`, `cornerRadius`, and `mask` path (Shutter only). Shadows always use `shadowPath`. Use one full-screen `NSVisualEffectView` for blur, with only its alpha animated, and no per-card blur.
6. **Close is the same path in reverse.** When it settles at 0, order the panels out (keep them alive) and restore focus. For "switch to another workspace", run `aerospace workspace X` at commit, wait for the change callback, then play the reverse zoom from the chosen card to full screen and drop the overlay. That exit is not in the lab yet; it is the natural next exploration.
7. **Two monitors:** one progress value drives every panel. Each panel zooms into its own visible workspace (main: `3`, built-in: `F`), and the built-in card's screen rect uses 1512×982 so the notch-area content maps 1:1.

## Lab notes and limitations

- The browser cannot see finger contact. "Lift" is inferred from 120 ms without wheel events, or from a decaying momentum tail (5 shrinking deltas), and the inertial tail is then ignored until a new acceleration. Holding the fingers perfectly still mid-swipe therefore counts as a lift in the lab. The native multitouch path does not have this problem.
- Trackpad wheel deltas vary per machine. Tune **Full-open travel**, and use **Invert scroll** if swiping up closes.
- Slow-mo (0.25×) slows the springs and the scripted swipes, not your own finger tracking.
- The live readout (progress, raw finger value, velocity, phase, input, decision + reason) and the 3-second plot make it easy to compare springs. Try the *Bouncy* preset to see why ζ < 1 on close looks broken.
