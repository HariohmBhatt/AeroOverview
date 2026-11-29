import AppKit
import SwiftUI
import XCTest
@testable import AeroOverview

/// Layout checks for the Glass design, plus optional PNG snapshots of L1 and L2.
/// Set GLASS_SNAPSHOT_DIR to a directory to write the PNGs (they are skipped otherwise).
@MainActor
final class GlassDesignTests: XCTestCase {
    private static let external = CGSize(width: 2560, height: 1440)
    private static let builtIn = CGSize(width: 1512, height: 982)

    override func setUp() async throws {
        GlassScreens.override = [
            0: GlassScreenInfo(size: Self.external, usable: CGRect(x: 0, y: 25, width: 2560, height: 1415),
                               name: "External Display", builtIn: false),
            1: GlassScreenInfo(size: Self.builtIn, usable: CGRect(x: 2560, y: 38, width: 1512, height: 944),
                               name: "Built-in Retina Display", builtIn: true),
        ]
    }

    override func tearDown() async throws {
        GlassScreens.override = nil
        GlassDesign.snapshotMode = false
    }

    func testOrderFitsAndFrames() {
        let model = Self.fixtureModel()
        let external = context(model, screen: 0)
        let order = GlassDesign.workspaceOrder(external) ?? []
        XCTAssertEqual(order.prefix(7), ["1", "2", "3", "4", "5", "E", "M"])
        XCTAssertEqual(Set(order), Set(model.snapshot!.monitors[0].workspaces.map(\.id)))

        for (screen, size, top) in [(0, Self.external, CGFloat(25)), (1, Self.builtIn, CGFloat(38))] {
            let ui = glassUIScale(size)
            let layout = GlassL1Layout(monitors: model.snapshot!.monitors, here: screen,
                                       aspect: { GlassScreens.info($0)?.aspect ?? 1.6 },
                                       maxWidth: size.width - 120 * ui, availableHeight: size.height - top - 220, ui: ui)
            XCTAssertTrue(layout.fits, "screen \(screen) should fit without scrolling")
            XCTAssertEqual(layout.sections.first?.screenIndex, screen)
            XCTAssertEqual(layout.sections.map(\.workspaceCount).reduce(0, +), 31)

            let frame = GlassDesign.detailFrame(context(model, screen: screen))
            XCTAssertGreaterThan(frame.width, 0)
            XCTAssertGreaterThan(frame.height, 300)
            XCTAssertTrue(CGRect(origin: .zero, size: size).contains(frame))
        }
    }

