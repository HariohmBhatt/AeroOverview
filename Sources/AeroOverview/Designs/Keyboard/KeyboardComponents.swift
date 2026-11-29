import AppKit
import SwiftUI

extension KeyboardDesign {
    /// A small key cap, used for every shortcut in the pane, the action bar, and the footer.
    struct KeyCap: View {
        let text: String
        let s: CGFloat
        var size: CGFloat = 21
        var dimmed = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 4 * s, style: .continuous)
            Text(text)
                .font(.system(size: 11 * s, weight: .semibold, design: mono))
                .foregroundStyle(dimmed ? Palette.text2 : hex(0xf2f4f7))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 4 * s)
                .frame(minWidth: size * s, minHeight: size * s)
                .background {
                    ZStack {
                        shape.fill(hex(0x0a0b0d)).offset(y: 2 * s)
                        shape.fill(hex(0x292e37))
                        shape.strokeBorder(hex(0x485362), lineWidth: 1)
                    }
                }
                .padding(.bottom, 2 * s)
        }
    }

    /// The large key cap at the top of the pane, striped in its display's colour.
    struct BigCap: View {
        let label: String
        let color: Color
        let s: CGFloat

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 12 * s, style: .continuous)
            Text(label)
                .font(.system(size: (label.count > 2 ? 18 : 32) * s, weight: .semibold, design: mono))
                .foregroundStyle(hex(0xf3f5f9))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 6 * s)
                .frame(width: 60 * s, height: 62 * s)
                .background {
                    ZStack {
                        shape.fill(Palette.keyBase).offset(y: 4 * s)
                        shape.fill(LinearGradient(colors: [hex(0x2a2f38), hex(0x1d2027)], startPoint: .top, endPoint: .bottom))
                        shape.strokeBorder(hex(0x3a404c), lineWidth: 1)
                    }
                }
                .overlay(alignment: .bottom) {
                    Capsule().fill(color).frame(height: 2 * s).padding(.horizontal, 12 * s).padding(.bottom, 6 * s)
                }
                .padding(.bottom, 4 * s)
        }
    }

    /// Four white corner brackets: where a tap will go.
    struct Brackets: Shape {
        var length: CGFloat
        var radius: CGFloat

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let l = min(length, rect.width / 2, rect.height / 2)
            let r = min(radius, l)
            let corners: [(CGPoint, CGFloat, CGFloat)] = [
                (CGPoint(x: rect.minX, y: rect.minY), 1, 1), (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
                (CGPoint(x: rect.minX, y: rect.maxY), 1, -1), (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1),
            ]
            for (corner, dx, dy) in corners {
                path.move(to: CGPoint(x: corner.x, y: corner.y + dy * l))
                path.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * r))
                path.addQuadCurve(to: CGPoint(x: corner.x + dx * r, y: corner.y), control: corner)
                path.addLine(to: CGPoint(x: corner.x + dx * l, y: corner.y))
            }
            return path
        }
    }

    struct SelectionBrackets: View {
        let s: CGFloat
        var length: CGFloat = 18

        var body: some View {
            Brackets(length: length * s, radius: 6 * s)
                .stroke(.white, style: StrokeStyle(lineWidth: 2.5 * s, lineCap: .round, lineJoin: .round))
                .shadow(color: .white.opacity(0.5), radius: 5 * s)
                .allowsHitTesting(false)
        }
    }

    /// Diagonal stripes for reserved keys and empty previews (the mockup's repeating-linear-gradient).
    struct Hatch: View {
        let stripe: CGFloat
        var light = hex(0x0f1114)
        var dark = hex(0x0c0e10)

        var body: some View {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(dark))
                var path = Path()
                var x = -size.height
                while x < size.width {
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x + size.height, y: 0))
                    x += stripe * 2.83
                }
                context.stroke(path, with: .color(light), lineWidth: stripe)
            }
        }
    }

    struct PaneBackground: View {
        let s: CGFloat

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 18 * s, style: .continuous)
            shape.fill(LinearGradient(colors: [Palette.paneTop, Palette.paneBottom], startPoint: .top, endPoint: .bottom))
                .overlay { shape.strokeBorder(Palette.paneBorder, lineWidth: 1) }
                .overlay(alignment: .top) {
                    shape.strokeBorder(.white.opacity(0.04), lineWidth: 1).mask(alignment: .top) {
                        Rectangle().frame(height: 2)
                    }
                }
        }
    }

    /// Workspace title, its display, and its window count, with the big cap.
    struct PaneHead<Trailing: View>: View {
        let label: String
        let title: String
        let display: DisplayInfo?
        let detail: String
        let s: CGFloat
        @ViewBuilder var trailing: () -> Trailing

        private var meta: Text {
            guard let display else { return Text(detail) }
            return Text(display.short).foregroundColor(display.color) + Text(" · \(display.name) · \(detail)")
        }

        var body: some View {
            HStack(spacing: 14 * s) {
                BigCap(label: label, color: display?.color ?? Palette.dim, s: s)
                VStack(alignment: .leading, spacing: 5 * s) {
                    Text(title)
                        .font(.system(size: 21 * s, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                    meta
                        .font(.system(size: 12 * s, design: mono))
                        .foregroundColor(Palette.text2)
                }
                .lineLimit(1)
                Spacer(minLength: 8 * s)
                trailing()
            }
        }
    }

    /// The command line and the gesture hint. Only this view observes the echo state.
    struct Footer: View {
        @ObservedObject var echo: Echo
        let fallback: EchoLine?
        let hud: String
        let message: String?
        let s: CGFloat

        var body: some View {
            HStack(spacing: 18 * s) {
                if let line = echo.hover ?? echo.last ?? fallback {
                    HStack(spacing: 0) {
                        Text("❯").foregroundStyle(Palette.m1).padding(.trailing, 8 * s)
                        if !line.command.isEmpty {
                            Text(line.command).foregroundStyle(Palette.text).layoutPriority(1)
                        }
                        if !line.note.isEmpty {
                            Text((line.command.isEmpty ? "# " : "   # ") + line.note).foregroundStyle(Palette.text2)
                        }
                    }
                    .font(.system(size: 13 * s, design: mono))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 10 * s)
                    .padding(.vertical, 7 * s)
                    .background(hex(0x11141b, 0.91), in: RoundedRectangle(cornerRadius: 8 * s, style: .continuous))
                }
                if let message {
                    Text(message)
                        .font(.system(size: 12 * s, design: mono))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 0)
                Text(hud)
                    .font(.system(size: 13 * s, design: mono))
                    .foregroundStyle(hex(0xe0e5ed))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 11 * s)
                    .padding(.vertical, 6 * s)
                    .background(hex(0x141820, 0.93), in: Capsule())
                    .overlay { Capsule().strokeBorder(hex(0x444c59), lineWidth: 1) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .top) { Rectangle().fill(Palette.rule).frame(height: 1) }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Window tiles

extension KeyboardDesign {
    /// Tile boxes in unit coordinates, matching the mockup's `layout(n)` and floating spread.
    static func tileFrames(_ windows: [OverviewWindow], in size: CGSize,
                           desktop: [UInt32: DesktopWindow], inset: CGFloat) -> [UInt32: CGRect] {
        var frames: [UInt32: CGRect] = [:]
        let tiled = windows.filter { !$0.isFloating }
        let floating = windows.filter(\.isFloating)
        let boxes = patternBoxes(tiled.count)
        for (window, box) in zip(tiled, boxes) { frames[window.id] = box }
        for (index, window) in floating.enumerated() {
            if floating.count == 1 {
                frames[window.id] = CGRect(x: 0.09, y: 0.08, width: 0.82, height: 0.8)
            } else {
                let spread = CGFloat(index) / CGFloat(floating.count - 1)
                frames[window.id] = CGRect(x: 0.05 + 0.31 * spread, y: 0.08 + 0.26 * spread, width: 0.58, height: 0.61)
            }
        }
        let measured = windows.compactMap { desktop[$0.id]?.bounds }
        let tiledMeasured = tiled.compactMap { desktop[$0.id]?.bounds }
        let union = (tiledMeasured.isEmpty ? measured : tiledMeasured).reduce(CGRect.null) { $0.union($1) }
        var result: [UInt32: CGRect] = [:]
        for window in windows {
            var rect: CGRect
            if !union.isNull, union.width > 0, union.height > 0, let bounds = desktop[window.id]?.bounds {
                rect = CGRect(x: (bounds.minX - union.minX) / union.width, y: (bounds.minY - union.minY) / union.height,
                              width: bounds.width / union.width, height: bounds.height / union.height)
                    .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                if rect.isNull || rect.width < 0.05 || rect.height < 0.05 { rect = frames[window.id] ?? .zero }
            } else {
                rect = frames[window.id] ?? .zero
            }
            let scaled = CGRect(x: rect.minX * size.width, y: rect.minY * size.height,
                                width: rect.width * size.width, height: rect.height * size.height)
            result[window.id] = scaled.insetBy(dx: min(inset, scaled.width / 4), dy: min(inset, scaled.height / 4))
        }
        return result
    }

    static func patternBoxes(_ count: Int) -> [CGRect] {
        switch count {
        case 0: return []
        case 1: return [CGRect(x: 0, y: 0, width: 1, height: 1)]
        case 2: return [CGRect(x: 0, y: 0, width: 0.5, height: 1), CGRect(x: 0.5, y: 0, width: 0.5, height: 1)]
        case 3: return [CGRect(x: 0, y: 0, width: 0.5, height: 1), CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
                        CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)]
        case 4: return [CGRect(x: 0, y: 0, width: 0.5, height: 0.5), CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
                        CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5), CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)]
        case 5: return [CGRect(x: 0, y: 0, width: 0.5, height: 1), CGRect(x: 0.5, y: 0, width: 0.25, height: 0.5),
                        CGRect(x: 0.75, y: 0, width: 0.25, height: 0.5), CGRect(x: 0.5, y: 0.5, width: 0.25, height: 0.5),
                        CGRect(x: 0.75, y: 0.5, width: 0.25, height: 0.5)]
        default:
            let columns = Int(ceil(sqrt(Double(count))))
            let rows = (count + columns - 1) / columns
            return (0..<count).map { index in
                CGRect(x: CGFloat(index % columns) / CGFloat(columns), y: CGFloat(index / columns) / CGFloat(rows),
                       width: 1 / CGFloat(columns), height: 1 / CGFloat(rows))
            }
        }
    }

    /// The miniature workspace: real thumbnails when cached, otherwise the app icon on a window-coloured tile.
    struct WindowTiles: View {
        @ObservedObject var model: OverlayModel
        let workspace: OverviewWorkspace
        let size: CGSize
        let s: CGFloat
        let corner: CGFloat
        var flags = false
        var register: TransitionGeometry?
        let open: (AeroSpaceClient.Action) -> Void
        let echo: Echo

        var body: some View {
            let desktop = workspace.isVisible ? model.desktopFrames : [:]
            let frames = KeyboardDesign.tileFrames(workspace.windows, in: size, desktop: desktop, inset: max(1, corner * 0.6))
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: corner + 2, style: .continuous)
                    .fill(.black.opacity(0.35))
                    .overlay {
                        RoundedRectangle(cornerRadius: corner + 2, style: .continuous).strokeBorder(.white.opacity(0.05))
                    }
                ForEach(workspace.windows) { window in
                    if let frame = frames[window.id], frame.width > 1, frame.height > 1 {
                        tile(window, frame: frame)
                            .zIndex(window.isFloating ? 2 : window.isFullscreen == true ? 3 : 0)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
        }

        private func tile(_ window: OverviewWindow, frame: CGRect) -> some View {
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
            let line = KeyboardDesign.line("focus:\(window.id)", .focus(workspace: workspace.id, window: window.id),
                                           note: "\(window.appName) · click to focus")
            return Button {
                open(.focus(workspace: workspace.id, window: window.id))
            } label: {
                ZStack {
                    Palette.window
                    if let thumbnail = model.thumbnail(for: window.id) {
                        Image(decorative: thumbnail, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: frame.width, height: frame.height)
                    } else {
                        Image(nsImage: model.icon(for: window))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: min(frame.width, frame.height) * 0.56, height: min(frame.width, frame.height) * 0.56)
                    }
                }
                .frame(width: frame.width, height: frame.height)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.white.opacity(window.isFloating ? 0.22 : 0.1), lineWidth: max(0.5, s * 0.6)) }
                .overlay(alignment: .topTrailing) {
                    if flags, window.isFloating || window.isFullscreen == true, frame.width > 90 * s {
                        FlagBadge(text: [window.isFloating ? "Floating" : nil, window.isFullscreen == true ? "Fullscreen" : nil]
                            .compactMap { $0 }.joined(separator: " · "), s: s * 0.9)
                            .padding(5 * s)
                    }
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .keyboardAnchor(register.map { geometry in { geometry.previews.setObject($0, forKey: NSNumber(value: window.id)) } })
            .onHover { echo.hover(line, active: $0) }
            .keyboardHelp("\(window.appName) — \(window.displayTitle)")
            .accessibilityLabel("\(window.appName), \(window.displayTitle)")
            .keyboardDrag(window.id) { Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48) }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
        }
    }

    struct FlagBadge: View {
        let text: String
        let s: CGFloat

        var body: some View {
            Text(text)
                .font(.system(size: 10 * s, weight: .semibold, design: mono))
                .foregroundStyle(Palette.floatingText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6 * s)
                .padding(.vertical, 4 * s)
                .background(hex(0x22242c), in: RoundedRectangle(cornerRadius: 4 * s))
                .overlay { RoundedRectangle(cornerRadius: 4 * s).strokeBorder(hex(0x55515d), lineWidth: 1) }
                .allowsHitTesting(false)
        }
    }
}

