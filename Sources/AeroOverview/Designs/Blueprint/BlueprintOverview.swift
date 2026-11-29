import AppKit
import SwiftUI

struct BlueprintOverview: View {
    let context: OverviewDesignContext
    @ObservedObject private var model: OverlayModel
    private let displays: [BlueprintDisplay]

    init(context: OverviewDesignContext) {
        self.context = context
        _model = ObservedObject(wrappedValue: context.model)
        displays = NSScreen.screens.map {
            BlueprintDisplay(name: $0.localizedName, size: $0.frame.size, hasNotch: $0.safeAreaInsets.top > 0)
        }
    }

    var body: some View {
        let monitor = model.snapshot?.monitors.first { $0.screenIndex == context.screenIndex }
        let index = BlueprintWorkspaceIndex(monitor?.workspaces ?? [])
        VStack(spacing: 11) {
            BlueprintHeader(context: context, level: "L1 OVERVIEW", path: breadcrumb(monitor)) {
                EmptyView()
            }
            .background { TransitionAnchor { context.geometry.header = $0 } }

            GeometryReader { proxy in
                if let monitor {
                    let other = model.snapshot?.monitors.filter { $0.screenIndex != context.screenIndex } ?? []
                    let secondaryWidth = other.isEmpty || proxy.size.width < 880 ? 0 : floor(proxy.size.width * 0.28)
                    HStack(alignment: .top, spacing: 13) {
                        sheet(monitor, index: index, size: CGSize(
                            width: proxy.size.width - (secondaryWidth > 0 ? secondaryWidth + 13 : 0),
                            height: proxy.size.height
                        ), primary: true)
                        if secondaryWidth > 0 {
                            secondarySheets(other, width: secondaryWidth, height: proxy.size.height)
                        }
                    }
                } else {
                    Text(model.snapshot == nil && model.message == nil ? "Loading workspaces…" : "No workspaces on this display")
                        .font(BlueprintInk.mono(14))
                        .foregroundStyle(BlueprintInk.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(BlueprintInk.panel)
                        .overlay { BlueprintInk.frame() }
                }
            }

            if let message = model.message {
                Text(message).font(BlueprintInk.mono(12)).foregroundStyle(BlueprintInk.amber)
                    .lineLimit(2)
            }
            BlueprintHUD(level: "L1", hint: model.scrubbing
                         ? "← → Workspaces   ·   Release to select"
                         : "← → Workspaces   ·   ↑ Inspect   ·   Tap to go   ·   ↓ Close")
        }
        .padding(.horizontal, 37)
        .padding(.top, context.topInset + 31)
        .padding(.bottom, context.bottomInset + 22)
        .background {
            BlueprintPaper(topInset: context.topInset, bottomInset: context.bottomInset)
        }
        .foregroundStyle(BlueprintInk.text)
        .environment(\.colorScheme, .dark)
    }

    private func breadcrumb(_ monitor: OverviewMonitor?) -> String {
        guard let monitor else { return context.screenName }
        let base = "M\(monitor.id)  ›  \(context.screenName)"
        let selection = model.scrubbing ? model.scrubScroll ?? model.selection : model.selection
        guard let workspace = monitor.workspaces.first(where: { $0.id == selection }) else { return base }
        return base + "  ›  WS[\(workspace.id)]  ›  " + BlueprintDrawing.layoutLabel(workspace.windows)
    }

    @ViewBuilder
    private func secondarySheets(_ monitors: [OverviewMonitor], width: CGFloat, height: CGFloat) -> some View {
        if let monitor = monitors.first, monitors.count == 1 {
            sheet(monitor, index: BlueprintWorkspaceIndex(monitor.workspaces),
                  size: CGSize(width: width, height: height), primary: false)
        } else {
            VStack(spacing: 11) {
                ForEach(monitors) { monitor in
                    sheet(monitor, index: BlueprintWorkspaceIndex(monitor.workspaces),
                          size: CGSize(width: width, height: max(1, (height - CGFloat(monitors.count - 1) * 11) / CGFloat(monitors.count))),
                          primary: false)
                }
            }
        }
    }

    private func sheet(_ monitor: OverviewMonitor, index: BlueprintWorkspaceIndex, size: CGSize,
                       primary: Bool) -> some View {
        let display = display(for: monitor, primary: primary)
        let maxColumns = max(1, min(primary ? 12 : 6, Int((size.width - 14) / 66)))
        let indexRows = (index.empty.count + maxColumns - 1) / maxColumns
        let cellColumns = max(1, (index.empty.count + indexRows - 1) / max(1, indexRows))
        let indexHeight: CGFloat = index.empty.isEmpty ? 0 : 32 + 11 + 8 + CGFloat(indexRows * 42 + max(0, indexRows - 1) * 6)
        let available = CGSize(width: max(1, size.width - 28), height: max(1, size.height - indexHeight - 66))
        let ratio = display.size.map { $0.width / max(1, $0.height) } ?? 1.55
        let cards = BlueprintCardGrid(count: index.populated.count, fitting: available, aspect: ratio, primary: primary)

        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 11) {
                    VStack(spacing: 0) {
                        sheetHeading(monitor, display: display, count: index.populated.count, primary: primary)
                        if index.populated.isEmpty {
                            Text("No populated workspaces")
                                .font(BlueprintInk.mono(13)).foregroundStyle(BlueprintInk.muted)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .frame(minHeight: max(140, available.height + 22))
                        } else {
                            LazyVGrid(columns: cards.columns, alignment: .center, spacing: BlueprintCardGrid.gap) {
                                ForEach(index.populated) { workspace in
                                    hosted(workspace, primary: primary) {
                                        BlueprintWorkspaceCard(context: context, workspace: workspace, primary: primary,
                                                               selected: primary && model.selection == workspace.id)
                                    }
                                    .frame(width: cards.size.width, height: cards.size.height)
                                    .id(workspace.id)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, minHeight: max(0, available.height + 22), alignment: .center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .background {
                        BlueprintInk.panel.opacity(0.75)
                            .overlay { BlueprintGrid(step: 20, majorEvery: 5) }
                    }
                    .overlay { BlueprintInk.frame() }

                    if !index.empty.isEmpty {
                        emptySchedule(index.empty, monitorID: monitor.id, columns: cellColumns, primary: primary)
                    }
                }
            }
            .scrollIndicators(.automatic)
            .frame(width: size.width, height: size.height)
            .onChange(of: model.selection, initial: true) { _, selection in
                guard primary, !model.scrubbing, let selection, monitor.workspaces.contains(where: { $0.id == selection }) else { return }
                reader.scrollTo(selection)
            }
            .onChange(of: model.scrubScroll, initial: true) { _, selection in
                guard primary, let selection, monitor.workspaces.contains(where: { $0.id == selection }) else { return }
                reader.scrollTo(selection)
            }
        }
    }

    private func display(for monitor: OverviewMonitor, primary: Bool) -> BlueprintDisplay {
        if primary {
            let hasNotch = displays.indices.contains(context.screenIndex) && displays[context.screenIndex].hasNotch
            return BlueprintDisplay(name: context.screenName, size: context.screenSize, hasNotch: hasNotch)
        }
        if displays.indices.contains(monitor.screenIndex) { return displays[monitor.screenIndex] }
        return BlueprintDisplay(name: "Display \(monitor.screenIndex + 1)", size: nil, hasNotch: false)
    }

    @ViewBuilder
    private func hosted<Content: View>(_ workspace: OverviewWorkspace, primary: Bool,
                                       @ViewBuilder content: @escaping () -> Content) -> some View {
        if primary {
            HostedWorkspaceCard(geometry: context.geometry, workspaceID: workspace.id, content: content)
        } else {
            content()
        }
    }

    private func sheetHeading(_ monitor: OverviewMonitor, display: BlueprintDisplay, count: Int,
                              primary: Bool) -> some View {
        HStack(spacing: 12) {
            Text("SHEET " + String(format: "%02d", monitor.screenIndex + 1))
                .font(BlueprintInk.mono(12, .bold)).tracking(0.8)
                .foregroundStyle(BlueprintInk.line)
            Text(display.name)
                .font(BlueprintInk.mono(13, .semibold)).foregroundStyle(BlueprintInk.text)
            if let size = display.size, primary {
                Text("\(Int(size.width)) × \(Int(size.height)) pt")
                    .font(BlueprintInk.mono(11)).foregroundStyle(BlueprintInk.muted)
            }
            if display.hasNotch {
                Image(systemName: "macbook")
                    .font(.system(size: 12))
                    .foregroundStyle(BlueprintInk.cyan)
                    .accessibilityLabel("Built-in display with notch")
            }
            Spacer(minLength: 0)
            Text(primary ? "\(count) POPULATED  /  \(monitor.workspaces.count) WORKSPACES"
                 : "\(count) / \(monitor.workspaces.count)")
                .font(BlueprintInk.mono(11)).foregroundStyle(BlueprintInk.cyan)
                .fixedSize()
        }
        .lineLimit(1)
        .padding(.horizontal, 13)
        .frame(height: 37)
        .background(BlueprintInk.strip)
        .overlay(alignment: .bottom) { BlueprintInk.line.opacity(0.32).frame(height: 1) }
    }

    private func emptySchedule(_ empty: [OverviewWorkspace], monitorID: Int, columns: Int, primary: Bool) -> some View {
        VStack(spacing: 0) {
            BlueprintStrip(title: "EMPTY WORKSPACE INDEX", detail: primary ? "\(empty.count) EMPTY  ·  OPEN OR DROP A WINDOW" : "\(empty.count) EMPTY")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
                ForEach(empty) { workspace in
                    hosted(workspace, primary: primary) {
                        BlueprintTarget(context: context, workspace: workspace, monitorID: monitorID,
                                        selected: primary && model.selection == workspace.id) {
                            context.open(.workspace(workspace.id))
                        }
                    }
                    .frame(height: 42)
                    .id(workspace.id)
                }
            }
            .padding(8)
        }
        .background(BlueprintInk.panel.opacity(0.94))
        .overlay { BlueprintInk.frame() }
    }
}

private struct BlueprintDisplay {
    let name: String
    let size: CGSize?
    let hasNotch: Bool
}

private struct BlueprintCardGrid {
    static let gap: CGFloat = 15
    let columns: [GridItem]
    let size: CGSize

