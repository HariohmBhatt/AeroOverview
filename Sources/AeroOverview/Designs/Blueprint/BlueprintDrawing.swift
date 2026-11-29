import AppKit
import SwiftUI

struct BlueprintDrawing: View {
    let context: OverviewDesignContext
    let entries: [WorkspaceWindow]
    let compact: Bool
    let useDesktopFrames: Bool
    var registerPreviews = true
    var sameApp = false
    var selectedID: UInt32?

    var body: some View {
        let tiled = entries.filter { !$0.window.isFloating }
        let floating = entries.filter { $0.window.isFloating }
        GeometryReader { proxy in
            let size = proxy.size
            let inset: CGFloat = compact ? 8 : 17
            let gap: CGFloat = compact ? 5 : 9
            let caption: CGFloat = compact ? 15 : 25
            let field = CGRect(x: inset, y: inset, width: max(1, size.width - inset * 2),
                               height: max(1, size.height - inset * 2))
            let floats = floatingField(field, tiled: tiled.count, floating: floating.count)
            let tiledHeight = min(field.height, max(1, floats.minY - field.minY - gap))
            let tiledField = CGRect(x: field.minX, y: field.minY, width: field.width,
                                   height: floating.isEmpty ? field.height : tiledHeight)

            ZStack(alignment: .topLeading) {
                if tiled.isEmpty && !compact {
                    emptyTiledField(field, hasFloating: !floating.isEmpty)
                }
                if !tiled.isEmpty {
                    tiledLayer(tiled, in: tiledField, caption: caption, gap: gap)
                }
                if !floating.isEmpty {
                    floatingLayer(floating, in: floats, gap: gap)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .background {
            if !compact {
                BlueprintInk.deep.opacity(0.76)
                    .overlay { BlueprintGrid(step: 24, majorEvery: 5) }
            }
        }
        .overlay {
            if !compact { BlueprintInk.frame(BlueprintInk.line.opacity(0.42)) }
        }
    }

    static func layoutLabel(_ windows: [OverviewWindow]) -> String {
        let tiled = windows.filter { !$0.isFloating }
        if windows.isEmpty { return "Empty" }
        if tiled.isEmpty { return "Floating layer" }
        if let layout = commonLayout(tiled) { return layout }
        return tiled.contains { $0.layout != nil } ? "Mixed layout" : "Layout unavailable"
    }

    private static func commonLayout(_ windows: [OverviewWindow]) -> String? {
        guard let layout = windows.first?.layout, windows.allSatisfy({ $0.layout == layout }) else { return nil }
        return layout
    }

    private func emptyTiledField(_ field: CGRect, hasFloating: Bool) -> some View {
        Text(hasFloating ? "NO TILED WINDOWS" : "NO WINDOWS IN THIS WORKSPACE")
            .font(BlueprintInk.mono(12)).tracking(0.9)
            .foregroundStyle(BlueprintInk.muted)
            .padding(.top, hasFloating ? 19 : 0)
            .frame(width: field.width, height: field.height, alignment: hasFloating ? .top : .center)
            .overlay {
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(BlueprintInk.line.opacity(0.27), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            .position(x: field.midX, y: field.midY)
            .allowsHitTesting(false)
    }

    private func tiledLayer(_ windows: [WorkspaceWindow], in field: CGRect, caption: CGFloat, gap: CGFloat) -> some View {
        let content = field.insetBy(dx: 5, dy: 0)
        let slots = CGRect(x: content.minX, y: content.minY + caption,
                           width: max(1, content.width), height: max(1, content.height - caption - 5))
        let measured = useDesktopFrames
            ? BlueprintProjection.fitted(windows, using: context.model.desktopFrames, in: slots, gap: gap)
            : nil
        let commonLayout = Self.commonLayout(windows.map(\.window))
        let direction = sameApp ? nil : commonLayout
        let frames = measured ?? BlueprintProjection.schematic(windows, in: slots, gap: gap,
                                                               layout: direction, compact: compact)
        let title = sameApp ? "SAME-APP WINDOWS" : Self.layoutLabel(windows.map(\.window))
        let source = measured != nil ? "MEASURED" : sameApp ? "ACROSS WORKSPACES" : "SCHEMATIC"

        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(BlueprintInk.panel.opacity(0.38))
                .overlay { BlueprintInk.frame(BlueprintInk.line.opacity(0.31), radius: 3) }
                .frame(width: field.width, height: field.height)
                .position(x: field.midX, y: field.midY)
                .allowsHitTesting(false)

            diagramLabel(title, note: source, color: BlueprintInk.cyan)
                .frame(width: max(1, field.width - 14), height: caption)
                .position(x: field.midX, y: field.minY + caption / 2)
                .allowsHitTesting(false)

            ForEach(windows) { entry in
                if let frame = frames[entry.id] {
                    tile(entry, frame: frame, measured: measured != nil)
                }
            }
        }
    }

    private func floatingLayer(_ windows: [WorkspaceWindow], in field: CGRect, gap: CGFloat) -> some View {
        let caption: CGFloat = compact ? 17 : 27
        let inset: CGFloat = compact ? 5 : 8
        let slots = CGRect(x: field.minX + inset, y: field.minY + caption,
                           width: max(1, field.width - inset * 2), height: max(1, field.height - caption - inset))
        let frames = BlueprintProjection.schematic(windows, in: slots, gap: gap, layout: nil, compact: compact)

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4)
                .fill(BlueprintInk.panel)
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(BlueprintInk.amber.opacity(0.82), style: StrokeStyle(lineWidth: 1.25, dash: [5, 4]))
                }
                .frame(width: field.width, height: field.height)
                .position(x: field.midX, y: field.midY)
                .allowsHitTesting(false)

            diagramLabel(floatLabel(width: field.width), note: String(windows.count), color: BlueprintInk.amber)
                .frame(width: max(1, field.width - 14), height: caption)
                .position(x: field.midX, y: field.minY + caption / 2)
                .allowsHitTesting(false)

            ForEach(windows) { entry in
                if let frame = frames[entry.id] {
                    tile(entry, frame: frame, measured: false)
                }
            }
        }
    }

    private func floatLabel(width: CGFloat) -> String {
        if !compact { return "Z+1  //  FLOATING LAYER" }
        return width < 119 ? "FLOAT" : "FLOATING LAYER"
    }

    private func floatingField(_ field: CGRect, tiled: Int, floating: Int) -> CGRect {
        guard floating > 0 else { return .zero }
        if tiled == 0 {
            let width = field.width * (floating < 3 ? 0.84 : 1)
            let height = field.height * (floating < 3 ? 0.74 : 0.88)
            return CGRect(x: field.midX - width / 2, y: field.midY - height / 2, width: width, height: height)
        }

        let wide = floating > (compact ? 2 : 3) || tiled > 4
        let width = wide ? field.width : field.width * (floating == 1 ? 0.45 : 0.67)
        let height = field.height * (wide ? 0.37 : compact ? 0.38 : 0.28)
        let inset: CGFloat = wide ? 0 : compact ? 6 : 11
        return CGRect(x: field.maxX - width - inset, y: field.maxY - height - inset, width: width, height: height)
    }

    private func diagramLabel(_ title: String, note: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text(title).fontWeight(.semibold).lineLimit(1)
            Spacer(minLength: 0)
            Text(note).foregroundStyle(color.opacity(0.79)).lineLimit(1)
        }
        .foregroundStyle(color)
        .font(BlueprintInk.mono(compact ? 8 : 11))
    }