// MARK: - App groups

extension KeyboardDesign {
    /// Windows grouped by app: icon, name, count, then a chip per window.
    struct AppGroups: View {
        @ObservedObject var model: OverlayModel
        let entries: [WorkspaceWindow]
        let current: UInt32?
        let acrossWorkspaces: Bool
        let maxRows: Int
        let maxChips: Int
        let s: CGFloat
        let lineFor: (WorkspaceWindow) -> EchoLine
        let echo: Echo
        let choose: (WorkspaceWindow) -> Void

        var body: some View {
            let groups = Self.groups(entries)
            let shown = groups.prefix(max(1, groups.count > maxRows ? maxRows - 1 : maxRows))
            VStack(alignment: .leading, spacing: 6 * s) {
                ForEach(shown, id: \.key) { group in
                    row(group.items)
                }
                if groups.count > shown.count {
                    Text("+ \(groups.count - shown.count) more apps")
                        .font(.system(size: 11 * s, design: mono))
                        .foregroundStyle(Palette.dim)
                }
            }
        }

        static func groups(_ entries: [WorkspaceWindow]) -> [(key: String, items: [WorkspaceWindow])] {
            var order: [String] = []
            var map: [String: [WorkspaceWindow]] = [:]
            for entry in entries {
                let key = entry.window.bundleID ?? entry.window.appName
                if map[key] == nil { order.append(key) }
                map[key, default: []].append(entry)
            }
            return order.map { ($0, map[$0] ?? []) }
        }

