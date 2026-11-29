import AppKit
import SwiftUI

/// L2: the selected card expands into a glass panel around its windows, with a send rail above and the
/// action bar below.
struct GlassDetailView: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext

    @State private var picking = false
    @State private var fired: String?

    var body: some View {
        GeometryReader { bounds in
            let metrics = GlassDetailMetrics(size: bounds.size, topInset: context.topInset,
                                             bottomInset: context.bottomInset)
            if let workspace = model.detailWorkspace {
                let windows = model.detailWindows
                let selected = windows.first { $0.id == model.detail?.windowID }
                ZStack(alignment: .topLeading) {
                    rail(metrics, current: workspace.id)
                        .frame(width: bounds.size.width, height: metrics.railHeight)
                        .offset(y: metrics.railTop)
                    panel(workspace, windows: windows, selected: selected, metrics: metrics)
                        .frame(width: metrics.panel.width, height: metrics.panel.height)
                        .offset(x: metrics.panel.minX, y: metrics.panel.minY)
                    actionBar(selected, workspace: workspace, metrics: metrics)
                        .frame(width: metrics.actionBar.width, height: metrics.actionBar.height)
                        .offset(x: metrics.actionBar.minX, y: metrics.actionBar.minY)
                    GlassHintBar(items: hintItems(workspace), ui: metrics.ui)
                        .frame(width: bounds.size.width, height: metrics.hintsHeight)
                        .offset(y: metrics.hintsCenterY - metrics.hintsHeight / 2)
                }
                .frame(width: bounds.size.width, height: bounds.size.height, alignment: .topLeading)
            }
        }
        .environment(\.colorScheme, .dark)
        .onChange(of: model.detail?.workspace) { _, _ in picking = false }
    }

    private var appMode: Bool { model.detail?.appBundleID != nil }

    private func hintItems(_ workspace: OverviewWorkspace) -> [GlassHintBar.Item] {
        [.text(appMode ? "App windows" : "Workspace \(workspace.id)"), .text("← → select window"),
         .key("↓", "swipe back"), .key("↩", "or tap to focus"), .text("drag to a workspace to send")]
    }

    // MARK: Panel

    private func panel(_ workspace: OverviewWorkspace, windows: [WorkspaceWindow], selected: WorkspaceWindow?,
                       metrics: GlassDetailMetrics) -> some View {
        let ui = metrics.ui
        let screen = metrics.screen
        let screenShape = RoundedRectangle(cornerRadius: 24 * ui, style: .continuous)
        let frames = windowFrames(windows, workspace: workspace, selected: selected?.id, metrics: metrics)
        return ZStack(alignment: .topLeading) {
            panelHeader(workspace, windows: windows, selected: selected, ui: ui)
                .padding(.leading, 20 * ui).padding(.trailing, 18 * ui)
                .frame(width: metrics.panel.width, height: metrics.headHeight)
            if !appMode {
                screenShape.fill(GlassPalette.screen)
                    .overlay { screenShape.strokeBorder(Color.black.opacity(0.2), lineWidth: 1) }
                    .frame(width: screen.width, height: screen.height)
                    .offset(x: screen.minX, y: screen.minY)
                    .allowsHitTesting(false)
            }
            if windows.isEmpty {
                VStack(spacing: 6) {
                    Text("Workspace \(workspace.id) has no windows.")
                    Text("Return switches to it  ·  drag a window here from another screen")
                        .font(.system(size: 13 * ui)).foregroundStyle(GlassPalette.ink3)
                }
                .font(.system(size: 15 * ui))
                .foregroundStyle(GlassPalette.ink2)
                .frame(width: screen.width, height: screen.height)
                .offset(x: screen.minX, y: screen.minY)
            }
            ForEach(windows) { entry in
                if let tile = frames[entry.id] {
                    let isSelected = entry.id == selected?.id
                    GlassDetailWindow(model: model, context: context, entry: entry, size: tile.rect.size, ui: ui,
                                      selected: isSelected,
                                      sibling: !appMode && !isSelected && selected?.window.bundleID != nil
                                          && entry.window.bundleID == selected?.window.bundleID,
                                      showWorkspace: appMode)
                        .frame(width: tile.rect.width, height: tile.rect.height)
                        .background {
                            if !GlassDesign.snapshotMode {
                                TransitionAnchor {
                                    context.geometry.detailWindows.setObject($0, forKey: NSNumber(value: entry.id))
                                }
                            }
                        }
                        .position(x: tile.rect.midX, y: tile.rect.midY)
                        .zIndex(tile.z + (isSelected && entry.window.isFloating ? 5 : 0))
                }
            }
        }
        .frame(width: metrics.panel.width, height: metrics.panel.height, alignment: .topLeading)
        .glassSlab(40 * ui, .live)
        .glassDropTarget(model, isTargeted: nil, enabled: !appMode) { context.move($0, workspace.id) }
    }

    private func windowFrames(_ windows: [WorkspaceWindow], workspace: OverviewWorkspace, selected: UInt32?,
                              metrics: GlassDetailMetrics) -> [UInt32: GlassTiles.Tile] {
        let minimum = 56 * metrics.ui
        if appMode {
            let rects = GlassDetailMetrics.appGrid(count: windows.count, in: metrics.inner, ui: metrics.ui)
            return Dictionary(uniqueKeysWithValues: zip(windows, rects).map {
                ($0.id, GlassTiles.Tile(rect: $1.glassAtLeast(minimum, in: metrics.inner), z: 1))
            })
        }
        let screen = metrics.screen
        let useDesktop = workspace.isVisible
        let tiles = GlassTiles.frames(windows.map(\.window), in: screen.size, gap: 10 * metrics.ui, top: selected,
                                      desktop: useDesktop ? model.desktopFrames : [:],
                                      usable: GlassScreens.info(context.screenIndex)?.usable)
        let bounds = CGRect(origin: .zero, size: screen.size)
        return tiles.mapValues { tile in
            let rect = tile.rect.insetBy(dx: 0, dy: 0).glassAtLeast(minimum, in: bounds)
                .offsetBy(dx: screen.minX, dy: screen.minY)
            return GlassTiles.Tile(rect: rect, z: tile.z)
        }
    }

    private func panelHeader(_ workspace: OverviewWorkspace, windows: [WorkspaceWindow], selected: WorkspaceWindow?,
                             ui: CGFloat) -> some View {
        var groups: [(key: String, window: OverviewWindow, count: Int)] = []
        for entry in windows {
            let key = entry.window.bundleID ?? entry.window.appName
            if let index = groups.firstIndex(where: { $0.key == key }) { groups[index].count += 1 } else {
                groups.append((key, entry.window, 1))
            }
        }
        let selectedKey = selected.map { $0.window.bundleID ?? $0.window.appName }
        let spaces = Set(windows.map(\.workspace)).count
        let appName = windows.first.map { glassShortName($0.window.appName) } ?? "app"
        let title = appMode ? "All \(appName) windows" : "Workspace \(workspace.id)"
        let screenName = context.screenName
        let layoutWord = windows.contains { $0.window.layout?.hasSuffix("accordion") == true } ? "accordion" : "tiles"
        let meta = appMode
            ? "same app across \(spaces) workspace\(spaces == 1 ? "" : "s") · A returns to \(workspace.id)"
            : windows.isEmpty ? "empty · \(screenName)"
            : "\(windows.count) window\(windows.count == 1 ? "" : "s") · \(screenName) · \(layoutWord)"
        let visibleGroups = groups.prefix(6)

        return HStack(spacing: 12 * ui) {
            if appMode, let first = windows.first {
                GlassAppIcon(image: model.icon(for: first.window), size: 36 * ui)
            } else {
                GlassKeyBadge(label: workspace.id, focused: workspace.isFocused, size: 36 * ui)
            }
            Text(title).font(.system(size: 19 * ui, weight: .semibold)).lineLimit(1).fixedSize()
            if let message = model.message {
                Text(message).font(.system(size: 13 * ui)).foregroundStyle(.orange).lineLimit(1)
            } else {
                Text(meta).font(.system(size: 13 * ui)).foregroundStyle(GlassPalette.ink2).lineLimit(1)
            }
            Spacer(minLength: 8)
            HStack(spacing: 8 * ui) {
                ForEach(Array(visibleGroups), id: \.key) { group in
                    appGroup(group.window, count: group.count, on: group.key == selectedKey, ui: ui)
                }
                if groups.count > visibleGroups.count {
                    Text("+\(groups.count - visibleGroups.count)")
                        .font(.system(size: 12.5 * ui, weight: .semibold))
                        .padding(.horizontal, 10 * ui).frame(height: 32 * ui)
                        .glassChip(16 * ui)
                }
            }
            .fixedSize()
            Button(action: context.close) {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 11 * ui, weight: .bold))
                    Text("Close")
                }
                .font(.system(size: 12.5 * ui, weight: .semibold))
                .padding(.horizontal, 13 * ui).frame(height: 32 * ui)
                .glassChip(16 * ui)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassHelp("Close the overview (Esc). Swipe down with four fingers for all workspaces.")
            .accessibilityLabel("Close overview")
        }
        .foregroundStyle(GlassPalette.ink)
    }

    private func appGroup(_ window: OverviewWindow, count: Int, on: Bool, ui: CGFloat) -> some View {
        HStack(spacing: 7 * ui) {
            GlassAppIcon(image: model.icon(for: window), size: 22 * ui)
            Text(glassShortName(window.appName)).lineLimit(1)
            Text("\(count)")
                .font(.system(size: 11 * ui, weight: .heavy))
                .foregroundStyle(GlassPalette.ink)
                .frame(minWidth: 19 * ui, minHeight: 19 * ui)
                .background(Color(red: 0.5, green: 0.55, blue: 0.7).opacity(0.34), in: Capsule())
        }
        .font(.system(size: 12.5 * ui, weight: .semibold))
        .foregroundStyle(on ? GlassPalette.ink : GlassPalette.ink2)
        .padding(.leading, 5 * ui).padding(.trailing, 10 * ui)
        .frame(height: 32 * ui)
        .glassChip(16 * ui)
        .overlay {
            if on {
                Capsule().strokeBorder(GlassPalette.ring, lineWidth: 1.5).shadow(color: GlassPalette.glow, radius: 7)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(window.appName), \(count) window\(count == 1 ? "" : "s")")
    }

    // MARK: Send rail

    private func rail(_ metrics: GlassDetailMetrics, current: String) -> some View {
        let ui = metrics.ui
        let monitors = model.snapshot?.monitors ?? []
        let occupied = monitors.reduce(0) { $0 + $1.workspaces.filter { !$0.windows.isEmpty }.count }
        let empty = monitors.reduce(0) { $0 + $1.workspaces.filter(\.windows.isEmpty).count }
        // Size every part up front so the rail fits the display; it only scrolls past ~45 workspaces.
        let spacing = 6 * ui, label = 92 * ui, pads = 28 * ui, divider = 1 + 8 * ui + spacing
        let emptyWidth = 28 * ui
        let maxWidth = context.screenSize.width - 2 * metrics.margin
        let fixed = pads + label + spacing + CGFloat(max(0, monitors.count - 1)) * divider
            + CGFloat(empty) * (emptyWidth + spacing)
        let chipWidth = min(104 * ui, max(50 * ui, (maxWidth - fixed) / CGFloat(max(1, occupied)) - spacing))
        let total = fixed + CGFloat(occupied) * (chipWidth + spacing)
        let content = HStack(spacing: spacing) {
            VStack(alignment: .leading, spacing: 1) {
                Text(picking ? "Pick a" : "Send to")
                Text(picking ? "workspace" : "drag · ⇧key")
            }
            .font(.system(size: 12 * ui, weight: .semibold))
            .foregroundStyle(picking ? GlassPalette.ring : GlassPalette.ink2)
            .lineLimit(1)
            .frame(width: label, alignment: .leading)
            ForEach(Array(monitors.enumerated()), id: \.element.id) { index, monitor in
                if index > 0 {
                    Rectangle().fill(GlassPalette.rimMid).frame(width: 1, height: 40 * ui).padding(.horizontal, 4 * ui)
                }
                ForEach(monitor.workspaces.filter { !$0.windows.isEmpty }) { workspace in
                    railChip(workspace, screenIndex: monitor.screenIndex, width: chipWidth, ui: ui,
                             current: !appMode && workspace.id == current)
                }
                ForEach(monitor.workspaces.filter(\.windows.isEmpty)) { workspace in
                    railChip(workspace, screenIndex: monitor.screenIndex, width: emptyWidth, ui: ui,
                             current: !appMode && workspace.id == current)
                }
            }
        }
        .padding(.leading, 16 * ui).padding(.trailing, 12 * ui)
        .frame(height: metrics.railHeight)
        .fixedSize()

        return Group {
            if total <= maxWidth + 1 || GlassDesign.snapshotMode {
                content
            } else {
                ScrollView(.horizontal) { content }
                    .scrollIndicators(.hidden)
                    .frame(width: maxWidth, height: metrics.railHeight)
            }
        }
        .glassSlab(24 * ui, .live)
        .frame(maxWidth: .infinity)
    }

    private func railChip(_ workspace: OverviewWorkspace, screenIndex: Int, width: CGFloat, ui: CGFloat,
                          current: Bool) -> some View {
        GlassRailChip(model: model, context: context, workspace: workspace, screenIndex: screenIndex,
                      width: width, height: 56 * ui, ui: ui, current: current, picking: picking) {
            fire("pick")
            picking = false
            context.act(.send(workspace.id))
        }
    }

    // MARK: Action bar

    private func actionBar(_ selected: WorkspaceWindow?, workspace: OverviewWorkspace,
                           metrics: GlassDetailMetrics) -> some View {
        let ui = metrics.ui
        let window = selected?.window
        let armed = window.map { model.closeConfirmation == $0.id } ?? false
        let hasWindow = window != nil
        let row1: [GlassAction] = [
            .init(name: "focus", label: "Focus · go", keys: [.init("↩") { if let selected { context.go(selected) } }],
                  style: .go, enabled: hasWindow),
            .init(name: "move", label: "Move", keys: directions("⇧") { .move($0) }, enabled: hasWindow),
            .init(name: "join", label: "Join", keys: directions("⌃") { .join($0) }, enabled: hasWindow),
            .init(name: "pick", label: picking ? "Pick on rail" : "Send to…",
                  keys: [.init("⇧ key") { picking.toggle() }], style: picking ? .active : .plain, enabled: hasWindow),
            .init(name: "monitor", label: "Other display", keys: [.init("⇧⇥") { context.act(.sendToOtherMonitor) }],
                  enabled: hasWindow),
            .init(name: "baf", label: "Back-and-forth", keys: [.init("⇥") { context.backAndForth() }]),
        ]
        let row2: [GlassAction] = [
            .init(name: "tiles", label: "Tiles ↔ accordion",
                  keys: [.init("/") { context.act(.tiles) }, .init(",") { context.act(.accordion) }], enabled: hasWindow),
            .init(name: "float", label: "Float ↔ tile", keys: [.init("F") { context.act(.float) }], enabled: hasWindow),
            .init(name: "fs", label: "Fullscreen", keys: [.init("⇧F") { context.act(.fullscreen) }], enabled: hasWindow),
            .init(name: "resize", label: "Resize",
                  keys: [.init("−") { context.act(.shrink) }, .init("=") { context.act(.grow) }], enabled: hasWindow),
            .init(name: "close", label: armed ? "Confirm close" : "Close ×2", keys: [.init("⌫") { context.act(.close) }],
                  style: armed ? .danger : .plain, enabled: hasWindow),
            .init(name: "cycle", label: appMode ? "Back to \(workspace.id)" : "App’s windows",
                  keys: [.init("A") { context.cycleApp() }], style: appMode ? .active : .plain,
                  enabled: window?.bundleID != nil),
        ]
        return HStack(spacing: 14 * ui) {
            actionInfo(selected, workspace: workspace, ui: ui)
                .frame(width: min(340 * ui, metrics.actionBar.width * 0.26), alignment: .leading)
            VStack(spacing: 6 * ui) {
                actionRow(row1, ui: ui)
                actionRow(row2, ui: ui)
            }
        }
        .padding(.leading, 18 * ui).padding(.trailing, 14 * ui)
        .frame(width: metrics.actionBar.width, height: metrics.actionBar.height)
        .glassSlab(30 * ui, .live)
    }

    private func directions(_ modifier: String,
                            _ action: @escaping (CardDirection) -> AeroSpaceClient.WindowAction) -> [GlassAction.Key] {
        [("H", CardDirection.left), ("J", .down), ("K", .up), ("L", .right)].map { letter, direction in
            GlassAction.Key(modifier + letter, help: "\(direction.rawValue.capitalized)") { context.act(action(direction)) }
        }
    }

    private func actionRow(_ actions: [GlassAction], ui: CGFloat) -> some View {
        HStack(spacing: 6 * ui) {
            ForEach(actions, id: \.name) { action in
                GlassActionButton(action: action, ui: ui, fired: fired == action.name) { fire(action.name) }
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 38 * ui)
    }

    private func fire(_ name: String) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { fired = name }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            if fired == name { withAnimation(.easeOut(duration: 0.2)) { fired = nil } }
        }
    }

    private func actionInfo(_ selected: WorkspaceWindow?, workspace: OverviewWorkspace, ui: CGFloat) -> some View {
        HStack(spacing: 12 * ui) {
            if let selected {
                let window = selected.window
                GlassAppIcon(image: model.icon(for: window), size: 48 * ui)
                VStack(alignment: .leading, spacing: 2 * ui) {
                    HStack(spacing: 8) {
                        Text(glassShortName(window.appName)).font(.system(size: 16 * ui, weight: .semibold))
                        GlassWindowTags(window: window, height: 17 * ui)
                    }
                    Text(window.bundleID ?? "no bundle id")
                        .font(.system(size: 11 * ui, design: .monospaced))
                        .foregroundStyle(GlassPalette.ink2)
                    (Text("ws \(selected.workspace) · ")
                        + Text(layoutLabel(window)).fontWeight(.semibold).foregroundColor(GlassPalette.ink)
                        + Text(" · \(window.displayTitle)"))
                        .font(.system(size: 12 * ui))
                        .foregroundStyle(GlassPalette.ink2)
                }
                .lineLimit(1)
                .truncationMode(.tail)
            } else {
                VStack(alignment: .leading, spacing: 3 * ui) {
                    Text("Workspace \(workspace.id) is empty").font(.system(size: 16 * ui, weight: .semibold))
                    Text("Return switches to this workspace").font(.system(size: 12 * ui)).foregroundStyle(GlassPalette.ink2)
                }
            }
        }
        .foregroundStyle(GlassPalette.ink)
    }

    private func layoutLabel(_ window: OverviewWindow) -> String {
        if window.isFullscreen == true { return "fullscreen" }
        switch window.layout {
        case "floating": return "floating"
        case "h_tiles": return "tiled · horizontal"
        case "v_tiles": return "tiled · vertical"
        case "h_accordion": return "accordion · horizontal"
        case "v_accordion": return "accordion · vertical"
        case nil: return "layout unknown"
        default: return window.layoutName
        }
    }
}

