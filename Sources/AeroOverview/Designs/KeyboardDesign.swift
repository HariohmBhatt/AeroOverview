// Keyboard design: every workspace sits on its QWERTY key (designs/keyboard.html, designs/keyboard.md).
// L1 is the keyboard map plus a pane that previews the selected workspace. L2 is one large pane that grows out of the
// key: the window canvas, app groups, key-cap actions, and a compact keyboard for sending the selected window.
import AppKit
import SwiftUI

enum KeyboardDesign: OverviewSkin {
    static let chrome = OverviewChrome(
        backdropMaterial: .hudWindow,
        backdropBlurOpacity: 1,
        backdropTint: CGColor(red: 8 / 255, green: 9 / 255, blue: 12 / 255, alpha: 0.70),
        scrubRingColor: CGColor(red: 1, green: 1, blue: 1, alpha: 0.95),
        scrubRingWidth: 2.5,
        scrubRingCornerRadius: 14,
        scrubRingGlowRadius: 6,
        transitionCardCornerRadius: 3
    )

    /// Test hook. ImageRenderer cannot draw NSViews, so snapshot tests draw the keys inline instead of in
    /// `HostedWorkspaceCard`. Production code never sets it.
    static var snapshotMode = false
    /// Test hook that replaces the NSScreen lookup for display names, sizes, and built-in detection.
    static var displayOverride: [Int: (name: String, size: CGSize, builtIn: Bool)]?

    static func overview(_ context: OverviewDesignContext) -> some View {
        OverviewView(context: context, model: context.model)
    }

    static func detail(_ context: OverviewDesignContext) -> some View {
        DetailView(context: context, model: context.model)
    }

    static func detailFrame(_ context: OverviewDesignContext) -> CGRect {
        let pane = Metrics.detailPane(size: context.screenSize, top: context.topInset, bottom: context.bottomInset)
        return CGRect(x: pane.minX, y: context.screenSize.height - pane.maxY, width: pane.width, height: pane.height)
    }

    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]? {
        guard let snapshot = context.model.snapshot,
              let monitor = snapshot.monitors.first(where: { $0.screenIndex == context.screenIndex }) else { return nil }
        let own = Set(monitor.workspaces.map(\.id))
        return KeyMap(snapshot: snapshot).readingOrder.filter(own.contains)
    }
}

// MARK: - Palette

extension KeyboardDesign {
    nonisolated static func hex(_ value: UInt32, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255,
              blue: Double(value & 0xff) / 255, opacity: alpha)
    }

    enum Palette {
        static let m1 = hex(0x6cc8ff)
        static let m2 = hex(0xffb454)
        static let extra = [hex(0x8ee59b), hex(0xff8fb8), hex(0xc6a6ff)]
        static let text = hex(0xe9ecf1)
        static let text2 = hex(0xa3aab6)
        static let dim = hex(0x6a717d)
        static let line = hex(0x23262e)
        static let rule = hex(0x303640)
        static let paneTop = hex(0x181a20, 0.95)
        static let paneBottom = hex(0x101216, 0.95)
        static let paneBorder = hex(0x262a32)
        static let keyTop = hex(0x252a33)
        static let keyBottom = hex(0x1a1d23)
        static let keyHoverTop = hex(0x2c323d)
        static let keyBorder = hex(0x333945)
        static let keyBase = hex(0x0a0b0e)
        static let emptyTop = hex(0x131519)
        static let emptyBottom = hex(0x0f1115)
        static let emptyHoverTop = hex(0x171a1f)
        static let emptyBorder = hex(0x1b1e24)
        static let control = hex(0x1b1e25)
        static let controlHover = hex(0x2c313b)
        static let controlHoverBorder = hex(0x586273)
        static let pressed = hex(0x293749)
        static let pressedBorder = hex(0x7695b6)
        static let confirm = hex(0xcd8761)
        static let layoutState = hex(0xcce8ff)
        static let floatingText = hex(0xf2cca3)
        static let canvas = hex(0x07080a)
        static let window = hex(0x1a1c21)
        static let titleBar = hex(0x24272e)
    }

    nonisolated static let mono = Font.Design.monospaced
}

