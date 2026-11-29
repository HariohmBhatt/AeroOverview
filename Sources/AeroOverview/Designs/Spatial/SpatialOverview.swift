import AppKit
import SwiftUI

struct SpatialOverview: View {
    @ObservedObject private var model: OverlayModel
    let context: OverviewDesignContext
    let displays: [SpatialDisplay]

    init(context: OverviewDesignContext, displays: [SpatialDisplay]) {
        self.context = context
        self.displays = displays
        self._model = ObservedObject(wrappedValue: context.model)
    }

    var body: some View {
        GeometryReader { bounds in
            // Each display shows only its own workspaces (and its own empty tray); the other display's
            // panel shows the rest. Sending a window to the other display stays available in L2.
            let monitors = (model.snapshot?.monitors ?? []).filter { $0.screenIndex == context.screenIndex }
            let panes = monitors.map(display)
            let margin = min(70, max(24, bounds.size.width * 0.035))
            let empty = panes.first?.workspaces.empty ?? []
            VStack(spacing: 18) {
                desk(panes)
                if !empty.isEmpty { emptyRow(empty) }
            }
            .padding(.horizontal, margin)
            .padding(.top, context.topInset + 24)
            .padding(.bottom, context.bottomInset + 24)
        }
        .background {
            Color.clear.contentShape(Rectangle())
                .onTapGesture(perform: context.close)
                .accessibilityHidden(true)
        }
        .background {
            RadialGradient(colors: [Color(red: 0.13, green: 0.29, blue: 0.35).opacity(0.35), .clear],
                           center: UnitPoint(x: 0.55, y: 0.33), startRadius: 0,
                           endRadius: context.screenSize.width * 0.5)
                .allowsHitTesting(false)
        }
        .foregroundStyle(SpatialPalette.ink)
        .environment(\.colorScheme, .dark)
    }

    /// Empty workspaces as plain key tiles: still clickable, drop targets, and reachable by scrub/keys.
    private func emptyRow(_ empty: [OverviewWorkspace]) -> some View {
        let columns = [GridItem(.adaptive(minimum: 30, maximum: 30), spacing: 6)]
        let width = min(CGFloat(empty.count) * 36, context.screenSize.width * 0.7)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(empty) { workspace in
                SpatialEmptyTarget(model: model, context: context, workspace: workspace, isPrimary: true)
                    .frame(width: 30)
            }
        }
        .frame(width: width)
    }

    private func display(_ monitor: OverviewMonitor) -> SpatialMonitor {
        let actual = displays.first { $0.index == monitor.screenIndex }
        let frame = actual?.frame ?? CGRect(x: 0, y: -CGFloat(monitor.screenIndex) * context.screenSize.height,
                                           width: context.screenSize.width, height: context.screenSize.height)
        let name = SpatialDisplay.name(for: monitor.screenIndex, displays: displays, context: context)
        let display = SpatialDisplay(index: monitor.screenIndex, name: name, frame: frame,
                                     builtIn: actual?.builtIn ?? false, hasNotch: actual?.hasNotch ?? false)
        let mainTop = displays.first?.frame.maxY ?? context.screenSize.height
        let desktopBounds = CGRect(x: frame.minX, y: mainTop - frame.maxY, width: frame.width, height: frame.height)
        return SpatialMonitor(display: display, desktopBounds: desktopBounds,
                              workspaces: SpatialWorkspaces(monitor.workspaces))
    }

    private func desk(_ panes: [SpatialMonitor]) -> some View {
        GeometryReader { area in
            if panes.isEmpty {
                Text(model.snapshot == nil && model.message == nil ? "Loading workspaces…" : "No displays with workspaces")
                    .font(.system(size: 16))
                    .foregroundStyle(SpatialPalette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let map = SpatialDeskLayout(panes: panes, size: area.size)
                ForEach(map.placements) { placement in
                    SpatialMonitorView(model: model, context: context, placement: placement)
                }
            }
        }
    }
}

struct SpatialMonitor: Identifiable {
    var id: Int { display.index }
    let display: SpatialDisplay
    let desktopBounds: CGRect
    let workspaces: SpatialWorkspaces
}

struct SpatialDeskLayout {
    struct Placement: Identifiable {
        var id: Int { monitor.id }
        let monitor: SpatialMonitor
        let screen: CGRect
        let rail: CGRect
        let label: CGRect
        let labelBeside: Bool
    }

    let placements: [Placement]

