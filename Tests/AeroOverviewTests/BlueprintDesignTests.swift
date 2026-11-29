import AppKit
import SwiftUI
import XCTest
@testable import AeroOverview

final class BlueprintDesignTests: XCTestCase {
    func testScheduleFollowsPopulatedCardsInReadingOrder() {
        let window = OverviewWindow(id: 9, appName: "Notes", bundleID: "com.apple.Notes", title: nil)
        let workspaces = [
            OverviewWorkspace(id: "1", isFocused: false, isVisible: false, windows: []),
            OverviewWorkspace(id: "A", isFocused: false, isVisible: false, windows: [window]),
            OverviewWorkspace(id: "B", isFocused: false, isVisible: false, windows: []),
            OverviewWorkspace(id: "F", isFocused: true, isVisible: true, windows: [window]),
        ]

        XCTAssertEqual(BlueprintWorkspaceIndex(workspaces).readingOrder, ["A", "F", "1", "B"])
    }

    func testMeasuredProjectionKeepsSplitAndFallsBackForOverlappingWindows() throws {
        let windows = (1...2).map {
            WorkspaceWindow(workspace: "2", window: OverviewWindow(
                id: UInt32($0), appName: "Terminal", bundleID: "com.apple.Terminal", title: nil, layout: "h_tiles"
            ))
        }
        let field = CGRect(x: 20, y: 30, width: 810, height: 440)
        let left = DesktopWindow(bounds: CGRect(x: -1200, y: 20, width: 400, height: 500), order: 1)
        let right = DesktopWindow(bounds: CGRect(x: -800, y: 20, width: 600, height: 500), order: 0)
        let measured = try XCTUnwrap(BlueprintProjection.fitted(windows, using: [1: left, 2: right], in: field, gap: 10))

        XCTAssertEqual(measured[1], CGRect(x: 25, y: 52.5, width: 314, height: 395))
        let rightSlot = try XCTUnwrap(measured[2])
        XCTAssertEqual(rightSlot.origin, CGPoint(x: 349, y: 52.5))
        XCTAssertEqual(rightSlot.width, 476, accuracy: 0.001)
        XCTAssertEqual(rightSlot.height, 395, accuracy: 0.001)
        XCTAssertNil(BlueprintProjection.fitted(windows, using: [1: left, 2: left], in: field, gap: 10))
        XCTAssertNil(BlueprintProjection.fitted(windows, using: [1: left], in: field, gap: 10))
    }

    func testCrowdedSchematicKeepsEveryWindowReachable() {
        let windows = (1...28).map {
            WorkspaceWindow(workspace: "2", window: OverviewWindow(
                id: UInt32($0), appName: "Terminal", bundleID: "com.apple.Terminal", title: nil, layout: "h_tiles"
            ))
        }
        let field = CGRect(x: 12, y: 18, width: 375, height: 210)
        let frames = BlueprintProjection.schematic(windows, in: field, gap: 5, layout: "h_tiles", compact: true)

        XCTAssertEqual(Set(frames.keys), Set(windows.map(\.id)))
        let slots = windows.compactMap { frames[$0.id] }
        for (index, rect) in slots.enumerated() {
            XCTAssertFalse(rect.isEmpty)
            XCTAssertTrue(field.contains(rect))
            XCTAssertFalse(slots[..<index].contains { $0.intersects(rect) })
        }
    }