    private func tile(_ entry: WorkspaceWindow, frame: CGRect, measured: Bool) -> some View {
        let dimensions = measured ? context.model.desktopFrames[entry.id]?.bounds.size : nil
        let visual = BlueprintWindowTile(
            context: context, entry: entry, size: frame.size, compact: compact,
            registerPreview: compact && registerPreviews, sameApp: sameApp,
            selected: entry.id == selectedID, dimensions: dimensions
        )

        return Group {
            if compact {
                visual
            } else {
                visual.background {
                    TransitionAnchor { context.geometry.detailWindows.setObject($0, forKey: NSNumber(value: entry.id)) }
                }
            }
        }
        .position(x: frame.midX, y: frame.midY)
    }
}

enum BlueprintProjection {
    static func fitted(_ windows: [WorkspaceWindow], using desktop: [UInt32: DesktopWindow],
                       in field: CGRect, gap: CGFloat) -> [UInt32: CGRect]? {
        let bounds = windows.compactMap { desktop[$0.id]?.bounds }
        guard !bounds.isEmpty, bounds.count == windows.count else { return nil }
        for (index, rect) in bounds.enumerated() {
            let overlaps = bounds[..<index].contains {
                let overlap = rect.intersection($0)
                return !overlap.isNull && overlap.width > 2 && overlap.height > 2
            }
            if overlaps { return nil }
        }
        let enclosing = bounds.reduce(CGRect.null) { $0.union($1) }
        guard enclosing.width > 0, enclosing.height > 0 else { return nil }
        let factor = min(field.width / enclosing.width, field.height / enclosing.height)
        let offsetX = field.midX - enclosing.width * factor / 2
        let offsetY = field.midY - enclosing.height * factor / 2
        let projected = bounds.map { rect in
            CGRect(x: offsetX + (rect.minX - enclosing.minX) * factor,
                   y: offsetY + (rect.minY - enclosing.minY) * factor,
                   width: rect.width * factor, height: rect.height * factor)
                .insetBy(dx: gap / 2, dy: gap / 2)
        }
        guard projected.allSatisfy({ $0.width >= 44 && $0.height >= 32 }) else { return nil }
        return Dictionary(uniqueKeysWithValues: zip(windows.map(\.id), projected))
    }

