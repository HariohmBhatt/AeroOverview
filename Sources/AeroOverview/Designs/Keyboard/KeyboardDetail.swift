import AppKit
import SwiftUI

// MARK: - L2 workspace detail

extension KeyboardDesign {
    struct DetailMetrics {
        let s: CGFloat
        let pad: CGFloat
        let header: CGFloat
        let footer: CGFloat
        let gap: CGFloat
        let columnGap: CGFloat
        let right: CGFloat
        let left: CGFloat
        let body: CGFloat
        let sendUnit: CGFloat
        let sendKey: CGFloat
        let sendRow: CGFloat
        let sendHeight: CGFloat
        let canvas: CGSize
        let actions: CGFloat

        init(size: CGSize, rows: Int) {
            s = max(0.72, min(1.45, min(size.width / 1800, size.height / 1000)))
            pad = 20 * s
            header = 66 * s
            footer = 44 * s
            gap = 14 * s
            columnGap = 20 * s
            right = max(380, min(700, size.width * 0.28))
            left = size.width - 2 * pad - right - columnGap
            body = max(100, size.height - 2 * pad - header - footer - 2 * gap)
            sendUnit = min(left / KeyMap.widthUnits, 56 * s)
            sendKey = sendUnit * 0.74
            sendRow = sendKey + 6 * s
            sendHeight = 26 * s + CGFloat(rows) * sendRow - 6 * s
            canvas = CGSize(width: left, height: max(80, body - gap - sendHeight))
            actions = 6 * (36 * s + 5 * s) + 40 * s + 34 * s
        }
    }

    struct DetailView: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        @State private var echo = Echo()
        @State private var sendArmed = false

        var body: some View {
            ZStack(alignment: .topLeading) {
                if let workspace = model.detailWorkspace {
                    let frame = Metrics.detailPane(size: context.screenSize, top: context.topInset, bottom: context.bottomInset)
                    pane(workspace, frame: frame)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                }
            }
            .frame(width: context.screenSize.width, height: context.screenSize.height, alignment: .topLeading)
            .environment(\.colorScheme, .dark)
            .onChange(of: model.detail?.windowID) { _, _ in sendArmed = false }
        }