// MARK: - Key map

extension KeyboardDesign {
    /// The QWERTY map. Workspaces sit on the key with their name; other names wrap into extra rows underneath.
    struct KeyMap {
        struct Key: Identifiable {
            let id: String
            let label: String
            let row: Int
            let column: CGFloat
            let workspace: OverviewWorkspace?
            let screenIndex: Int?
        }

        enum Modifier: CaseIterable {
            case tab, enter, shift, esc

            var row: Int { switch self { case .tab: 1; case .enter: 2; case .shift, .esc: 3 } }
            var column: CGFloat { switch self { case .tab, .shift: 0; case .enter: 9.75; case .esc: 8.25 } }
            var width: CGFloat { switch self { case .tab: 0.5; case .enter: 0.75; case .shift: 1.25; case .esc: 2.25 } }
            var glyph: String { switch self { case .tab: "⇥"; case .enter: "⏎"; case .shift: "⇧"; case .esc: "esc" } }
        }

        static let rows: [(offset: CGFloat, keys: [String])] = [
            (0, ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]),
            (0.5, ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"]),
            (0.75, ["A", "S", "D", "F", "G", "H", "J", "K", "L"]),
            (1.25, ["Z", "X", "C", "V", "B", "N", "M"]),
        ]
        static let reserved: [String: (glyph: String, caption: String)] = [
            "H": ("←", "cursor"), "J": ("↓", "cursor"), "K": ("↑", "cursor"), "L": ("→", "cursor"),
        ]
        static let extraPerRow = 10
        /// Keyboard width in key units, including the trailing gap removed.
        static let widthUnits: CGFloat = 10.5 - 10.0 / 124

        let keys: [Key]
        let rowCount: Int

        init(snapshot: WorkspaceSnapshot?) {
            var all: [(OverviewWorkspace, Int)] = []
            var byKey: [String: (OverviewWorkspace, Int)] = [:]
            for monitor in snapshot?.monitors ?? [] {
                for workspace in monitor.workspaces {
                    all.append((workspace, monitor.screenIndex))
                    let name = workspace.id.uppercased()
                    if byKey[name] == nil { byKey[name] = (workspace, monitor.screenIndex) }
                }
            }
            var placed = Set<String>()
            var keys: [Key] = []
            for (row, line) in Self.rows.enumerated() {
                for (index, label) in line.keys.enumerated() {
                    let column = line.offset + CGFloat(index)
                    if let (workspace, screen) = byKey[label] {
                        placed.insert(workspace.id)
                        keys.append(Key(id: "ws:" + workspace.id, label: workspace.id, row: row, column: column,
                                        workspace: workspace, screenIndex: screen))
                    } else {
                        keys.append(Key(id: "key:" + label, label: label, row: row, column: column,
                                        workspace: nil, screenIndex: nil))
                    }
                }
            }
            let extra = all.filter { !placed.contains($0.0.id) }
            for (index, (workspace, screen)) in extra.enumerated() {
                keys.append(Key(id: "ws:" + workspace.id, label: workspace.id, row: Self.rows.count + index / Self.extraPerRow,
                                column: CGFloat(index % Self.extraPerRow), workspace: workspace, screenIndex: screen))
            }
            self.keys = keys
            rowCount = Self.rows.count + (extra.count + Self.extraPerRow - 1) / Self.extraPerRow
        }

        /// Row-major, left to right: the order a reader scans the map.
        var readingOrder: [String] { keys.compactMap(\.workspace?.id) }

        static func heightUnits(rows: Int) -> CGFloat { (CGFloat(rows) * 162 - 12) / 124 }
    }
}

// MARK: - Displays

extension KeyboardDesign {
    struct DisplayInfo {
        let screenIndex: Int
        let short: String
        let name: String
        let aspect: CGFloat
        let color: Color
    }

