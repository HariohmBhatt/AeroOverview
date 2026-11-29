import AppKit
import SwiftUI
import XCTest
@testable import AeroOverview

final class CanvasDesignTests: XCTestCase {
    @MainActor
    func testOrderUsesLocalPostersThenLocalEmptyKeys() {
        let model = fixture()
        let local = context(model, screen: 1)
        XCTAssertEqual(CanvasDesign.workspaceOrder(local), ["6", "7", "D", "F", "8", "9", "C", "V"])
        XCTAssertEqual(CanvasDesign.detailFrame(local), CGRect(origin: .zero, size: local.screenSize))
    }

    @MainActor
    func testRenderCanvas() throws {
        guard ProcessInfo.processInfo.environment["AERO_RENDER_CANVAS"] == "1" else {
            throw XCTSkip("Set AERO_RENDER_CANVAS=1 to render both displays")
        }
        _ = NSApplication.shared
        let model = fixture()
        let notes = [
            "swift build\nBuilding for debugging…\n[1/4] Compiling AeroOverview\n[2/4] Linking AeroOverview\nBuild complete! (1.83s)",
            "git status --short\n M Sources/Workspace.swift\n M Tests/LayoutTests.swift\n\ngit branch --show-current\nnative-canvas"
        ]
        for (index, note) in notes.enumerated() {
            let terminal = VStack(alignment: .leading, spacing: 14) {
                Text("❯  ~/code/aerospace-overview").foregroundStyle(.mint)
                Text(note).foregroundStyle(.white.opacity(0.89))
                Text("❯  ▏").foregroundStyle(.mint)
            }.font(.system(size: 17, design: .monospaced))
                .padding(24).frame(width: 580, height: 410, alignment: .topLeading)
                .background(Color(red: 0.055, green: 0.085, blue: 0.095))
            let id = model.snapshot!.workspaces.first { $0.id == "2" }!.windows[index].id
            model.updateThumbnail(try XCTUnwrap(ImageRenderer(content: terminal).cgImage), for: id)
        }

        let document = VStack(alignment: .leading, spacing: 13) {
            Text("DEVELOPER DOCUMENTATION").font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.blue)
            Text("SwiftUI").font(.system(size: 56, weight: .bold, design: .serif))
            Divider()
            Text("Window management").font(.title2.weight(.semibold))
            Text("Organize windows and scenes in your app.").font(.body)
            Text("WindowGroup     Window     Settings").font(.system(size: 14, design: .monospaced))
                .foregroundStyle(.blue).padding(.top, 12)
        }.padding(26).frame(width: 520, height: 310, alignment: .topLeading)
            .foregroundStyle(.black).background(Color(white: 0.95))
        let documentID = model.snapshot!.workspaces.first { $0.id == "1" }!.windows.last!.id
        model.updateThumbnail(try XCTUnwrap(ImageRenderer(content: document).cgImage), for: documentID)