    init(count: Int, fitting: CGSize, aspect: CGFloat, primary: Bool) {
        let minimum: CGFloat = primary ? 205 : 140
        let limit = min(max(1, count), max(1, Int((fitting.width + Self.gap) / minimum)))
        let choices = (1...limit).map { columns in
            let rows = max(1, (count + columns - 1) / columns)
            let width = (fitting.width - CGFloat(columns - 1) * Self.gap) / CGFloat(columns)
            let height = (fitting.height - CGFloat(rows - 1) * Self.gap) / CGFloat(rows)
            let maximum = min(width, max(0, height - BlueprintWorkspaceCard.stripHeight) * aspect, 850)
            let scrollable = min(width, max(maximum, minimum))
            let fill = 1 - 0.12 * CGFloat(rows * columns - count) / CGFloat(rows * columns)
            return (columns: columns, width: scrollable, score: maximum * fill)
        }
        let best = choices.max(by: { $0.score < $1.score }) ?? (columns: 1, width: fitting.width, score: 0)
        let width = floor(best.width)
        size = CGSize(width: width, height: floor(width / aspect + BlueprintWorkspaceCard.stripHeight))
        columns = Array(repeating: GridItem(.fixed(width), spacing: Self.gap), count: best.columns)
    }
}

private struct BlueprintWorkspaceCard: View {
    static let stripHeight: CGFloat = 62

    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let primary: Bool
    let selected: Bool

