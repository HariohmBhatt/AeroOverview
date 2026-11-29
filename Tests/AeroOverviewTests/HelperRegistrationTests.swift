import ServiceManagement
import XCTest
@testable import AeroOverview

final class HelperRegistrationTests: XCTestCase {
    @MainActor
    func testRegistrationFollowsAnUpdatedOrMovedApp() async throws {
        let service = TestService()
        let registration = HelperRegistration(service: service, defaults: temporaryDefaults())
        let installed = try await registration.registerIfNeeded(stamp: "original")
        XCTAssertEqual(installed, .enabled)
        XCTAssertEqual(service.registeredProgram, "original")

        // Model launchd retaining its registration even after the app changes on disk.
        service.programOnDisk = "updated"
        let unchanged = try await registration.registerIfNeeded(stamp: "original")
        XCTAssertEqual(unchanged, .enabled)
        XCTAssertEqual(service.registeredProgram, "original")

        let updated = try await registration.registerIfNeeded(stamp: "updated")
        XCTAssertEqual(updated, .enabled)
        XCTAssertEqual(service.registeredProgram, "updated")

        service.programOnDisk = "moved"
        _ = try await registration.registerIfNeeded(stamp: "moved")
        XCTAssertEqual(service.registeredProgram, "moved")
    }

    @MainActor
    func testApprovalIsKeptUntilTheUserEnablesTheHelper() async throws {
        let service = TestService()
        let registration = HelperRegistration(service: service, defaults: temporaryDefaults())
        _ = try await registration.registerIfNeeded(stamp: "original")
        service.status = .requiresApproval
        service.programOnDisk = "moved"

        let pending = try await registration.registerIfNeeded(stamp: "moved")
        XCTAssertEqual(pending, .requiresApproval)
        XCTAssertEqual(service.registeredProgram, "original")

        service.status = .enabled
        _ = try await registration.registerIfNeeded(stamp: "moved")
        XCTAssertEqual(service.registeredProgram, "moved")

        try registration.unregister()
        try registration.unregister()
        XCTAssertEqual(service.status, .notRegistered)
        XCTAssertNil(service.registeredProgram)
    }

    @MainActor
    func testRegistrationFailureCanBeRetried() async throws {
        let service = TestService()
        let registration = HelperRegistration(service: service, defaults: temporaryDefaults())
        service.registrationError = CocoaError(.fileWriteNoPermission)
        do {
            _ = try await registration.registerIfNeeded(stamp: "original")
            XCTFail("Expected registration to report the error")
        } catch let error as CocoaError {
            XCTAssertEqual(error.code, .fileWriteNoPermission)
        }

        service.registrationError = nil
        _ = try await registration.registerIfNeeded(stamp: "original")
        XCTAssertEqual(service.registeredProgram, "original")
    }

    @MainActor
    func testStampComesFromTheShippedPlistAndExecutable() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let bundle = root.appendingPathComponent("AeroOverview.app")
        let agents = bundle.appendingPathComponent("Contents/Library/LaunchAgents")
        let binary = bundle.appendingPathComponent("Contents/MacOS/aero-swipe")
        let plistName = "local.aerooverview.swipe.plist"
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/\(plistName)")
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: agents.appendingPathComponent(plistName))
        XCTAssertThrowsError(try HelperRegistration.stamp(for: bundle))

        try Data("original".utf8).write(to: binary)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        let originalStamp = try HelperRegistration.stamp(for: bundle)
        XCTAssertTrue(originalStamp.hasPrefix(bundle.resolvingSymlinksInPath().path + "\n"))
        try Data("updated".utf8).write(to: binary)
        XCTAssertNotEqual(try HelperRegistration.stamp(for: bundle), originalStamp)
    }

    private func temporaryDefaults() -> UserDefaults {
        let name = "HelperRegistrationTests.\(UUID())"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }
}

@MainActor
private final class TestService: BackgroundService {
    var status: SMAppService.Status = .notRegistered
    var programOnDisk = "original"
    var registeredProgram: String?
    var registrationError: Error?

    func register() throws {
        if let registrationError { throw registrationError }
        guard status == .notRegistered else { throw CocoaError(.fileWriteFileExists) }
        registeredProgram = programOnDisk
        status = .enabled
    }

    func unregister() throws {
        guard registeredProgram != nil else { throw CocoaError(.fileNoSuchFile) }
        registeredProgram = nil
        status = .notRegistered
    }

    func unregisterAndWait() async throws { try unregister() }
}
