import AppKit
import os
import OverviewIPC

private let logger = Logger(subsystem: OverviewIPC.bundleIdentifier, category: "Overview")

enum Invocation: String {
    case show, hide, toggle

    init?(flag: String) {
        switch flag {
        case OverviewIPC.showFlag: self = .show
        case OverviewIPC.hideFlag: self = .hide
        case OverviewIPC.toggleFlag: self = .toggle
        default: return nil
        }
    }

    var notification: Notification.Name {
        switch self {
        case .show: return OverviewIPC.showNotification
        case .hide: return OverviewIPC.hideNotification
        case .toggle: return OverviewIPC.toggleNotification
        }
    }
}

@MainActor
final class OverviewController: NSObject, NSApplicationDelegate {
    private enum GestureMotion {
        case vertical(step: OverviewStep, fallback: OverviewLevel, origin: Double)
        case scrub(SelectionScrub, origin: Double)
        case closedHorizontal
    }

    private struct Contact {
        let id: UInt64
        let direction: SwipeDirection
        let motion: GestureMotion
        var lastFrame: UInt64
        var travel: Double
        var pendingRender: Bool
    }

    private let initial: Invocation?
    private let initialOptions: [String: String]
    private let client: AeroSpaceClient
    private let dryRunActions: Bool
    private let model = OverlayModel()
    private var panels: [OverviewPanel] = []
    private var observers: [NSObjectProtocol] = []
    private var started = false
    private var pending: [Invocation] = []
    private var session: UUID?
    private var previousApp: NSRunningApplication?
    private var restoreFocusOnHide = true
    private var keyboardMonitor: Any?
    private var refreshTask: Task<Void, Never>?
    private var refreshPending = false
    private var scheduledRefresh: DispatchWorkItem?
    private var subscription: Process?
    private var captureTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    private var detailCapture: Task<Void, Never>?
    private var pendingThumbnails: [CGWindowID: CGImage] = [:]
    private var actionInFlight = false
    private var permissionRequested = false
    private var typedName = ""
    private var typingTask: Task<Void, Never>?
    private var confirmationTask: Task<Void, Never>?
    private var designHUDTask: Task<Void, Never>?
    private var actionError = false

    private var receiver: GestureReceiver?
    private lazy var controls = AppControls(showOverview: { [weak self] in self?.invoke(.show) },
                                            chooseDesign: { [weak self] in self?.chooseDesign($0) })
    private var settings = OverviewSettings()
    private var styleOverride: AnimationStyle?
    private var debugLatency = false
    private var level = OverviewLevel.closed
    private var progress = 0.0
    private var verticalStep: OverviewStep?
    private var scrubSpring: (selection: SelectionScrub, spring: OverviewSpring)?
    private var scrubPosition = 0.0
    private var scrubIndex = 0
    private var pulseTime = -Double.infinity
    private var contact: Contact?
    private var spring: OverviewSpring?
    private var displayLink: CADisplayLink?
    private var latencies: [Double] = []

    init(initial: Invocation?, options: [String: String], dryRunActions: Bool) {
        self.initial = initial
        initialOptions = options
        self.dryRunActions = dryRunActions
        client = AeroSpaceClient(dryRunActions: dryRunActions)
        super.init()
        let center = DistributedNotificationCenter.default()
        for action in [Invocation.show, .hide, .toggle] {
            observers.append(center.addObserver(forName: action.notification, object: nil, queue: .main) {
                [weak self] notification in
                MainActor.assumeIsolated {
                    self?.configure(notification.userInfo as? [String: String] ?? [:])
                    self?.invoke(action)
                }
            })
        }
        observers.append(center.addObserver(forName: OverviewIPC.configureNotification, object: nil, queue: .main) {
            [weak self] notification in
            MainActor.assumeIsolated { self?.configure(notification.userInfo as? [String: String] ?? [:]) }
        })
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = .load(styleOverride: styleOverride, debugLatency: debugLatency)
        configure(initialOptions)
        makePanels()
        if dryRunActions { logger.notice("AeroOverview started with --dry-run-actions") }
        receiver = GestureReceiver { [weak self] frame in self?.receive(frame) }
        if receiver == nil { logger.error("Could not bind the gesture socket. Discrete commands are still available.") }
        subscribe()
        refresh()
        started = true
        controls.start(showMenu: settings.menuBar)
        if let initial { invoke(initial) }
        for action in pending { invoke(action) }
        pending.removeAll()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let subscription, subscription.isRunning { subscription.terminate() }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        completeHide()
        model.snapshot = nil
        makePanels()
        scheduleRefresh()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if session == nil { scheduleRefresh() }
        controls.checkApproval()
    }

