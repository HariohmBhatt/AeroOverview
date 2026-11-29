import AppKit
import SwiftUI
import XCTest
@testable import AeroOverview

@MainActor
final class KeyboardDesignTests: XCTestCase {
    func testWorkspacesSitOnTheirKeysAndUnknownNamesWrap() {
        let map = KeyboardDesign.KeyMap(snapshot: Self.snapshot())
        let byLabel = Dictionary(map.keys.map { ($0.label, $0) }, uniquingKeysWith: { first, _ in first })
        XCTAssertEqual(byLabel["F"]?.row, 2)
        XCTAssertEqual(byLabel["F"]?.column, 3.75)
        XCTAssertEqual(byLabel["F"]?.screenIndex, 1)
        XCTAssertNil(byLabel["H"]?.workspace, "h j k l stay reserved for the cursor")
        XCTAssertNil(byLabel["0"]?.workspace)
        XCTAssertEqual(byLabel["web"]?.row, 4, "names without a key wrap into an extra row")
        XCTAssertEqual(map.rowCount, 5)
        XCTAssertEqual(map.readingOrder.prefix(6), ["1", "2", "3", "4", "5", "6"])
        XCTAssertEqual(Set(map.readingOrder).count, Self.snapshot().workspaces.count)
    }

    func testWorkspaceOrderIsThisDisplaysKeysInReadingOrder() {
        let model = OverlayModel()
        model.snapshot = Self.snapshot()
        let external = KeyboardDesign.workspaceOrder(Self.context(model, screen: 0, size: CGSize(width: 2560, height: 1440)))
        let builtIn = KeyboardDesign.workspaceOrder(Self.context(model, screen: 1, size: CGSize(width: 1512, height: 982)))
        XCTAssertEqual(builtIn, ["6", "7", "8", "9", "D", "F", "C", "V"])
        XCTAssertEqual(external?.first, "1")
        XCTAssertEqual(external?.last, "web")
        XCTAssertEqual(external?.count, 24)
        XCTAssertNil(KeyboardDesign.workspaceOrder(Self.context(OverlayModel(), screen: 0, size: CGSize(width: 800, height: 600))))
    }

    func testLayoutsFitTheRealDisplays() {
        for (size, top, side) in [(CGSize(width: 2560, height: 1440), 25.0, true), (CGSize(width: 1920, height: 1080), 25.0, true),
                                  (CGSize(width: 1512, height: 982), 38.0, false)] {
            let metrics = KeyboardDesign.Metrics(size: size, top: top, bottom: 0, rows: 5)
            let bounds = CGRect(origin: .zero, size: size)
            XCTAssertEqual(metrics.side, side, "\(size)")
            for rect in [metrics.header, metrics.keyboard, metrics.pane, metrics.footer] {
                XCTAssertTrue(bounds.contains(rect), "\(rect) escapes \(size)")
            }
            XCTAssertFalse(metrics.keyboard.intersects(metrics.pane))
            XCTAssertGreaterThan(metrics.keyboard.minY, top)

            let model = OverlayModel()
            let frame = KeyboardDesign.detailFrame(Self.context(model, screen: 0, size: size, top: top))
            XCTAssertGreaterThan(frame.width, 0)
            XCTAssertGreaterThan(frame.height, 0)
            XCTAssertTrue(bounds.contains(frame))
            XCTAssertLessThanOrEqual(frame.maxY, size.height - top)
        }
    }

    func testCommandsEchoTheRealAeroSpaceInvocation() {
        XCTAssertEqual(KeyboardDesign.line(.move(.left), window: 42, note: "").command,
                       "aerospace move --window-id 42 left")
        XCTAssertEqual(KeyboardDesign.line("go", .focus(workspace: "W", window: 7), note: "").command,
                       "aerospace workspace -- W && aerospace focus --window-id 7")
        XCTAssertEqual(KeyboardDesign.shell([["workspace", "--", "my space"]]), "aerospace workspace -- 'my space'")
    }

