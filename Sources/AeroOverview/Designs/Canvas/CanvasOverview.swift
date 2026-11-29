import SwiftUI

struct CanvasOverview: View {
    let context: OverviewDesignContext
    @ObservedObject var model: OverlayModel

    var body: some View {
        let monitors = model.snapshot?.monitors ?? []
        let local = monitors.first { $0.screenIndex == context.screenIndex }
        let other = monitors.first { $0.screenIndex != context.screenIndex }
        let spaces = monitors.flatMap(\.workspaces)
        VStack(spacing: 16) {
            masthead(spaces)
                .background { TransitionAnchor { context.geometry.header = $0 } }
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(CanvasPaper.gold)
            }
            GeometryReader { area in
                let rail = other != nil && area.size.width >= 1080
                let gutter: CGFloat = 19
                let width = rail ? (area.size.width - 2 * gutter - 1) * 0.72 : area.size.width
                HStack(spacing: gutter) {
                    spread(local, width: width, primary: true)
                        .frame(width: width)
                    if rail, let other {
                        Rectangle().fill(CanvasPaper.rule).frame(width: 1)
                        spread(other, width: max(1, area.size.width - width - 2 * gutter - 1), primary: false)
                    }
                }
            }
            if spaces.contains(where: { $0.windows.isEmpty }) {
                ticker(local: local, others: monitors.filter { $0.screenIndex != context.screenIndex })
            }
            CanvasHUD(detail: false)
        }
        .padding(.horizontal, min(54, max(20, context.screenSize.width * 0.023)))
        .padding(.top, context.topInset + 22).padding(.bottom, context.bottomInset + 14)
        .foregroundStyle(CanvasPaper.ink).environment(\.colorScheme, .dark)
    }

    private func masthead(_ spaces: [OverviewWorkspace]) -> some View {
        let occupied = spaces.filter { !$0.windows.isEmpty }.count
        return HStack(alignment: .firstTextBaseline, spacing: 18) {
            (Text("Aero").font(CanvasPaper.serif(38)) +
             Text("Overview").font(CanvasPaper.serif(38, .regular).italic()).foregroundColor(CanvasPaper.dim))
                .tracking(-1.6)
            Text("ISSUE · CANVAS").tracking(1.2)
            if context.screenSize.width > 900 {
                Text("\(occupied) OCCUPIED  ·  \(spaces.count - occupied) EMPTY  ·  \(spaces.reduce(0) { $0 + $1.windows.count }) WINDOWS")
                    .foregroundStyle(CanvasPaper.dim)
            }
            Spacer()
            if context.screenSize.width > 1250 {
                Text("HJKL / arrows  Select     Workspace key  Jump").foregroundStyle(CanvasPaper.dim)
            }
            CanvasTag(text: "L1 · Overview", ink: CanvasPaper.mint)
            Button { context.close() } label: { CanvasTag(text: "Close ×", ink: CanvasPaper.ink) }
                .buttonStyle(.plain)
        }
        .font(CanvasPaper.mono()).lineLimit(1)
        .padding(.bottom, 13).overlay(alignment: .bottom) { Rectangle().fill(CanvasPaper.rule).frame(height: 1) }
    }

    private func spread(_ monitor: OverviewMonitor?, width: CGFloat, primary: Bool) -> some View {
        let active = monitor?.workspaces.filter { !$0.windows.isEmpty } ?? []
        let number = monitor?.id ?? context.screenIndex + 1
        let rows = Self.spans(active.count, width: width, primary: primary)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("DISPLAY " + String(format: "%02d", number)).fontWeight(.bold)
                if let name = primary ? context.screenName : monitor.flatMap({ screen(for: $0)?.localizedName }) {
                    Text(name.uppercased()).foregroundStyle(CanvasPaper.dim).truncationMode(.tail)
                }
                Spacer(minLength: 0)
                Text("\(active.count) OCCUPIED").foregroundStyle(CanvasPaper.dim)
            }
            .font(CanvasPaper.mono()).tracking(0.7).lineLimit(1)
            if !primary, let monitor { miniDisplay(active, monitor: monitor) }
            GeometryReader { area in
                if active.isEmpty {
                    VStack(spacing: 9) {
                        Image(systemName: "rectangle.on.rectangle.angled").font(.system(size: 32, weight: .light))
                        Text(model.snapshot == nil ? "Loading workspaces…" : "No occupied spaces")
                            .font(CanvasPaper.serif(27, .medium))
                    }
                    .foregroundStyle(CanvasPaper.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(CanvasPaper.rule) }
                } else {
                    let gap: CGFloat = primary ? 16 : 12
                    let height = max(primary ? 184 : 132,
                                     (area.size.height + gap) / CGFloat(max(1, rows.count)) - gap)
                    ScrollViewReader { reader in
                        ScrollView {
                            VStack(spacing: gap) {
                                ForEach(rows.indices, id: \.self) { row in
                                    let spans = rows[row]
                                    let start = rows.prefix(row).reduce(0) { $0 + $1.count }
                                    HStack(spacing: gap) {
                                        ForEach(spans.indices, id: \.self) { col in
                                            let workspace = active[start + col]
                                            let unit = (width + gap) / 12
                                            let size = CGSize(width: max(1, unit * CGFloat(spans[col]) - gap), height: height)
                                            let tile = CanvasPoster(context: context, workspace: workspace, monitor: number,
                                                                    size: size, primary: primary,
                                                                    selected: primary && !model.scrubbing && model.selection == workspace.id)
                                            if primary {
                                                HostedWorkspaceCard(geometry: context.geometry, workspaceID: workspace.id) { tile }
                                                    .frame(width: size.width, height: height).id(workspace.id)
                                            } else {
                                                tile.frame(width: size.width, height: height)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .onChange(of: model.selection, initial: true) { _, id in
                            if primary, !model.scrubbing, let id { reader.scrollTo(id) }
                        }
                        .onChange(of: model.scrubScroll) { _, id in
                            if primary, let id { reader.scrollTo(id) }
                        }
                    }
                }
            }
        }
    }

    private static func spans(_ count: Int, width: CGFloat, primary: Bool) -> [[Int]] {
        guard count > 0 else { return [] }
        if primary, width >= 665 {
            switch count {
            case 1: return [[12]]
            case 2: return [[7, 5]]
            case 3: return [[7, 5], [12]]
            case 4: return [[5, 7], [7, 5]]
            case 5: return [[7, 5], [4, 4, 4]]
            case 6: return [[7, 5], [4, 4, 4], [12]]
            case 7: return [[7, 5], [5, 7], [4, 4, 4]]
            case 8: return [[7, 5], [4, 4, 4], [5, 7], [12]]
            case 9: return [[7, 5], [4, 4, 4], [4, 4, 4], [12]]
            default: break
            }
        }
        let columns = primary ? max(1, min(3, Int(width / 250))) : (count > 3 && width >= 350 ? 2 : 1)
        return stride(from: 0, to: count, by: columns).map { start in
            let n = min(columns, count - start)
            return Array(repeating: 12 / n, count: n)
        }
    }

    private func screen(for monitor: OverviewMonitor) -> NSScreen? {
        NSScreen.screens.indices.contains(monitor.screenIndex) ? NSScreen.screens[monitor.screenIndex] : nil
    }

    private func miniDisplay(_ active: [OverviewWorkspace], monitor: OverviewMonitor) -> some View {
        let displayID = screen(for: monitor)?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        let builtIn = displayID.map { CGDisplayIsBuiltin($0) != 0 } ?? false
        return HStack(spacing: 5) {
            ForEach(active.prefix(5)) { space in
                let accent = CanvasPaper.accent(space.windows.first)
                Button { context.open(.workspace(space.id)) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(space.id).font(CanvasPaper.serif(25)).foregroundStyle(accent)
                        Text(space.windows.first?.appName ?? "").font(CanvasPaper.mono(9)).foregroundStyle(CanvasPaper.dim)
                    }
                    .lineLimit(1).padding(6).frame(maxWidth: .infinity, alignment: .leading)
                    .background(accent.opacity(space.isVisible ? 0.17 : 0.055), in: RoundedRectangle(cornerRadius: 5))
                    .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(space.isVisible ? accent.opacity(0.75) : CanvasPaper.rule) }
                }.buttonStyle(.plain)
            }
            if active.isEmpty { Text("Empty display").font(CanvasPaper.mono()) }
            if active.count > 5 { Text("+\(active.count - 5)").font(CanvasPaper.mono()) }
        }
        .padding(.horizontal, 10).padding(.top, 15).padding(.bottom, 9)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [CanvasPaper.color(0x30272e), CanvasPaper.color(0x252537)],
                                   startPoint: .bottomLeading, endPoint: .topTrailing), in: RoundedRectangle(cornerRadius: 9))
        .overlay(alignment: .top) {
            if builtIn { UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4)
                .fill(CanvasPaper.black).frame(width: 54, height: 8) }
        }
        .padding(6).background(CanvasPaper.black, in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(CanvasPaper.rule) }
    }

    private func ticker(local: OverviewMonitor?, others: [OverviewMonitor]) -> some View {
        let monitors = [local].compactMap { $0 } + others
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("EMPTY SPACES").font(CanvasPaper.mono(11, .bold))
                Text("CLICK OR DROP").font(CanvasPaper.mono(9)).foregroundStyle(CanvasPaper.dim)
            }
            Divider()
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(monitors) { monitor in
                            let empty = monitor.workspaces.filter(\.windows.isEmpty)
                            if !empty.isEmpty {
                                Text("M\(monitor.id)").font(CanvasPaper.mono(10)).foregroundStyle(CanvasPaper.dim)
                                    .padding(.horizontal, 4)
                                ForEach(empty) { space in
                                    let primary = monitor.screenIndex == context.screenIndex
                                    let key = CanvasEmptyKey(context: context, workspace: space,
                                                             selected: primary && model.selection == space.id && !model.scrubbing)
                                    if primary {
                                        HostedWorkspaceCard(geometry: context.geometry, workspaceID: space.id) { key }
                                            .frame(width: CanvasEmptyKey.width(for: space.id), height: 34)
                                            .id(space.id)
                                    } else { key }
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: model.selection, initial: true) { _, id in
                    if !model.scrubbing, let id { reader.scrollTo(id) }
                }
                .onChange(of: model.scrubScroll) { _, id in if let id { reader.scrollTo(id) } }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9).fixedSize(horizontal: false, vertical: true)
        .background(CanvasPaper.surface, in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(CanvasPaper.rule) }
    }
}

