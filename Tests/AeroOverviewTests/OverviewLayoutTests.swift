import CoreGraphics
import Foundation
import XCTest
@testable import AeroOverview

final class OverviewLayoutTests: XCTestCase {
    func testRowsFitTheDisplayAndNavigationFollowsColumns() throws {
        let windows = try JSONDecoder().decode([OverviewWindow].self, from: Data("""
            [{"window-id": 1, "app-name": "Editor", "window-title": "Draft"}]
            """.utf8))
        let workspaces: [OverviewWorkspace] = (1...9).map { index in
            let isFocused = index == 1
            let items = index <= 4 ? windows : []
            return OverviewWorkspace(id: String(index), isFocused: isFocused, isVisible: isFocused, windows: items)
        }
        let layout = OverviewLayout(width: 960, workspaces: workspaces)

        XCTAssertEqual(layout.activeRows.map { $0.workspaces.map(\.id) }, [["1", "2", "3"], ["4"]])
        XCTAssertEqual(layout.emptyRows.map { $0.workspaces.map(\.id) }, [["5", "6", "7", "8", "9"]])
        XCTAssertEqual(layout.emptyRows.first?.height, 43)
        for row in layout.activeRows + layout.emptyRows {
            let total = row.width * CGFloat(row.workspaces.count) + row.gap * CGFloat(row.workspaces.count - 1)
            XCTAssertLessThanOrEqual(total, 960)
        }
        XCTAssertEqual(layout.neighbor(of: "1", toward: .right), "2")
        XCTAssertEqual(layout.neighbor(of: "2", toward: .down), "4")
        XCTAssertEqual(layout.neighbor(of: "4", toward: .up), "1")
        XCTAssertEqual(layout.neighbor(of: "4", toward: .down), "6")
        XCTAssertNil(layout.neighbor(of: "5", toward: .left))
    }

    func testSparseDisplaysSizeContentToTheCards() throws {
        let windows = try JSONDecoder().decode([OverviewWindow].self, from: Data("""
            [{"window-id": 1, "app-name": "Editor", "window-title": "Draft"}]
            """.utf8))
        let workspaces = ["1", "2"].map { name in
            OverviewWorkspace(id: name, isFocused: false, isVisible: false, windows: windows)
        }
        let layout = OverviewLayout(width: 1500, workspaces: workspaces)
        XCTAssertEqual(layout.width, 894)
    }

    func testThumbnailsFitTheirTileWithoutStretching() {
        let layout = WindowTileLayout(count: 2, cardWidth: 400, cardHeight: 225)
        XCTAssertEqual(layout.columns, 2)
        XCTAssertEqual(layout.previewSize, CGSize(width: 184, height: 148))
        let landscape = WindowTileLayout.fit(CGSize(width: 1600, height: 900), in: layout.previewSize)
        let portrait = WindowTileLayout.fit(CGSize(width: 900, height: 1600), in: layout.previewSize)
        XCTAssertEqual(landscape.width, 184, accuracy: 0.01)
        XCTAssertEqual(landscape.height, 103.5, accuracy: 0.01)
        XCTAssertEqual(portrait.width, 83.25, accuracy: 0.01)
        XCTAssertEqual(portrait.height, 148, accuracy: 0.01)
    }

    func testCrowdedWorkspaceKeepsTitlesAndPreviewSpace() {
        let layout = WindowTileLayout(count: 60, cardWidth: 300, cardHeight: 175)
        XCTAssertEqual(layout.columns, 3)
        XCTAssertEqual(layout.size.width, 260.0 / 3, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(layout.previewSize.height, 33)
    }
}
