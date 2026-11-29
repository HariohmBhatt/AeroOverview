import AppKit
import SwiftUI
import XCTest
@testable import AeroOverview

final class SpatialDesignTests: XCTestCase {
    func testNavigationOrderMatchesPrimaryFilmstripDisplayAndTray() async {
        await MainActor.run {
            let model = Self.fixture()
            XCTAssertEqual(SpatialDesign.workspaceOrder(Self.context(model, display: Self.displays[0])),
                           ["1", "2", "4", "5", "M", "W", "3", "A", "B", "E", "G", "I", "N", "O", "P",
                            "Q", "R", "S", "T", "U", "X", "Y", "Z"])
            XCTAssertEqual(SpatialDesign.workspaceOrder(Self.context(model, display: Self.displays[1])),
                           ["6", "7", "D", "F", "8", "9", "C", "V"])
        }
    }

    func testRendersBothDisplaysWhenRequested() async throws {
        guard ProcessInfo.processInfo.environment["AERO_SPATIAL_PNGS"] == "1" else { return }
        try await MainActor.run {
            _ = NSApplication.shared
            let model = Self.fixture()
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("aero-spatial-proof")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for window in (model.snapshot?.workspaces ?? []).flatMap(\.windows) {
                guard window.id != 10 && window.id != 14 && window.id != 22 else { continue }
                model.updateThumbnail(Self.fixtureThumbnail(window), for: window.id)
            }

            for display in Self.displays {
                let context = Self.context(model, display: display)
                let suffix = display.builtIn ? "macbook" : "external"
                model.selection = display.builtIn ? "F" : "2"
                let expectedCards = display.builtIn ? ["6", "7", "D", "F"] : ["1", "2", "3", "4", "5", "M", "W"]
                try Self.render(SpatialOverview(context: context, displays: Self.displays), context: context,
                                to: directory.appendingPathComponent("L1-\(suffix).png")) { _ in
                    XCTAssertEqual(Set(context.geometry.cards.keyEnumerator().allObjects.compactMap { $0 as? String }),
                                   Set(expectedCards))
                    let monitor = model.snapshot?.monitors.first { $0.screenIndex == display.index }
                    let expectedPreviews = (monitor?.workspaces ?? []).flatMap(\.windows).map(\.id)
                    let previewIDs = context.geometry.previews.keyEnumerator().allObjects.compactMap { $0 as? NSNumber }
                    XCTAssertEqual(Set(previewIDs.map(\.uint32Value)), Set(expectedPreviews))
                    XCTAssertNotNil(context.geometry.header?.window)
                }

                let emptyID = display.builtIn ? "V" : "Z"
                if display.builtIn {
                    model.selection = emptyID
                } else {
                    model.scrubScroll = emptyID
                    model.scrubbing = true
                }
                try Self.render(SpatialOverview(context: context, displays: Self.displays), context: context,
                                to: directory.appendingPathComponent("L1-empty-\(suffix).png")) { host in
                    guard let anchor = context.geometry.cards.object(forKey: emptyID as NSString) else {
                        return XCTFail("Missing empty workspace anchor for \(emptyID)")
                    }
                    XCTAssertTrue(anchor.window === host.window)
                    XCTAssertTrue(host.bounds.contains(anchor.convert(anchor.bounds, to: host)))
                }
                model.scrubbing = false
                model.scrubScroll = nil

                let workspace = display.builtIn ? "F" : "2"
                model.detail = DetailSelection(workspace: workspace, windowID: display.builtIn ? 14 : 5)
                try Self.render(SpatialDetail(context: context, displays: Self.displays), context: context,
                                to: directory.appendingPathComponent("L2-\(suffix).png")) { host in
                    Self.assertDetailAnchors(in: host, context: context)
                }
            }

            let context = Self.context(model, display: Self.displays[1])
            model.detail = DetailSelection(workspace: "F", windowID: 5, appBundleID: "com.apple.Terminal")
            model.closeConfirmation = 5
            try Self.render(SpatialDetail(context: context, displays: Self.displays), context: context,
                            to: directory.appendingPathComponent("L2-app-filter.png")) { host in
                Self.assertDetailAnchors(in: host, context: context)
            }

            let crowded = Self.fixture(crowded: true)
            let crowdedContext = Self.context(crowded, display: Self.displays[1])
            crowded.detail = DetailSelection(workspace: "F", windowID: 14)
            try Self.render(SpatialDetail(context: crowdedContext, displays: Self.displays), context: crowdedContext,
                            to: directory.appendingPathComponent("L2-crowded-macbook.png")) { host in
                Self.assertDetailAnchors(in: host, context: crowdedContext)
            }
            print("Spatial renders at \(directory.path)")
        }
    }

