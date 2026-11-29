import Foundation
import XCTest
@testable import AeroOverview

final class WorkspaceSnapshotTests: XCTestCase {
    func testSnapshotKeepsEmptyWorkspacesAndMapsMonitorIDsToAppKitScreens() throws {
        let snapshot = try WorkspaceSnapshot.decode(
            monitors: Data("""
                [
                  {"monitor-id": 8, "monitor-appkit-nsscreen-screens-id": 2},
                  {"monitor-id": 2, "monitor-appkit-nsscreen-screens-id": 1},
                  {"monitor-id": 3, "monitor-appkit-nsscreen-screens-id": 3}
                ]
                """.utf8),
            workspaces: Data("""
                [
                  {"workspace": "1", "monitor-id": 2, "workspace-is-focused": true, "workspace-is-visible": true},
                  {"workspace": "A", "monitor-id": 2, "workspace-is-focused": false, "workspace-is-visible": false},
                  {"workspace": "B", "monitor-id": 8, "workspace-is-focused": false, "workspace-is-visible": true}
                ]
                """.utf8),
            windows: Data("""
                [
                  {"window-id": 123, "app-name": "Editor", "app-bundle-id": "test.editor",
                   "window-title": "Draft.swift", "workspace": "1"},
                  {"window-id": 4294967295, "app-name": "Terminal", "app-bundle-id": null,
                   "window-title": "", "workspace": "1"}
                ]
                """.utf8)
        )

        XCTAssertEqual(snapshot.monitors.map(\.id), [8, 2, 3])
        XCTAssertEqual(snapshot.monitors.map(\.screenIndex), [1, 0, 2])
        XCTAssertEqual(snapshot.monitors.map { $0.workspaces.map(\.id) }, [["B"], ["1", "A"], []])
        XCTAssertEqual(snapshot.workspaces.filter(\.isFocused).map(\.id), ["1"])
        XCTAssertEqual(snapshot.workspaces.filter(\.isVisible).map(\.id), ["B", "1"])
        XCTAssertEqual(snapshot.workspaces.map { $0.windows.map(\.id) }, [[], [123, 4_294_967_295], []])
        XCTAssertEqual(snapshot.workspaces.flatMap { $0.windows.map(\.displayTitle) }, ["Draft.swift", "Terminal"])
        XCTAssertNil(snapshot.workspaces[1].windows[1].bundleID)
    }

    func testParsesEmptyResponses() throws {
        let empty = Data("[]".utf8)
        let snapshot = try WorkspaceSnapshot.decode(monitors: empty, workspaces: empty, windows: empty)
        XCTAssertEqual(snapshot.monitors, [])
    }

    func testRejectsMalformedMonitorMapping() {
        let empty = Data("[]".utf8)
        let malformed = Data(#"[{"monitor-id": 8, "monitor-appkit-nsscreen-screens-id": "2"}]"#.utf8)
        XCTAssertThrowsError(try WorkspaceSnapshot.decode(monitors: malformed, workspaces: empty, windows: empty))
        let invalid = Data(#"[{"monitor-id": 8, "monitor-appkit-nsscreen-screens-id": 0}]"#.utf8)
        XCTAssertThrowsError(try WorkspaceSnapshot.decode(monitors: invalid, workspaces: empty, windows: empty))
    }
}