    static func schematic(_ windows: [WorkspaceWindow], in field: CGRect, gap: CGFloat,
                          layout: String?, compact: Bool) -> [UInt32: CGRect] {
        guard !windows.isEmpty else { return [:] }
        let count = windows.count
        let minWidth: CGFloat = compact ? 79 : 155
        let minHeight: CGFloat = compact ? 45 : 86
        let columns: Int
        if layout == "h_tiles", CGFloat(count) * minWidth <= field.width {
            columns = count
        } else if layout == "v_tiles", CGFloat(count) * minHeight <= field.height {
            columns = 1
        } else {
            let aspect = field.width / max(1, field.height)
            columns = min(count, max(1, Int(sqrt(CGFloat(count) * aspect / 1.55).rounded())))
        }
        let rowCount = (count + columns - 1) / columns
        let height = field.height / CGFloat(rowCount)
        return Dictionary(uniqueKeysWithValues: windows.enumerated().map { index, entry in
            let row = index / columns
            let columnsInRow = min(columns, count - row * columns)
            let width = field.width / CGFloat(columnsInRow)
            let rect = CGRect(x: field.minX + CGFloat(index % columns) * width,
                              y: field.minY + CGFloat(row) * height, width: width, height: height)
                .insetBy(dx: min(gap / 2, width / 8), dy: min(gap / 2, height / 8))
            return (entry.id, rect)
        })
    }
}

private struct BlueprintWindowTile: View {
    let context: OverviewDesignContext
    let entry: WorkspaceWindow
    let size: CGSize
    let compact: Bool
    let registerPreview: Bool
    let sameApp: Bool
    let selected: Bool
    let dimensions: CGSize?

    @State private var hovered = false

    private var outlined: Bool { selected && !context.model.scrubbing }
    private var border: Color {
        if entry.window.isFloating { return BlueprintInk.amber.opacity(hovered ? 0.92 : 0.60) }
        return BlueprintInk.cyan.opacity(hovered ? 0.91 : 0.43)
    }

