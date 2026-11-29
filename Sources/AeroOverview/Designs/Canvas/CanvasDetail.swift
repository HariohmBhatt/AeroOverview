import SwiftUI

private struct CanvasAppGroup: Identifiable {
    let id: String
    let windows: [WorkspaceWindow]
    var app: OverviewWindow { windows[0].window }
    var floats: Bool { windows.contains { $0.window.isFloating } }

    static func rows(_ entries: [WorkspaceWindow], capacity: Int) -> [[Self]] {
        let key: (WorkspaceWindow) -> String = { $0.window.bundleID ?? $0.window.appName }
        let byApp = Dictionary(grouping: entries, by: key)
        var seen = Set<String>()
        var rows: [[Self]] = []
        var used = 0
        for entry in entries where seen.insert(key(entry)).inserted {
            let group = Self(id: key(entry), windows: byApp[key(entry), default: [entry]])
            let slots = min(capacity, group.windows.count)
            if rows.isEmpty || used + slots > capacity {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(group)
            used += slots
        }
        return rows
    }
}

struct CanvasDetail: View {
    let context: OverviewDesignContext
    @ObservedObject var model: OverlayModel

    var body: some View {
        if let workspace = model.detailWorkspace {
            let entries = model.detailWindows
            let selected = entries.first { $0.id == model.detail?.windowID }
            let sameApp = model.detail?.appBundleID != nil
            let accent = CanvasPaper.accent((sameApp ? selected?.window : workspace.windows.first))
            VStack(alignment: .leading, spacing: 15) {
                HStack(alignment: .lastTextBaseline, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sameApp ? "LEVEL 02  /  SAME APP ACROSS WORKSPACES" :
                                "LEVEL 02  /  \(context.screenName.uppercased())")
                            .font(CanvasPaper.mono(11, .bold)).tracking(1.15).foregroundStyle(accent)
                        Text(sameApp ? entries.first?.window.appName ?? "App windows" : "Workspace \(workspace.id)")
                            .font(CanvasPaper.serif(43)).tracking(-1.6)
                    }
                    Text(sameApp ? CanvasPaper.count(entries.count, "window") :
                            "\(CanvasPaper.apps(workspace.windows))\(entries.isEmpty ? "" : " · ")\(CanvasPaper.count(entries.count, "window"))")
                        .font(.system(size: 15)).foregroundStyle(CanvasPaper.dim).lineLimit(1)
                    Spacer(minLength: 0)
                    if let layout = (selected?.window.isFloating == false ? selected?.window :
                        entries.first { !$0.window.isFloating }?.window) {
                        CanvasTag(text: layout.layoutName, ink: accent)
                    }
                    Button { context.close() } label: { CanvasTag(text: "Close ×", ink: CanvasPaper.ink) }.buttonStyle(.plain)
                }
                .padding(.bottom, 12)
                .overlay(alignment: .bottom) { Rectangle().fill(CanvasPaper.rule).frame(height: 1) }
                if let message = model.message { Text(message).font(.callout).foregroundStyle(CanvasPaper.gold) }
                GeometryReader { area in
                    if entries.isEmpty {
                        VStack(spacing: 5) {
                            Text(workspace.id).font(CanvasPaper.serif(135)).foregroundStyle(accent.opacity(0.5))
                            Text("No windows in this workspace").font(CanvasPaper.serif(27, .medium))
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        stage(entries, area: area.size)
                    }
                }
                if let selected {
                    CanvasActionBar(context: context, entry: selected, sameApp: sameApp,
                                    confirmClose: model.closeConfirmation == selected.id)
                }
                CanvasHUD(detail: true).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, min(54, max(20, context.screenSize.width * 0.023)))
            .padding(.top, context.topInset + 28).padding(.bottom, context.bottomInset + 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .bottomLeading) {
                Text(workspace.id).font(CanvasPaper.serif(min(480, context.screenSize.height * 0.44)))
                    .foregroundStyle(accent.opacity(0.11)).padding(.leading, 24).padding(.bottom, 90)
                    .accessibilityHidden(true)
            }
            .background(CanvasPaper.black.opacity(0.88))
            .foregroundStyle(CanvasPaper.ink).environment(\.colorScheme, .dark)
        }
    }

