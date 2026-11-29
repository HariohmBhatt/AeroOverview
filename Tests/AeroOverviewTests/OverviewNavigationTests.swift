import CoreGraphics
import XCTest
@testable import AeroOverview

final class OverviewNavigationTests: XCTestCase {
    func testVerticalSwipesConnectAdjacentLevelsInBothDirections() {
        XCTAssertEqual(OverviewStep(from: .closed, direction: .up)?.destination(.up), .workspaces)
        XCTAssertEqual(OverviewStep(from: .workspaces, direction: .up)?.destination(.up), .windows)
        XCTAssertEqual(OverviewStep(from: .windows, direction: .down)?.destination(.down), .workspaces)
        XCTAssertEqual(OverviewStep(from: .workspaces, direction: .down)?.destination(.down), .closed)
        XCTAssertNil(OverviewStep(from: .closed, direction: .down))
        XCTAssertNil(OverviewStep(from: .windows, direction: .up))
    }

    func testScrubTracksFractionalTravelThenSnapsAndFlicks() {
        let scrub = SelectionScrub(items: [.workspace("1"), .workspace("2"), .workspace("3")], startIndex: 1)
        XCTAssertEqual(scrub.position(at: 1.4), 1.4)
        XCTAssertEqual(scrub.destination(at: 1.4, velocity: 30, flickThreshold: 180), 1)
        XCTAssertEqual(scrub.destination(at: 1.4, velocity: 190, flickThreshold: 180), 2)
        XCTAssertEqual(scrub.destination(at: 1.4, velocity: -190, flickThreshold: 180), 0)
        XCTAssertEqual(scrub.destination(at: 2.2, velocity: 190, flickThreshold: 180), 2)
        XCTAssertEqual(scrub.position(at: -0.23), -0.08, accuracy: 0.00001)
        XCTAssertEqual(scrub.position(at: 2.23), 2.08, accuracy: 0.00001)
    }

    func testDetailUsesRealGeometryAndEvenSplitsWhenHidden() {
        let first = WorkspaceWindow(workspace: "1", window: OverviewWindow(id: 42, appName: "A", bundleID: nil, title: nil))
        let second = WorkspaceWindow(workspace: "1", window: OverviewWindow(id: 43, appName: "B", bundleID: nil, title: nil))
        let bounds = CGSize(width: 400, height: 200)
        let frames = [
            42 as UInt32: DesktopWindow(bounds: CGRect(x: 200, y: 80, width: 300, height: 200), order: 0),
            43: DesktopWindow(bounds: CGRect(x: 100, y: 80, width: 100, height: 200), order: 1),
        ]
        let visible = DetailLayout(windows: [first, second], size: bounds, desktopFrames: frames)
        XCTAssertEqual(visible.frames[42], CGRect(x: 103, y: 3, width: 294, height: 194))
        XCTAssertEqual(visible.frames[43], CGRect(x: 3, y: 3, width: 94, height: 194))
        let hidden = DetailLayout(windows: [first, second], size: bounds, desktopFrames: [:])
        XCTAssertEqual(hidden.frames[42], CGRect(x: 5, y: 5, width: 190, height: 190))
        XCTAssertEqual(hidden.frames[43], CGRect(x: 205, y: 5, width: 190, height: 190))
    }
}