    init(panes: [SpatialMonitor], size: CGSize) {
        let railHeight: CGFloat = min(103, max(61, size.height * 0.115))
        let rowGap: CGFloat = 15
        let sideBySide = panes.contains { first in
            panes.contains { second in
                first.id != second.id && first.desktopBounds.minY < second.desktopBounds.maxY
                    && second.desktopBounds.minY < first.desktopBounds.maxY
            }
        }
        let legendWidth: CGFloat = 0
        let labelHeight: CGFloat = 0
        let panelBounds = panes.reduce(CGRect.null) { $0.union($1.desktopBounds) }
        let ordered = panes.sorted {
            ($0.desktopBounds.minY, $0.desktopBounds.minX, $0.id) <
                ($1.desktopBounds.minY, $1.desktopBounds.minX, $1.id)
        }
        let mapWidth = max(1, size.width - legendWidth - 12)

        // Insert a lane for each filmstrip where screens touch in the desk arrangement.
        // A common scale keeps widths, heights, and horizontal offsets proportional.
        func frames(at scale: CGFloat) -> [CGRect] {
            var results: [CGRect] = []
            for (index, pane) in ordered.enumerated() {
                let bounds = pane.desktopBounds
                let left = (bounds.minX - panelBounds.minX) * scale
                var top = (bounds.minY - panelBounds.minY) * scale + railHeight
                for prior in 0..<index {
                    let other = ordered[prior].desktopBounds
                    if other.maxY <= bounds.minY && other.minX < bounds.maxX && bounds.minX < other.maxX {
                        top = max(top, results[prior].maxY + labelHeight + railHeight
                                  + max(rowGap, (bounds.minY - other.maxY) * scale))
                    }
                }
                results.append(CGRect(x: left, y: top, width: bounds.width * scale, height: bounds.height * scale))
            }
            return results
        }

        var lower: CGFloat = 0
        var upper = min(mapWidth / max(1, panelBounds.width), size.height / max(1, panelBounds.height))
        for _ in 0..<14 {
            let attempt = (lower + upper) / 2
            let bottom = frames(at: attempt).map(\.maxY).max() ?? 0
            if bottom + labelHeight <= size.height - 8 { lower = attempt } else { upper = attempt }
        }
        let screens = frames(at: max(0.001, lower))
        let imageBounds = screens.reduce(CGRect.null) { $0.union($1) }
        let x = max(0, (mapWidth - imageBounds.width) / 2)
        let y = max(0, (size.height - imageBounds.maxY - labelHeight) / 2)
        let legendX = x + imageBounds.maxX + 16
        placements = zip(ordered, screens).map { pane, rawScreen in
            let screen = rawScreen.offsetBy(dx: x, dy: y)
            let rail = CGRect(x: screen.minX, y: screen.minY - railHeight,
                              width: screen.width, height: railHeight - 8)
            let label = sideBySide
                ? CGRect(x: screen.minX, y: screen.maxY + 9, width: screen.width, height: labelHeight)
                : CGRect(x: legendX, y: screen.midY - 39, width: legendWidth - 16, height: 78)
            return Placement(monitor: pane, screen: screen, rail: rail, label: label, labelBeside: !sideBySide)
        }
    }
}

private struct SpatialMonitorView: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let placement: SpatialDeskLayout.Placement

    private var display: SpatialDisplay { placement.monitor.display }
    private var workspaces: SpatialWorkspaces { placement.monitor.workspaces }
    private var isPrimary: Bool { display.index == context.screenIndex }

    var body: some View {
        Group {
            filmstrip
                .frame(width: placement.rail.width, height: placement.rail.height)
                .position(x: placement.rail.midX, y: placement.rail.midY)
            displayCard
                .position(x: placement.screen.midX, y: placement.screen.midY)
        }
    }

    private var displayCard: some View {
        Group {
            if let workspace = workspaces.visible {
                workspaceCard(workspace, size: placement.screen.size, large: true)
            } else {
                RoundedRectangle(cornerRadius: 11)
                    .fill(SpatialPalette.well)
                    .overlay { Text("No visible workspace").font(.callout).foregroundStyle(SpatialPalette.muted) }
                    .modifier(SpatialOutline(radius: 11, selected: false))
                    .frame(width: placement.screen.width, height: placement.screen.height)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 13, y: 8)
    }

    private var filmstrip: some View {
        let scale = display.frame.width / max(1, display.frame.height)
        let width = min(126, max(76, (placement.rail.height - 23) * scale))
        let height = min(placement.rail.height - 2, width / scale + 22)
        let requested = model.scrubbing ? model.scrubScroll : model.selection
        let target = workspaces.filmstrip.first { $0.id == requested }?.id
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(workspaces.filmstrip) { workspace in
                        workspaceCard(workspace, size: CGSize(width: width, height: height), large: false)
                            .id(workspace.id)
                    }
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 2)
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: target, initial: true) { _, id in
                guard let id else { return }
                reader.scrollTo(id, anchor: .center)
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottomLeading)
    }

    private func workspaceCard(_ workspace: OverviewWorkspace, size: CGSize, large: Bool) -> some View {
        let card = SpatialWorkspaceCard(
            model: model, context: context, workspace: workspace, display: display,
            desktopBounds: placement.monitor.desktopBounds, size: size, large: large, isPrimary: isPrimary
        )
        return Group {
            if isPrimary {
                HostedWorkspaceCard(geometry: context.geometry, workspaceID: workspace.id) { card }
            } else {
                card
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

private struct SpatialEmptyTarget: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let isPrimary: Bool
    @State private var dropTarget = false

    var body: some View {
        GeometryReader { bounds in
            if isPrimary {
                HostedWorkspaceCard(geometry: context.geometry, workspaceID: workspace.id) {
                    tile(size: bounds.size)
                }
            } else {
                tile(size: bounds.size)
            }
        }
        .frame(height: 29)
        .onDrop(of: [windowDragType], isTargeted: $dropTarget) { providers in
            receiveWindowDrop(providers, model: model) { context.move($0, workspace.id) }
        }
    }

    private func tile(size: CGSize) -> some View {
        let selected = isPrimary && !model.scrubbing && model.selection == workspace.id
        return Button {
            context.open(.workspace(workspace.id))
        } label: {
            Text(workspace.id)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: size.width, height: size.height)
                .background(SpatialPalette.edge.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
                .modifier(SpatialOutline(radius: 5, selected: selected || dropTarget))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Switch to empty workspace \(workspace.id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
