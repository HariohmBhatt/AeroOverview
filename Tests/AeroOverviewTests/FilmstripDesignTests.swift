import AppKit
import SwiftUI
import XCTest
@testable import AeroOverview

final class FilmstripDesignTests: XCTestCase {
    @MainActor
    func testWorkspaceOrderAndDetailFrame() {
        let model = fixture()
        let external = context(model, screen: 0)
        let laptop = context(model, screen: 1)
        XCTAssertEqual(Array((FilmstripDesign.workspaceOrder(external) ?? []).prefix(4)), ["1", "2", "3", "W"])
        XCTAssertEqual(FilmstripDesign.workspaceOrder(laptop), ["6", "D", "F", "7", "8", "9", "C", "V"])
        XCTAssertEqual(FilmstripDesign.detailFrame(laptop), CGRect(origin: .zero, size: laptop.screenSize))
    }

    @MainActor
    func testRenderFilmstrip() throws {
        guard ProcessInfo.processInfo.environment["FILMSTRIP_RENDER"] == "1" else {
            throw XCTSkip("Set FILMSTRIP_RENDER=1 to render both displays")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AeroOverview-Filmstrip")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let model = fixture()
        let wallpaper = NSImage(contentsOfFile: "/System/Library/Desktop Pictures/Sonoma.heic")
        for entry in model.snapshot!.workspaces.flatMap(\.windows) where entry.appName != "Calendar" {
            let renderer = ImageRenderer(content: SampleWindow(window: entry, wallpaper: wallpaper))
            model.updateThumbnail(try XCTUnwrap(renderer.cgImage), for: entry.id)
        }
        for screen in 0...1 {
            let ctx = context(model, screen: screen)
            let workspace = try XCTUnwrap(model.snapshot?.monitors[screen].workspaces.first(where: \.isVisible))
            model.selection = workspace.id
            model.detail = DetailSelection(workspace: workspace.id, windowID: workspace.windows[1].id)
            for detail in [false, true] {
                let size = ctx.screenSize
                let scene = ZStack {
                    Color(white: 0.35)
                    if let wallpaper {
                        Image(nsImage: wallpaper).resizable().scaledToFill()
                            .frame(width: size.width, height: size.height).clipped()
                    }
                    Color(cgColor: FilmstripDesign.chrome.backdropTint)
                    if detail { FilmstripDesign.detail(ctx) } else { FilmstripDesign.overview(ctx) }
                }
                .frame(width: size.width, height: size.height)
                let host = NSHostingView(rootView: scene)
                let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                                      backing: .buffered, defer: false)
                window.contentView = host
                settle(host)
                let anchor = detail
                    ? ctx.geometry.detailWindows.object(forKey: NSNumber(value: model.detail!.windowID!))
                    : ctx.geometry.cards.object(forKey: workspace.id as NSString)
                let view = try XCTUnwrap(anchor)
                XCTAssertEqual(view.convert(view.bounds, to: host).midX, size.width / 2, accuracy: 6)
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let path = directory.appendingPathComponent("\(screen == 0 ? "external" : "builtin")-L\(detail ? 2 : 1).png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: path)
                print("Rendered \(path.path)")
                if !detail {
                    XCTAssertNotNil(ctx.geometry.previews.object(forKey: NSNumber(value: workspace.windows[0].id)))
                    model.scrubbing = true
                    model.scrubScroll = screen == 0 ? "Z" : "V"
                    settle(host)
                    let revealed = try XCTUnwrap(ctx.geometry.cards.object(forKey: model.scrubScroll! as NSString))
                    XCTAssertEqual(revealed.convert(revealed.bounds, to: host).midX, size.width / 2, accuracy: 6)
                    model.scrubbing = false
                    model.scrubScroll = nil
                }
                if detail && screen == 0 {
                    model.detail = DetailSelection(workspace: "2", windowID: 80, appBundleID: "com.apple.Terminal")
                    settle(host)
                    let remote = try XCTUnwrap(ctx.geometry.detailWindows.object(forKey: 80))
                    XCTAssertEqual(remote.convert(remote.bounds, to: host).midX, size.width / 2, accuracy: 6)
                    model.detail = DetailSelection(workspace: "W", windowID: 118)
                    settle(host)
                    let last = try XCTUnwrap(ctx.geometry.detailWindows.object(forKey: 118))
                    XCTAssertEqual(last.convert(last.bounds, to: host).midX, size.width / 2, accuracy: 6)
                    model.detail = DetailSelection(workspace: "Z", windowID: nil)
                    settle(host)
                    XCTAssertTrue(model.detailWindows.isEmpty)
                }
                window.contentView = nil
            }
        }
    }

    @MainActor
    private func settle(_ view: NSView) {
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
    }

    @MainActor
    private func context(_ model: OverlayModel, screen: Int) -> OverviewDesignContext {
        OverviewDesignContext(model: model, geometry: TransitionGeometry(), screenIndex: screen,
                              screenName: screen == 0 ? "External Display" : "Built-in Retina Display",
                              screenSize: screen == 0 ? CGSize(width: 2560, height: 1440) : CGSize(width: 1512, height: 982),
                              topInset: screen == 0 ? 25 : 38, bottomInset: 16, close: {}, open: { _ in },
                              move: { _, _ in }, go: { _ in }, act: { _ in }, cycleApp: {}, backAndForth: {})
    }

    @MainActor
    private func fixture() -> OverlayModel {
        let model = OverlayModel()
        func window(_ id: UInt32, _ app: String, _ bundle: String, _ title: String, floats: Bool = false) -> OverviewWindow {
            OverviewWindow(id: id, appName: app, bundleID: bundle, title: title, layout: floats ? "floating" : "h_tiles")
        }
        let contents: [String: [OverviewWindow]] = [
            "1": [window(10, "Safari", "com.apple.Safari", "Release notes")],
            "2": [window(20, "TextEdit", "com.apple.TextEdit", "Workspace notes"),
                  window(21, "Terminal", "com.apple.Terminal", "swift build", floats: true),
                  window(22, "Terminal", "com.apple.Terminal", "zsh · AeroOverview", floats: true)],
            "3": [window(30, "Preview", "com.apple.Preview", "Sonoma.heic")],
            "W": (100...118).map { window($0, "Calendar", "com.apple.iCal", "Calendar \($0 - 99)") },
            "6": [window(60, "Preview", "com.apple.Preview", "Sonoma.heic")],
            "D": [window(70, "Safari", "com.apple.Safari", "Release notes")],
            "F": [window(80, "Terminal", "com.apple.Terminal", "swift build", floats: true),
                  window(82, "Calendar", "com.apple.iCal", "Work calendar"),
                  window(81, "TextEdit", "com.apple.TextEdit", "Workspace notes")]
        ]
        let keys = ["12345ABEGIMNOPQRSTUWXYZ", "6789CDFV"]
        model.snapshot = WorkspaceSnapshot(monitors: keys.enumerated().map { screen, ids in
            OverviewMonitor(id: screen + 1, screenIndex: screen, workspaces: ids.map { character in
                let id = String(character)
                return OverviewWorkspace(id: id, isFocused: id == "F", isVisible: id == "2" || id == "F",
                                         windows: contents[id] ?? [])
            })
        })
        return model
    }
}

private struct SampleWindow: View {
    let window: OverviewWindow
    let wallpaper: NSImage?

