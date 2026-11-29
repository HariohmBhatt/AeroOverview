import AppKit
import SwiftUI

struct SpatialWorkspaceCard: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let display: SpatialDisplay
    let desktopBounds: CGRect
    let size: CGSize
    let large: Bool
    let isPrimary: Bool
    @State private var hovered = false
    @State private var dropTarget = false

    private var focused: Bool { workspace.isFocused }
    private var selected: Bool { isPrimary && !model.scrubbing && model.selection == workspace.id }

    var body: some View {
        let captionHeight: CGFloat = large ? 0 : 22
        let screenSize = CGSize(width: size.width, height: max(1, size.height - captionHeight))
        let radius: CGFloat = large ? (display.hasNotch ? 13 : 11) : 7
        ZStack(alignment: .topLeading) {
            Button {
                context.open(.workspace(workspace.id))
            } label: {
                Rectangle().fill(.clear).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Switch to workspace \(workspace.id)")
            .accessibilityValue(focused ? "Focused" : workspace.isVisible ? "Visible" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
            VStack(spacing: 0) {
                screen(size: screenSize, radius: radius)
                if !large { caption.frame(height: captionHeight) }
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if selected || dropTarget {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(SpatialPalette.accent, lineWidth: 2)
                    .shadow(color: SpatialPalette.accent.opacity(0.55), radius: 5)
                    .allowsHitTesting(false)
            }
        }
        .onHover { hovered = $0 }
        .onDrop(of: [windowDragType], isTargeted: $dropTarget) { providers in
            receiveWindowDrop(providers, model: model) { context.move($0, workspace.id) }
        }
        .foregroundStyle(SpatialPalette.ink)
        .environment(\.colorScheme, .dark)
    }

    private var caption: some View {
        HStack(spacing: 5) {
            Text(workspace.id)
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 4)
                .frame(minWidth: 16, minHeight: 16)
                .background(SpatialPalette.edge.opacity(0.17), in: RoundedRectangle(cornerRadius: 4))
            Text(workspace.windows.first?.appName ?? "Empty")
                .font(.system(size: 11))
                .foregroundStyle(selected ? SpatialPalette.accent : SpatialPalette.muted)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func screen(size: CGSize, radius: CGFloat) -> some View {
        let bezel: CGFloat = large ? 6 : 1
        let surface = CGSize(width: max(1, size.width - 2 * bezel), height: max(1, size.height - 2 * bezel))
        let gap = large ? min(11, max(4, surface.width * 0.018)) : 2
        let marginX = large ? min(17, surface.width * 0.038) : 3
        let marginY = large ? min(17, surface.height * 0.075) : 3
        let area = CGRect(x: marginX, y: marginY, width: max(1, surface.width - marginX * 2),
                          height: max(1, surface.height - marginY * 2))
        let frames = SpatialWindowFrames(windows: workspace.windows, in: area, gap: gap, composition: .desktop)
        let desktop = workspace.isVisible ? model.desktopFrames : [:]
        let shape = RoundedRectangle(cornerRadius: radius)
        return ZStack(alignment: .topLeading) {
            SpatialPalette.wallpaper(builtIn: display.builtIn)
                .allowsHitTesting(false)
            if workspace.windows.isEmpty && large {
                Text("No windows")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(SpatialPalette.ink.opacity(0.83))
                    .frame(width: surface.width, height: surface.height)
                    .allowsHitTesting(false)
            }
            ForEach(workspace.windows) { window in
                if let frame = placedWindow(window, in: surface, fallback: frames, desktop: desktop) {
                    preview(window, size: frame.size)
                        .position(x: frame.midX, y: frame.midY)
                        .zIndex(windowDepth(window, desktop: desktop))
                }
            }
            if large && display.hasNotch {
                UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4)
                    .fill(SpatialPalette.well)
                    .frame(width: min(50, surface.width * 0.11), height: 8)
                    .frame(width: surface.width, alignment: .top)
                    .zIndex(1_000_000)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: surface.width, height: surface.height)
        .clipShape(RoundedRectangle(cornerRadius: max(2, radius - bezel)))
        .padding(bezel)
        .background(SpatialPalette.well, in: shape)
        .overlay {
            shape.strokeBorder(focused ? SpatialPalette.accent.opacity(0.55)
                               : SpatialPalette.edge.opacity(hovered ? 0.69 : large ? 0.37 : 0.39))
                .allowsHitTesting(false)
        }
    }

    private func placedWindow(_ window: OverviewWindow, in size: CGSize,
                              fallback: SpatialWindowFrames, desktop: [UInt32: DesktopWindow]) -> CGRect? {
        guard let actual = desktop[window.id]?.bounds else { return fallback.frames[window.id] }
        let visible = desktopBounds.intersection(actual)
        guard !visible.isNull, visible.width > 0, visible.height > 0 else { return fallback.frames[window.id] }
        let scaleX = size.width / max(1, desktopBounds.width)
        let scaleY = size.height / max(1, desktopBounds.height)
        return CGRect(x: (visible.minX - desktopBounds.minX) * scaleX, y: (visible.minY - desktopBounds.minY) * scaleY,
                      width: visible.width * scaleX, height: visible.height * scaleY)
    }

    private func windowDepth(_ window: OverviewWindow, desktop: [UInt32: DesktopWindow]) -> Double {
        let rank = Double(min(desktop[window.id]?.order ?? 0, 9999))
        return (window.isFloating ? 20_000 : 10_000) - rank
    }

    private func preview(_ window: OverviewWindow, size: CGSize) -> some View {
        let radius: CGFloat = large ? 5 : 2
        return Button {
            context.open(.focus(workspace: workspace.id, window: window.id))
        } label: {
            SpatialWindowImage(model: model, window: window, size: size, showFallbackTitle: true)
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .modifier(SpatialOutline(radius: radius, selected: false))
                .contentShape(RoundedRectangle(cornerRadius: radius))
        }
        .buttonStyle(.plain)
        .background {
            if isPrimary {
                TransitionAnchor { context.geometry.previews.setObject($0, forKey: NSNumber(value: window.id)) }
            }
        }
        .accessibilityLabel("Focus \(window.displayTitle) in workspace \(workspace.id)")
        .help(window.displayTitle)
        .onDrag { windowDragProvider(window.id) } preview: {
            Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48)
        }
    }
}

struct SpatialWindowImage: View {
    // Observed so a thumbnail that arrives after the first render replaces the icon placeholder.
    @ObservedObject var model: OverlayModel
    let window: OverviewWindow
    let size: CGSize
    var showFallbackTitle: Bool

    var body: some View {
        ZStack {
            SpatialPalette.well
            if let thumbnail = model.thumbnail(for: window.id) {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else {
                let iconSize = max(1, min(size.width * 0.32, size.height * 0.47, 60))
                VStack(spacing: min(5, size.height / 12)) {
                    Image(nsImage: model.icon(for: window))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: iconSize, height: iconSize)
                    if showFallbackTitle && size.width >= 27 && size.height >= 20 {
                        Text(window.displayTitle)
                            .font(.system(size: min(13, max(7, size.height / 8)), weight: .medium))
                            .foregroundStyle(SpatialPalette.muted)
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .accessibilityHidden(true)
    }
}

struct SpatialWindowFrames {
    enum Composition { case desktop, appGroup }

    let frames: [UInt32: CGRect]

    init(windows: [OverviewWindow], in area: CGRect, gap: CGFloat, composition: Composition) {
        let tiled = windows.filter { !$0.isFloating }
        let floating = windows.filter(\.isFloating)
        var result = Self.tiles(tiled, in: area, gap: gap, composition: composition)
        let floatingArea = tiled.isEmpty
            ? area
            : CGRect(x: area.minX + area.width * 0.43, y: area.minY + area.height * 0.24,
                     width: area.width * 0.54, height: area.height * 0.71)
        let floatingColumns = Self.gridColumns(count: floating.count, in: floatingArea)
        let floatingFrames = Self.grid(floating, in: floatingArea, columns: floatingColumns, gap: gap)
        result.merge(floatingFrames) { _, new in new }
        frames = result
    }

    private static func tiles(_ windows: [OverviewWindow], in area: CGRect, gap: CGFloat,
                              composition: Composition) -> [UInt32: CGRect] {
        guard let first = windows.first else { return [:] }
        let count = windows.count
        let vertical = first.layout?.hasPrefix("v_") == true

        if first.layout?.hasSuffix("_accordion") == true, (2...6).contains(count) {
            let axis = vertical ? area.height : area.width
            let step = min(composition == .desktop ? 13 : 25, axis * 0.40 / CGFloat(count - 1))
            let inset = step * CGFloat(count - 1)
            return Dictionary(uniqueKeysWithValues: windows.enumerated().map { index, window in
                let offset = CGFloat(index) * step
                return (window.id, CGRect(x: area.minX + (vertical ? 0 : offset),
                                          y: area.minY + (vertical ? offset : 0),
                                          width: area.width - (vertical ? 0 : inset),
                                          height: area.height - (vertical ? inset : 0)))
            })
        }
        if composition == .desktop, !vertical, (3...5).contains(count), area.width > gap * 3 {
            let leadWidth = area.width * 0.54
            let lead = CGRect(x: area.minX, y: area.minY, width: leadWidth, height: area.height)
            let tail = CGRect(x: lead.maxX + gap, y: area.minY, width: area.width - leadWidth - gap, height: area.height)
            var result = grid(Array(windows.dropFirst()), in: tail, columns: count == 5 ? 2 : 1, gap: gap)
            result[first.id] = lead
            return result
        }
        let columns: Int
        if vertical && count <= 3 {
            columns = 1
        } else if composition == .desktop && count <= 3 {
            columns = count
        } else {
            columns = gridColumns(count: count, in: area)
        }
        return grid(windows, in: area, columns: columns, gap: gap)
    }

    private static func gridColumns(count: Int, in area: CGRect) -> Int {
        let aspect = area.width / max(1, area.height)
        return min(max(1, count), max(1, Int((sqrt(CGFloat(count) * aspect / 1.45)).rounded())))
    }

    private static func grid(_ windows: [OverviewWindow], in area: CGRect, columns: Int,
                             gap: CGFloat) -> [UInt32: CGRect] {
        guard !windows.isEmpty else { return [:] }
        let rows = (windows.count + columns - 1) / columns
        let gapY = min(gap, area.height / CGFloat(rows * 3))
        let height = (area.height - gapY * CGFloat(rows - 1)) / CGFloat(rows)
        return Dictionary(uniqueKeysWithValues: windows.enumerated().map { index, window in
            let row = index / columns
            let countInRow = min(columns, windows.count - row * columns)
            let gapX = min(gap, area.width / CGFloat(countInRow * 3))
            let width = (area.width - gapX * CGFloat(countInRow - 1)) / CGFloat(countInRow)
            return (window.id, CGRect(x: area.minX + CGFloat(index % columns) * (width + gapX),
                                      y: area.minY + CGFloat(row) * (height + gapY), width: width, height: height))
        })
    }
}