    @MainActor
    private static func assertDetailAnchors(in host: NSView, context: OverviewDesignContext,
                                            file: StaticString = #filePath, line: UInt = #line) {
        let anchors = context.geometry.detailWindows
        let ids = anchors.keyEnumerator().allObjects.compactMap { $0 as? NSNumber }
        XCTAssertEqual(Set(ids.map(\.uint32Value)), Set(context.model.detailWindows.map(\.id)), file: file, line: line)
        for id in ids {
            guard let anchor = anchors.object(forKey: id) else {
                XCTFail("Missing window anchor for \(id)", file: file, line: line)
                continue
            }
            XCTAssertTrue(anchor.window === host.window, file: file, line: line)
            let frame = anchor.convert(anchor.bounds, to: nil)
            XCTAssertFalse(frame.isEmpty, file: file, line: line)
            XCTAssertTrue(SpatialDesign.detailFrame(context).contains(frame), file: file, line: line)
        }
    }

    @MainActor
    private static func render<V: View>(_ content: V, context: OverviewDesignContext, to url: URL,
                                         verifyAnchors: (NSView) -> Void) throws {
        let frame = CGRect(origin: .zero, size: context.screenSize)
        let root = content
            .frame(width: frame.width, height: frame.height)
            .background(Color(red: 0.059, green: 0.098, blue: 0.134))
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }
        let host = NSHostingView(rootView: root)
        window.contentView = host
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        // Keep the native workspace hosts in the render so the fixture also checks their anchors.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.035))
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil,
                                                   pixelsWide: Int(frame.width), pixelsHigh: Int(frame.height),
                                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = frame.size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        verifyAnchors(host)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: url)
    }

    private static let displays = [
        SpatialDisplay(index: 0, name: "External Display",
                       frame: CGRect(x: 0, y: 0, width: 2560, height: 1440), builtIn: false, hasNotch: false),
        SpatialDisplay(index: 1, name: "Built-in Retina Display",
                       frame: CGRect(x: 176, y: -982, width: 1512, height: 982), builtIn: true, hasNotch: true),
    ]

    @MainActor
    private static func context(_ model: OverlayModel, display: SpatialDisplay) -> OverviewDesignContext {
        OverviewDesignContext(model: model, geometry: TransitionGeometry(), screenIndex: display.index,
                              screenName: display.name, screenSize: display.frame.size, topInset: display.builtIn ? 38 : 24,
                              bottomInset: 0, close: {}, open: { _ in }, move: { _, _ in }, go: { _ in },
                              act: { _ in }, cycleApp: {}, backAndForth: {})
    }

    @MainActor
    private static func fixture(crowded: Bool = false) -> OverlayModel {
        func win(_ id: UInt32, _ app: String, _ bundle: String, _ title: String, _ layout: String = "h_tiles",
                 fullscreen: Bool = false) -> OverviewWindow {
            OverviewWindow(id: id, appName: app, bundleID: bundle, title: title, layout: layout, isFullscreen: fullscreen)
        }

        var windows: [String: [OverviewWindow]] = [
            "1": [win(1, "Safari", "com.apple.Safari", "Pull requests"), win(2, "Safari", "com.apple.Safari", "SwiftUI documentation")],
            "2": [win(3, "Xcode", "com.apple.dt.Xcode", "OverviewController.swift"),
                  win(4, "Terminal", "com.apple.Terminal", "zsh — ~/code/api", "floating"),
                  win(5, "Terminal", "com.apple.Terminal", "htop", "floating"),
                  win(10, "Xcode", "com.apple.dt.Xcode", "SpatialOverview.swift"),
                  win(11, "Xcode", "com.apple.dt.Xcode", "AeroOverview tests"),
                  win(12, "Xcode", "com.apple.dt.Xcode", "Build settings", "floating")],
            "3": [win(6, "Safari", "com.apple.Safari", "Research and notes"),
                  win(16, "Safari", "com.apple.Safari", "AeroSpace reference"),
                  win(17, "Finder", "com.apple.finder", "Downloads", "floating")],
            "4": [win(7, "Freeform", "com.apple.freeform", "Overview explorations")],
            "5": [win(8, "Music", "com.apple.Music", "Deep Focus", "floating")],
            "6": [win(9, "Calendar", "com.apple.iCal", "November")],
            "7": [win(18, "Mail", "com.apple.mail", "Inbox")],
            "D": [win(20, "Preview", "com.apple.Preview", "Workspace layouts.pdf")],
            "F": [win(13, "Xcode", "com.apple.dt.Xcode", "AeroOverview"),
                  win(14, "Terminal", "com.apple.Terminal", "swift build", "floating"),
                  win(15, "Notes", "com.apple.Notes", "Gesture notes", fullscreen: true)],
            "M": [win(21, "Messages", "com.apple.MobileSMS", "Messages")],
            "W": [win(22, "Notes", "com.apple.Notes", "Budget"), win(23, "Notes", "com.apple.Notes", "Reading list")],
        ]
        if crowded {
            let apps = [("Safari", "com.apple.Safari"), ("Mail", "com.apple.mail"), ("Finder", "com.apple.finder"),
                        ("Freeform", "com.apple.freeform"), ("Preview", "com.apple.Preview"), ("Music", "com.apple.Music")]
            windows["F", default: []] += apps.enumerated().flatMap { index, app in
                (1...3).map { column in
                    win(UInt32(100 + index * 3 + column), app.0, app.1, "\(app.0) document \(column)",
                        column == 3 ? "floating" : "h_tiles")
                }
            }
        }
        let assignments = ["1 2 3 4 5 A B E G I M N O P Q R S T U W X Y Z", "6 7 8 9 C D F V"]
        let monitors = assignments.enumerated().map { index, ids in
            OverviewMonitor(id: index + 1, screenIndex: index, workspaces: ids.split(separator: " ").map {
                let name = String($0)
                return OverviewWorkspace(id: name, isFocused: name == "F", isVisible: name == "3" || name == "F",
                                         windows: windows[name, default: []])
            })
        }
        let snapshot = WorkspaceSnapshot(monitors: monitors)
        let model = OverlayModel()
        model.snapshot = snapshot
        model.updateDesktopFrames([
            6: DesktopWindow(bounds: CGRect(x: 36, y: 56, width: 1510, height: 1320), order: 2),
            16: DesktopWindow(bounds: CGRect(x: 1568, y: 56, width: 956, height: 1320), order: 3),
            17: DesktopWindow(bounds: CGRect(x: 1520, y: 380, width: 820, height: 700), order: 0),
            13: DesktopWindow(bounds: CGRect(x: 205, y: 1498, width: 950, height: 880), order: 4),
            15: DesktopWindow(bounds: CGRect(x: 1170, y: 1498, width: 487, height: 880), order: 5),
            14: DesktopWindow(bounds: CGRect(x: 885, y: 1830, width: 550, height: 410), order: 1),
        ], for: snapshot)
        return model
    }

    @MainActor
    private static func fixtureThumbnail(_ window: OverviewWindow) -> CGImage? {
        let dark = ["Terminal", "Xcode", "Music"].contains(window.appName)
        let ink = dark ? Color(red: 0.74, green: 0.86, blue: 0.93) : Color(red: 0.17, green: 0.25, blue: 0.35)
        let body = VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach([Color.red, .yellow, .green], id: \.self) { color in
                    Circle().fill(color.opacity(0.86)).frame(width: 8, height: 8)
                }
                Text(window.appName).font(.system(size: 11, weight: .semibold)).padding(.leading, 10)
                Spacer()
            }
            .padding(.horizontal, 13)
            .frame(height: 28)
            .background(ink.opacity(0.12))
            HStack(alignment: .top, spacing: 0) {
                if window.appName != "Terminal" {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(["Recents", "Workspace", "Projects", "Archive"], id: \.self) { label in
                            Text(label).font(.system(size: 11, weight: .medium))
                        }
                        Spacer()
                    }
                    .padding(13)
                    .frame(width: 105, alignment: .leading)
                    .background(ink.opacity(0.065))
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(window.displayTitle)
                        .font(.system(size: 24, weight: .bold, design: window.appName == "Terminal" ? .monospaced : .default))
                    ForEach(0..<8) { row in
                        Capsule()
                            .fill(ink.opacity(row == 0 ? 0.39 : 0.17))
                            .frame(width: CGFloat(110 + (row * 37) % 165), height: row == 0 ? 6 : 4)
                    }
                    Spacer()
                }
                .padding(22)
                Spacer()
            }
        }
        .frame(width: 540, height: 340)
        .foregroundStyle(ink)
        .background(dark ? Color(red: 0.083, green: 0.128, blue: 0.178) : Color(red: 0.93, green: 0.95, blue: 0.97))
        return ImageRenderer(content: body).cgImage
    }
}