    var body: some View {
        let terminal = window.appName == "Terminal"
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach([Color.red, .yellow, .green].indices, id: \.self) { i in
                    Circle().fill([Color.red, .yellow, .green][i]).frame(width: 10, height: 10)
                }
                Spacer()
                Text(window.displayTitle).font(.system(size: 12, weight: .semibold))
                Spacer()
            }
            .padding(10).background(.gray.opacity(0.16))
            if terminal {
                VStack(alignment: .leading, spacing: 6) {
                    Text("studio  ~/Developer/AeroOverview").foregroundStyle(.mint)
                    Text("$ swift build")
                    Text("Building for debugging…")
                    Text("[7/7] Linking AeroOverview")
                    Text("Build complete! (1.42s)").foregroundStyle(.green)
                    Text("$ ▌")
                }
                .font(.system(size: 16, design: .monospaced)).padding(18)
            } else if window.appName == "Preview", let wallpaper {
                Image(nsImage: wallpaper).resizable().scaledToFill()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(window.appName == "Safari" ? "AeroOverview" : "Workspace notes")
                        .font(.system(size: 35, weight: .semibold, design: .serif))
                    Divider()
                    Text(window.appName == "Safari" ? "Release notes" : "Wednesday, November 18")
                        .font(.title3.weight(.medium))
                    Text("Swipe up with four fingers to see the workspaces on this display. Select a window to focus it.")
                        .font(.system(size: 18, design: .serif))
                }
                .padding(27)
            }
            Spacer(minLength: 0)
        }
        .frame(width: 620, height: 315, alignment: .topLeading).clipped()
        .background(terminal ? Color(white: 0.09) : Color(red: 0.96, green: 0.95, blue: 0.91))
        .foregroundStyle(terminal ? .white : .black)
    }
}
