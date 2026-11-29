import AppKit
import SwiftUI

// MARK: - L1 overview

extension KeyboardDesign {
    struct OverviewView: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        @State private var echo = Echo()
        @State private var filter: Int?

        var body: some View {
            let map = KeyMap(snapshot: model.snapshot)
            let metrics = Metrics(size: context.screenSize, top: context.topInset, bottom: context.bottomInset,
                                  rows: map.rowCount)
            let displays = KeyboardDesign.displays(model.snapshot, context: context)
            let workspaces = model.snapshot?.workspaces ?? []
            let selected = workspaces.first { $0.id == model.selection } ?? workspaces.first(where: \.isFocused)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: context.close)
                    .accessibilityHidden(true)

                HeaderBar(model: model, displays: displays, filter: $filter, s: metrics.s)
                    .frame(width: metrics.header.width, height: metrics.header.height)
                    .keyboardAnchor { context.geometry.header = $0 }
                    .position(x: metrics.header.midX, y: metrics.header.midY)

                KeyboardMapView(context: context, model: model, map: map, metrics: metrics, displays: displays,
                                filter: filter, echo: echo)
                    .frame(width: metrics.keyboard.width, height: metrics.keyboard.height)
                    .position(x: metrics.keyboard.midX, y: metrics.keyboard.midY)

                SummaryPane(context: context, model: model, workspace: selected,
                            display: selected.flatMap { workspace in
                                displays[model.snapshot?.monitors.first { $0.workspaces.contains { $0.id == workspace.id } }?
                                    .screenIndex ?? -1]
                            },
                            metrics: metrics, echo: echo)
                    .frame(width: metrics.pane.width, height: metrics.pane.height)
                    .position(x: metrics.pane.midX, y: metrics.pane.midY)

                if let legend = metrics.legend {
                    Legend(s: metrics.s)
                        .frame(width: legend.width, height: legend.height, alignment: .topLeading)
                        .position(x: legend.midX, y: legend.midY)
                }