        let editor = VStack(alignment: .leading, spacing: 13) {
            Text("EXPLORER     /     Sources     /     Workspace.swift").font(.caption)
            Divider()
            Text("import SwiftUI").foregroundStyle(.pink)
            Text("struct Workspace: Identifiable {").foregroundStyle(.cyan)
            Text("    let id: String\n    var windows: [Window]\n}").foregroundStyle(.white)
            Text("extension Workspace {\n    var isEmpty: Bool { windows.isEmpty }\n}").foregroundStyle(.mint)
        }.font(.system(size: 15, design: .monospaced))
            .padding(22).frame(width: 520, height: 310, alignment: .topLeading)
            .foregroundStyle(.white.opacity(0.8)).background(Color(red: 0.085, green: 0.095, blue: 0.14))
        let editorID = model.snapshot!.workspaces.first { $0.id == "2" }!.windows.last!.id
        model.updateThumbnail(try XCTUnwrap(ImageRenderer(content: editor).cgImage), for: editorID)

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AeroOverview-Canvas")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for screen in 0..<2 {
            let c = context(model, screen: screen)
            model.selection = screen == 0 ? "2" : "F"
            let local = model.snapshot!.monitors[screen]
            let space = local.workspaces.first { $0.id == model.selection }!
            model.detail = DetailSelection(workspace: space.id, windowID: space.windows.first!.id)
            try render(CanvasDesign.overview(c), c, directory.appendingPathComponent("L1-\(screen + 1).png")) {
                XCTAssertNotNil(c.geometry.header?.window)
                let anchors = Set(c.geometry.cards.keyEnumerator().allObjects.compactMap { $0 as? String })
                XCTAssertEqual(anchors, Set(local.workspaces.map(\.id)))
                for ws in local.workspaces {
                    for w in ws.windows.prefix(3) { XCTAssertNotNil(c.geometry.previews.object(forKey: NSNumber(value: w.id))?.window) }
                }
            }
            try render(CanvasDesign.detail(c), c, directory.appendingPathComponent("L2-\(screen + 1).png")) {
                for w in space.windows {
                    XCTAssertNotNil(c.geometry.detailWindows.object(forKey: NSNumber(value: w.id))?.window)
                }
            }
        }

        let c = context(model, screen: 0)
        let sameApp = model.snapshot!.workspaces.first { $0.id == "F" }!.windows.last!
        model.detail = DetailSelection(workspace: "2", windowID: sameApp.id, appBundleID: sameApp.bundleID)
        model.closeConfirmation = sameApp.id
        try render(CanvasDesign.detail(c), c, directory.appendingPathComponent("L2-same-app.png")) {
            let ids = c.geometry.detailWindows.keyEnumerator().allObjects.compactMap { ($0 as? NSNumber)?.uint32Value }
            XCTAssertEqual(Set(ids), Set(model.detailWindows.map(\.id)))
            XCTAssertEqual(Set(model.detailWindows.map(\.workspace)), ["2", "F"])
        }
    }

    @MainActor
    private func render<V: View>(_ view: V, _ context: OverviewDesignContext, _ url: URL, verify: () -> Void) throws {
        let size = context.screenSize
        let rect = CGRect(origin: .zero, size: size)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height)
            .background(Color(red: 0.067, green: 0.067, blue: 0.085)))
        host.sizingOptions = []
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -12000, y: -12000))
        host.frame = rect
        window.displayIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.10))
        host.layoutSubtreeIfNeeded()
        verify()
        let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: rect))
        host.cacheDisplay(in: rect, to: image)
        try XCTUnwrap(image.representation(using: .png, properties: [:])).write(to: url)
        print(url.path)
        window.close()
    }

    @MainActor
    private func context(_ model: OverlayModel, screen: Int) -> OverviewDesignContext {
        let external = screen == 0
        return OverviewDesignContext(model: model, geometry: TransitionGeometry(), screenIndex: model.snapshot!.monitors[screen].screenIndex,
            screenName: external ? "External Display" : "Built-in Retina Display",
            screenSize: external ? CGSize(width: 2560, height: 1440) : CGSize(width: 1512, height: 982),
            topInset: external ? 25 : 38, bottomInset: 5, close: {}, open: { _ in },
            move: { _, _ in }, go: { _ in }, act: { _ in }, cycleApp: {}, backAndForth: {})
    }

    @MainActor
    private func fixture() -> OverlayModel {
        let browser = ("Zen", "app.zen-browser.zen", "SwiftUI documentation", "h_tiles")
        let term = ("iTerm2", "com.googlecode.iterm2", "zsh · ~/code", "floating")
        let items: [String: [(String, String, String, String)]] = [
            "1": [browser, ("Zen", "app.zen-browser.zen", "Pull requests", "h_tiles")],
            "2": [term, ("iTerm2", "com.googlecode.iterm2", "Git status", "floating"), ("Cursor", "com.todesktop.230313mzl4w4u92", "Workspace.swift", "h_tiles")],
            "3": [("Google Chrome", "com.google.Chrome", "Research notes", "h_tiles")],
            "4": [("Figma", "com.figma.Desktop", "Overview explorations", "v_tiles")],
            "5": [("Spotify", "com.spotify.client", "Deep Focus", "floating")],
            "M": [("Messages", "com.apple.MobileSMS", "Messages", "h_tiles")],
            "W": [("Notion", "notion.id", "Budget", "v_tiles"), ("Notion", "notion.id", "Reading list", "v_tiles")],
            "6": [("Slack", "com.tinyspeck.slackmacgap", "#general", "v_tiles")],
            "7": [("Mail", "com.apple.mail", "Inbox", "v_tiles")],
            "D": [("Claude", "com.anthropic.claudefordesktop", "Claude", "h_tiles")],
            "F": [("T3 Code (Nightly)", "t3code", "AeroSpace Workspace Overview", "h_tiles"), term]
        ]
        let builtInIndex = NSScreen.screens.firstIndex { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return CGDisplayIsBuiltin(id) != 0
        } ?? 1
        let externalIndex = NSScreen.screens.indices.first { $0 != builtInIndex } ?? (builtInIndex + 1)
        var nextID: UInt32 = 0
        let model = OverlayModel()
        model.snapshot = WorkspaceSnapshot(monitors: ["12345ABEGIMNOPQRSTUWXYZ", "6789CDFV"].enumerated().map { index, names in
            OverviewMonitor(id: index + 1, screenIndex: index == 0 ? externalIndex : builtInIndex, workspaces: names.map(String.init).map { id in
                OverviewWorkspace(id: id, isFocused: id == "F", isVisible: ["F", "3"].contains(id),
                    windows: items[id, default: []].map { app, bundle, title, layout in
                        nextID += 1
                        return OverviewWindow(id: nextID, appName: app, bundleID: bundle, title: title, layout: layout)
                    })
            })
        })
        return model
    }
}