    func testTileFramesStayInsideTheMiniature() {
        let windows = (0..<7).map { OverviewWindow(id: UInt32($0), appName: "App", bundleID: nil, title: nil,
                                                   layout: $0 == 6 ? "floating" : "h_tiles") }
        let size = CGSize(width: 94, height: 53)
        let frames = KeyboardDesign.tileFrames(windows, in: size, desktop: [:], inset: 1.5)
        XCTAssertEqual(frames.count, 7)
        for frame in frames.values {
            XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: -0.01, dy: -0.01).contains(frame))
        }
    }

    /// Writes PNGs of both levels at the real display sizes. Run with KEYBOARD_SNAPSHOTS=<directory>.
    func testRenderSnapshots() throws {
        guard let directory = ProcessInfo.processInfo.environment["KEYBOARD_SNAPSHOTS"] else {
            throw XCTSkip("Set KEYBOARD_SNAPSHOTS to a directory to render PNGs")
        }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        KeyboardDesign.snapshotMode = true
        KeyboardDesign.displayOverride = [0: ("External Display", CGSize(width: 2560, height: 1440), false),
                                          1: ("Built-in Retina Display", CGSize(width: 1512, height: 982), true)]
        defer {
            KeyboardDesign.snapshotMode = false
            KeyboardDesign.displayOverride = nil
        }
        let model = OverlayModel()
        model.snapshot = Self.snapshot()
        for window in model.snapshot!.workspaces.flatMap(\.windows) where window.id % 3 != 0 {
            model.updateThumbnail(Self.thumbnail(for: window), for: window.id)
        }
        model.selection = "2"

        let screens: [(String, Int, CGSize, CGFloat)] = [
            ("external-2560", 0, CGSize(width: 2560, height: 1440), 25),
            ("external-1920", 0, CGSize(width: 1920, height: 1080), 25),
            ("builtin-1512", 1, CGSize(width: 1512, height: 982), 38),
        ]
        for (name, screen, size, top) in screens {
            let context = Self.context(model, screen: screen, size: size, top: top)
            try write(KeyboardDesign.overview(context), size: size, to: "\(directory)/keyboard-l1-\(name).png")
        }

        model.detail = DetailSelection(workspace: "2", windowID: 202)
        try write(KeyboardDesign.detail(Self.context(model, screen: 0, size: CGSize(width: 2560, height: 1440), top: 25)),
                  size: CGSize(width: 2560, height: 1440), to: "\(directory)/keyboard-l2-external-2560.png")
        model.closeConfirmation = 202
        try write(KeyboardDesign.detail(Self.context(model, screen: 0, size: CGSize(width: 1920, height: 1080), top: 25)),
                  size: CGSize(width: 1920, height: 1080), to: "\(directory)/keyboard-l2-external-1920.png")
        model.closeConfirmation = nil

        model.selection = "F"
        model.detail = DetailSelection(workspace: "F", windowID: 602, appBundleID: "com.googlecode.iterm2")
        try write(KeyboardDesign.detail(Self.context(model, screen: 1, size: CGSize(width: 1512, height: 982), top: 38)),
                  size: CGSize(width: 1512, height: 982), to: "\(directory)/keyboard-l2-builtin-app.png")

        model.selection = "Q"
        model.detail = DetailSelection(workspace: "Q")
        try write(KeyboardDesign.detail(Self.context(model, screen: 0, size: CGSize(width: 1512, height: 982), top: 38)),
                  size: CGSize(width: 1512, height: 982), to: "\(directory)/keyboard-l2-empty.png")
    }

    // MARK: Fixture

    private func write(_ view: some View, size: CGSize, to path: String) throws {
        let content = view
            .frame(width: size.width, height: size.height)
            .background {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.05, green: 0.08, blue: 0.15), Color(red: 0.08, green: 0.06, blue: 0.14),
                                            Color(red: 0.04, green: 0.10, blue: 0.11)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Color(red: 8 / 255, green: 9 / 255, blue: 12 / 255).opacity(0.70)
                }
            }
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        let data = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: path))
    }

    static func context(_ model: OverlayModel, screen: Int, size: CGSize, top: CGFloat = 25) -> OverviewDesignContext {
        OverviewDesignContext(model: model, geometry: TransitionGeometry(), screenIndex: screen,
                              screenName: screen == 0 ? "External Display" : "Built-in Retina Display", screenSize: size,
                              topInset: top, bottomInset: 0, close: {}, open: { _ in }, move: { _, _ in }, go: { _ in },
                              act: { _ in }, cycleApp: {}, backAndForth: {})
    }

    static func snapshot() -> WorkspaceSnapshot {
        func window(_ id: UInt32, _ app: String, _ bundle: String, _ title: String, floating: Bool = false,
                    fullscreen: Bool = false) -> OverviewWindow {
            OverviewWindow(id: id, appName: app, bundleID: bundle, title: title,
                           layout: floating ? "floating" : "h_tiles", isFullscreen: fullscreen)
        }
        let windows: [String: [OverviewWindow]] = [
            "1": [window(101, "Zen", "app.zen-browser.zen", "GitHub — pull requests"),
                  window(102, "Zen", "app.zen-browser.zen", "Docs — SwiftUI")],
            "2": [window(201, "Cursor", "com.todesktop.230313mzl4w4u92", "server.ts — api"),
                  window(202, "iTerm2", "com.googlecode.iterm2", "zsh — ~/code/api", floating: true),
                  window(203, "iTerm2", "com.googlecode.iterm2", "htop", floating: true)],
            "3": [window(301, "Google Chrome", "com.google.Chrome", "Research notes — Google Chrome")],
            "4": [window(401, "Figma", "com.figma.Desktop", "Overview — explorations")],
            "5": [window(501, "Spotify", "com.spotify.client", "Deep Focus", floating: true)],
            "6": [window(601, "Slack", "com.tinyspeck.slackmacgap", "#general")],
            "7": [window(701, "Mail", "com.apple.mail", "Inbox")],
            "D": [window(801, "Claude", "com.anthropic.claudefordesktop", "Claude")],
            "F": [window(901, "T3 Code (Nightly)", "t3code", "AeroSpace Workspace Overview Tool"),
                  window(602, "iTerm2", "com.googlecode.iterm2", "swift build", floating: true)],
            "W": [window(1001, "Notion", "notion.id", "Budget"), window(1002, "Notion", "notion.id", "Reading list"),
                  window(1003, "Finder", "com.apple.finder", "Downloads", floating: true),
                  window(1004, "Safari", "com.apple.Safari", "Apple Developer Documentation"),
                  window(1005, "Xcode", "com.apple.dt.Xcode", "AeroOverview — KeyboardDesign.swift", fullscreen: true)],
            "M": [window(1101, "Messages", "com.apple.MobileSMS", "Messages")],
            "web": [window(1201, "Safari", "com.apple.Safari", "Hacker News")],
        ]
        func workspaces(_ names: [String], visible: String, focused: String?) -> [OverviewWorkspace] {
            names.map { OverviewWorkspace(id: $0, isFocused: $0 == focused, isVisible: $0 == visible, windows: windows[$0] ?? []) }
        }
        let external = ["1", "2", "3", "4", "5", "A", "B", "E", "G", "I", "M", "N", "O", "P", "Q", "R", "S", "T", "U",
                        "W", "X", "Y", "Z", "web"]
        let builtIn = ["6", "7", "8", "9", "C", "D", "F", "V"]
        return WorkspaceSnapshot(monitors: [
            OverviewMonitor(id: 1, screenIndex: 0, workspaces: workspaces(external, visible: "3", focused: nil)),
            OverviewMonitor(id: 2, screenIndex: 1, workspaces: workspaces(builtIn, visible: "F", focused: "F")),
        ])
    }

    /// A stand-in capture: an app-tinted window with a title bar and a few content bars.
    static func thumbnail(for window: OverviewWindow) -> CGImage? {
        let width = 960, height = 600
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let hue = CGFloat(abs(window.appName.hashValue % 360)) / 360
        let base = NSColor(hue: hue, saturation: 0.45, brightness: window.appName == "Notion" ? 0.95 : 0.22, alpha: 1)
        context.setFillColor(base.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(NSColor(white: 0.16, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: height - 44, width: width, height: 44))
        for (index, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            context.setFillColor(color.cgColor)
            context.fillEllipse(in: CGRect(x: 18 + index * 26, y: height - 30, width: 16, height: 16))
        }
        context.setFillColor(NSColor(hue: hue, saturation: 0.7, brightness: 0.85, alpha: 1).cgColor)
        context.fill(CGRect(x: 40, y: height - 210, width: width - 80, height: 120))
        context.setFillColor(NSColor(white: window.appName == "Notion" ? 0 : 1, alpha: 0.22).cgColor)
        for row in 0..<9 {
            let w = 260 + (row * 97 + Int(window.id)) % 520
            context.fill(CGRect(x: 40, y: height - 250 - row * 38, width: w, height: 14))
        }
        return context.makeImage()
    }
}