    private func stage(_ entries: [WorkspaceWindow], area: CGSize) -> some View {
        let capacity = max(1, min(8, Int(area.width / 270)))
        let rows = CanvasAppGroup.rows(entries, capacity: capacity)
        let gap: CGFloat = 14
        let rowHeight = (area.height - gap * CGFloat(rows.count - 1)) / CGFloat(max(1, rows.count))
        return ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: gap) {
                    ForEach(rows.indices, id: \.self) { r in
                        let groups = rows[r]
                        let total = groups.reduce(0) { $0 + min(capacity, $1.windows.count) }
                        let unit = (area.width - gap * CGFloat(groups.count - 1)) / CGFloat(total)
                        HStack(alignment: .top, spacing: gap) {
                            ForEach(groups) { group in
                                groupView(group, width: unit * CGFloat(min(capacity, group.windows.count)), height: rowHeight - 8)
                                    .padding(.top, group.floats ? 0 : 8)
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: model.detail?.windowID, initial: true) { _, id in
                if let id { reader.scrollTo(id) }
            }
        }
    }

    private func groupView(_ group: CanvasAppGroup, width: CGFloat, height: CGFloat) -> some View {
        let padding: CGFloat = 13
        let gap: CGFloat = 10
        let usable = max(1, width - 2 * padding)
        let cols = max(1, min(group.windows.count, Int((usable + gap) / 220)))
        let rowCount = (group.windows.count + cols - 1) / cols
        let cardWidth = (usable - CGFloat(cols - 1) * gap) / CGFloat(cols)
        let available = (height - padding * 2 - 48 - CGFloat(rowCount - 1) * gap) / CGFloat(rowCount)
        let cardHeight = max(118, min(available, max(225, cardWidth * 1.18)))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(nsImage: model.icon(for: group.app)).resizable().frame(width: 31, height: 31)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.app.appName).font(.system(size: 16, weight: .bold))
                    if let bundle = group.app.bundleID {
                        Text(bundle).font(CanvasPaper.mono(10)).foregroundStyle(CanvasPaper.dim)
                            .truncationMode(.middle)
                    }
                }.lineLimit(1)
                Spacer(minLength: 1)
                CanvasTag(text: "×\(group.windows.count)")
                if group.floats && width > 420 {
                    CanvasTag(text: "Floating · above tiled", ink: CanvasPaper.gold, fill: CanvasPaper.gold.opacity(0.09))
                }
            }.frame(height: 38)
            ForEach(0..<rowCount, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(group.windows[(r * cols)..<min((r + 1) * cols, group.windows.count)]) { entry in
                        detailCard(entry, width: cardWidth, height: cardHeight)
                    }
                }
            }
        }
        .padding(padding).frame(width: width, alignment: .leading)
        .background(CanvasPaper.surface.opacity(group.floats ? 0.94 : 0.76), in: RoundedRectangle(cornerRadius: 19))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(group.floats ? CanvasPaper.gold.opacity(0.4) : CanvasPaper.rule) }
    }

    private func detailCard(_ entry: WorkspaceWindow, width: CGFloat, height: CGFloat) -> some View {
        let selected = model.detail?.windowID == entry.id
        return Button { context.go(entry) } label: {
            CanvasWindowFace(model: context.model, geometry: context.geometry, window: entry.window, detail: true,
                             origin: model.detail?.appBundleID == nil ? nil : entry.workspace)
                .frame(width: width, height: height)
                .overlay {
                    if selected && !model.scrubbing {
                        RoundedRectangle(cornerRadius: 14).strokeBorder(CanvasPaper.ink, lineWidth: 2.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.window.appName), \(entry.window.displayTitle), workspace \(entry.workspace)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(entry.window.displayTitle)
        .background { TransitionAnchor { context.geometry.detailWindows.setObject($0, forKey: NSNumber(value: entry.id)) } }
        .onDrag { windowDragProvider(entry.id) }
        .id(entry.id)
    }
}

private struct CanvasActionBar: View {
    let context: OverviewDesignContext
    let entry: WorkspaceWindow
    let sameApp: Bool
    let confirmClose: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 18) {
                HStack(spacing: 8) {
                    Image(nsImage: context.model.icon(for: entry.window)).resizable().frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.window.appName).font(.system(size: 15, weight: .bold))
                        if let bundle = entry.window.bundleID { Text(bundle).font(CanvasPaper.mono(10)).foregroundStyle(CanvasPaper.dim) }
                        Text(entry.window.layoutName.uppercased() + (entry.window.isFullscreen == true ? " · FULLSCREEN" : ""))
                            .font(CanvasPaper.mono(10, .semibold)).foregroundStyle(CanvasPaper.accent(entry.window))
                    }
                }.lineLimit(1).frame(maxWidth: min(195, context.screenSize.width * 0.19), alignment: .leading)
                Divider()
                CanvasActionFlow {
                    action("↩", "Go") { context.go(entry) }
                    direction("⇧", "Move", action: AeroSpaceClient.WindowAction.move)
                    direction("⌃", "Join", action: AeroSpaceClient.WindowAction.join)
                    menu("⇧WS", "Send") {
                        ForEach(context.model.snapshot?.monitors ?? []) { monitor in
                            Section("Display \(monitor.id)") {
                                ForEach(monitor.workspaces) { ws in
                                    Button("Workspace \(ws.id)   ⇧\(ws.id)") { context.act(.send(ws.id)) }
                                }
                            }
                        }
                    }
                    action("⇧Tab", "Monitor") { context.act(.sendToOtherMonitor) }
                    menu("/ ,", "Layout") {
                        Button("Tiles   /") { context.act(.tiles) }
                        Button("Accordion   ,") { context.act(.accordion) }
                    }
                    action("F", "Float / Tile") { context.act(.float) }
                    action("⇧F", "Fullscreen") { context.act(.fullscreen) }
                    menu("− =", "Resize") {
                        Button("Smaller   −50") { context.act(.shrink) }
                        Button("Larger   +50  (=)") { context.act(.grow) }
                    }
                    action("A", sameApp ? "Exit app" : "Same app", run: context.cycleApp)
                        .disabled(entry.window.bundleID == nil)
                    action("Tab", "Back / Forth", run: context.backAndForth)
                    action("⌫", confirmClose ? "Confirm close" : "Close", danger: true) { context.act(.close) }
                }
            }.fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(CanvasPaper.rule).frame(height: 1)
            HStack(spacing: 12) {
                Text("DROP TO SEND").font(CanvasPaper.mono(10, .bold)).tracking(0.8).foregroundStyle(CanvasPaper.dim)
                ScrollView(.horizontal) {
                    HStack(spacing: 5) {
                        ForEach(context.model.snapshot?.monitors ?? []) { monitor in
                            Text("M\(monitor.id)").font(CanvasPaper.mono(10)).foregroundStyle(CanvasPaper.dim)
                                .padding(.horizontal, 4)
                            ForEach(monitor.workspaces) { ws in
                                CanvasEmptyKey(context: context, workspace: ws, selected: false, dropOnly: true)
                            }
                        }
                    }
                }.scrollIndicators(.hidden)
            }
        }
        .padding(13)
        .background(CanvasPaper.black.opacity(0.94), in: RoundedRectangle(cornerRadius: 15))
        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(CanvasPaper.ink.opacity(0.29)) }
    }

    private func label(_ key: String, _ title: String, danger: Bool = false) -> some View {
        HStack(spacing: 5) {
            Text(key).font(CanvasPaper.mono(10, .bold)).padding(.horizontal, 4).padding(.vertical, 2)
                .background(.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 3))
            Text(title).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(danger ? CanvasPaper.color(0xffa89e) : CanvasPaper.ink)
        .padding(.horizontal, 8).frame(height: 28)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(danger ? .red.opacity(0.45) : CanvasPaper.rule) }
        .fixedSize()
    }

    private func action(_ key: String, _ title: String, danger: Bool = false, run: @escaping () -> Void) -> some View {
        Button(action: run) { label(key, title, danger: danger) }.buttonStyle(.plain)
    }

    private func menu<Items: View>(_ key: String, _ title: String, @ViewBuilder items: () -> Items) -> some View {
        Menu(content: items) {
            Text(key + "  " + title)
                .font(CanvasPaper.mono(11, .semibold))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
        .fixedSize().padding(.horizontal, 8).frame(height: 28)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(CanvasPaper.rule).allowsHitTesting(false) }
    }

    private func direction(_ modifier: String, _ title: String,
                           action: @escaping (CardDirection) -> AeroSpaceClient.WindowAction) -> some View {
        menu(modifier + "HJKL", title) {
            Button("Left   \(modifier)H") { context.act(action(.left)) }
            Button("Down   \(modifier)J") { context.act(action(.down)) }
            Button("Up   \(modifier)K") { context.act(action(.up)) }
            Button("Right   \(modifier)L") { context.act(action(.right)) }
        }
    }
}

private struct CanvasActionFlow: Layout {
    private func positions(_ views: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var row: CGFloat = 0
        var points: [CGPoint] = []
        for view in views {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += row + 5
                row = 0
            }
            points.append(CGPoint(x: x, y: y))
            row = max(row, size.height)
            x += size.width + 5
        }
        return (points, y + row)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 650
        return CGSize(width: width, height: positions(subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let points = positions(subviews, width: bounds.width).points
        for (view, point) in zip(subviews, points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), anchor: .topLeading, proposal: .unspecified)
        }
    }
}