        private func pane(_ workspace: OverviewWorkspace, frame: CGRect) -> some View {
            let map = KeyMap(snapshot: model.snapshot)
            let metrics = DetailMetrics(size: frame.size, rows: map.rowCount)
            let s = metrics.s
            let displays = KeyboardDesign.displays(model.snapshot, context: context)
            let windows = model.detailWindows
            let selected = windows.first { $0.id == model.detail?.windowID }
            let appMode = model.detail?.appBundleID != nil
            let screen = model.snapshot?.monitors.first { $0.workspaces.contains { $0.id == workspace.id } }?.screenIndex
            let display = screen.flatMap { displays[$0] }
            let count = windows.count
            let title = appMode ? "\(windows.first?.window.appName ?? "App") windows" : "Workspace \(workspace.id) detail"
            let detail = appMode ? "\(count) across all workspaces" : "\(count) window\(count == 1 ? "" : "s")"
            let groupRows = max(1, Int((metrics.body - metrics.actions - metrics.gap - 30 * s) / (30 * s)))
            return VStack(alignment: .leading, spacing: 0) {
                PaneHead(label: workspace.id, title: title, display: appMode ? nil : display, detail: detail, s: s) {
                    HStack(spacing: 10 * s) {
                        hint("4F ↓", "overview", s: s)
                        Button(action: context.close) {
                            hint("esc", "close", s: s)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close overview")
                    }
                }
                .frame(height: metrics.header)

                HStack(alignment: .top, spacing: metrics.columnGap) {
                    VStack(alignment: .leading, spacing: metrics.gap) {
                        WindowCanvas(context: context, model: model, workspace: workspace, windows: windows,
                                     selected: selected?.id, appMode: appMode, size: metrics.canvas, s: s, echo: echo)
                        SendMap(context: context, model: model, map: map, displays: displays, metrics: metrics,
                                current: workspace.id, selected: selected, armed: $sendArmed, echo: echo)
                    }
                    .frame(width: metrics.left, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: metrics.gap) {
                        Text(appMode ? "SAME APP · ALL WORKSPACES" : "APPS")
                            .font(.system(size: 10.5 * s, weight: .semibold, design: mono))
                            .tracking(0.8 * s)
                            .foregroundStyle(Palette.dim)
                        AppGroups(model: model, entries: windows, current: selected?.id, acrossWorkspaces: appMode,
                                  maxRows: groupRows, maxChips: 2, s: s,
                                  lineFor: { entry in
                                      KeyboardDesign.line("go:\(entry.id)", .focus(workspace: entry.workspace, window: entry.id),
                                                          note: "click to go")
                                  },
                                  echo: echo, choose: context.go)
                        if windows.isEmpty {
                            Text("No windows here yet.")
                                .font(.system(size: 12 * s, design: mono))
                                .foregroundStyle(Palette.dim)
                        }
                        Spacer(minLength: 0)
                        ActionBar(context: context, model: model, selected: selected, appMode: appMode,
                                  sendArmed: $sendArmed, s: s, echo: echo)
                    }
                    .frame(width: metrics.right, height: metrics.body, alignment: .topLeading)
                }
                .padding(.top, metrics.gap)

                Footer(echo: echo,
                       fallback: selected.map {
                           KeyboardDesign.line("go:\($0.id)", .focus(workspace: $0.workspace, window: $0.id),
                                               note: "⏎ or four-finger tap")
                       } ?? KeyboardDesign.line("go:" + workspace.id, .workspace(workspace.id), note: "⏎ or four-finger tap"),
                       hud: "Workspace detail · ← → windows · tap to go to \(selected?.workspace ?? workspace.id) · ↓ overview",
                       message: model.message, s: max(0.85, s))
                    .frame(height: metrics.footer)
                    .padding(.top, metrics.gap)
            }
            .padding(metrics.pad)
            .background { PaneBackground(s: s) }
        }

        private func hint(_ key: String, _ text: String, s: CGFloat) -> some View {
            HStack(spacing: 6 * s) {
                KeyCap(text: key, s: s)
                Text(text).font(.system(size: 12 * s, design: mono)).foregroundStyle(Palette.text2)
            }
            .padding(.horizontal, 8 * s)
            .padding(.vertical, 5 * s)
            .background(Palette.control, in: RoundedRectangle(cornerRadius: 7 * s, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 7 * s, style: .continuous).strokeBorder(Palette.rule) }
        }
    }

    // MARK: Window canvas