    @MainActor
    func testRenderBlueprintAtBothDisplaySizes() async throws {
        guard ProcessInfo.processInfo.environment["AERO_BLUEPRINT_RENDER"] == "1" else {
            throw XCTSkip("Set AERO_BLUEPRINT_RENDER=1 to write the Blueprint PNG fixtures.")
        }
        _ = NSApplication.shared
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("aerooverview-blueprint", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let model = fixtureModel()
        for (index, name, size, top, selection, windowID, label) in [
            (0, "External Display", CGSize(width: 2560, height: 1440), CGFloat(24), "2", UInt32(201), "external"),
            (1, "Built-in Retina Display", CGSize(width: 1512, height: 982), CGFloat(38), "F", UInt32(604), "built-in"),
        ] {
            model.selection = selection
            model.detail = DetailSelection(workspace: selection, windowID: windowID)
            model.closeConfirmation = index == 1 ? windowID : nil
            let context = OverviewDesignContext(
                model: model, geometry: TransitionGeometry(), screenIndex: index, screenName: name,
                screenSize: size, topInset: top, bottomInset: 0, close: {}, open: { _ in }, move: { _, _ in },
                go: { _ in }, act: { _ in }, cycleApp: {}, backAndForth: {}
            )
            XCTAssertEqual(BlueprintDesign.detailFrame(context), CGRect(origin: .zero, size: size))

            try render(BlueprintDesign.overview(context), size: size, to: output.appendingPathComponent("\(label)-l1.png")) {
                let local = index == 0 ? "2" : "F"
                let remote = index == 0 ? "F" : "2"
                let localWindow: UInt32 = index == 0 ? 201 : 603
                let remoteWindow: UInt32 = index == 0 ? 603 : 201
                XCTAssertNotNil(context.geometry.header)
                XCTAssertNotNil(context.geometry.cards.object(forKey: local as NSString))
                XCTAssertNotNil(context.geometry.cards.object(forKey: (index == 0 ? "Z" : "V") as NSString))
                XCTAssertNil(context.geometry.cards.object(forKey: remote as NSString))
                XCTAssertNotNil(context.geometry.previews.object(forKey: NSNumber(value: localWindow)))
                XCTAssertNil(context.geometry.previews.object(forKey: NSNumber(value: remoteWindow)))
            }
            try render(BlueprintDesign.detail(context), size: size, to: output.appendingPathComponent("\(label)-l2.png")) {
                for entry in model.detailWindows {
                    let anchor = context.geometry.detailWindows.object(forKey: NSNumber(value: entry.id))
                    XCTAssertGreaterThan(anchor?.bounds.width ?? 0, 0)
                    XCTAssertGreaterThan(anchor?.bounds.height ?? 0, 0)
                }
            }
            if index == 1 {
                model.detail = DetailSelection(workspace: "F", windowID: 201, appBundleID: "com.apple.Terminal")
                model.closeConfirmation = nil
                XCTAssertEqual(model.detailWindows.map(\.workspace), ["2", "2", "F"])
                try render(BlueprintDesign.detail(context), size: size, to: output.appendingPathComponent("built-in-l2-app.png")) {
                    for entry in model.detailWindows {
                        XCTAssertNotNil(context.geometry.detailWindows.object(forKey: NSNumber(value: entry.id)))
                    }
                }
            }
        }
    }

    @MainActor
    private func render<V: View>(_ view: V, size: CGSize, to file: URL, checkAnchors: () -> Void) throws {
        let frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height)
            .background(BlueprintInk.deep))
        window.contentView = host
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        checkAnchors()

        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: frame))
        host.cacheDisplay(in: frame, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: file)
        print("Blueprint fixture: \(file.path)")
        window.contentView = nil
    }

    @MainActor
    private func fixtureModel() -> OverlayModel {
        let external = ["1", "2", "3", "4", "5", "A", "B", "E", "G", "I", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "W", "X", "Y", "Z"]
        let internalDisplay = ["6", "7", "8", "9", "C", "D", "F", "V"]
        let sample: [String: [OverviewWindow]] = [
            "1": [
                window(101, "Safari", "com.apple.Safari", "Pull requests", "v_tiles"),
                window(102, "Safari", "com.apple.Safari", "SwiftUI documentation", "v_tiles"),
            ],
            "2": [
                window(201, "Terminal", "com.apple.Terminal", "zsh — ~/code/api", "h_tiles"),
                window(202, "Terminal", "com.apple.Terminal", "htop", "floating"),
                window(203, "Xcode", "com.apple.dt.Xcode", "OverviewPanel.swift", "h_tiles"),
            ],
            "3": [window(301, "Google Chrome", "com.google.Chrome", "Research and references", "h_tiles", fullscreen: true)],
            "4": [window(401, "Preview", "com.apple.Preview", "Blueprint explorations", "h_tiles")],
            "5": [window(501, "Music", "com.apple.Music", "Deep focus", "floating")],
            "6": [window(601, "Messages", "com.apple.MobileSMS", "Team chat", "h_tiles")],
            "D": [window(602, "Notes", "com.apple.Notes", "Review notes", "h_tiles")],
            "F": [
                window(603, "T3 Code", "t3code", "AeroSpace Workspace Overview Tool", "h_tiles"),
                window(604, "Terminal", "com.apple.Terminal", "swift build", "floating"),
                window(605, "Finder", "com.apple.finder", "AeroOverview", "floating"),
            ],
            "W": [window(701, "Numbers", "com.apple.iWork.Numbers", "Budget", "h_tiles")],
        ]
        let monitors = [external, internalDisplay].enumerated().map { index, ids in
            OverviewMonitor(id: index + 1, screenIndex: index, workspaces: ids.map { id in
                OverviewWorkspace(id: id, isFocused: id == "F", isVisible: id == "F" || id == "2", windows: sample[id] ?? [])
            })
        }
        let model = OverlayModel()
        let snapshot = WorkspaceSnapshot(monitors: monitors)
        model.snapshot = snapshot
        model.updateDesktopFrames([
            201: DesktopWindow(bounds: CGRect(x: 0, y: 30, width: 1050, height: 1375), order: 1),
            203: DesktopWindow(bounds: CGRect(x: 1050, y: 30, width: 1510, height: 1375), order: 2),
            603: DesktopWindow(bounds: CGRect(x: 2560, y: 40, width: 1512, height: 942), order: 1),
        ], for: snapshot)
        for window in sample.values.flatMap({ $0 }) where window.id != 203 && window.id != 605 {
            let renderer = ImageRenderer(content: BlueprintFixturePreview(window: window).frame(width: 480, height: 290))
            model.updateThumbnail(renderer.cgImage, for: window.id)
        }
        return model
    }

    private func window(_ id: UInt32, _ app: String, _ bundle: String, _ title: String, _ layout: String,
                        fullscreen: Bool = false) -> OverviewWindow {
        OverviewWindow(id: id, appName: app, bundleID: bundle, title: title, layout: layout, isFullscreen: fullscreen)
    }
}