// MARK: - L2 window

struct GlassDetailWindow: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let entry: WorkspaceWindow
    let size: CGSize
    let ui: CGFloat
    let selected: Bool
    let sibling: Bool
    let showWorkspace: Bool

    @State private var hovered = false

    var body: some View {
        let window = entry.window
        let shape = RoundedRectangle(cornerRadius: 18 * ui, style: .continuous)
        let thumbnail = model.thumbnail(for: window.id)
        let ring = selected && !model.scrubbing
        Button { context.go(entry) } label: {
            ZStack {
                if let thumbnail {
                    GlassPalette.windowBase
                    Image(decorative: thumbnail, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: size.width, height: size.height, alignment: .top)
                        .clipped()
                } else {
                    fallback(window)
                }
                if thumbnail != nil && size.height >= 70 && size.width >= 48 {
                    chip(window, compact: size.width < 170 * ui)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 10 * ui)
                }
                if window.isFloating || window.isFullscreen == true {
                    GlassWindowTags(window: window, compact: size.width < 150 * ui, height: 23 * ui)
                        .padding(10 * ui)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                if showWorkspace {
                    Text("ws \(entry.workspace)")
                        .font(GlassPalette.rounded(15 * ui, .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12 * ui)
                        .frame(height: 34 * ui)
                        .background(GlassPalette.focusedGradient,
                                    in: RoundedRectangle(cornerRadius: 12 * ui, style: .continuous))
                        .padding(10 * ui)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                if model.closeConfirmation == window.id {
                    ZStack {
                        GlassPalette.danger
                        VStack(spacing: 4) {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 26 * ui))
                            Text("Press ⌫ again to close").font(.system(size: 16 * ui, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .background {
                shape.fill(GlassPalette.windowBase)
                    .shadow(color: Color(red: 0, green: 0, blue: 0.04).opacity(window.isFloating ? 0.7 : 0.55),
                            radius: window.isFloating ? 22 : 14, y: window.isFloating ? 16 : 10)
            }
            .overlay {
                ZStack {
                    shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                    shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.28), .clear], startPoint: .top,
                                                      endPoint: UnitPoint(x: 0.5, y: 0.05)), lineWidth: 1)
                    if window.isFloating { shape.strokeBorder(GlassPalette.floatRim, lineWidth: 1.5) }
                    if sibling { shape.strokeBorder(Color(red: 0.667, green: 0.831, blue: 1).opacity(0.7), lineWidth: 2.5) }
                    if ring {
                        shape.strokeBorder(GlassPalette.ring, lineWidth: 2.5).shadow(color: GlassPalette.glow, radius: 12)
                    }
                }
                .allowsHitTesting(false)
            }
            .brightness(hovered ? 0.05 : 0)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel("\(window.appName), \(window.displayTitle)\(window.isFloating ? ", floating" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .glassHelp("\(window.appName) — \(window.displayTitle)")
        .glassDragSource(window, model: model)
    }

    private func chip(_ window: OverviewWindow, compact: Bool) -> some View {
        HStack(spacing: 8 * ui) {
            GlassAppIcon(image: model.icon(for: window), size: 24 * ui)
            if !compact {
                Text(window.displayTitle)
                    .font(.system(size: 13.5 * ui, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.leading, 5 * ui)
        .padding(.trailing, compact ? 5 * ui : 14 * ui)
        .frame(height: 34 * ui)
        .background(GlassPalette.chipFill, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6) }
        .frame(maxWidth: size.width - 20 * ui)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func fallback(_ window: OverviewWindow) -> some View {
        let icon = max(16, min(64 * ui, size.height * 0.36, size.width * 0.5))
        return ZStack {
            LinearGradient(colors: [Color(red: 0.2, green: 0.22, blue: 0.36), Color(red: 0.13, green: 0.14, blue: 0.25)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 10 * ui) {
                GlassAppIcon(image: model.icon(for: window), size: icon)
                if size.height > 110 {
                    Text(window.displayTitle)
                        .font(.system(size: 14 * ui, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14 * ui)
                    Text(window.appName)
                        .font(.system(size: 12 * ui))
                        .foregroundStyle(GlassPalette.ink2)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Rail chip

struct GlassRailChip: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let screenIndex: Int
    let width: CGFloat
    let height: CGFloat
    let ui: CGFloat
    let current: Bool
    let picking: Bool
    let send: () -> Void

    @State private var dropTarget = false
    @State private var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14 * ui, style: .continuous)
        let empty = workspace.windows.isEmpty
        Button { if picking && !current { send() } } label: {
            ZStack(alignment: .leading) {
                shape.fill(workspace.isFocused && empty ? AnyShapeStyle(GlassPalette.focusedGradient)
                                                        : AnyShapeStyle(GlassPalette.glassSolid))
                Text(workspace.id)
                    .font(GlassPalette.rounded(14 * ui, .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: empty ? width : 22 * ui)
                    .padding(.leading, empty ? 0 : 3 * ui)
                if !empty { mini.padding(.leading, 24 * ui).padding(.trailing, 5 * ui).padding(.vertical, 6 * ui) }
            }
            .frame(width: width, height: height)
            .overlay {
                ZStack {
                    shape.strokeBorder(GlassPalette.rimLo, lineWidth: 1)
                    shape.strokeBorder(LinearGradient(colors: [GlassPalette.rimMid, .clear], startPoint: .top,
                                                      endPoint: UnitPoint(x: 0.5, y: 0.25)), lineWidth: 1)
                    if current {
                        shape.strokeBorder(GlassPalette.accent, lineWidth: 2).shadow(color: GlassPalette.glow, radius: 7)
                    } else if picking || dropTarget {
                        shape.strokeBorder(GlassPalette.ring, lineWidth: dropTarget ? 2.5 : 1.5)
                            .shadow(color: GlassPalette.glow, radius: dropTarget ? 14 : 6)
                    }
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .scaleEffect(dropTarget ? 1.18 : hovered ? 1.06 : 1)
        .animation(.spring(response: 0.28, dampingFraction: 0.62), value: dropTarget)
        .animation(.spring(response: 0.28, dampingFraction: 0.7), value: hovered)
        .zIndex(dropTarget ? 3 : 0)
        .onHover { hovered = $0 }
        .glassDropTarget(model, isTargeted: $dropTarget) { context.move($0, workspace.id) }
        .accessibilityLabel("Send to workspace \(workspace.id)")
        .glassHelp(picking ? "Send the selected window to \(workspace.id)"
                      : "Drag a window here, or press ⇧\(workspace.id), to send it to \(workspace.id)")
    }

    private var mini: some View {
        GeometryReader { area in
            let frames = GlassTiles.frames(workspace.windows, in: area.size, gap: 1.5,
                                           desktop: workspace.isVisible ? model.desktopFrames : [:],
                                           usable: GlassScreens.info(screenIndex)?.usable)
            ZStack(alignment: .topLeading) {
                ForEach(workspace.windows) { window in
                    if let tile = frames[window.id] {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(glassAppGradient(window.bundleID ?? window.appName))
                            .overlay {
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .strokeBorder(Color.black.opacity(0.35), lineWidth: 0.5)
                            }
                            .frame(width: tile.rect.width, height: tile.rect.height)
                            .position(x: tile.rect.midX, y: tile.rect.midY)
                            .zIndex(tile.z)
                    }
                }
            }
        }
        .background(GlassPalette.screen, in: RoundedRectangle(cornerRadius: 7 * ui, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 7 * ui, style: .continuous))
    }
}

// MARK: - Action buttons

struct GlassAction {
    struct Key {
        let label: String
        var help: String?
        let perform: () -> Void

        init(_ label: String, help: String? = nil, perform: @escaping () -> Void) {
            self.label = label
            self.help = help
            self.perform = perform
        }
    }

    enum Style { case plain, go, active, danger }

    let name: String
    let label: String
    let keys: [Key]
    var style: Style = .plain
    var enabled = true
}

struct GlassActionButton: View {
    let action: GlassAction
    let ui: CGFloat
    let fired: Bool
    let didFire: () -> Void

    @State private var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13 * ui, style: .continuous)
        let single = action.keys.count == 1
        let content = HStack(spacing: 7 * ui) {
            HStack(spacing: 2) {
                ForEach(action.keys.indices, id: \.self) { index in
                    let key = action.keys[index]
                    if single {
                        GlassKeycap(label: key.label, size: 20 * ui)
                    } else {
                        Button {
                            key.perform()
                            didFire()
                        } label: { GlassKeycap(label: key.label, size: 20 * ui) }
                        .buttonStyle(.plain)
                        .glassHelp(key.help.map { "\(action.label) \($0.lowercased())" } ?? action.label)
                    }
                }
            }
            .fixedSize()
            Text(action.label)
                .font(.system(size: 14 * ui, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .foregroundStyle(GlassPalette.ink)
        .padding(.horizontal, 8 * ui)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(fill, in: shape)
        .overlay {
            ZStack {
                shape.strokeBorder(GlassPalette.rimLo, lineWidth: 1)
                shape.strokeBorder(LinearGradient(colors: [GlassPalette.rimMid, .clear], startPoint: .top,
                                                  endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 1)
                if fired || action.style == .active {
                    shape.strokeBorder(GlassPalette.ring, lineWidth: 1.5).shadow(color: GlassPalette.glow, radius: 10)
                }
            }
            .allowsHitTesting(false)
        }
        .scaleEffect(fired ? 1.06 : 1)
        .contentShape(shape)

        Group {
            if single {
                Button {
                    action.keys[0].perform()
                    didFire()
                } label: { content }
                .buttonStyle(.plain)
            } else {
                content
            }
        }
        .disabled(!action.enabled)
        .opacity(action.enabled ? 1 : 0.4)
        .onHover { hovered = $0 }
        .accessibilityLabel(action.label)
        .glassHelp(action.label)
    }

    private var fill: AnyShapeStyle {
        if fired { return AnyShapeStyle(GlassPalette.accent.opacity(0.42)) }
        switch action.style {
        case .go:
            return AnyShapeStyle(LinearGradient(colors: [Color(red: 0.365, green: 0.706, blue: 1).opacity(0.55),
                                                         Color(red: 0.039, green: 0.424, blue: 1).opacity(0.5)],
                                                startPoint: .top, endPoint: .bottom))
        case .danger:
            return AnyShapeStyle(Color(red: 0.85, green: 0.18, blue: 0.25).opacity(0.55))
        case .active:
            return AnyShapeStyle(GlassPalette.accent.opacity(0.28))
        case .plain:
            return AnyShapeStyle(Color.white.opacity(hovered ? 0.2 : 0.1))
        }
    }
}