private struct CanvasPoster: View {
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let monitor: Int
    let size: CGSize
    let primary: Bool
    let selected: Bool
    @State private var hovered = false

    var body: some View {
        let accent = CanvasPaper.accent(workspace.windows.first)
        let compact = size.width < 300 || size.height < 210
        let pad: CGFloat = compact ? 11 : 19
        let shape = RoundedRectangle(cornerRadius: 17)
        let status = workspace.isFocused ? "Focused" : workspace.isVisible ? "Visible" : "M\(monitor)"
        let glyph = min(primary ? 245 : 156, size.height * 0.68, size.width * 0.43)
        ZStack {
            Button { context.open(.workspace(workspace.id)) } label: {
                shape.fill(CanvasPaper.surface)
                    .overlay {
                        RadialGradient(colors: [accent.opacity(0.17), .clear], center: UnitPoint(x: 0.15, y: 0.72),
                                       startRadius: 0, endRadius: size.width * 0.78).clipShape(shape)
                    }
                    .contentShape(shape)
            }
            .buttonStyle(.plain).accessibilityLabel("Open workspace \(workspace.id)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            Text(workspace.id).font(CanvasPaper.serif(glyph, .black)).tracking(-glyph * 0.055)
                .foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.22)
                .frame(maxWidth: size.width * 0.54, alignment: .leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.leading, pad).padding(.bottom, compact ? 22 : 30)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    CanvasTag(text: status, ink: workspace.isVisible ? CanvasPaper.black : CanvasPaper.dim,
                              fill: workspace.isVisible ? accent : CanvasPaper.black.opacity(0.55))
                    if selected { CanvasTag(text: "Selected", ink: CanvasPaper.black, fill: CanvasPaper.ink) }
                    Spacer(minLength: 0)
                    if workspace.windows.count > 3 {
                        Text("+\(workspace.windows.count - 3)").font(CanvasPaper.mono())
                    }
                }
                Spacer()
                Rectangle().fill(CanvasPaper.rule).frame(height: 1)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(CanvasPaper.apps(workspace.windows)).font(.system(size: compact ? 12 : 15, weight: .semibold))
                    Spacer(minLength: 0)
                    Text(CanvasPaper.count(workspace.windows.count, "window")).font(CanvasPaper.mono(compact ? 9 : 11))
                        .foregroundStyle(CanvasPaper.dim).fixedSize()
                }.lineLimit(1)
            }.padding(pad).allowsHitTesting(false)
            deck
        }
        .foregroundStyle(CanvasPaper.ink)
        .frame(width: size.width, height: size.height).clipShape(shape)
        .overlay { shape.strokeBorder(selected ? CanvasPaper.ink : hovered ? accent : CanvasPaper.rule,
                                     lineWidth: selected ? 2.5 : 1).allowsHitTesting(false) }
        .onHover { hovered = $0 }
        .modifier(CanvasDestination(context: context, id: workspace.id, radius: 17))
    }

    private var deck: some View {
        let windows = Array(workspace.windows.prefix(3))
        let n = windows.count
        let spread = hovered && n > 1
        let width = min(470, size.width * (spread ? 0.74 / CGFloat(n) : 0.55), max(72, (size.height - 77) * 1.8))
        let height = min(size.height * 0.58, width * 0.60)
        let right = min(33, size.width * 0.06)
        return ZStack {
            ForEach(Array(windows.enumerated()), id: \.element.id) { index, window in
                let depth = CGFloat(n - index - 1)
                let angle = spread ? Double(index) - 1 : n == 1 ? -1.5 : 2.5 - Double(depth) * 5
                Button { context.open(.focus(workspace: workspace.id, window: window.id)) } label: {
                    CanvasWindowFace(model: context.model, geometry: context.geometry, window: window, anchorPreview: primary)
                        .frame(width: width, height: height).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("\(window.appName), \(window.displayTitle)")
                .onDrag { windowDragProvider(window.id) }
                .rotationEffect(.degrees(angle))
                .position(x: size.width - right - width / 2 - depth * (spread ? width * 1.02 : width * 0.1),
                          y: size.height * 0.49 + depth * 4)
            }
        }
        .animation(.easeOut(duration: 0.19), value: hovered)
    }
}