                Footer(echo: echo,
                       fallback: selected.map {
                           KeyboardDesign.line("go:" + $0.id, .workspace($0.id), note: "⏎ or four-finger tap goes here")
                       },
                       hud: "Overview · ← → workspaces · tap to go\(selected.map { " to " + $0.id } ?? "") · ↓ cancel",
                       message: model.message, s: max(0.85, metrics.s))
                    .frame(width: metrics.footer.width, height: metrics.footer.height)
                    .position(x: metrics.footer.midX, y: metrics.footer.midY)
            }
            .frame(width: context.screenSize.width, height: context.screenSize.height, alignment: .topLeading)
            .environment(\.colorScheme, .dark)
        }
    }

    // MARK: Header

    struct HeaderBar: View {
        @ObservedObject var model: OverlayModel
        let displays: [Int: DisplayInfo]
        @Binding var filter: Int?
        let s: CGFloat

        var body: some View {
            let monitors = model.snapshot?.monitors ?? []
            let all = monitors.flatMap(\.workspaces)
            let windows = all.reduce(0) { $0 + $1.windows.count }
            let occupied = all.filter { !$0.windows.isEmpty }.count
            let t = max(0.85, min(1.25, s))
            HStack(spacing: 22 * t) {
                (Text("aero").foregroundColor(Palette.text) + Text("/overview").foregroundColor(Palette.dim))
                    .font(.system(size: 17 * t, weight: .semibold, design: mono))
                    .fixedSize()
                ForEach(monitors) { monitor in
                    if let display = displays[monitor.screenIndex] {
                        chip(monitor, display: display, t: t)
                    }
                }
                Spacer(minLength: 0)
                (Text("\(windows)").foregroundColor(Palette.text).fontWeight(.semibold)
                    + Text(" windows · ").foregroundColor(Palette.dim)
                    + Text("\(occupied)").foregroundColor(Palette.text).fontWeight(.semibold)
                    + Text("/\(all.count) workspaces occupied").foregroundColor(Palette.dim))
                    .font(.system(size: 12.5 * t, design: mono))
                    .lineLimit(1)
            }
        }

        private func chip(_ monitor: OverviewMonitor, display: DisplayInfo, t: CGFloat) -> some View {
            let used = monitor.workspaces.filter { !$0.windows.isEmpty }.count
            let visible = monitor.workspaces.first(where: \.isVisible)
            let focused = monitor.workspaces.contains(where: \.isFocused)
            let on = filter == monitor.screenIndex
            let shape = RoundedRectangle(cornerRadius: 10 * t, style: .continuous)
            return Button {
                filter = on ? nil : monitor.screenIndex
            } label: {
                HStack(spacing: 10 * t) {
                    Capsule().fill(display.color).frame(width: 4 * t, height: 20 * t)
                    Text(display.short).fontWeight(.semibold).foregroundStyle(Palette.text)
                    Text(display.name).lineLimit(1)
                    Text("\(used)/\(monitor.workspaces.count) used")
                    if let visible {
                        HStack(spacing: 5 * t) {
                            Text("▣").foregroundStyle(display.color)
                            KeyCap(text: visible.id, s: t * 0.95)
                        }
                    }
                    if focused { Text("● focus").foregroundStyle(display.color) }
                }
                .font(.system(size: 12.5 * t, design: mono))
                .foregroundStyle(Palette.text2)
                .fixedSize()
                .padding(.leading, 12 * t)
                .padding(.trailing, 14 * t)
                .frame(height: 40 * t)
                .background(on ? hex(0x20232a, 0.9) : hex(0x14161b, 0.6), in: shape)
                .overlay { shape.strokeBorder(on ? display.color : Palette.line, lineWidth: 1) }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .keyboardHelp(on ? "Show every display's keys" : "Dim the other displays' keys")
            .accessibilityLabel("\(display.short) \(display.name)")
        }
    }

    // MARK: Keyboard

    struct KeyboardMapView: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let map: KeyMap
        let metrics: Metrics
        let displays: [Int: DisplayInfo]
        let filter: Int?
        let echo: Echo

        var body: some View {
            let selection = KeyboardDesign.selection(model)
            ZStack(alignment: .topLeading) {
                ForEach(map.keys) { key in
                    let frame = metrics.frame(row: key.row, column: key.column)
                    Group {
                        if let workspace = key.workspace, let screen = key.screenIndex {
                            KeySlot(context: context, model: model, workspace: workspace, label: key.label,
                                    display: displays[screen], metrics: metrics,
                                    owned: screen == context.screenIndex,
                                    faded: filter.map { $0 != screen } ?? false, echo: echo)
                        } else {
                            ReservedKey(label: key.label, metrics: metrics)
                        }
                    }
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .zIndex(key.workspace?.id == selection ? 1 : 0)
                }
                ForEach(KeyMap.Modifier.allCases, id: \.self) { modifier in
                    let frame = metrics.frame(row: modifier.row, column: modifier.column, width: modifier.width)
                    ModifierKey(modifier: modifier, metrics: metrics, echo: echo, selection: selection) {
                        switch modifier {
                        case .tab: context.open(.backAndForth)
                        case .enter: if let selection { context.open(.workspace(selection)) }
                        case .esc: context.close()
                        case .shift: break
                        }
                    }
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                }
            }
        }
    }

    /// One workspace key. The face lives in a layer-backed host for the transition; rings, glow, and brackets sit
    /// outside it so they can extend past the key without clipping.
    struct KeySlot: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let workspace: OverviewWorkspace
        let label: String
        let display: DisplayInfo?
        let metrics: Metrics
        let owned: Bool
        let faded: Bool
        let echo: Echo
        @State private var dropTarget = false

        var body: some View {
            let s = metrics.s
            let color = display?.color ?? Palette.m1
            let inset = workspace.windows.isEmpty ? metrics.keyWidth * 0.04 : 0
            let selected = model.selection == workspace.id && !model.scrubbing
            let radius = 12 * s
            ZStack {
                if workspace.isFocused {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(color.opacity(0.4))
                        .padding(inset + 6 * s)
                        .shadow(color: color.opacity(0.9), radius: 20 * s)
                }
                face
            }
            .overlay {
                if dropTarget {
                    RoundedRectangle(cornerRadius: radius + 4 * s, style: .continuous)
                        .strokeBorder(.white, style: StrokeStyle(lineWidth: 2 * s, dash: [6 * s, 4 * s]))
                        .padding(inset - 4 * s)
                } else if workspace.isVisible || workspace.isFocused {
                    RoundedRectangle(cornerRadius: radius + 4 * s, style: .continuous)
                        .strokeBorder(color, lineWidth: (workspace.isFocused ? 2 : 1.5) * s)
                        .padding(inset - 4 * s)
                }
            }
            .overlay {
                if selected { SelectionBrackets(s: s).padding(inset - 9 * s) }
            }
            .opacity(faded ? 0.22 : owned ? 1 : 0.4)
            .keyboardDrop($dropTarget, model: model) { context.move($0, workspace.id) }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }

        @ViewBuilder private var face: some View {
            let content = KeyFace(context: context, model: model, workspace: workspace, label: label, display: display,
                                  metrics: metrics, registers: owned, echo: echo)
            if owned && !KeyboardDesign.snapshotMode {
                HostedWorkspaceCard(geometry: context.geometry, workspaceID: workspace.id) { content }
                    .frame(width: metrics.keyWidth, height: metrics.keyHeight)
            } else {
                content
            }
        }
    }

    struct KeyFace: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let workspace: OverviewWorkspace
        let label: String
        let display: DisplayInfo?
        let metrics: Metrics
        let registers: Bool
        let echo: Echo
        @State private var hovered = false

        var body: some View {
            let s = metrics.s
            let occupied = !workspace.windows.isEmpty
            let inset = occupied ? 0 : metrics.keyWidth * 0.04
            let shape = RoundedRectangle(cornerRadius: 12 * s, style: .continuous)
            let color = display?.color ?? Palette.m1
            let line = KeyboardDesign.line("ws:" + workspace.id, .workspace(workspace.id),
                                           note: occupied ? "click to switch" : "empty · switch or drop a window")
            ZStack(alignment: .topLeading) {
                Button {
                    context.open(.workspace(workspace.id))
                } label: {
                    shape.fill(LinearGradient(
                        colors: occupied ? [hovered ? Palette.keyHoverTop : Palette.keyTop, Palette.keyBottom]
                            : [hovered ? Palette.emptyHoverTop : Palette.emptyTop, Palette.emptyBottom],
                        startPoint: .top, endPoint: .bottom))
                    .overlay { shape.strokeBorder(occupied ? Palette.keyBorder : Palette.emptyBorder, lineWidth: 1) }
                    .overlay(alignment: .top) {
                        shape.inset(by: 1).stroke(.white.opacity(occupied ? 0.08 : 0.025), lineWidth: 1)
                            .mask(alignment: .top) { Rectangle().frame(height: 3 * s) }
                    }
                    .contentShape(shape)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Workspace \(workspace.id), \(workspace.windows.count) window\(workspace.windows.count == 1 ? "" : "s")")
                .accessibilityValue(workspace.isFocused ? "Focused" : workspace.isVisible ? "Visible" : "")

                content(occupied: occupied, color: color, s: s, inset: inset)
                    .padding(EdgeInsets(top: 10 * s, leading: 10 * s, bottom: 12 * s, trailing: 10 * s))

                Capsule()
                    .fill(color.opacity(occupied ? 0.6 : 0.22))
                    .frame(height: 2 * s)
                    .padding(.horizontal, 12 * s)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 5 * s)
                    .allowsHitTesting(false)
            }
            .background {
                shape.fill(Palette.keyBase).offset(y: (occupied ? 4 : 2) * s)
            }
            .padding(inset)
            .frame(width: metrics.keyWidth, height: metrics.keyHeight)
            .onHover { inside in
                hovered = inside
                echo.hover(line, active: inside)
            }
            .keyboardHelp(workspace.windows.isEmpty ? "Workspace \(workspace.id) — empty" : "Workspace \(workspace.id)")
        }

        private func content(occupied: Bool, color: Color, s: CGFloat, inset: CGFloat) -> some View {
            let inner = metrics.keyWidth - 20 * s - 2 * inset
            let aspect = display?.aspect ?? 1.6
            let miniHeight = min(inner / aspect, metrics.keyHeight - 82 * s)
            return VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 2 * s) {
                    Text(label)
                        .font(.system(size: (label.count > 2 ? 17 : 27) * s, weight: occupied ? .semibold : .medium, design: mono))
                        .foregroundStyle(occupied ? hex(0xf3f5f9) : hovered ? hex(0x8d94a0) : hex(0x4b515c))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 3 * s) {
                        Text(display?.short ?? "")
                            .foregroundStyle(color.opacity(occupied ? 0.75 : 0.35))
                        if workspace.isFocused {
                            Text("FOCUS")
                                .font(.system(size: 8.5 * s, weight: .bold, design: mono))
                                .foregroundStyle(hex(0x0b0c0f))
                                .padding(.horizontal, 4 * s).padding(.vertical, 2 * s)
                                .background(color, in: RoundedRectangle(cornerRadius: 3 * s))
                        } else if workspace.isVisible {
                            Text("▣ ON").font(.system(size: 9 * s, weight: .semibold, design: mono)).foregroundStyle(color)
                        }
                    }
                    .font(.system(size: 9.5 * s, weight: .semibold, design: mono))
                    .tracking(0.5 * s)
                }
                .frame(height: 30 * s, alignment: .top)
                .allowsHitTesting(false)

                if occupied {
                    WindowTiles(model: model, workspace: workspace, size: CGSize(width: inner, height: miniHeight), s: s,
                                corner: 2.5 * s, register: registers ? context.geometry : nil, open: context.open, echo: echo)
                        .padding(.top, 6 * s)
                    appLine(s: s)
                        .padding(.top, 7 * s)
                        .allowsHitTesting(false)
                } else {
                    Spacer(minLength: 0)
                    let selected = model.selection == workspace.id
                    Text(workspace.isVisible ? "on screen · empty" : "empty")
                        .font(.system(size: 10 * s, design: mono))
                        .foregroundStyle(hex(0x5a606b))
                        .lineLimit(1)
                        .opacity(hovered || selected || workspace.isVisible ? 1 : 0)
                        .padding(.bottom, 2 * s)
                        .allowsHitTesting(false)
                }
            }
        }

        private func appLine(s: CGFloat) -> some View {
            let windows = workspace.windows
            var seen = Set<String>()
            let apps = windows.filter { seen.insert($0.bundleID ?? $0.appName).inserted }
            let name = windows.count == 1 ? windows[0].appName.lowercased()
                : apps.count == 1 ? "\(apps[0].appName.lowercased()) ×\(windows.count)" : "×\(windows.count)"
            return HStack(spacing: 4 * s) {
                ForEach(apps.prefix(3)) { window in
                    Image(nsImage: model.icon(for: window)).resizable().interpolation(.high)
                        .frame(width: 15 * s, height: 15 * s)
                }
                Text(name)
                    .font(.system(size: 10.5 * s, weight: .medium, design: mono))
                    .foregroundStyle(Palette.text2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 2 * s)
            }
            .frame(height: 15 * s)
        }
    }

    /// A key with no workspace: H J K L move the selection, the rest are blank.
    struct ReservedKey: View {
        let label: String
        let metrics: Metrics
        var compact = false

        var body: some View {
            let s = metrics.s
            let shape = RoundedRectangle(cornerRadius: (compact ? 6 : 12) * s, style: .continuous)
            let hint = KeyMap.reserved[label]
            Hatch(stripe: (compact ? 3 : 3.6) * s)
                .clipShape(shape)
                .overlay { shape.strokeBorder(hex(0x1e2127), style: StrokeStyle(lineWidth: 1, dash: [4 * s, 3 * s])) }
                .overlay(alignment: .topLeading) {
                    Text(label)
                        .font(.system(size: (compact ? 13 : 27) * s, weight: .medium, design: mono))
                        .foregroundStyle(hex(0x30343c))
                        .padding((compact ? 5 : 10) * s)
                }
                .overlay {
                    if !compact {
                        VStack(spacing: 0) {
                            Text(hint?.glyph ?? "—")
                                .font(.system(size: 26 * s, design: mono))
                                .foregroundStyle(hex(0x4a505a))
                                .padding(.top, 56 * s)
                            Spacer()
                            Text(hint?.caption ?? "no workspace")
                                .font(.system(size: 10 * s, design: mono))
                                .foregroundStyle(hex(0x3a3f47))
                                .tracking(0.4 * s)
                                .padding(.bottom, 16 * s)
                        }
                    }
                }
                .scaleEffect(compact ? 1 : 0.92)
                .accessibilityHidden(true)
        }
    }

    struct ModifierKey: View {
        let modifier: KeyMap.Modifier
        let metrics: Metrics
        let echo: Echo
        let selection: String?
        let action: () -> Void
        @State private var hovered = false

        var body: some View {
            let s = metrics.s
            let shape = RoundedRectangle(cornerRadius: 12 * s, style: .continuous)
            let caption: String
            let line: EchoLine?
            switch modifier {
            case .tab:
                caption = "last workspace"
                line = KeyboardDesign.line("mod:tab", .backAndForth, note: "⇥ back-and-forth")
            case .enter:
                caption = "go"
                line = selection.map { KeyboardDesign.line("mod:enter", .workspace($0), note: "⏎ go") }
            case .shift:
                caption = "send\nwindow"
                line = EchoLine(id: "mod:shift", command: "", note: "in workspace detail, ⇧ + a workspace key sends the window")
            case .esc:
                caption = "cancel overview"
                line = EchoLine(id: "mod:esc", command: "", note: "esc or four-finger ↓ returns to the desktop")
            }
            return Button(action: action) {
                Group {
                    if modifier == .tab {
                        VStack(spacing: 8 * s) {
                            Text("⇥").font(.system(size: 17 * s, weight: .medium, design: mono)).foregroundStyle(hex(0xa6adb9))
                            Text(caption)
                                .font(.system(size: 10.5 * s, design: mono))
                                .fixedSize()
                                .rotationEffect(.degrees(-90))
                                .frame(width: 14 * s, height: 96 * s)
                                .foregroundStyle(hovered ? hex(0x8d94a0) : hex(0x5c636e))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.vertical, 12 * s)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(modifier.glyph).font(.system(size: 20 * s, weight: .medium, design: mono))
                                .foregroundStyle(hex(0xa6adb9))
                            Spacer(minLength: 0)
                            Text(caption)
                                .font(.system(size: 10.5 * s, design: mono))
                                .lineSpacing(2 * s)
                                .foregroundStyle(hovered ? hex(0x8d94a0) : hex(0x5c636e))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(12 * s)
                    }
                }
                .background {
                    ZStack {
                        shape.fill(hex(0x08090b)).offset(y: 3 * s)
                        shape.fill(LinearGradient(colors: hovered ? [hex(0x1d2026), hex(0x16181c)] : [hex(0x17191e), hex(0x131519)],
                                                  startPoint: .top, endPoint: .bottom))
                        shape.strokeBorder(hex(0x23262d), lineWidth: 1)
                    }
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .disabled(modifier == .shift)
            .onHover { inside in
                hovered = inside
                echo.hover(line, active: inside)
            }
            .accessibilityLabel(caption.replacingOccurrences(of: "\n", with: " "))
        }
    }

    // MARK: Pane

    struct SummaryPane: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let workspace: OverviewWorkspace?
        let display: DisplayInfo?
        let metrics: Metrics
        let echo: Echo

        var body: some View {
            let s = max(0.82, min(1.3, metrics.s))
            let pad = 18 * s
            Group {
                if let workspace {
                    if metrics.side {
                        vertical(workspace, s: s, pad: pad)
                    } else {
                        horizontal(workspace, s: s, pad: pad)
                    }
                } else {
                    Text(model.snapshot == nil && model.message == nil ? "Loading workspaces…" : "No workspaces")
                        .font(.system(size: 14 * s, design: mono))
                        .foregroundStyle(Palette.text2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(pad)
            .frame(width: metrics.pane.width, height: metrics.pane.height, alignment: .topLeading)
            .background { PaneBackground(s: s) }
        }

        private func head(_ workspace: OverviewWorkspace, s: CGFloat) -> some View {
            let count = workspace.windows.count
            return PaneHead(label: workspace.id, title: "Workspace \(workspace.id)", display: display,
                            detail: "\(count) window\(count == 1 ? "" : "s")", s: s) { EmptyView() }
        }

        private func vertical(_ workspace: OverviewWorkspace, s: CGFloat, pad: CGFloat) -> some View {
            let inner = metrics.pane.width - 2 * pad
            let aspect = display?.aspect ?? 1.6
            let previewHeight = workspace.windows.isEmpty ? 150 * s : inner / aspect
            let used = 66 * s + 16 * s + previewHeight + 12 * s + 120 * s
            let rows = max(1, Int((metrics.pane.height - 2 * pad - used) / (30 * s)))
            return VStack(alignment: .leading, spacing: 0) {
                head(workspace, s: s)
                preview(workspace, size: CGSize(width: inner, height: previewHeight), s: s)
                    .padding(.top, 16 * s)
                groups(workspace, rows: rows, s: s)
                    .padding(.top, 12 * s)
                Spacer(minLength: 8 * s)
                help(workspace, s: s)
            }
        }

        private func horizontal(_ workspace: OverviewWorkspace, s: CGFloat, pad: CGFloat) -> some View {
            let height = metrics.pane.height - 2 * pad
            let aspect = display?.aspect ?? 1.6
            let previewWidth = min(height * aspect, (metrics.pane.width - 2 * pad) * 0.42)
            let previewHeight = workspace.windows.isEmpty ? height : min(height, previewWidth / aspect)
            return HStack(alignment: .top, spacing: 20 * s) {
                VStack(alignment: .leading, spacing: 0) {
                    head(workspace, s: s)
                    Spacer(minLength: 8 * s)
                    help(workspace, s: s)
                }
                .frame(width: 340 * s, alignment: .leading)
                preview(workspace, size: CGSize(width: previewWidth, height: previewHeight), s: s)
                groups(workspace, rows: max(1, Int(height / (30 * s))), s: s)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .clipped()
            }
        }

        @ViewBuilder
        private func preview(_ workspace: OverviewWorkspace, size: CGSize, s: CGFloat) -> some View {
            let shape = RoundedRectangle(cornerRadius: 10 * s, style: .continuous)
            if workspace.windows.isEmpty {
                Hatch(stripe: 5.6 * s, light: hex(0x101116), dark: hex(0x0c0e11))
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(Palette.rule, lineWidth: 1) }
                    .overlay {
                        Text(workspace.isVisible ? "Empty workspace\non screen" : "Empty workspace\ndrop a window on its key")
                            .multilineTextAlignment(.center)
                            .lineSpacing(4 * s)
                            .font(.system(size: 13 * s, design: mono))
                            .foregroundStyle(Palette.text2)
                    }
                    .frame(width: size.width, height: size.height)
            } else {
                WindowTiles(model: model, workspace: workspace,
                            size: CGSize(width: size.width - 16 * s, height: size.height - 16 * s), s: s,
                            corner: 5 * s, flags: true, open: context.open, echo: echo)
                    .padding(8 * s)
                    .background(Palette.canvas, in: shape)
                    .overlay { shape.strokeBorder(Palette.rule, lineWidth: 1) }
                    .frame(width: size.width, height: size.height)
            }
        }

        private func groups(_ workspace: OverviewWorkspace, rows: Int, s: CGFloat) -> some View {
            let entries = workspace.windows.map { WorkspaceWindow(workspace: workspace.id, window: $0) }
            return AppGroups(model: model, entries: entries, current: nil, acrossWorkspaces: false, maxRows: rows,
                             maxChips: 3, s: s,
                             lineFor: { entry in
                                 KeyboardDesign.line("focus:\(entry.id)", .focus(workspace: entry.workspace, window: entry.id),
                                                     note: "click to focus")
                             },
                             echo: echo) { entry in
                context.open(.focus(workspace: entry.workspace, window: entry.id))
            }
        }

        private func help(_ workspace: OverviewWorkspace, s: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 8 * s) {
                Rectangle().fill(Palette.rule).frame(height: 1).padding(.bottom, 6 * s)
                helpRow("⏎", "Go to workspace \(workspace.id)", s: s)
                helpRow("4F ↑", "See windows and actions", s: s)
                helpRow("⇥", "Back to the last workspace", s: s)
            }
        }

        private func helpRow(_ key: String, _ text: String, s: CGFloat) -> some View {
            HStack(spacing: 8 * s) {
                KeyCap(text: key, s: s)
                Text(text).font(.system(size: 13 * s)).foregroundStyle(Palette.text2).lineLimit(1)
            }
        }
    }

    // MARK: Legend

    struct Legend: View {
        let s: CGFloat

        var body: some View {
            let items: [(Sample, String, String)] = [
                (.occupied, "occupied", "raised; shows its windows and app icons"),
                (.empty, "empty", "recessed — still a switch and drop target"),
                (.reserved, "reserved", "h j k l move the selection"),
                (.visible, "on screen", "ring in the display's colour"),
                (.focused, "focused", "thicker ring and glow; one per system"),
                (.selection, "selection", "white brackets show where a tap goes"),
            ]
            let columns = Array(repeating: GridItem(.flexible(), spacing: 18 * s, alignment: .leading), count: 3)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14 * s) {
                ForEach(items, id: \.1) { sample, title, detail in
                    HStack(spacing: 12 * s) {
                        SampleKey(kind: sample, s: s)
                        VStack(alignment: .leading, spacing: 2 * s) {
                            Text(title).font(.system(size: 12.5 * s, weight: .semibold)).foregroundStyle(Palette.text)
                            Text(detail).font(.system(size: 12 * s)).foregroundStyle(Palette.text2).lineLimit(2)
                        }
                    }
                }
            }
            .padding(.top, 6 * s)
            .allowsHitTesting(false)
        }

        enum Sample { case occupied, empty, reserved, visible, focused, selection }

        struct SampleKey: View {
            let kind: Sample
            let s: CGFloat

            var body: some View {
                let shape = RoundedRectangle(cornerRadius: 7 * s, style: .continuous)
                let raised = kind == .occupied || kind == .visible || kind == .focused
                ZStack(alignment: .topLeading) {
                    if kind == .reserved {
                        Hatch(stripe: 2.8 * s).clipShape(shape)
                            .overlay { shape.strokeBorder(hex(0x23262d), style: StrokeStyle(lineWidth: 1, dash: [3 * s, 2 * s])) }
                    } else if raised {
                        shape.fill(Palette.keyBase).offset(y: 2 * s)
                        shape.fill(LinearGradient(colors: [Palette.keyTop, Palette.keyBottom], startPoint: .top, endPoint: .bottom))
                            .overlay { shape.strokeBorder(Palette.keyBorder, lineWidth: 1) }
                    } else {
                        shape.fill(hex(0x111317)).overlay { shape.strokeBorder(Palette.emptyBorder, lineWidth: 1) }
                    }
                    Text(label)
                        .font(.system(size: 14 * s, weight: .semibold, design: mono))
                        .foregroundStyle(raised ? Palette.text : hex(0x4b515c))
                        .padding(.horizontal, 7 * s).padding(.vertical, 5 * s)
                    if kind == .occupied {
                        HStack(spacing: 2 * s) {
                            RoundedRectangle(cornerRadius: 1.5 * s).fill(hex(0x3d4452))
                            RoundedRectangle(cornerRadius: 1.5 * s).fill(hex(0x3d4452))
                        }
                        .frame(height: 14 * s)
                        .padding(.horizontal, 7 * s)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 7 * s)
                    }
                }
                .frame(width: 40 * s, height: 46 * s)
                .shadow(color: kind == .focused ? Palette.m2 : kind == .occupied ? Palette.m1.opacity(0.4) : .clear,
                        radius: kind == .focused ? 10 * s : 6 * s)
                .overlay {
                    switch kind {
                    case .visible:
                        RoundedRectangle(cornerRadius: 10 * s).strokeBorder(Palette.m1, lineWidth: 1.5 * s).padding(-3 * s)
                    case .focused:
                        RoundedRectangle(cornerRadius: 10 * s).strokeBorder(Palette.m2, lineWidth: 2 * s).padding(-3 * s)
                    case .selection:
                        SelectionBrackets(s: s, length: 9).padding(-5 * s)
                    default:
                        EmptyView()
                    }
                }
                .scaleEffect(kind == .empty || kind == .reserved ? 0.92 : 1)
            }

            private var label: String {
                switch kind {
                case .occupied: "3"
                case .empty: "Q"
                case .reserved: "H"
                case .visible: "1"
                case .focused: "F"
                case .selection: ""
                }
            }
        }
    }
}

extension KeyboardDesign {
    /// The L1 selection, falling back to the focused workspace while the controller has not chosen one yet.
    @MainActor static func selection(_ model: OverlayModel) -> String? {
        model.selection ?? model.snapshot?.workspaces.first(where: \.isFocused)?.id
    }
}
