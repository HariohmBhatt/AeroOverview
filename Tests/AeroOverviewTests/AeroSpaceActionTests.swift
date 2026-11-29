import XCTest
@testable import AeroOverview

final class AeroSpaceActionTests: XCTestCase {
    func testWindowActionsAlwaysAddressTheSelectedWindow() {
        let cases: [(AeroSpaceClient.WindowAction, [String])] = [
            (.move(.up), ["move", "--window-id", "42", "up"]),
            (.join(.left), ["join-with", "--window-id", "42", "left"]),
            (.send("4"), ["move-node-to-workspace", "--window-id", "42", "--", "4"]),
            (.sendToOtherMonitor, ["move-node-to-monitor", "--window-id", "42", "next", "--wrap-around"]),
            (.tiles, ["layout", "--window-id", "42", "tiles", "horizontal", "vertical"]),
            (.accordion, ["layout", "--window-id", "42", "accordion", "horizontal", "vertical"]),
            (.float, ["layout", "--window-id", "42", "floating", "tiling"]),
            (.fullscreen, ["fullscreen", "--window-id", "42"]),
            (.shrink, ["resize", "--window-id", "42", "smart", "-50"]),
            (.grow, ["resize", "--window-id", "42", "smart", "+50"]),
            (.close, ["close", "--window-id", "42"]),
        ]
        for (action, expected) in cases {
            XCTAssertEqual(AeroSpaceClient.Action.window(42, action).commands, [expected])
        }
    }

    func testGoSwitchesWorkspaceBeforeFocusingTheWindow() {
        XCTAssertEqual(AeroSpaceClient.Action.focus(workspace: "-alternate", window: 42).commands,
                       [["workspace", "--", "-alternate"], ["focus", "--window-id", "42"]])
        XCTAssertEqual(AeroSpaceClient.Action.workspace("next").commands, [["workspace", "--", "next"]])
        XCTAssertEqual(AeroSpaceClient.Action.backAndForth.commands, [["workspace-back-and-forth"]])
    }

    func testClosedSwipeSkipsEmptyWorkspacesAndWraps() {
        let ordered = ["1", "2", "3", "4", "5", "A", "D", "F"]
        let filled: Set<String> = ["1", "2", "3", "D", "F"]
        XCTAssertEqual(AeroSpaceClient.adjacentWorkspace(ordered: ordered, nonEmpty: filled, focused: "3", next: true), "D")
        XCTAssertEqual(AeroSpaceClient.adjacentWorkspace(ordered: ordered, nonEmpty: filled, focused: "D", next: false), "3")
        XCTAssertEqual(AeroSpaceClient.adjacentWorkspace(ordered: ordered, nonEmpty: filled, focused: "F", next: true), "1")
        XCTAssertEqual(AeroSpaceClient.adjacentWorkspace(ordered: ordered, nonEmpty: filled, focused: "1", next: false), "F")
        // Focused on an empty workspace: step to the neighbouring filled ones.
        XCTAssertEqual(AeroSpaceClient.adjacentWorkspace(ordered: ordered, nonEmpty: filled, focused: "4", next: true), "D")
        XCTAssertEqual(AeroSpaceClient.adjacentWorkspace(ordered: ordered, nonEmpty: filled, focused: "4", next: false), "3")
        // Nothing else to go to.
        XCTAssertNil(AeroSpaceClient.adjacentWorkspace(ordered: ordered, nonEmpty: ["2"], focused: "2", next: true))
    }

    func testClosedSwipeWrapsInEitherDirection() {
        XCTAssertEqual(AeroSpaceClient.Action.relativeWorkspace(next: true).commands,
                       [["workspace", "next", "--wrap-around"]])
        XCTAssertEqual(AeroSpaceClient.Action.relativeWorkspace(next: false).commands,
                       [["workspace", "prev", "--wrap-around"]])
    }
}