    @State private var targeted = false
    @State private var hovered = false

    var body: some View {
        let entries = workspace.windows.map { WorkspaceWindow(workspace: workspace.id, window: $0) }
        ZStack {
            Button {
                context.open(.workspace(workspace.id))
            } label: {
                Rectangle().fill(BlueprintInk.well).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open workspace \(workspace.id)")
            .accessibilityValue(workspace.isFocused ? "Focused" : workspace.isVisible ? "Visible" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])

            VStack(spacing: 0) {
                header.allowsHitTesting(false)
                BlueprintDrawing(context: context, entries: entries, compact: true,
                                 useDesktopFrames: workspace.isVisible, registerPreviews: primary)
                footer.allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay { BlueprintInk.frame(border) }
        .overlay {
            if selected && !context.model.scrubbing { BlueprintReticle() }
        }
        .onHover { hovered = $0 }
        .onDrop(of: [windowDragType], isTargeted: $targeted) { providers in
            receiveWindowDrop(providers, model: context.model) { context.move($0, workspace.id) }
        }
    }

    private var border: Color {
        if targeted { return BlueprintInk.mint }
        if workspace.isFocused { return BlueprintInk.amber.opacity(0.82) }
        return BlueprintInk.line.opacity(hovered || workspace.isVisible ? 0.75 : 0.42)
    }

    private var header: some View {
        HStack(spacing: 8) {
            BlueprintBadge(title: "WS " + workspace.id, color: workspace.isFocused ? BlueprintInk.amber : BlueprintInk.cyan,
                           filled: workspace.isVisible || workspace.isFocused)
            if primary {
                Text(BlueprintDrawing.layoutLabel(workspace.windows))
                    .font(BlueprintInk.mono(10)).foregroundStyle(BlueprintInk.cyan).lineLimit(1)
            }
            Spacer(minLength: 0)
            if targeted {
                BlueprintBadge(title: "DROP", color: BlueprintInk.mint)
            } else if workspace.isFocused {
                BlueprintBadge(title: "FOCUSED", color: BlueprintInk.amber)
            } else if workspace.isVisible {
                BlueprintBadge(title: "VISIBLE")
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 37)
        .background(BlueprintInk.strip)
        .overlay(alignment: .bottom) { BlueprintInk.line.opacity(0.29).frame(height: 1) }
    }

    private var footer: some View {
        let floating = workspace.windows.filter(\.isFloating).count
        return HStack(spacing: 7) {
            Text("\(workspace.windows.count - floating) TILED").foregroundStyle(BlueprintInk.muted)
            if floating > 0 {
                Text("+ \(floating) FLOAT").foregroundStyle(BlueprintInk.amber)
            }
            Spacer(minLength: 0)
            Text("\(workspace.windows.count) WIN").foregroundStyle(BlueprintInk.muted)
        }
        .font(BlueprintInk.mono(9))
        .padding(.horizontal, 9)
        .frame(height: 25)
        .background(BlueprintInk.panel)
        .overlay(alignment: .top) { BlueprintInk.line.opacity(0.23).frame(height: 1) }
    }
}