    func testTilesUseDesktopFramesAndKeepFloatingOnTop() {
        let windows = [OverviewWindow(id: 1, appName: "A", bundleID: nil, title: nil, layout: "h_tiles"),
                       OverviewWindow(id: 2, appName: "B", bundleID: nil, title: nil, layout: "floating")]
        let tree = GlassTiles.unitFrames(windows, top: nil, desktop: [:], usable: nil)
        XCTAssertEqual(tree[1]?.rect, CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertGreaterThan(tree[2]!.z, tree[1]!.z)

        let usable = CGRect(x: 100, y: 0, width: 1000, height: 500)
        let desktop: [UInt32: DesktopWindow] = [1: DesktopWindow(bounds: CGRect(x: 100, y: 0, width: 500, height: 500), order: 1),
                       2: DesktopWindow(bounds: CGRect(x: 600, y: 250, width: 250, height: 250), order: 0)]
        let measured = GlassTiles.unitFrames(windows, top: nil, desktop: desktop, usable: usable)
        XCTAssertEqual(measured[1]?.rect, CGRect(x: 0, y: 0, width: 0.5, height: 1))
        XCTAssertEqual(measured[2]?.rect, CGRect(x: 0.5, y: 0.5, width: 0.25, height: 0.5))
    }

    func testSnapshots() throws {
        guard let directory = ProcessInfo.processInfo.environment["GLASS_SNAPSHOT_DIR"] else {
            throw XCTSkip("Set GLASS_SNAPSHOT_DIR to write Glass snapshots")
        }
        GlassDesign.snapshotMode = true
        let url = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let model = Self.fixtureModel()

        model.selection = "2"
        try render(GlassDesign.overview(context(model, screen: 0)), size: Self.external, to: url, "glass-l1-external")
        model.selection = "F"
        try render(GlassDesign.overview(context(model, screen: 1)), size: Self.builtIn, to: url, "glass-l1-builtin")

        model.selection = "2"
        model.detail = DetailSelection(workspace: "2", windowID: 22)
        try render(GlassDesign.detail(context(model, screen: 0)), size: Self.external, to: url, "glass-l2-external")
        model.closeConfirmation = 23
        model.detail = DetailSelection(workspace: "2", windowID: 23, appBundleID: "com.googlecode.iterm2")
        try render(GlassDesign.detail(context(model, screen: 0)), size: Self.external, to: url, "glass-l2-app-external")
        model.closeConfirmation = nil
        model.selection = "F"
        model.detail = DetailSelection(workspace: "F", windowID: 61)
        try render(GlassDesign.detail(context(model, screen: 1)), size: Self.builtIn, to: url, "glass-l2-builtin")
        model.detail = DetailSelection(workspace: "E", windowID: 51)
        try render(GlassDesign.detail(context(model, screen: 0)), size: Self.external, to: url, "glass-l2-many")
        model.detail = DetailSelection(workspace: "Q", windowID: nil)
        try render(GlassDesign.detail(context(model, screen: 0)), size: Self.external, to: url, "glass-l2-empty")
    }

    // MARK: - Helpers

    private func context(_ model: OverlayModel, screen: Int) -> OverviewDesignContext {
        let size = screen == 0 ? Self.external : Self.builtIn
        return OverviewDesignContext(
            model: model, geometry: TransitionGeometry(), screenIndex: screen,
            screenName: screen == 0 ? "External Display" : "Built-in Retina Display", screenSize: size,
            topInset: screen == 0 ? 25 : 38, bottomInset: 0,
            close: {}, open: { _ in }, move: { _, _ in }, go: { _ in }, act: { _ in }, cycleApp: {}, backAndForth: {})
    }

    private func render<V: View>(_ view: V, size: CGSize, to directory: URL, _ name: String) throws {
        // Stand-ins for what the panel draws behind the SwiftUI views: the wallpaper, its blur and the dim tint.
        let root = ZStack {
            Self.wallpaper
            Color(cgColor: GlassDesign.chrome.backdropTint)
            view
        }
        .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: root)
        renderer.scale = 1
        guard let image = renderer.cgImage else { return XCTFail("No image for \(name)") }
        let rep = NSBitmapImageRep(cgImage: image)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: directory.appendingPathComponent(name + ".png"))
    }

    private static var wallpaper: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.06, green: 0.05, blue: 0.2), Color(red: 0.24, green: 0.1, blue: 0.42),
                                    Color(red: 0.55, green: 0.16, blue: 0.4), Color(red: 0.08, green: 0.2, blue: 0.45)],
                           startPoint: .top, endPoint: .bottom)
            Ellipse().fill(Color(red: 0.85, green: 0.25, blue: 0.4).opacity(0.7)).frame(width: 1900, height: 520)
                .offset(x: -500, y: 120).blur(radius: 120)
            Ellipse().fill(Color(red: 0.1, green: 0.5, blue: 0.9).opacity(0.7)).frame(width: 1700, height: 480)
                .offset(x: 600, y: 420).blur(radius: 130)
            Ellipse().fill(Color(red: 0.55, green: 0.2, blue: 0.95).opacity(0.6)).frame(width: 1400, height: 420)
                .offset(x: 500, y: -380).blur(radius: 120)
        }
    }

    // MARK: - Fixture: the user's two monitors and 31 workspaces, with a busy day of windows

    private static func fixtureModel() -> OverlayModel {
        func window(_ id: UInt32, _ app: String, _ bundle: String?, _ title: String, _ layout: String = "h_tiles",
                    fullscreen: Bool = false) -> OverviewWindow {
            OverviewWindow(id: id, appName: app, bundleID: bundle, title: title, layout: layout, isFullscreen: fullscreen)
        }
        let windows: [String: [OverviewWindow]] = [
            "1": [window(11, "Zen", "app.zen-browser.zen", "GitHub — pull requests"),
                  window(12, "Zen", "app.zen-browser.zen", "Docs — SwiftUI")],
            "2": [window(21, "Cursor", "com.todesktop.230313mzl4w4u92", "server.ts — api"),
                  window(22, "iTerm2", "com.googlecode.iterm2", "htop", "floating"),
                  window(23, "iTerm2", "com.googlecode.iterm2", "zsh — ~/code/api", "floating")],
            "3": [window(31, "Google Chrome", "com.google.Chrome", "Research notes — Google Chrome")],
            "4": [window(41, "Figma", "com.figma.Desktop", "Overview — explorations")],
            "5": [window(42, "Spotify", "com.spotify.client", "Deep Focus", "floating")],
            "E": [window(51, "Xcode", "com.apple.dt.Xcode", "AeroOverview — GlassDesign.swift"),
                  window(52, "Simulator", "com.apple.iphonesimulator", "iPhone 17 Pro"),
                  window(53, "Safari", "com.apple.Safari", "Developer Documentation"),
                  window(54, "Preview", "com.apple.Preview", "mockup.png"),
                  window(55, "Terminal", "com.apple.Terminal", "swift test"),
                  window(56, "Notes", "com.apple.Notes", "Glass ideas"),
                  window(57, "Finder", "com.apple.finder", "Downloads", "floating")],
            "M": [window(71, "Messages", "com.apple.MobileSMS", "Messages")],
            "W": [window(81, "Notion", "notion.id", "Budget", "v_accordion"),
                  window(82, "Notion", "notion.id", "Reading list", "v_accordion")],
            "6": [window(91, "Slack", "com.tinyspeck.slackmacgap", "#general")],
            "7": [window(92, "Mail", "com.apple.mail", "Inbox")],
            "D": [window(93, "Claude", "com.anthropic.claudefordesktop", "Claude")],
            "F": [window(61, "T3 Code (Nightly)", "t3code", "AeroSpace Workspace Overview Tool"),
                  window(62, "iTerm2", "com.googlecode.iterm2", "swift build", "floating")],
        ]
        func workspaces(_ names: [String], visible: String, focused: String?) -> [OverviewWorkspace] {
            names.map { OverviewWorkspace(id: $0, isFocused: $0 == focused, isVisible: $0 == visible,
                                          windows: windows[$0] ?? []) }
        }
        let snapshot = WorkspaceSnapshot(monitors: [
            OverviewMonitor(id: 1, screenIndex: 0, workspaces: workspaces(
                ["1", "2", "3", "4", "5", "A", "B", "E", "G", "I", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "W",
                 "X", "Y", "Z"], visible: "3", focused: nil)),
            OverviewMonitor(id: 2, screenIndex: 1, workspaces: workspaces(
                ["6", "7", "8", "9", "C", "D", "F", "V"], visible: "F", focused: "F")),
        ])
        let model = OverlayModel()
        model.snapshot = snapshot
        model.session = UUID()
        model.updateDesktopFrames([
            31: DesktopWindow(bounds: CGRect(x: 10, y: 35, width: 2540, height: 1395), order: 2),
            61: DesktopWindow(bounds: CGRect(x: 2568, y: 46, width: 1496, height: 928), order: 1),
            62: DesktopWindow(bounds: CGRect(x: 3300, y: 420, width: 640, height: 430), order: 0),
        ], for: snapshot)
        // Some windows have no thumbnail yet: they fall back to their app icon.
        let missing: Set<UInt32> = [42, 54, 56, 71, 93]
        for workspace in snapshot.workspaces {
            for window in workspace.windows where !missing.contains(window.id) {
                model.updateThumbnail(thumbnail(for: window), for: window.id)
            }
        }
        return model
    }

    /// A fake window: title bar, sidebar and text lines in an app-specific palette.
    private static func thumbnail(for window: OverviewWindow) -> CGImage {
        let width = window.isFloating ? 480 : 720, height = window.isFloating ? 320 : 450
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        var hash: UInt32 = 2166136261
        for byte in window.appName.utf8 { hash = (hash ^ UInt32(byte)) &* 16777619 }
        let dark = ["iTerm2", "Cursor", "Terminal", "Xcode", "Spotify", "Figma"].contains(window.appName)
        let hue = CGFloat(hash % 360) / 360
        let accent = NSColor(hue: hue, saturation: 0.7, brightness: 0.95, alpha: 1).cgColor
        context.setFillColor(dark ? CGColor(red: 0.1, green: 0.1, blue: 0.13, alpha: 1)
                                  : CGColor(red: 0.97, green: 0.97, blue: 0.98, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(dark ? CGColor(red: 0.16, green: 0.16, blue: 0.2, alpha: 1)
                                  : CGColor(red: 0.9, green: 0.9, blue: 0.92, alpha: 1))
        context.fill(CGRect(x: 0, y: height - 28, width: width, height: 28))
        for (index, color) in [CGColor(red: 1, green: 0.37, blue: 0.34, alpha: 1),
                               CGColor(red: 1, green: 0.74, blue: 0.18, alpha: 1),
                               CGColor(red: 0.16, green: 0.78, blue: 0.25, alpha: 1)].enumerated() {
            context.setFillColor(color)
            context.fillEllipse(in: CGRect(x: 11 + index * 15, y: height - 19, width: 9, height: 9))
        }
        context.setFillColor(dark ? CGColor(red: 0.13, green: 0.13, blue: 0.17, alpha: 1)
                                  : CGColor(red: 0.93, green: 0.93, blue: 0.95, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 4, height: height - 56))
        context.setFillColor(accent)
        context.fill(CGRect(x: width / 4 + 60, y: height - 300, width: width / 2, height: 160))
        for line in 0..<12 {
            context.setFillColor(dark ? CGColor(gray: 1, alpha: 0.25) : CGColor(gray: 0, alpha: 0.18))
            context.fill(CGRect(x: width / 4 + 60, y: height - 360 - line * 42,
                                width: (width / 2) - (line * 37 % 260), height: 16))
        }
        return context.makeImage()!
    }
}