    private func configure(_ options: [String: String]) {
        if let style = options[OverviewIPC.styleOption] {
            styleOverride = AnimationStyle(rawValue: style)
        }
        if let latency = options[OverviewIPC.debugLatencyOption] { debugLatency = latency == "true" }
        if let value = options[OverviewDesign.notificationOption], let design = OverviewDesign(name: value) {
            chooseDesign(design)
        }
        if dryRunActions, let key = options[OverviewIPC.replayKeyOption], session != nil,
           let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: key == "~" ? .shift : [],
                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: NSApp.keyWindow?.windowNumber ?? 0,
                                        context: nil, characters: key, charactersIgnoringModifiers: key,
                                        isARepeat: false, keyCode: key == "~" ? 50 : 0) {
            _ = handleKey(event)
        }
    }

    private var opening: Bool {
        if let contact, case .vertical(let step, _, _) = contact.motion {
            return step.destination(contact.direction) != .closed
        }
        return level != .closed
    }

    private func invoke(_ action: Invocation) {
        guard started else {
            pending.append(action)
            return
        }
        switch action {
        case .show: show()
        case .hide: hide()
        case .toggle: if opening { hide() } else { show() }
        }
    }

    private func show() {
        guard !opening else { return }
        if session == nil { beginSession() }
        verticalStep = OverviewStep(from: .closed, direction: .up)
        settle(at: .workspaces, velocity: 0)
    }

    private func hide(restoreFocus: Bool = true) {
        guard session != nil else { return }
        restoreFocusOnHide = restoreFocus
        clearScrub()
        if progress >= 1 { prepareMotion() }
        verticalStep = OverviewStep(from: .workspaces, direction: .down)
        settle(at: .closed, velocity: 0)
    }

    private func makePanels() {
        panels = NSScreen.screens.enumerated().map { index, screen in
            let context = OverviewDesignContext(
                model: model, geometry: TransitionGeometry(),
                screenIndex: index, screenName: screen.localizedName, screenSize: screen.frame.size,
                topInset: screen.frame.maxY - screen.visibleFrame.maxY,
                bottomInset: screen.visibleFrame.minY - screen.frame.minY,
                close: { [weak self] in self?.hide() },
                open: { [weak self] action in self?.perform(action, keepOpen: false) },
                move: { [weak self] id, workspace in self?.move(id, to: workspace) },
                go: { [weak self] entry in self?.go(entry) },
                act: { [weak self] action in self?.act(action) },
                cycleApp: { [weak self] in self?.cycleApp() },
                backAndForth: { [weak self] in self?.perform(.backAndForth, keepOpen: false) }
            )
            let panel = OverviewPanel(screen: screen, context: context, design: settings.design)
            panel.onSwitchDesign = { [weak self] backward in
                guard let self else { return }
                self.chooseDesign(self.settings.design.cycled(backward: backward))
            }
            return panel
        }
        layoutPanels()
        panels.forEach { $0.warmBackingStore() }
    }

    private func layoutPanels() {
        for panel in panels {
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
        }
    }

    private func chooseDesign(_ design: OverviewDesign) {
        let changed = design != settings.design
        settings.design = design
        do {
            try OverviewSettings.persistDesign(design)
        } catch {
            logger.error("Could not save design: \(error.localizedDescription, privacy: .public)")
        }
        if changed { logger.notice("Overview design=\(design.rawValue, privacy: .public)") }
        guard applyDesign(), session != nil, opening else { return }

        designHUDTask?.cancel()
        panels.forEach { $0.showDesignHUD(true) }
        designHUDTask = Task {
            try? await Task.sleep(for: .milliseconds(1250))
            if !Task.isCancelled { panels.forEach { $0.showDesignHUD(false) } }
        }
    }

    @discardableResult
    private func applyDesign() -> Bool {
        guard let panel = panels.first, panel.design != settings.design else { return false }
        withoutImplicitAnimations { panels.forEach { $0.setDesign(settings.design) } }
        layoutPanels()
        if verticalStep?.lower == .closed { prepareMotion() }
        render(progress)
        if let contact, case .scrub(let selection, _) = contact.motion {
            renderScrub(selection, position: scrubPosition, at: CACurrentMediaTime())
        } else if let scrubSpring {
            renderScrub(scrubSpring.selection, position: scrubPosition, at: CACurrentMediaTime())
        }
        return true
    }

    private func beginSession() {
        let newSession = UUID()
        session = newSession
        model.session = newSession
        previousApp = NSWorkspace.shared.frontmostApplication
        model.selection = initialSelection(in: model.snapshot)
        actionError = false
        model.message = nil
        restoreFocusOnHide = true
        settings = .load(styleOverride: styleOverride, debugLatency: debugLatency)
        applyDesign()
        panels.forEach { $0.setSwitcherVisible(settings.designSwitcher) }
        prepareMotion()
        render(0)
        for panel in panels {
            panel.ignoresMouseEvents = true
            panel.orderFrontRegardless()
        }
        captureVisibleWindows()
    }

    private func prepareMotion() {
        withoutImplicitAnimations {
            for (index, panel) in panels.enumerated() {
                let workspaces = model.snapshot?.monitors.first { $0.screenIndex == index }?.workspaces
                let visible = workspaces?.first(where: \.isFocused) ?? workspaces?.first(where: \.isVisible)
                panel.prepare(style: settings.style, workspace: visible, frames: model.desktopFrames) { model.thumbnail(for: $0) }
            }
        }
    }

    private func completeOpen() {
        for panel in panels { panel.ignoresMouseEvents = false }
        if keyboardMonitor == nil {
            keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let handled = MainActor.assumeIsolated { self?.handleKey(event) ?? false }
                logger.notice("Key code=\(event.keyCode) handled=\(handled) window=\(event.window?.windowNumber ?? -1)")
                return handled ? nil : event
            }
        }
        NSApp.activate()
        let mouseScreen = panels.firstIndex { $0.frame.contains(NSEvent.mouseLocation) }
        let focused = model.snapshot?.monitors.first { $0.workspaces.contains(where: \.isFocused) }?.screenIndex
        let keyScreen = focused ?? mouseScreen ?? 0
        if panels.indices.contains(keyScreen) { panels[keyScreen].makeKey() }
        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"
        logger.notice("Open complete active=\(NSApp.isActive) keyWindow=\(NSApp.keyWindow?.windowNumber ?? -1) keyScreen=\(keyScreen) front=\(front, privacy: .public)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"
            logger.notice("Open +0.5s active=\(NSApp.isActive) keyWindow=\(NSApp.keyWindow?.windowNumber ?? -1) panelsKey=\(self.panels.map(\.isKeyWindow).description, privacy: .public) front=\(front, privacy: .public)")
        }
        if refreshPending { scheduleRefresh() }
        if let snapshot = model.snapshot { captureThumbnails(for: snapshot, updateInactive: true) }
    }

    private func completeHide() {
        guard session != nil else { return }
        level = .closed
        verticalStep = nil
        clearScrub()
        clearConfirmation()
        model.detail = nil
        session = nil
        model.session = nil
        contact = nil
        spring = nil
        displayLink?.invalidate()
        displayLink = nil
        liveTask?.cancel()
        detailCapture?.cancel()
        designHUDTask?.cancel()
        designHUDTask = nil
        panels.forEach { $0.showDesignHUD(false) }
        resetTyping()
        if let keyboardMonitor { NSEvent.removeMonitor(keyboardMonitor) }
        keyboardMonitor = nil

        let wasFrontmost = NSWorkspace.shared.frontmostApplication == .current || NSApp.isActive
        for panel in panels { panel.orderOut(nil) }
        render(0)
        withoutImplicitAnimations { panels.forEach { $0.clearMotion() } }
        applyPendingThumbnails()
        model.selection = initialSelection(in: model.snapshot)
        layoutPanels()

        if wasFrontmost {
            if restoreFocusOnHide, let previousApp, previousApp != .current, !previousApp.isTerminated {
                NSApp.yieldActivation(to: previousApp)
                if !previousApp.activate(from: .current, options: []) { NSApp.deactivate() }
            } else {
                NSApp.deactivate()
            }
        }
        previousApp = nil
        scheduleRefresh()
    }

    private func receive(_ frame: GestureFrame) {
        let now = DispatchTime.now().uptimeNanoseconds
        guard frame.timestamp <= now, now - frame.timestamp < 750_000_000 else { return }
        switch frame.event {
        case .begin(let direction, let travel, _):
            guard contact == nil else { return }
            let motion = direction.isHorizontal ? beginHorizontal() : beginVertical(direction)
            guard let motion else { return }
            contact = Contact(id: frame.id, direction: direction, motion: motion, lastFrame: frame.timestamp,
                              travel: travel, pendingRender: true)
            latencies.removeAll(keepingCapacity: true)
            renderContact()
            startDisplayLink()
            if settings.debugLatency {
                let first = latencies.first ?? 0
                let candidates = panels.reduce(0) { $0 + $1.zoomCandidateCount }
                let windows = panels.reduce(0) { $0 + $1.zoomWindowCount }
                logger.notice("Gesture \(frame.id) began \(direction.rawValue, privacy: .public) style=\(self.settings.style.rawValue, privacy: .public) first_ms=\(first, format: .fixed(precision: 2)) zoom_windows=\(windows)/\(candidates)")
            }
        case .progress(let travel, _):
            guard var active = contact, active.id == frame.id, frame.timestamp >= active.lastFrame else { return }
            active.travel = travel
            active.lastFrame = frame.timestamp
            active.pendingRender = true
            contact = active
        case .end(let velocity):
            guard let active = contact, active.id == frame.id, frame.timestamp >= active.lastFrame else { return }
            finishContact(velocity: velocity, cancelled: false, outcome: "release")
        case .cancel:
            guard let active = contact, active.id == frame.id, frame.timestamp >= active.lastFrame else { return }
            finishContact(velocity: 0, cancelled: true, outcome: "cancel")
        case .tap:
            guard contact == nil, level != .closed else { return }
            go()
        }
    }

    private func beginVertical(_ direction: SwipeDirection) -> GestureMotion? {
        if spring != nil, verticalStep?.destination(direction) == level {
            guard OverviewStep(from: level, direction: direction) != nil else { return nil }
            finishVertical()
        }
        guard let step = verticalStep ?? OverviewStep(from: level, direction: direction) else { return nil }
        finishScrub()
        let fallback = level
        if step.upper == .windows, model.detail == nil {
            guard let workspace = model.selection else { return nil }
            enterDetail(workspace)
        }
        if session == nil { beginSession() }
        if step.lower == .closed && spring == nil && direction == .down { prepareMotion() }
        resetTyping()
        clearConfirmation()
        panels.forEach { $0.ignoresMouseEvents = true }
        spring = nil
        verticalStep = step
        return .vertical(step: step, fallback: fallback, origin: progress)
    }

    private func beginHorizontal() -> GestureMotion? {
        if spring != nil { finishVertical() }
        guard level != .closed else {
            settings = .load(styleOverride: styleOverride, debugLatency: debugLatency)
            return settings.closedHorizontal ? .closedHorizontal : nil
        }
        resetTyping()
        clearConfirmation()
        if let current = scrubSpring {
            scrubSpring = nil
            let selection = SelectionScrub(items: current.selection.items,
                                           startIndex: current.selection.index(at: scrubPosition))
            return .scrub(selection, origin: scrubPosition)
        }
        let mouse = panels.firstIndex { $0.frame.contains(NSEvent.mouseLocation) }
        let preferred = mouse ?? model.snapshot?.monitors.first { $0.workspaces.contains(where: \.isFocused) }?.screenIndex
        let order = level == .workspaces
            ? panels.indices.sorted { $0 == preferred && $1 != preferred }.flatMap { index in
                workspaceOrder(on: index).map(NavigationItem.workspace)
            }
            : model.detailWindows.map { NavigationItem.window($0.id) }
        guard !order.isEmpty else { return nil }
        let current = level == .workspaces ? model.selection.map(NavigationItem.workspace)
            : model.detail?.windowID.map(NavigationItem.window)
        let start = current.flatMap { order.firstIndex(of: $0) } ?? 0
        let selection = SelectionScrub(items: order, startIndex: start)
        scrubIndex = start
        scrubPosition = selection.start
        pulseTime = -.infinity
        model.scrubbing = true
        return .scrub(selection, origin: selection.start)
    }

    private func workspaceOrder(on index: Int) -> [String] {
        let panel = panels[index]
        let layout = model.layout(screenIndex: index, screenWidth: panel.frame.width)
        let classicOrder = (layout.activeRows + layout.emptyRows).flatMap(\.workspaces).map(\.id)
        guard let designOrder = panel.workspaceOrder else { return classicOrder }
        var remaining = Set(classicOrder)
        return (designOrder + classicOrder).filter { remaining.remove($0) != nil }
    }

    private func renderContact() {
        guard var active = contact, active.pendingRender else { return }
        switch active.motion {
        case .vertical(let step, _, let origin):
            let raw = origin + active.direction.sign * active.travel / settings.travelMM
            let relative = raw - step.lower.position
            // Keep an L1–L2 reversal inside its own segment, even after moving past the starting point.
            let next = step.lower == .workspaces ? 1 + max(0, relative) : min(1, raw)
            render(next)
        case .scrub(let selection, let origin):
            renderScrub(selection, position: origin + active.direction.sign * active.travel / settings.scrubMM,
                        at: CACurrentMediaTime())
        case .closedHorizontal:
            break
        }
        if settings.debugLatency {
            let elapsed = DispatchTime.now().uptimeNanoseconds - active.lastFrame
            latencies.append(Double(elapsed) / 1e6)
        }
        active.pendingRender = false
        contact = active
    }

    private func finishContact(velocity: Double, cancelled: Bool, outcome: String) {
        renderContact()
        guard let active = contact else { return }
        contact = nil
        let committed: Bool
        switch active.motion {
        case .vertical(let step, let fallback, _):
            committed = !cancelled && settings.commits(travel: active.travel, velocity: velocity)
            let target = committed ? step.destination(active.direction) : fallback
            settle(at: target, velocity: active.direction.sign * velocity / settings.travelMM)
        case .scrub(let selection, let origin):
            let direction = active.direction.sign
            let target = cancelled ? selection.startIndex : selection.destination(
                at: origin + direction * active.travel / settings.scrubMM, velocity: direction * velocity,
                flickThreshold: settings.flingMMPerSecond
            )
            committed = !cancelled
            scrubSpring = (selection, OverviewSpring(target: Double(target), position: scrubPosition,
                                                     velocity: min(8, max(-8, direction * velocity / settings.scrubMM)),
                                                     start: CACurrentMediaTime()))
        case .closedHorizontal:
            committed = !cancelled && (active.travel >= settings.scrubMM / 2 || velocity >= settings.flingMMPerSecond)
            if committed { perform(.relativeWorkspace(next: active.direction == .right), keepOpen: false, whileClosed: true) }
        }
        if settings.debugLatency, !latencies.isEmpty {
            let sorted = latencies.sorted()
            let p50 = sorted[(sorted.count - 1) / 2]
            let p95 = sorted[Int((Double(sorted.count) * 0.95).rounded(.up)) - 1]
            let maximum = sorted[sorted.count - 1]
            logger.notice("Gesture \(active.id) \(committed ? "commit" : outcome, privacy: .public) level=\(self.level.rawValue) rendered=\(sorted.count) p50_ms=\(p50, format: .fixed(precision: 2)) p95_ms=\(p95, format: .fixed(precision: 2)) max_ms=\(maximum, format: .fixed(precision: 2))")
        }
    }

    private func settle(at target: OverviewLevel, velocity: Double) {
        contact = nil
        level = target
        panels.forEach { $0.ignoresMouseEvents = true }
        spring = OverviewSpring(target: target.position, position: progress, velocity: min(8, max(-8, velocity)),
                                start: CACurrentMediaTime())
        startDisplayLink()
    }

    private func startDisplayLink() {
        guard displayLink == nil, let screen = NSScreen.screens.max(by: {
            $0.maximumFramesPerSecond < $1.maximumFramesPerSecond
        }) else { return }
        let link = screen.displayLink(target: self, selector: #selector(displayTick(_:)))
        let maximum = Float(min(120, screen.maximumFramesPerSecond))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, maximum), maximum: maximum, preferred: maximum)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func displayTick(_ link: CADisplayLink) {
        if let active = contact {
            if DispatchTime.now().uptimeNanoseconds - active.lastFrame > 750_000_000 {
                finishContact(velocity: 0, cancelled: true, outcome: "timeout")
            } else {
                renderContact()
            }
        } else if let spring {
            let sample = spring.sample(at: link.targetTimestamp)
            if sample.settled { finishVertical() } else { render(sample.position) }
        } else if let current = scrubSpring {
            let sample = current.spring.sample(at: link.targetTimestamp)
            renderScrub(current.selection, position: sample.position, at: link.targetTimestamp)
            if sample.settled { finishScrub() }
        } else {
            displayLink?.invalidate()
            displayLink = nil
            if refreshPending { scheduleRefresh() }
        }
    }

    private func finishVertical() {
        spring = nil
        verticalStep = nil
        render(level.position)
        switch level {
        case .closed:
            completeHide()
        case .workspaces, .windows:
            if level == .workspaces { model.detail = nil }
            withoutImplicitAnimations { panels.forEach { $0.clearMotion() } }
            applyPendingThumbnails()
            let wasInteractive = keyboardMonitor != nil
            if wasInteractive {
                panels.forEach { $0.ignoresMouseEvents = false }
                if refreshPending { scheduleRefresh() }
            } else {
                completeOpen()
            }
        }
        let workspace = model.selection ?? "-"
        logger.notice("Overview settled L\(self.level.rawValue) workspace=\(workspace, privacy: .public)")
    }

    private func render(_ value: Double) {
        let detailID = model.detail?.workspace
        let detailScreen = model.snapshot?.monitors.first { monitor in
            monitor.workspaces.contains { $0.id == detailID }
        }?.screenIndex
        withoutImplicitAnimations {
            for (index, panel) in panels.enumerated() {
                panel.apply(min(1, value), style: settings.style)
                panel.applyDetail(value - 1, workspace: detailID, matchingScreen: index == detailScreen)
            }
        }
        progress = value
    }

    private func selectionFrame(_ item: NavigationItem, onScreen: Bool = true) -> CGRect? {
        panels.lazy.compactMap { $0.selectionFrame(for: item, onScreen: onScreen) }.first
    }

    private func renderScrub(_ selection: SelectionScrub, position: Double, at time: Double) {
        scrubPosition = position
        let position = selection.position(at: position)
        let index = selection.index(at: position)
        if index != scrubIndex {
            scrubIndex = index
            pulseTime = time
            if case .workspace(let id) = selection.items[index], selectionFrame(.workspace(id)) == nil {
                model.scrubScroll = id
            }
        }
        let last = selection.items.count - 1
        let lower = min(last, max(0, Int(position.rounded(.down))))
        let upper = min(last, lower + 1)
        let from = selectionFrame(selection.items[lower])
        let to = selectionFrame(selection.items[upper])
        let rect: CGRect?
        if let from, let to {
            let fraction = max(0, min(1, position - Double(lower)))
            let edge = position < 0 ? position : max(0, position - Double(last))
            rect = CGRect(x: from.minX + (to.minX - from.minX) * fraction + edge * from.width * 0.8,
                          y: from.minY + (to.minY - from.minY) * fraction,
                          width: from.width + (to.width - from.width) * fraction,
                          height: from.height + (to.height - from.height) * fraction)
        } else {
            rect = from ?? to
        }
        let pulse = max(0, 1 - (time - pulseTime) / 0.14)
        withoutImplicitAnimations { panels.forEach { $0.showScrubRing(rect, pulse: pulse) } }
    }

    private func finishScrub() {
        guard let current = scrubSpring else { return }
        let item = current.selection.items[Int(current.spring.target)]
        switch item {
        case .workspace(let id):
            model.selection = id
            if selectionFrame(item) == nil { model.scrubScroll = id }
            logger.notice("Overview scrub selected workspace=\(id, privacy: .public)")
        case .window(let id):
            model.detail?.windowID = id
            logger.notice("Overview scrub selected window=\(id)")
        }
        clearScrub()
        applyPendingThumbnails()
        if refreshPending { scheduleRefresh() }
    }

    private func clearScrub() {
        scrubSpring = nil
        model.scrubbing = false
        model.scrubScroll = nil
        withoutImplicitAnimations { panels.forEach { $0.showScrubRing(nil, pulse: 0) } }
    }

    private func withoutImplicitAnimations(_ update: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        update()
        CATransaction.commit()
    }

    private func subscribe() {
        do {
            subscription = try client.subscribe(onChange: { [weak self] in
                DispatchQueue.main.async { self?.scheduleRefresh() }
            }, onExit: { [weak self] in
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.subscribe() }
            })
            scheduleRefresh()
        } catch {
            logger.error("Could not subscribe to AeroSpace: \(error.localizedDescription, privacy: .public)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.subscribe() }
        }
    }

    private func scheduleRefresh() {
        refreshPending = true
        guard scheduledRefresh == nil, refreshTask == nil, contact == nil, spring == nil, scrubSpring == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.scheduledRefresh = nil
            self?.refresh()
        }
        scheduledRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    private func refresh() {
        guard refreshTask == nil, contact == nil, spring == nil, scrubSpring == nil else {
            refreshPending = true
            return
        }
        refreshPending = false
        refreshTask = Task {
            defer {
                refreshTask = nil
                if refreshPending { scheduleRefresh() }
            }
            do {
                let snapshot = try await client.snapshot()
                let frames = await Task.detached(priority: .utility) { DesktopWindow.visibleFrames() }.value
                guard contact == nil, spring == nil, scrubSpring == nil else {
                    refreshPending = true
                    return
                }
                model.updateDesktopFrames(frames, for: snapshot)
                if !actionError, model.message != nil { model.message = nil }
                if model.snapshot != snapshot {
                    let previousIndex = model.detailWindows.firstIndex { $0.id == model.detail?.windowID } ?? 0
                    model.snapshot = snapshot
                    reconcileDetail(previousIndex: previousIndex)
                    if session == nil || !snapshot.workspaces.contains(where: { $0.id == model.selection }) {
                        model.selection = initialSelection(in: snapshot)
                    }
                    layoutPanels()
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.contact == nil, self.spring == nil, self.scrubSpring == nil else { return }
                        self.layoutPanels()
                    }
                    captureThumbnails(for: snapshot)
                    let count = snapshot.workspaces.reduce(0) { $0 + $1.windows.count }
                    logger.info("Loaded \(snapshot.monitors.count) monitors, \(snapshot.workspaces.count) workspaces, \(count) windows")
                }
            } catch {
                model.message = error.localizedDescription
                logger.error("Could not load AeroSpace snapshot: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func captureVisibleWindows() {
        guard let snapshot = model.snapshot else { return }
        let activeSession = session
        let windows = snapshot.workspaces.filter(\.isVisible).flatMap(\.windows)
        let requests = windows.map { ThumbnailRequest(id: $0.id, pixels: CGSize(width: 1152, height: 720)) }
        liveTask?.cancel()
        liveTask = Task {
            // Capture frames and thumbnails by window ID. The overlay can already be on screen.
            let frames = await Task.detached(priority: .userInitiated) { DesktopWindow.visibleFrames() }.value
            guard !Task.isCancelled, session == activeSession else { return }
            model.updateDesktopFrames(frames, for: snapshot)
            if settings.style == .zoom {
                withoutImplicitAnimations {
                    panels.forEach { $0.updateZoomFrames(frames, image: { model.thumbnail(for: $0) }) }
                }
                render(progress)
            }
            guard await ensureCapturePermission(), !Task.isCancelled else { return }
            do {
                try await ThumbnailCapture.refresh(requests) { [weak self] id, image in
                    guard let self, self.session == activeSession, let image else { return }
                    if self.settings.style == .zoom {
                        self.withoutImplicitAnimations {
                            for panel in self.panels {
                                panel.updateZoomImage(image, for: id, frames: frames)
                            }
                        }
                        self.render(self.progress)
                    }
                    self.receiveThumbnail(image, for: id)
                }
            } catch {
                logger.error("Could not capture visible windows: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func captureThumbnails(for snapshot: WorkspaceSnapshot, updateInactive: Bool = false) {
        guard CGPreflightScreenCaptureAccess() else { return }
        captureTask?.cancel()
        let inactive = updateInactive
            ? Set(snapshot.workspaces.filter { !$0.isVisible }.flatMap(\.windows).map(\.id))
            : []
        let requests = thumbnailRequests(for: snapshot).filter {
            inactive.contains($0.id) || model.thumbnail(for: $0.id) == nil
        }
        guard !requests.isEmpty else {
            captureTask = nil
            return
        }
        captureTask = Task {
            defer { if !Task.isCancelled { captureTask = nil } }
            do {
                try await ThumbnailCapture.refresh(requests) { [weak self] id, image in
                    if let image { self?.receiveThumbnail(image, for: id) }
                }
            } catch {
                guard !Task.isCancelled else { return }
                logger.error("Could not enumerate capture windows: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func receiveThumbnail(_ image: CGImage, for id: CGWindowID) {
        if contact != nil || spring != nil || scrubSpring != nil {
            pendingThumbnails[id] = image
        } else {
            model.updateThumbnail(image, for: id)
        }
    }

    private func applyPendingThumbnails() {
        for (id, image) in pendingThumbnails { model.updateThumbnail(image, for: id) }
        pendingThumbnails.removeAll(keepingCapacity: true)
    }

    private func ensureCapturePermission() async -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        guard !permissionRequested, Bundle.main.bundleIdentifier == OverviewIPC.bundleIdentifier else { return false }
        permissionRequested = true
        return await Task.detached { CGRequestScreenCaptureAccess() }.value
    }

    private func thumbnailRequests(for snapshot: WorkspaceSnapshot) -> [ThumbnailRequest] {
        let screens = NSScreen.screens
        var visible: [ThumbnailRequest] = []
        var hidden: [ThumbnailRequest] = []

        for monitor in snapshot.monitors where screens.indices.contains(monitor.screenIndex) {
            let screen = screens[monitor.screenIndex]
            let layout = model.layout(screenIndex: monitor.screenIndex, screenWidth: screen.frame.width)
            for row in layout.activeRows {
                for workspace in row.workspaces {
                    let tile = WindowTileLayout(count: workspace.windows.count,
                                                cardWidth: row.width, cardHeight: row.height)
                    let pixels = CGSize(width: min(640, tile.previewSize.width * screen.backingScaleFactor),
                                        height: min(360, tile.previewSize.height * screen.backingScaleFactor))
                    let requests = workspace.windows.map { ThumbnailRequest(id: $0.id, pixels: pixels) }
                    if workspace.isVisible { visible += requests } else { hidden += requests }
                }
            }
        }
        return visible + hidden
    }

    private func perform(_ action: AeroSpaceClient.Action, keepOpen: Bool, whileClosed: Bool = false) {
        guard !actionInFlight, whileClosed ? session == nil : session != nil && level != .closed else { return }
        let shownSession = session
        actionInFlight = true
        actionError = false
        model.message = nil
        resetTyping()
        clearConfirmation()
        Task {
            defer {
                actionInFlight = false
                scheduleRefresh()
            }
            do {
                try await client.perform(action)
                guard session == shownSession, !keepOpen, !whileClosed else { return }
                hide(restoreFocus: false)
            } catch {
                guard session == shownSession else { return }
                actionError = true
                model.message = error.localizedDescription
                logger.error("AeroSpace action failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func enterDetail(_ workspace: String) {
        model.detail = DetailSelection(workspace: workspace)
        reconcileDetail()
        if let source = model.detailWorkspace, CGPreflightScreenCaptureAccess() {
            let requests = source.windows.map { ThumbnailRequest(id: $0.id, pixels: CGSize(width: 1152, height: 720)) }
            let detailSession = session
            detailCapture?.cancel()
            detailCapture = Task {
                try? await ThumbnailCapture.refresh(requests) { [weak self] id, image in
                    guard let self, self.session == detailSession, let image else { return }
                    self.receiveThumbnail(image, for: id)
                }
            }
        }
    }

    private func reconcileDetail(previousIndex: Int = 0) {
        guard var detail = model.detail else { return }
        if model.detailWorkspace == nil, let fallback = initialSelection(in: model.snapshot) {
            detail = DetailSelection(workspace: fallback)
            model.selection = fallback
            model.detail = detail
        }
        if model.detailWindows.isEmpty, detail.appBundleID != nil {
            detail.appBundleID = nil
            model.detail = detail
        }
        let windows = model.detailWindows
        if !windows.contains(where: { $0.id == detail.windowID }) {
            clearConfirmation()
            let index = min(previousIndex, windows.count - 1)
            detail.windowID = index >= 0 ? windows[index].id : nil
            model.detail = detail
        }
    }

    private func cycleApp() {
        finishScrub()
        guard level == .windows, let selected = selectedWindow else { return }
        clearConfirmation()
        if model.detail?.appBundleID != nil {
            model.detail?.appBundleID = nil
            reconcileDetail()
        } else if let bundleID = selected.window.bundleID {
            model.detail?.appBundleID = bundleID
        }
    }

    private var selectedWindow: WorkspaceWindow? {
        model.detailWindows.first { $0.id == model.detail?.windowID }
    }

    private func go(_ entry: WorkspaceWindow? = nil) {
        finishScrub()
        switch level {
        case .closed:
            break
        case .workspaces:
            if let workspace = model.selection { perform(.workspace(workspace), keepOpen: false) }
        case .windows:
            if let selected = entry ?? selectedWindow {
                perform(.focus(workspace: selected.workspace, window: selected.id), keepOpen: false)
            } else if let workspace = model.detail?.workspace {
                perform(.workspace(workspace), keepOpen: false)
            }
        }
    }

    private func act(_ action: AeroSpaceClient.WindowAction) {
        finishScrub()
        guard level == .windows, let selected = selectedWindow, !actionInFlight else { return }
        switch action {
        case .close where model.closeConfirmation != selected.id:
            clearConfirmation()
            model.closeConfirmation = selected.id
            confirmationTask = Task {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { clearConfirmation() }
            }
        case .send(let workspace):
            move(selected.id, to: workspace)
        default:
            perform(.window(selected.id, action), keepOpen: true)
        }
    }

    private func clearConfirmation() {
        confirmationTask?.cancel()
        confirmationTask = nil
        model.closeConfirmation = nil
    }

    private func move(_ id: UInt32, to workspace: String) {
        guard session != nil, let snapshot = model.snapshot,
              snapshot.workspaces.contains(where: { $0.id == workspace }),
              let source = snapshot.workspaces.first(where: { $0.windows.contains { $0.id == id } }),
              source.id != workspace else { return }
        perform(.window(id, .send(workspace)), keepOpen: true)
    }

    private func initialSelection(in snapshot: WorkspaceSnapshot?) -> String? {
        guard let workspaces = snapshot?.workspaces else { return nil }
        return (workspaces.first(where: \.isFocused) ?? workspaces.first(where: \.isVisible) ?? workspaces.first)?.id
    }

    private func select(toward direction: CardDirection) {
        finishScrub()
        clearConfirmation()
        if level == .windows {
            selectWindow(toward: direction)
            return
        }
        guard let snapshot = model.snapshot,
              let selection = model.selection,
              let source = snapshot.monitors.first(where: { $0.workspaces.contains { $0.id == selection } }),
              panels.indices.contains(source.screenIndex) else { return }

        let sourceFrame = panels[source.screenIndex].frame
        let panel = panels[source.screenIndex]
        let neighbor: String?
        if panel.workspaceOrder != nil,
           let reference = panel.selectionFrame(for: .workspace(selection), onScreen: false) {
            neighbor = source.workspaces.compactMap { workspace -> (String, CGFloat)? in
                guard workspace.id != selection,
                      let target = panel.selectionFrame(for: .workspace(workspace.id), onScreen: false),
                      let distance = spatialDistance(from: reference, to: target, toward: direction) else { return nil }
                return (workspace.id, distance)
            }.min { $0.1 < $1.1 }?.0
        } else {
            let layout = model.layout(screenIndex: source.screenIndex, screenWidth: sourceFrame.width)
            neighbor = layout.neighbor(of: selection, toward: direction)
        }
        if let neighbor {
            model.selection = neighbor
            return
        }

        let destination = snapshot.monitors.filter { !$0.workspaces.isEmpty && panels.indices.contains($0.screenIndex) }
            .compactMap { monitor -> (OverviewMonitor, CGFloat)? in
                let frame = panels[monitor.screenIndex].frame
                let dx = frame.midX - sourceFrame.midX
                let dy = frame.midY - sourceFrame.midY
                let distance: CGFloat
                switch direction {
                case .left: distance = -dx
                case .right: distance = dx
                case .up: distance = dy
                case .down: distance = -dy
                }
                let horizontal = direction == .left || direction == .right
                let separation = horizontal ? (frame.minX >= sourceFrame.maxX || frame.maxX <= sourceFrame.minX)
                                            : (frame.minY >= sourceFrame.maxY || frame.maxY <= sourceFrame.minY)
                return distance > 0 && separation ? (monitor, hypot(dx, dy)) : nil
            }
            .min { $0.1 < $1.1 }?.0

        if let destination {
            model.selection = (destination.workspaces.first(where: \.isVisible) ?? destination.workspaces.first)?.id
            panels[destination.screenIndex].makeKey()
        }
    }

    private func selectWindow(toward direction: CardDirection) {
        let windows = model.detailWindows
        guard let current = windows.firstIndex(where: { $0.id == model.detail?.windowID }) else { return }
        if model.detail?.appBundleID != nil, direction == .left || direction == .right {
            let step = direction == .right ? 1 : -1
            model.detail?.windowID = windows[(current + step + windows.count) % windows.count].id
            return
        }
        guard let source = selectionFrame(.window(windows[current].id)) else { return }
        let neighbor = windows.compactMap { entry -> (UInt32, CGFloat)? in
            guard entry.id != windows[current].id, let target = selectionFrame(.window(entry.id)),
                  let distance = spatialDistance(from: source, to: target, toward: direction) else { return nil }
            return (entry.id, distance)
        }.min { $0.1 < $1.1 }
        if let neighbor {
            model.detail?.windowID = neighbor.0
        } else {
            let step = direction == .right || direction == .down ? 1 : -1
            let next = current + step
            if windows.indices.contains(next), let target = selectionFrame(.window(windows[next].id)),
               hypot(target.midX - source.midX, target.midY - source.midY) <= 1 {
                model.detail?.windowID = windows[next].id
            }
        }
    }

    private func spatialDistance(from source: CGRect, to target: CGRect, toward direction: CardDirection) -> CGFloat? {
        let dx = target.midX - source.midX
        let dy = target.midY - source.midY
        let primary: CGFloat
        let cross: CGFloat
        switch direction {
        case .left: (primary, cross) = (-dx, dy)
        case .right: (primary, cross) = (dx, dy)
        case .up: (primary, cross) = (dy, dx)
        case .down: (primary, cross) = (-dy, dx)
        }
        return primary > 1 ? hypot(primary, cross) + abs(cross) : nil
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == 53 && modifiers.isEmpty {
            hide()
            return true
        }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        // Design switcher. ] / [ work on every layout. The key left of 1 also works, matched by position
        // (keyCode 50 = ` on ANSI, 10 = § on ISO) so it doesn't depend on what the layout types there.
        if session != nil, level != .closed, modifiers.isSubset(of: [.shift]) {
            let bracket: Bool? = event.keyCode == 30 ? false : event.keyCode == 33 ? true : nil // ] next, [ previous
            if let backward = bracket, modifiers.isEmpty {
                if !event.isARepeat { chooseDesign(settings.design.cycled(backward: backward)) }
                return true
            }
            if event.keyCode == 50 || event.keyCode == 10 || key == "`"
                || event.characters(byApplyingModifiers: []) == "`" {
                if !event.isARepeat { chooseDesign(settings.design.cycled(backward: modifiers.contains(.shift))) }
                return true
            }
        }
        guard contact == nil, level != .closed else { return false }
        if spring != nil { finishVertical() }

        let vim: [String: CardDirection] = ["h": .left, "j": .down, "k": .up, "l": .right]
        let arrows: [UInt16: CardDirection] = [123: .left, 124: .right, 125: .down, 126: .up]
        if modifiers.isEmpty {
            switch event.keyCode {
            case 36, 76:
                if !event.isARepeat { go() }
                return true
            case 48:
                if !event.isARepeat { perform(.backAndForth, keepOpen: false) }
                return true
            case 51, 117:
                guard level == .windows else { return false }
                if !event.isARepeat { act(.close) }
                return true
            default:
                break
            }
            if let direction = arrows[event.keyCode] ?? vim[key] {
                resetTyping()
                select(toward: direction)
                return true
            }
            if level == .windows {
                if key == "a" {
                    if !event.isARepeat { cycleApp() }
                    return true
                }
                let actions: [String: AeroSpaceClient.WindowAction] = [
                    "/": .tiles, ",": .accordion, "f": .float, "-": .shrink, "−": .shrink, "=": .grow,
                ]
                if let action = actions[key] {
                    if !event.isARepeat || action == .shrink || action == .grow { act(action) }
                    return true
                }
            }
        }

        if level == .windows {
            if modifiers == .control, let direction = vim[key] {
                act(.join(direction))
                return true
            }
            if modifiers == .shift {
                if let direction = vim[key] {
                    act(.move(direction))
                    return true
                }
                if event.keyCode == 48 {
                    if !event.isARepeat { act(.sendToOtherMonitor) }
                    return true
                }
                if key == "f" {
                    if !event.isARepeat { act(.fullscreen) }
                    return true
                }
                if !event.isARepeat, let workspace = workspaceKey(event) {
                    act(.send(workspace))
                    return true
                }
            }
        }
        guard !event.isARepeat, modifiers.isSubset(of: [.shift, .option]),
              let characters = event.characters, !characters.isEmpty,
              characters.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }),
              characters.utf16.allSatisfy({ !(0xF700...0xF8FF).contains($0) }) else { return false }
        finishScrub()
        clearConfirmation()
        type(characters)
        return true
    }

    private func workspaceKey(_ event: NSEvent) -> String? {
        let characters = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? ""
        return model.snapshot?.workspaces.first {
            $0.id.caseInsensitiveCompare(characters) == .orderedSame
        }?.id
    }

    private func type(_ characters: String) {
        guard let workspaces = model.snapshot?.workspaces else { return }
        let exact = workspaces.first { $0.id.caseInsensitiveCompare(characters) == .orderedSame }
        typedName += characters
        let folded = typedName.lowercased()
        var names = workspaces.filter { $0.id.lowercased().hasPrefix(folded) }
        if names.isEmpty {
            typedName = characters
            names = workspaces.filter { $0.id.lowercased().hasPrefix(characters.lowercased()) }
        }
        let match = names.first { $0.id.caseInsensitiveCompare(typedName) == .orderedSame } ?? exact
        if let match {
            model.selection = match.id
            if level == .windows, model.detail?.workspace != match.id {
                enterDetail(match.id)
                render(progress)
            }
        }
        typingTask?.cancel()
        typingTask = Task {
            try? await Task.sleep(for: .milliseconds(420))
            if !Task.isCancelled { typedName = "" }
        }
    }

    private func resetTyping() {
        typedName = ""
        typingTask?.cancel()
        typingTask = nil
    }
}