    @MainActor
    static func displays(_ snapshot: WorkspaceSnapshot?, context: OverviewDesignContext) -> [Int: DisplayInfo] {
        let screens = NSScreen.screens
        var others = ([Palette.m1] + Palette.extra).makeIterator()
        var result: [Int: DisplayInfo] = [:]
        for (order, monitor) in (snapshot?.monitors ?? []).enumerated() {
            let index = monitor.screenIndex
            var name = "Display \(order + 1)"
            var size = index == context.screenIndex ? context.screenSize : CGSize(width: 16, height: 10)
            var builtIn = false
            if let override = displayOverride?[index] {
                (name, size, builtIn) = override
            } else if screens.indices.contains(index) {
                let screen = screens[index]
                name = screen.localizedName
                size = screen.frame.size
                if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
                    builtIn = CGDisplayIsBuiltin(number) != 0
                }
            }
            if index == context.screenIndex, !context.screenName.isEmpty, displayOverride == nil { name = context.screenName }
            let color = builtIn ? Palette.m2 : (others.next() ?? Palette.m1)
            result[index] = DisplayInfo(screenIndex: index, short: "M\(order + 1)", name: name,
                                        aspect: max(1.2, min(2.4, size.width / max(1, size.height))), color: color)
        }
        return result
    }
}

// MARK: - Metrics

extension KeyboardDesign {
    /// L1 geometry. Wide displays put the pane beside the keys; narrower ones (the 14″ built-in) fold it underneath.
    struct Metrics {
        let side: Bool
        let unit: CGFloat
        let margin: CGFloat
        let header: CGRect
        let keyboard: CGRect
        let pane: CGRect
        let legend: CGRect?
        let footer: CGRect

        var s: CGFloat { unit / 124 }
        var gap: CGFloat { 10 * s }
        var keyWidth: CGFloat { unit - gap }
        var keyHeight: CGFloat { 150 * s }
        var rowStep: CGFloat { 162 * s }

        func frame(row: Int, column: CGFloat, width: CGFloat = 1) -> CGRect {
            CGRect(x: column * unit, y: CGFloat(row) * rowStep, width: width * unit - gap, height: keyHeight)
        }

        static func margin(width: CGFloat, side: Bool) -> CGFloat {
            side ? min(80, max(28, width * 0.029)) : min(44, max(18, width * 0.024))
        }

        static func isSide(_ size: CGSize, top: CGFloat, bottom: CGFloat) -> Bool {
            size.width / max(1, size.height - top - bottom) >= 1.62
        }

        static func detailPane(size: CGSize, top: CGFloat, bottom: CGFloat) -> CGRect {
            let margin = margin(width: size.width, side: isSide(size, top: top, bottom: bottom))
            let y = top + margin * 0.45
            return CGRect(x: margin, y: y, width: max(1, size.width - 2 * margin),
                          height: max(1, size.height - bottom - margin * 0.45 - y))
        }

