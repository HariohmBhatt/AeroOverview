import XCTest
@testable import AeroOverview

final class OverviewDesignTests: XCTestCase {
    func testDesignNamesAndCycleOrder() {
        let names = ["classic", "spatial", "keyboard", "filmstrip", "glass", "blueprint", "canvas"]
        var design = OverviewDesign.classic
        for name in names {
            XCTAssertEqual(OverviewDesign(name: " " + name.uppercased() + " "), design)
            XCTAssertEqual(design.rawValue, name)
            design = design.cycled(backward: false)
        }
        XCTAssertEqual(design, .classic)
        for name in names.reversed() {
            design = design.cycled(backward: true)
            XCTAssertEqual(design.rawValue, name)
        }
        XCTAssertNil(OverviewDesign(name: "unknown"))
        XCTAssertEqual(OverviewDesign.glass.hudLabel, "Glass (5/7)")
    }

    func testConfigDefaultsAndIgnoresAnInvalidDesign() throws {
        try withConfig { url in
            XCTAssertEqual(OverviewSettings.load(styleOverride: nil, debugLatency: false, from: url).design, .classic)

            try "design = GLASS # keep this\ndesign = unknown\n".write(to: url, atomically: true, encoding: .utf8)
            XCTAssertEqual(OverviewSettings.load(styleOverride: .rise, debugLatency: false, from: url).design, .glass)
        }
    }

    func testPersistCreatesAConfigAndCanSwitchBackToClassic() throws {
        try withConfig { url in
            let nested = url.deletingLastPathComponent().appendingPathComponent("new/overview.conf")
            try OverviewSettings.persistDesign(.glass, to: nested)
            XCTAssertEqual(try String(contentsOf: nested, encoding: .utf8), "design = glass\n")
            try OverviewSettings.persistDesign(.classic, to: nested)
            XCTAssertEqual(OverviewSettings.load(styleOverride: nil, debugLatency: false, from: nested).design, .classic)
        }
    }

    func testPersistUpdatesTheLastAssignmentAndPreservesOtherContent() throws {
        try withConfig { url in
            let config = "# design = spatial\r\nstyle = rise\r\ndesign = canvas\r\n  DESIGN =  unknown  # keep\r\nscrub_mm = 22"
            try config.write(to: url, atomically: true, encoding: .utf8)
            try OverviewSettings.persistDesign(.blueprint, to: url)

            let expected = "# design = spatial\r\nstyle = rise\r\ndesign = canvas\r\n  DESIGN =  blueprint  # keep\r\nscrub_mm = 22"
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), expected)
            let settings = OverviewSettings.load(styleOverride: nil, debugLatency: false, from: url)
            XCTAssertEqual(settings.design, .blueprint)
            XCTAssertEqual(settings.scrubMM, 22)
        }
    }

    func testPersistAppendsWhenThereIsOnlyACommentedDesign() throws {
        try withConfig { url in
            let config = "style = rise\n# design = filmstrip"
            try config.write(to: url, atomically: true, encoding: .utf8)
            try OverviewSettings.persistDesign(.keyboard, to: url)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), config + "\ndesign = keyboard\n")
        }
    }

    func testMenuBarDefaultsOnAndCanBeTurnedOff() throws {
        try withConfig { url in
            XCTAssertTrue(OverviewSettings.load(styleOverride: nil, debugLatency: false, from: url).menuBar)
            try "MENU_BAR = OFF # hide\nmenu_bar = unknown\n".write(to: url, atomically: true, encoding: .utf8)
            XCTAssertFalse(OverviewSettings.load(styleOverride: nil, debugLatency: false, from: url).menuBar)
            try "menu_bar = off\nmenu_bar = on\n".write(to: url, atomically: true, encoding: .utf8)
            XCTAssertTrue(OverviewSettings.load(styleOverride: nil, debugLatency: false, from: url).menuBar)
        }
    }

    func testOpenSettingsCreatesCommentedDefaultsAndPreservesAnExistingFile() throws {
        try withConfig { url in
            try OverviewSettings.createFileIfMissing(at: url)
            let template = try String(contentsOf: url, encoding: .utf8)
            XCTAssertTrue(template.split(separator: "\n").allSatisfy { $0.hasPrefix("#") })
            XCTAssertTrue(template.contains("# menu_bar = on"))

            let existing = "design = spatial\nmenu_bar = off\n"
            try existing.write(to: url, atomically: true, encoding: .utf8)
            try OverviewSettings.createFileIfMissing(at: url)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), existing)
        }
    }

    private func withConfig(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory.appendingPathComponent("overview.conf"))
    }
}