private struct BlueprintFixturePreview: View {
    let window: OverviewWindow

    var body: some View {
        let terminal = window.bundleID == "com.apple.Terminal"
        let tone: Color = terminal ? .mint : window.isFloating ? .orange : Color(red: 0.41, green: 0.62, blue: 0.88)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach([Color.red, .yellow, .green], id: \.self) { color in
                    Circle().fill(color.opacity(0.73)).frame(width: 7, height: 7)
                }
                Spacer()
                Text(window.displayTitle).font(.system(size: 10, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Color.white.opacity(0.07))
            HStack(spacing: 0) {
                if !terminal {
                    VStack(alignment: .leading, spacing: 15) {
                        ForEach(["Overview", "Projects", "Recent", "Archive"], id: \.self) {
                            Text($0).font(.system(size: 9)).foregroundStyle(.white.opacity(0.64))
                        }
                        Spacer()
                    }
                    .frame(width: 83, alignment: .leading)
                    .padding(12)
                    .background(Color.white.opacity(0.04))
                }
                VStack(alignment: .leading, spacing: 11) {
                    Text(terminal ? "$ " + window.displayTitle : window.displayTitle)
                        .font(.system(size: terminal ? 13 : 19, weight: .semibold, design: terminal ? .monospaced : .default))
                        .foregroundStyle(tone)
                    if !terminal {
                        RoundedRectangle(cornerRadius: 3).fill(tone.opacity(0.23)).frame(height: 58)
                    }
                    ForEach(0..<9, id: \.self) { row in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(tone.opacity(row.isMultiple(of: 3) ? 0.35 : 0.15))
                            .frame(width: CGFloat(85 + (row * 29 % 213)), height: 4)
                    }
                    Spacer()
                }
                .padding(15)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(Color.white.opacity(0.80))
        .background(Color(red: 0.075, green: 0.092, blue: 0.129))
    }
}