    var body: some View {
        let window = entry.window
        let captionHeight: CGFloat = size.height < 29 ? 0 : min(compact ? 22 : 32, size.height * 0.38)
        let previewSize = CGSize(width: size.width, height: max(1, size.height - captionHeight))
        Button {
            if compact {
                context.open(.focus(workspace: entry.workspace, window: entry.id))
            } else {
                context.go(entry)
            }
        } label: {
            VStack(spacing: 0) {
                preview(window, size: previewSize)
                if captionHeight > 0 { caption(window, height: captionHeight) }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
            .overlay { BlueprintInk.frame(border, radius: 3) }
            .overlay {
                if outlined { BlueprintReticle() }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(window.appName), \(window.displayTitle), workspace \(entry.workspace)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(window.displayTitle)
        .onHover { hovered = $0 }
        .onDrag { windowDragProvider(entry.id) } preview: {
            Image(nsImage: context.model.icon(for: window)).resizable().frame(width: 48, height: 48)
        }
    }

    @ViewBuilder
    private func preview(_ window: OverviewWindow, size: CGSize) -> some View {
        let image = context.model.thumbnail(for: window.id)
        let view = ZStack {
            BlueprintInk.deep
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable().scaledToFit()
                    .frame(width: size.width, height: size.height)
            } else {
                BlueprintGrid(step: 16)
                missingThumbnail(window, size: size)
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .topLeading) {
            if size.width > 103 && size.height > 48 {
                if window.isFullscreen == true {
                    BlueprintBadge(title: "FULLSCREEN", color: BlueprintInk.amber, filled: true).padding(5)
                } else if window.isFloating && !compact {
                    BlueprintBadge(title: "FLOATING", color: BlueprintInk.amber, filled: true).padding(5)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if sameApp, size.width > 106, size.height > 47 {
                BlueprintBadge(title: "WS " + entry.workspace).padding(5)
            } else if !compact, size.width > 180, size.height > 74, let dimensions {
                BlueprintBadge(title: "\(Int(dimensions.width.rounded())) × \(Int(dimensions.height.rounded())) pt").padding(5)
            }
        }
        if registerPreview {
            view.background {
                TransitionAnchor { context.geometry.previews.setObject($0, forKey: NSNumber(value: entry.id)) }
            }
        } else {
            view
        }
    }

    private func missingThumbnail(_ window: OverviewWindow, size: CGSize) -> some View {
        let iconSize = max(1, min(compact ? 42 : 65, size.height * 0.44, size.width * 0.40))
        return VStack(spacing: 5) {
            Image(nsImage: context.model.icon(for: window)).resizable().frame(width: iconSize, height: iconSize)
            if !compact, size.height > 114, size.width > 115 {
                Text(window.displayTitle)
                    .font(BlueprintInk.mono(12)).foregroundStyle(BlueprintInk.muted)
                    .lineLimit(1).padding(.horizontal, 8)
            }
        }
    }

    private func caption(_ window: OverviewWindow, height: CGFloat) -> some View {
        let icon = max(4, min(compact ? 14 : 17, height - 3))
        return HStack(spacing: compact ? 4 : 7) {
            Image(nsImage: context.model.icon(for: window)).resizable().frame(width: icon, height: icon)
            if !compact, size.width > 230 {
                Text(window.appName).fontWeight(.semibold).foregroundStyle(BlueprintInk.text)
                    .layoutPriority(1)
            }
            Text(window.displayTitle).foregroundStyle(BlueprintInk.muted)
            Spacer(minLength: 0)
            if !compact, size.width > 250 {
                Text("#\(window.id)").foregroundStyle(BlueprintInk.cyan)
                    .fixedSize()
            }
        }
        .font(BlueprintInk.mono(compact ? 9 : 11))
        .lineLimit(1)
        .padding(.horizontal, size.width < 58 ? 2 : 6)
        .frame(height: height)
        .background(BlueprintInk.strip)
        .overlay(alignment: .top) { BlueprintInk.line.opacity(0.23).frame(height: 1) }
    }
}