    struct WindowCanvas: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let workspace: OverviewWorkspace
        let windows: [WorkspaceWindow]
        let selected: UInt32?
        let appMode: Bool
        let size: CGSize
        let s: CGFloat
        let echo: Echo
        @State private var dropTarget = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10 * s, style: .continuous)
            let inner = CGSize(width: size.width - 16 * s, height: size.height - 16 * s)
            let useDesktop = workspace.isVisible && !appMode
            let layout = DetailLayout(windows: windows, size: inner, desktopFrames: useDesktop ? model.desktopFrames : [:])
            ZStack(alignment: .topLeading) {
                if windows.isEmpty {
                    Hatch(stripe: 5.6 * s, light: hex(0x101116), dark: hex(0x0c0e11))
                        .clipShape(shape)
                        .overlay {
                            Text("Empty workspace\nsend or drop a window on its key")
                                .multilineTextAlignment(.center)
                                .lineSpacing(5 * s)
                                .font(.system(size: 14 * s, design: mono))
                                .foregroundStyle(Palette.text2)
                        }
                } else {
                    shape.fill(Palette.canvas)
                }
                ZStack(alignment: .topLeading) {
                    ForEach(windows) { entry in
                        if let frame = layout.frames[entry.id] {
                            let isSelected = selected == entry.id
                            DetailWindowCard(model: model, entry: entry, selected: isSelected, appMode: appMode,
                                             size: frame.size, s: s, echo: echo, go: context.go)
                                .frame(width: frame.width, height: frame.height)
                                .keyboardAnchor { context.geometry.detailWindows.setObject($0, forKey: NSNumber(value: entry.id)) }
                                .position(x: frame.midX, y: frame.midY)
                                .zIndex((entry.window.isFullscreen == true ? 3 : entry.window.isFloating ? 2 : 0) + (isSelected ? 1 : 0))
                        }
                    }
                }
                .frame(width: inner.width, height: inner.height)
                .padding(8 * s)
            }
            .frame(width: size.width, height: size.height)
            .overlay { shape.strokeBorder(dropTarget ? .white : Palette.rule, lineWidth: dropTarget ? 2 : 1) }
            .keyboardDrop($dropTarget, model: model) { context.move($0, workspace.id) }
        }
    }

    struct DetailWindowCard: View {
        @ObservedObject var model: OverlayModel
        let entry: WorkspaceWindow
        let selected: Bool
        let appMode: Bool
        let size: CGSize
        let s: CGFloat
        let echo: Echo
        let go: (WorkspaceWindow) -> Void
        @State private var hovered = false

        var body: some View {
            let window = entry.window
            let shape = RoundedRectangle(cornerRadius: 8 * s, style: .continuous)
            let showSelection = selected && !model.scrubbing
            let line = KeyboardDesign.line("go:\(entry.id)", .focus(workspace: entry.workspace, window: entry.id),
                                           note: "click to go · drag onto a key to send")
            let flags = [window.isFloating ? "Floating" : nil, window.isFullscreen == true ? "Fullscreen" : nil].compactMap { $0 }
            Button { go(entry) } label: {
                ZStack {
                    Palette.window
                    if let thumbnail = model.thumbnail(for: window.id) {
                        Image(decorative: thumbnail, scale: 1).resizable().scaledToFit()
                    } else {
                        schematic(window)
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(showSelection ? .white.opacity(0.85) : hovered ? .white.opacity(0.3) : .white.opacity(0.12),
                                       lineWidth: showSelection ? 1.5 * s : 1)
                }
                .overlay(alignment: .topTrailing) {
                    if !flags.isEmpty, size.width > 110 * s {
                        FlagBadge(text: flags.joined(separator: " · "), s: s).padding(7 * s)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if size.height > 70 * s, size.width > 120 * s { caption(window) }
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .overlay {
                if showSelection { SelectionBrackets(s: s, length: 14).padding(-5 * s) }
            }
            .shadow(color: window.isFloating ? .black.opacity(0.6) : .clear, radius: window.isFloating ? 14 * s : 0, y: 6 * s)
            .onHover { inside in
                hovered = inside
                echo.hover(line, active: inside)
            }
            .keyboardHelp("\(window.appName) — \(window.displayTitle)")
            .accessibilityLabel("\(window.appName), \(window.displayTitle)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .keyboardDrag(window.id) { Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48) }
        }

        private func caption(_ window: OverviewWindow) -> some View {
            HStack(spacing: 6 * s) {
                if appMode {
                    Text(entry.workspace)
                        .font(.system(size: 11 * s, weight: .semibold, design: mono))
                        .foregroundStyle(hex(0xedf0f6))
                        .padding(.horizontal, 5 * s).padding(.vertical, 2 * s)
                        .background(hex(0x2a2f3a), in: RoundedRectangle(cornerRadius: 4 * s))
                }
                Image(nsImage: model.icon(for: window)).resizable().interpolation(.high).frame(width: 15 * s, height: 15 * s)
                Text(window.displayTitle)
                    .font(.system(size: 11.5 * s, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 7 * s)
            .padding(.vertical, 4 * s)
            .background(hex(0x181b23, 0.92), in: RoundedRectangle(cornerRadius: 5 * s, style: .continuous))
            .frame(maxWidth: size.width - 14 * s, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(7 * s)
            .allowsHitTesting(false)
        }

        /// No capture yet: a schematic window with traffic lights, the title, and the app icon.
        private func schematic(_ window: OverviewWindow) -> some View {
            let bar = max(14, min(26, size.height * 0.08))
            return VStack(spacing: 0) {
                HStack(spacing: bar * 0.22) {
                    ForEach([0xff5f57, 0xfebc2e, 0x28c840], id: \.self) { color in
                        Circle().fill(hex(UInt32(color))).frame(width: bar * 0.4, height: bar * 0.4)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, bar * 0.4)
                .frame(height: bar)
                .background(Palette.titleBar)
                ZStack {
                    hex(0x15171b)
                    let icon = min(64 * s, min(size.width, size.height) * 0.32)
                    Image(nsImage: model.icon(for: window)).resizable().interpolation(.high).frame(width: icon, height: icon)
                        .opacity(0.9)
                }
            }
        }
    }

    // MARK: Send map

    /// The keyboard again, compact: drop a window on a key, or arm ⇧ and click a key, to send it there.
    struct SendMap: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let map: KeyMap
        let displays: [Int: DisplayInfo]
        let metrics: DetailMetrics
        let current: String
        let selected: WorkspaceWindow?
        @Binding var armed: Bool
        let echo: Echo

        var body: some View {
            let s = metrics.s
            let unit = metrics.sendUnit
            let gap = 6 * s
            let width = unit * KeyMap.widthUnits
            let height = CGFloat(map.rowCount) * metrics.sendRow - gap
            VStack(alignment: .leading, spacing: 8 * s) {
                HStack(spacing: 10 * s) {
                    Text("SEND TO WORKSPACE")
                        .font(.system(size: 10.5 * s, weight: .semibold, design: mono))
                        .tracking(0.8 * s)
                        .foregroundStyle(armed ? .white : Palette.dim)
                    Text(armed ? "choose a key — or press ⇧ + its key" : "⇧ + key, or drag a window onto a key")
                        .font(.system(size: 11 * s, design: mono))
                        .foregroundStyle(armed ? Palette.text : Palette.dim)
                }
                .frame(height: 18 * s)
                ZStack(alignment: .topLeading) {
                    ForEach(map.keys) { key in
                        let frame = CGRect(x: key.column * unit, y: CGFloat(key.row) * metrics.sendRow,
                                           width: unit - gap, height: metrics.sendKey)
                        Group {
                            if let workspace = key.workspace {
                                SendKey(context: context, model: model, workspace: workspace,
                                        display: key.screenIndex.flatMap { displays[$0] }, current: workspace.id == current,
                                        selected: selected, armed: $armed, s: s, echo: echo)
                            } else {
                                CompactReserved(label: key.label, s: s)
                            }
                        }
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                    }
                    let shift = CGRect(x: 0, y: 3 * metrics.sendRow, width: 1.25 * unit - gap, height: metrics.sendKey)
                    ShiftKey(armed: $armed, enabled: selected != nil, s: s)
                        .frame(width: shift.width, height: shift.height)
                        .position(x: shift.midX, y: shift.midY)
                }
                .frame(width: width, height: height, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    struct SendKey: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let workspace: OverviewWorkspace
        let display: DisplayInfo?
        let current: Bool
        let selected: WorkspaceWindow?
        @Binding var armed: Bool
        let s: CGFloat
        let echo: Echo
        @State private var dropTarget = false
        @State private var hovered = false

        var body: some View {
            let occupied = !workspace.windows.isEmpty
            let color = display?.color ?? Palette.m1
            let shape = RoundedRectangle(cornerRadius: 6 * s, style: .continuous)
            let line = selected.map {
                KeyboardDesign.line(.send(workspace.id), window: $0.id, note: "⇧\(workspace.id.uppercased()) sends \($0.window.appName) here")
            }
            Button {
                guard armed, selected != nil else { return }
                armed = false
                if let line { echo.last = line }
                context.act(.send(workspace.id))
            } label: {
                ZStack(alignment: .topLeading) {
                    shape.fill(Palette.keyBase).offset(y: (occupied ? 2 : 1) * s)
                    shape.fill(LinearGradient(
                        colors: occupied ? [hovered && armed ? Palette.keyHoverTop : Palette.keyTop, Palette.keyBottom]
                            : [hovered && armed ? Palette.emptyHoverTop : Palette.emptyTop, Palette.emptyBottom],
                        startPoint: .top, endPoint: .bottom))
                    shape.strokeBorder(occupied ? Palette.keyBorder : Palette.emptyBorder, lineWidth: 1)
                    Text(workspace.id)
                        .font(.system(size: (workspace.id.count > 2 ? 10 : 14) * s, weight: .semibold, design: mono))
                        .foregroundStyle(occupied ? hex(0xf3f5f9) : hex(0x5a606b))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 6 * s).padding(.top, 4 * s)
                    if occupied {
                        Text("\(workspace.windows.count)")
                            .font(.system(size: 9.5 * s, weight: .semibold, design: mono))
                            .foregroundStyle(Palette.text2)
                            .padding(.trailing, 5 * s).padding(.top, 5 * s)
                            .frame(maxWidth: .infinity, alignment: .topTrailing)
                    }
                    Capsule().fill(color.opacity(occupied ? 0.7 : 0.3)).frame(height: 2 * s)
                        .padding(.horizontal, 6 * s)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 4 * s)
                }
                .scaleEffect(occupied ? 1 : 0.94)
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .overlay {
                if dropTarget || (armed && hovered) {
                    shape.strokeBorder(.white, style: StrokeStyle(lineWidth: 2 * s, dash: [4 * s, 3 * s])).padding(-3 * s)
                } else if current {
                    shape.strokeBorder(.white.opacity(0.9), lineWidth: 1.5 * s).padding(-3 * s)
                } else if armed {
                    shape.strokeBorder(.white.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [3 * s, 3 * s])).padding(-3 * s)
                } else if workspace.isVisible {
                    shape.strokeBorder(color.opacity(0.8), lineWidth: 1 * s).padding(-2 * s)
                }
            }
            .opacity(current && !dropTarget ? 1 : armed || dropTarget || hovered ? 1 : 0.82)
            .onHover { inside in
                hovered = inside
                echo.hover(line, active: inside)
            }
            .keyboardDrop($dropTarget, model: model) { context.move($0, workspace.id) }
            .keyboardHelp(armed ? "Send the selected window to \(workspace.id)" : "Drop a window here, or press ⇧\(workspace.id.uppercased())")
            .accessibilityLabel("Send to workspace \(workspace.id)")
        }
    }

    struct CompactReserved: View {
        let label: String
        let s: CGFloat

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 6 * s, style: .continuous)
            Hatch(stripe: 2.6 * s)
                .clipShape(shape)
                .overlay { shape.strokeBorder(hex(0x1e2127), style: StrokeStyle(lineWidth: 1, dash: [3 * s, 2 * s])) }
                .overlay(alignment: .topLeading) {
                    Text(KeyMap.reserved[label]?.glyph ?? label)
                        .font(.system(size: 12 * s, design: mono))
                        .foregroundStyle(hex(0x3a3f47))
                        .padding(.horizontal, 6 * s).padding(.top, 4 * s)
                }
                .scaleEffect(0.94)
                .accessibilityHidden(true)
        }
    }

    struct ShiftKey: View {
        @Binding var armed: Bool
        let enabled: Bool
        let s: CGFloat

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 6 * s, style: .continuous)
            Button { armed.toggle() } label: {
                HStack(spacing: 5 * s) {
                    Text("⇧").font(.system(size: 14 * s, weight: .medium, design: mono))
                    Text("send").font(.system(size: 10 * s, design: mono))
                }
                .foregroundStyle(armed ? .white : hex(0xa6adb9))
                .padding(.horizontal, 7 * s)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background {
                    ZStack {
                        shape.fill(hex(0x08090b)).offset(y: 2 * s)
                        shape.fill(LinearGradient(colors: armed ? [hex(0x2b2f38), hex(0x1f2229)] : [hex(0x17191e), hex(0x131519)],
                                                  startPoint: .top, endPoint: .bottom))
                        shape.strokeBorder(armed ? .white : hex(0x23262d), lineWidth: 1)
                    }
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
            .keyboardHelp("Arm send, then click a workspace key")
            .accessibilityLabel(armed ? "Cancel send" : "Send to workspace")
        }
    }

    // MARK: Action bar

    struct ActionBar: View {
        let context: OverviewDesignContext
        @ObservedObject var model: OverlayModel
        let selected: WorkspaceWindow?
        let appMode: Bool
        @Binding var sendArmed: Bool
        let s: CGFloat
        let echo: Echo

        var body: some View {
            VStack(alignment: .leading, spacing: 8 * s) {
                Rectangle().fill(Palette.rule).frame(height: 1)
                contextLine.padding(.top, 2 * s)
                grid
                Text(note)
                    .font(.system(size: 11.5 * s, design: mono))
                    .foregroundStyle(Palette.text2)
                    .lineLimit(1)
                    .frame(minHeight: 14 * s)
            }
        }

        @ViewBuilder private var contextLine: some View {
            if let window = selected?.window {
                HStack(spacing: 8 * s) {
                    Image(nsImage: model.icon(for: window)).resizable().interpolation(.high).frame(width: 20 * s, height: 20 * s)
                    Text(window.appName).font(.system(size: 12.5 * s, weight: .semibold)).foregroundStyle(Palette.text)
                        .lineLimit(1).fixedSize()
                    if let bundle = window.bundleID {
                        Text(bundle).font(.system(size: 10.5 * s, design: mono)).foregroundStyle(Palette.text2)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 6 * s)
                    Text(window.isFullscreen == true ? "Fullscreen · \(window.layoutName)" : window.layoutName)
                        .font(.system(size: 11 * s, weight: .semibold, design: mono))
                        .foregroundStyle(Palette.layoutState)
                        .lineLimit(1)
                        .fixedSize()
                }
                .frame(height: 22 * s)
            } else {
                Text("No window selected")
                    .font(.system(size: 12.5 * s, weight: .semibold))
                    .foregroundStyle(Palette.text2)
                    .frame(height: 22 * s)
            }
        }

        private var note: String {
            if sendArmed { return "Choose a workspace key to send the window." }
            if appMode { return "Same app across workspaces · ← → browse · A to exit" }
            if selected != nil { return "Drag a window onto any workspace key." }
            return "Send or drop a window here to fill this workspace."
        }

        private var grid: some View {
            let id = selected?.id
            let none = selected == nil
            let closing = id != nil && model.closeConfirmation == id
            func window(_ action: AeroSpaceClient.WindowAction, _ note: String) -> EchoLine? {
                id.map { KeyboardDesign.line(action, window: $0, note: note) }
            }
            return VStack(spacing: 5 * s) {
                HStack(spacing: 5 * s) {
                    ActionButton(keys: ["⏎"], label: "Focus / go", s: s, echo: echo, disabled: none,
                                 line: selected.map { KeyboardDesign.line("go", .focus(workspace: $0.workspace, window: $0.id), note: "go") }) {
                        if let selected { context.go(selected) }
                    }
                    ActionButton(keys: ["⇥"], label: "Back-and-forth", s: s, echo: echo,
                                 line: KeyboardDesign.line("bnf", .backAndForth, note: "previous workspace"), action: context.backAndForth)
                }
                HStack(spacing: 5 * s) {
                    directions("Move", modifier: "⇧", disabled: none, action: AeroSpaceClient.WindowAction.move)
                    directions("Join", modifier: "⌃", disabled: none, action: AeroSpaceClient.WindowAction.join)
                }
                HStack(spacing: 5 * s) {
                    ActionButton(keys: ["⇧", "key"], label: "Send to workspace", s: s, echo: echo, pressed: sendArmed,
                                 disabled: none,
                                 line: id.map { EchoLine(id: "send", command: shell([["move-node-to-workspace", "--window-id", String($0), "--", "<ws>"]]),
                                                         note: "then a workspace key") }) {
                        sendArmed.toggle()
                    }
                    ActionButton(keys: ["⇧⇥"], label: "Other monitor", s: s, echo: echo, disabled: none,
                                 line: window(.sendToOtherMonitor, "send to the next monitor")) { context.act(.sendToOtherMonitor) }
                }
                HStack(spacing: 5 * s) {
                    HStack(spacing: 5 * s) {
                        ActionButton(keys: ["/"], label: "Tiles", s: s, echo: echo, disabled: none,
                                     line: window(.tiles, "tiles ↔ accordion")) { context.act(.tiles) }
                        ActionButton(keys: [","], label: "Accordion", s: s, echo: echo, disabled: none,
                                     line: window(.accordion, "accordion")) { context.act(.accordion) }
                    }
                    ActionButton(keys: ["F"], label: "Float / tile", s: s, echo: echo,
                                 pressed: selected?.window.isFloating == true, disabled: none,
                                 line: window(.float, "float ↔ tile")) { context.act(.float) }
                }
                HStack(spacing: 5 * s) {
                    ActionButton(keys: ["⇧F"], label: "Fullscreen", s: s, echo: echo,
                                 pressed: selected?.window.isFullscreen == true, disabled: none,
                                 line: window(.fullscreen, "toggle fullscreen")) { context.act(.fullscreen) }
                    HStack(spacing: 5 * s) {
                        ActionButton(keys: ["−"], label: "Shrink", s: s, echo: echo, disabled: none,
                                     line: window(.shrink, "shrink")) { context.act(.shrink) }
                        ActionButton(keys: ["="], label: "Grow", s: s, echo: echo, disabled: none,
                                     line: window(.grow, "grow")) { context.act(.grow) }
                    }
                }
                HStack(spacing: 5 * s) {
                    ActionButton(keys: ["⌫"], label: closing ? "Confirm close" : "Close window", s: s, echo: echo,
                                 confirm: closing, disabled: none,
                                 line: window(.close, closing ? "press ⌫ again to close" : "asks again before closing")) { context.act(.close) }
                    ActionButton(keys: ["A"], label: "Same app", s: s, echo: echo, pressed: appMode,
                                 disabled: selected?.window.bundleID == nil,
                                 line: selected?.window.bundleID.map {
                                     EchoLine(id: "app", command: "", note: appMode ? "back to the workspace's windows"
                                                : "browse \($0) windows on every workspace")
                                 }, action: context.cycleApp)
                }
            }
        }

        private func directions(_ label: String, modifier: String, disabled: Bool,
                                action: @escaping (CardDirection) -> AeroSpaceClient.WindowAction) -> some View {
            let directions: [(String, CardDirection)] = [("H", .left), ("J", .down), ("K", .up), ("L", .right)]
            return HStack(spacing: 3 * s) {
                ForEach(directions, id: \.0) { key, direction in
                    ActionButton(keys: [modifier + key], label: "\(label) \(direction.rawValue)", s: s, echo: echo,
                                 compact: true, disabled: disabled,
                                 line: selected.map { KeyboardDesign.line(action(direction), window: $0.id, note: "\(label.lowercased()) \(direction.rawValue)") }) {
                        context.act(action(direction))
                    }
                }
                Text(label)
                    .font(.system(size: 11.5 * s))
                    .foregroundStyle(Palette.text2)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, 3 * s)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
    }

    struct ActionButton: View {
        let keys: [String]
        let label: String
        let s: CGFloat
        let echo: Echo
        var compact = false
        var pressed = false
        var confirm = false
        var disabled = false
        let line: EchoLine?
        let action: () -> Void
        @State private var hovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 7 * s, style: .continuous)
            let active = hovered && !disabled
            Button {
                if let line { echo.last = line }
                action()
            } label: {
                HStack(spacing: 4 * s) {
                    ForEach(keys, id: \.self) { KeyCap(text: $0, s: s) }
                    if !compact {
                        Text(label)
                            .font(.system(size: 11.5 * s, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.leading, 2 * s)
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, (compact ? 3 : 6) * s)
                .padding(.top, 4 * s)
                .padding(.bottom, 2 * s)
                .frame(maxWidth: compact ? nil : .infinity, minHeight: 36 * s)
                .background(pressed ? Palette.pressed : active ? Palette.controlHover : Palette.control, in: shape)
                .overlay {
                    shape.strokeBorder(confirm ? Palette.confirm : pressed ? Palette.pressedBorder
                                       : active ? Palette.controlHoverBorder : Palette.rule, lineWidth: confirm ? 1.5 : 1)
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .disabled(disabled)
            .opacity(disabled ? 0.45 : 1)
            .onHover { inside in
                hovered = inside
                echo.hover(line, active: inside)
            }
            .keyboardHelp(label)
            .accessibilityLabel(label)
        }
    }
}
