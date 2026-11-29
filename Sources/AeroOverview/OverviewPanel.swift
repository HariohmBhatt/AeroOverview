import AppKit
import SwiftUI

@MainActor
final class TransitionGeometry {
    let cards = NSMapTable<NSString, NSView>.strongToWeakObjects()
    let previews = NSMapTable<NSNumber, NSView>.strongToWeakObjects()
    let detailWindows = NSMapTable<NSNumber, NSView>.strongToWeakObjects()
    weak var header: NSView?
}

struct TransitionAnchor: NSViewRepresentable {
    let register: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        register(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { register(view) }
}

struct DesktopWindow: Equatable, Sendable {
    let bounds: CGRect
    let order: Int

    static func visibleFrames() -> [CGWindowID: Self] {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else { return [:] }
        var frames: [CGWindowID: Self] = [:]
        for (index, window) in windows.enumerated() {
            guard let id = window[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"],
                  let width = bounds["Width"], let height = bounds["Height"],
                  width > 0, height > 0 else { continue }
            frames[id] = Self(bounds: CGRect(x: x, y: y, width: width, height: height), order: index)
        }
        return frames
    }
}

@MainActor
private final class ZoomCanvas: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct DesignHUD: View {
    let label: String
    let topInset: CGFloat

    var body: some View {
        (Text(label).font(.system(size: 12, weight: .semibold))
            + Text("   [ ]  switch design").font(.system(size: 11, weight: .medium)).foregroundColor(.white.opacity(0.6)))
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(.black.opacity(0.78), in: Capsule())
            .padding(.top, topInset + 12)
            .padding(.trailing, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

/// Always-visible, clickable design switcher (‹ name n/7 ›), so designs can be compared without the keyboard.
private struct DesignSwitcher: View {
    let design: OverviewDesign
    let top: CGFloat
    let step: (Bool) -> Void

    var body: some View {
        HStack(spacing: 2) {
            arrow("chevron.left", backward: true)
            Text("\(design.rawValue.capitalized)  \(design.position)/\(OverviewDesign.allCases.count)")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 6)
            arrow("chevron.right", backward: false)
        }
        .padding(3)
        .background(.black.opacity(0.6), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
        .help("Switch overview design (also ] and [)")
        .fixedSize()
    }

    private func arrow(_ symbol: String, backward: Bool) -> some View {
        Button { step(backward) } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 20)
                .background(.white.opacity(0.12), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Hosts the switcher; sized to the switcher itself so it only claims its own clicks.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    // The switcher must work on the first click even when its panel isn't the key one.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class OverviewPanel: NSPanel {
    private struct ZoomWindow {
        let layer: CALayer
        var source: CGRect
        let slot: CGRect
    }

    private struct CardLayer {
        let layer: CALayer
        let distance: CGFloat
    }

    private var context: OverviewDesignContext
    private var geometry: TransitionGeometry { context.geometry }
    private(set) var design: OverviewDesign
    private var chrome: OverviewChrome
    private let overviewHosting: NSHostingView<AnyView>
    private let detailHosting: NSHostingView<AnyView>
    private var designHUD: NSHostingView<DesignHUD>?
    private var designSwitcher: FirstClickHostingView<DesignSwitcher>?
    private let switcherTop: CGFloat
    var onSwitchDesign: ((Bool) -> Void)?
    private let blur = NSVisualEffectView()
    private let dim = NSView()
    private let sheetView = NSView()
    private let zoomCanvas = ZoomCanvas()
    private let detailSheet = NSView()
    private var detailFrame: CGRect
    private let scrubCanvas = ZoomCanvas()
    private let scrubRing = CAShapeLayer()
    private let displayBounds: CGRect
    private var cardLayers: [CardLayer] = []
    private var zoomSlots: [CGWindowID: CGRect] = [:]
    private var zoomWindows: [CGWindowID: ZoomWindow] = [:]
    private var riseDistance: CGFloat = 0

    init(screen: NSScreen, context: OverviewDesignContext, design: OverviewDesign) {
        self.context = context
        self.design = design
        let skin = design.skin
        chrome = skin.chrome
        detailFrame = skin.detailFrame(context)
        let (overview, detail) = skin.hostedViews(context, design: design)
        overviewHosting = NSHostingView(rootView: overview)
        detailHosting = NSHostingView(rootView: detail)
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        displayBounds = displayID.map(CGDisplayBounds) ?? .zero
        // nonactivatingPanel: the panel can take keyboard focus even when macOS declines to activate the app
        // (which it does for a trackpad-gesture open, since there was no click in this app).
        // Below the notch strip, which notch apps (e.g. boringNotch) also occupy on external displays.
        switcherTop = max(screen.safeAreaInsets.top, 34) + 6
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        isOpaque = false
        hasShadow = false
        backgroundColor = .clear
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false

        blur.blendingMode = .behindWindow
        blur.state = .active
        let container = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        container.wantsLayer = true
        for view in [blur, dim, sheetView, zoomCanvas, detailSheet, scrubCanvas] {
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            view.wantsLayer = true
            container.addSubview(view)
        }
        zoomCanvas.layer?.masksToBounds = true
        host(overviewHosting, in: sheetView)
        host(detailHosting, in: detailSheet)
        detailSheet.isHidden = true
        scrubRing.frame = scrubCanvas.bounds
        scrubRing.fillColor = nil
        scrubRing.isHidden = true
        scrubCanvas.layer?.addSublayer(scrubRing)
        contentView = container
        installDesignSwitcher(in: container)
        applyChrome()
        apply(0, style: .fade)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    var workspaceOrder: [String]? { design.skin.workspaceOrder(context) }

    func setDesign(_ design: OverviewDesign) {
        guard self.design != design else { return }
        clearMotion()
        self.design = design
        context.geometry = TransitionGeometry()
        let skin = design.skin
        chrome = skin.chrome
        detailFrame = skin.detailFrame(context)
        let (overview, detail) = skin.hostedViews(context, design: design)
        overviewHosting.rootView = overview
        detailHosting.rootView = detail
        designSwitcher?.rootView = switcherView()
        layoutDesignSwitcher()
        applyChrome()
    }

    private func installDesignSwitcher(in container: NSView) {
        let hosting = FirstClickHostingView(rootView: switcherView())
        container.addSubview(hosting)
        designSwitcher = hosting
        layoutDesignSwitcher()
    }

    private func layoutDesignSwitcher() {
        guard let hosting = designSwitcher, let container = hosting.superview else { return }
        let size = hosting.fittingSize
        hosting.frame = CGRect(x: (container.bounds.width - size.width) / 2,
                               y: container.bounds.height - switcherTop - size.height,
                               width: size.width, height: size.height)
        hosting.autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin]
    }

    func setSwitcherVisible(_ visible: Bool) { designSwitcher?.isHidden = !visible }

    private func switcherView() -> DesignSwitcher {
        DesignSwitcher(design: design, top: switcherTop) { [weak self] backward in self?.onSwitchDesign?(backward) }
    }

    func showDesignHUD(_ visible: Bool) {
        if visible {
            let root = DesignHUD(label: design.hudLabel, topInset: context.topInset)
            if let designHUD {
                designHUD.rootView = root
            } else {
                let hosting = NSHostingView(rootView: root)
                host(hosting, in: scrubCanvas)
                designHUD = hosting
            }
        }
        designHUD?.isHidden = !visible
    }

    private func host<Content: View>(_ hosting: NSHostingView<Content>, in container: NSView) {
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        hosting.sizingOptions = []
        container.addSubview(hosting)
    }

    private func applyChrome() {
        blur.isHidden = chrome.backdropMaterial == nil
        if let material = chrome.backdropMaterial { blur.material = material }
        dim.layer?.backgroundColor = chrome.backdropTint
        scrubRing.strokeColor = chrome.scrubRingColor
        scrubRing.lineWidth = chrome.scrubRingWidth
        scrubRing.shadowColor = chrome.scrubRingColor
        scrubRing.shadowRadius = chrome.scrubRingGlowRadius
        scrubRing.shadowOffset = .zero
        scrubRing.shadowOpacity = chrome.scrubRingGlowRadius > 0 ? 1 : 0
    }

    func warmBackingStore() {
        ignoresMouseEvents = true
        alphaValue = 0
        orderFrontRegardless()
        displayIfNeeded()
        orderOut(nil)
        alphaValue = 1
    }

    func prepare(style: AnimationStyle, workspace: OverviewWorkspace?,
                 frames: [CGWindowID: DesktopWindow], image: (CGWindowID) -> CGImage?) {
        if let header = geometry.header {
            let bounds = header.convert(header.bounds, to: zoomCanvas)
            riseDistance = min(zoomCanvas.bounds.height, max(40, bounds.maxY + 12))
        } else {
            riseDistance = zoomCanvas.bounds.height
        }

        cardLayers = []
        zoomSlots = [:]
        if style == .depth {
            let focus = workspace.flatMap { geometry.cards.object(forKey: $0.id as NSString) }
            let focusFrame = focus.map { $0.convert($0.bounds, to: zoomCanvas) }
            let origin = focusFrame.map { CGPoint(x: $0.midX, y: $0.midY) }
                ?? CGPoint(x: zoomCanvas.bounds.midX, y: zoomCanvas.bounds.midY)
            let entries = geometry.cards.objectEnumerator()
            while let card = entries?.nextObject() as? NSView {
                guard let layer = card.layer else { continue }
                let rect = card.convert(card.bounds, to: zoomCanvas)
                let distance = hypot(rect.midX - origin.x, rect.midY - origin.y)
                cardLayers.append(CardLayer(layer: layer, distance: min(distance / 1100, 1)))
            }
        }

        for window in zoomWindows.values { window.layer.removeFromSuperlayer() }
        zoomWindows.removeAll(keepingCapacity: true)
        if style == .zoom, let workspace {
            for window in workspace.windows {
                guard let anchor = geometry.previews.object(forKey: NSNumber(value: window.id)) else { continue }
                let slot = anchor.convert(anchor.bounds, to: zoomCanvas)
                guard !slot.isEmpty, zoomCanvas.bounds.intersects(slot) else { continue }
                zoomSlots[window.id] = slot
            }
            updateZoomFrames(frames, image: image)
        }
    }

    func updateZoomFrames(_ frames: [CGWindowID: DesktopWindow], image: (CGWindowID) -> CGImage?) {
        for (id, slot) in zoomSlots {
            guard let window = frames[id], let source = localFrame(window.bounds) else { continue }
            if var existing = zoomWindows[id] {
                existing.source = source
                existing.layer.zPosition = -CGFloat(window.order)
                zoomWindows[id] = existing
            } else if let thumbnail = image(id) {
                let layer = CALayer()
                layer.contents = thumbnail
                layer.contentsGravity = .resizeAspect
                layer.zPosition = -CGFloat(window.order)
                layer.masksToBounds = chrome.transitionCardCornerRadius > 0
                zoomCanvas.layer?.addSublayer(layer)
                zoomWindows[id] = ZoomWindow(layer: layer, source: source, slot: slot)
            }
        }
    }

    func updateZoomImage(_ image: CGImage, for id: CGWindowID, frames: [CGWindowID: DesktopWindow]) {
        if let window = zoomWindows[id] {
            window.layer.contents = image
        } else if let frame = frames[id] {
            updateZoomFrames([id: frame], image: { _ in image })
        }
    }

    var zoomCandidateCount: Int { zoomSlots.count }
    var zoomWindowCount: Int { zoomWindows.count }

    func apply(_ progress: Double, style: AnimationStyle) {
        let movement = rubberBandedProgress(progress)
        let opacity = min(1, max(0, progress))
        let sheetLayer = sheetView.layer
        let backdrop: Double
        switch style {
        case .rise:
            backdrop = 0
        case .zoom:
            let clear = 1 - opacity
            backdrop = 1 - clear * clear * clear * clear
        case .depth, .fade:
            backdrop = opacity
        }
        blur.alphaValue = backdrop * chrome.backdropBlurOpacity
        dim.layer?.opacity = Float(style == .zoom ? backdrop : opacity)
        sheetLayer?.opacity = Float(opacity)

        switch style {
        case .rise:
            sheetLayer?.opacity = 1
            sheetLayer?.setAffineTransform(CGAffineTransform(translationX: 0, y: (movement - 1) * riseDistance))
        case .fade:
            let scale = 0.97 + 0.03 * movement
            sheetLayer?.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        case .depth:
            sheetLayer?.transform = CATransform3DIdentity
            for card in cardLayers {
                let delay = 0.18 * card.distance
                let stage = max(0, (movement - delay) / (1 - delay))
                let scale = 0.85 + 0.15 * stage
                card.layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
                card.layer.opacity = Float(min(1, stage * 1.35))
            }
        case .zoom:
            let scale = 0.92 + 0.08 * movement
            sheetLayer?.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            // Match the visible card slot, including the sheet's scale until it reaches rest.
            let center = CGPoint(x: zoomCanvas.bounds.midX, y: zoomCanvas.bounds.midY)
            for window in zoomWindows.values {
                let target = scaled(window.slot, around: center, by: scale)
                window.layer.frame = interpolate(window.source, target, at: opacity)
                if chrome.transitionCardCornerRadius > 0 {
                    window.layer.cornerRadius = chrome.transitionCardCornerRadius * opacity
                }
                window.layer.opacity = Float(min(opacity * 30, max(0, (1 - opacity) / 0.12)))
            }
        }
        zoomCanvas.layer?.opacity = style == .zoom && progress > 0 && progress < 1 ? 1 : 0
    }

    func applyDetail(_ progress: Double, workspace: String?, matchingScreen: Bool) {
        let amount = min(1, max(0, progress))
        sheetView.isHidden = matchingScreen && amount >= 1
        guard matchingScreen, let workspace, progress > 0 else {
            detailSheet.isHidden = true
            return
        }
        sheetView.layer?.opacity = Float(1 - amount)
        detailSheet.isHidden = false
        detailSheet.layer?.opacity = Float(min(1, amount * 5))
        guard progress != 1, let source = geometry.cards.object(forKey: workspace as NSString) else {
            detailSheet.layer?.transform = CATransform3DIdentity
            return
        }
        let start = source.convert(source.bounds, to: contentView)
        let target = detailFrame
        let rect = interpolate(start, target, at: rubberBandedProgress(progress))
        let center = CGPoint(x: detailSheet.bounds.midX, y: detailSheet.bounds.midY)
        let sx = max(0.01, rect.width / target.width)
        let sy = max(0.01, rect.height / target.height)
        let dx = rect.midX - center.x - (target.midX - center.x) * sx
        let dy = rect.midY - center.y - (target.midY - center.y) * sy
        detailSheet.layer?.setAffineTransform(CGAffineTransform(a: sx, b: 0, c: 0, d: sy, tx: dx, ty: dy))
    }

    func selectionFrame(for item: NavigationItem, onScreen: Bool = true) -> CGRect? {
        let view: NSView?
        switch item {
        case .workspace(let id): view = geometry.cards.object(forKey: id as NSString)
        case .window(let id):
            guard !detailSheet.isHidden else { return nil }
            view = geometry.detailWindows.object(forKey: NSNumber(value: id))
        }
        guard let view, view.window === self else { return nil }
        let rect = view.convert(view.bounds, to: nil)
        guard !rect.isEmpty else { return nil }
        if onScreen, let scroll = view.enclosingScrollView,
           !scroll.contentView.convert(scroll.contentView.bounds, to: nil).intersects(rect) { return nil }
        return convertToScreen(rect)
    }

    func showScrubRing(_ rect: CGRect?, pulse: Double) {
        scrubRing.isHidden = rect == nil
        guard let rect else { return }
        let local = convertFromScreen(rect).insetBy(dx: -3 - 4 * pulse, dy: -3 - 4 * pulse)
        let radius = chrome.scrubRingCornerRadius
        scrubRing.path = CGPath(roundedRect: local, cornerWidth: radius, cornerHeight: radius, transform: nil)
        scrubRing.lineWidth = chrome.scrubRingWidth + pulse
    }

    func clearMotion() {
        for card in cardLayers {
            card.layer.transform = CATransform3DIdentity
            card.layer.opacity = 1
        }
        cardLayers.removeAll()
        for window in zoomWindows.values { window.layer.removeFromSuperlayer() }
        zoomWindows.removeAll()
        zoomSlots.removeAll()
        zoomCanvas.layer?.opacity = 0
    }

    private func localFrame(_ bounds: CGRect) -> CGRect? {
        guard !displayBounds.isEmpty, displayBounds.intersects(bounds) else { return nil }
        return CGRect(x: bounds.minX - displayBounds.minX, y: displayBounds.maxY - bounds.maxY,
                      width: bounds.width, height: bounds.height)
    }

    private func interpolate(_ start: CGRect, _ end: CGRect, at fraction: CGFloat) -> CGRect {
        CGRect(x: start.minX + (end.minX - start.minX) * fraction,
               y: start.minY + (end.minY - start.minY) * fraction,
               width: start.width + (end.width - start.width) * fraction,
               height: start.height + (end.height - start.height) * fraction)
    }

    private func scaled(_ rect: CGRect, around center: CGPoint, by scale: CGFloat) -> CGRect {
        CGRect(x: center.x + (rect.minX - center.x) * scale, y: center.y + (rect.minY - center.y) * scale,
               width: rect.width * scale, height: rect.height * scale)
    }
}