        init(size: CGSize, top: CGFloat, bottom: CGFloat, rows: Int) {
            let width = size.width, height = size.height
            side = Self.isSide(size, top: top, bottom: bottom)
            margin = Self.margin(width: width, side: side)
            let headerHeight = min(64, max(40, height * 0.052))
            let footerHeight = min(52, max(36, height * 0.042))
            let headerY = top + margin * 0.45
            let y0 = headerY + headerHeight + margin * 0.5
            let y1 = height - bottom - footerHeight - margin * 0.45
            let available = max(120, y1 - y0)
            let heightUnits = KeyMap.heightUnits(rows: rows)
            if side {
                let paneWidth = min(700, max(360, width * 0.245))
                let room = width - 2 * margin - paneWidth - margin
                let legendUnits: CGFloat = 120 / 124
                unit = max(36, min(room / KeyMap.widthUnits, available / (heightUnits + legendUnits)))
                let keys = CGSize(width: unit * KeyMap.widthUnits, height: unit * heightUnits)
                let x = margin + max(0, (room - keys.width) / 2)
                keyboard = CGRect(origin: CGPoint(x: x, y: y0), size: keys)
                pane = CGRect(x: width - margin - paneWidth, y: y0, width: paneWidth, height: available)
                let legendTop = keyboard.maxY + 26 * (unit / 124)
                legend = y0 + available - legendTop >= 112 * (unit / 124)
                    ? CGRect(x: x, y: legendTop, width: keys.width, height: y0 + available - legendTop) : nil
                header = CGRect(x: margin, y: headerY, width: width - 2 * margin, height: headerHeight)
                footer = CGRect(x: margin, y: y1 + margin * 0.2, width: width - 2 * margin, height: footerHeight)
            } else {
                let paneHeight = min(330, max(190, available * 0.3))
                let spacing = margin * 0.6
                unit = max(32, min((width - 2 * margin) / KeyMap.widthUnits,
                                   (available - paneHeight - spacing) / heightUnits))
                let keys = CGSize(width: unit * KeyMap.widthUnits, height: unit * heightUnits)
                let x = (width - keys.width) / 2
                keyboard = CGRect(origin: CGPoint(x: x, y: y0), size: keys)
                pane = CGRect(x: x, y: keyboard.maxY + spacing, width: keys.width,
                              height: max(paneHeight, y0 + available - keyboard.maxY - spacing))
                legend = nil
                header = CGRect(x: margin, y: headerY, width: width - 2 * margin, height: headerHeight)
                footer = CGRect(x: margin, y: y1 + margin * 0.2, width: width - 2 * margin, height: footerHeight)
            }
        }
    }
}

// MARK: - Command echo

extension KeyboardDesign {
    struct EchoLine: Equatable {
        let id: String
        let command: String
        let note: String
    }

    /// Hover and last-click state for the footer. Views hold it in `@State` without observing it, so only the
    /// footer re-renders when the pointer moves between keys and actions.
    @MainActor
    final class Echo: ObservableObject {
        @Published var hover: EchoLine?
        @Published var last: EchoLine?

        func hover(_ line: EchoLine?, active: Bool) {
            if active { hover = line } else if hover?.id == line?.id { hover = nil }
        }
    }

    nonisolated static func shell(_ commands: [[String]]) -> String {
        commands.map { command in
            (["aerospace"] + command).map { word in
                word.isEmpty || word.contains(where: { " '\"$&|;<>()*?#\\".contains($0) })
                    ? "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'" : word
            }.joined(separator: " ")
        }.joined(separator: " && ")
    }

    static func line(_ id: String, _ action: AeroSpaceClient.Action, note: String) -> EchoLine {
        EchoLine(id: id, command: shell(action.commands), note: note)
    }

    static func line(_ action: AeroSpaceClient.WindowAction, window: UInt32, note: String) -> EchoLine {
        EchoLine(id: "\(action)", command: shell([action.arguments(for: window)]), note: note)
    }
}

// MARK: - AppKit-backed modifiers

extension View {
    /// Drop targets, drag sources, tooltips, and transition anchors are AppKit-backed and draw as placeholders in
    /// ImageRenderer. Snapshot tests skip them; the live panel always applies them.
    @MainActor @ViewBuilder
    func keyboardLive<Content: View>(@ViewBuilder _ transform: (Self) -> Content) -> some View {
        if KeyboardDesign.snapshotMode { self } else { transform(self) }
    }

    @MainActor func keyboardHelp(_ text: String) -> some View {
        keyboardLive { $0.help(text) }
    }

    @MainActor func keyboardAnchor(_ register: ((NSView) -> Void)?) -> some View {
        keyboardLive { view in
            if let register { view.background { TransitionAnchor(register: register) } } else { view }
        }
    }

    @MainActor func keyboardDrop(_ targeted: Binding<Bool>, model: OverlayModel,
                                 move: @escaping (UInt32) -> Void) -> some View {
        keyboardLive { view in
            view.onDrop(of: [windowDragType], isTargeted: targeted) { providers in
                receiveWindowDrop(providers, model: model, move: move)
            }
        }
    }

    @MainActor func keyboardDrag<Preview: View>(_ id: UInt32, @ViewBuilder preview: @escaping () -> Preview) -> some View {
        keyboardLive { $0.onDrag({ windowDragProvider(id) }, preview: preview) }
    }
}