        private func row(_ items: [WorkspaceWindow]) -> some View {
            let first = items[0].window
            let chips = items.prefix(maxChips)
            return HStack(spacing: 6 * s) {
                Image(nsImage: model.icon(for: first)).resizable().interpolation(.high)
                    .frame(width: 20 * s, height: 20 * s)
                Text(first.appName)
                    .font(.system(size: 12 * s, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .fixedSize()
                Text("\(items.count)")
                    .font(.system(size: 11 * s, design: mono))
                    .foregroundStyle(Palette.text2)
                HStack(spacing: 4 * s) {
                    ForEach(Array(chips), id: \.id) { entry in
                        Chip(title: (acrossWorkspaces ? entry.workspace + " · " : "") + entry.window.displayTitle,
                             current: entry.id == current, s: s, line: lineFor(entry), echo: echo) { choose(entry) }
                    }
                    if items.count > chips.count {
                        Text("+\(items.count - chips.count)")
                            .font(.system(size: 11 * s, design: mono))
                            .foregroundStyle(Palette.dim)
                            .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
            }
            .frame(height: 24 * s)
        }
    }

    struct Chip: View {
        let title: String
        let current: Bool
        let s: CGFloat
        let line: EchoLine
        let echo: Echo
        let action: () -> Void
        @State private var hovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 7 * s, style: .continuous)
            Button(action: action) {
                Text(title)
                    .font(.system(size: 11 * s))
                    .foregroundStyle(current ? .white : Palette.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 200 * s, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8 * s)
                    .padding(.vertical, 4 * s)
                    .background(current ? hex(0x313744) : hovered ? Palette.controlHover : Palette.control, in: shape)
                    .overlay { shape.strokeBorder(current ? hex(0x798595) : hovered ? Palette.controlHoverBorder : Palette.rule) }
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .onHover { hovered = $0; echo.hover(line, active: $0) }
            .keyboardHelp(title)
        }
    }
}
