import CryptoKit
import Foundation
import OverviewIPC
import ServiceManagement

@MainActor
protocol BackgroundService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
    func unregisterAndWait() async throws
}

extension SMAppService: BackgroundService {
    func unregisterAndWait() async throws {
        try await unregister()
    }
}

@MainActor
struct HelperRegistration {
    nonisolated static let label = "\(OverviewIPC.bundleIdentifier).swipe"
    nonisolated static let plistName = "\(label).plist"
    private static let stampKey = "RegisteredHelper"
    private static var appService: SMAppService { .agent(plistName: plistName) }

    let service: any BackgroundService
    var defaults: UserDefaults = .standard

    static var embedded: Self { Self(service: appService) }

    static func stamp(for bundleURL: URL) throws -> String {
        let bundle = bundleURL.resolvingSymlinksInPath()
        let plist = bundle.appendingPathComponent("Contents/Library/LaunchAgents/\(plistName)")
        let plistData = try Data(contentsOf: plist)
        let descriptor = try PropertyListDecoder().decode(AgentPlist.self, from: plistData)
        guard descriptor.label == label, let program = descriptor.bundleProgram,
              program.hasPrefix("Contents/MacOS/"), !program.split(separator: "/").contains("..") else {
            throw SetupError.invalidEmbeddedPlist
        }
        let executable = bundle.appendingPathComponent(program)
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw SetupError.invalidEmbeddedPlist
        }
        let plistHash = SHA256.hash(data: plistData)
        let executableHash = SHA256.hash(data: try Data(contentsOf: executable))
        return "\(bundle.path)\n\(plistHash)\n\(executableHash)"
    }

    func registerIfNeeded(stamp: String) async throws -> SMAppService.Status {
        switch service.status {
        case .requiresApproval:
            return .requiresApproval
        case .enabled:
            if defaults.string(forKey: Self.stampKey) == stamp { return .enabled }
            try await service.unregisterAndWait()
        case .notRegistered, .notFound:
            break
        @unknown default:
            throw SetupError.unknownServiceStatus
        }

        do {
            try service.register()
        } catch {
            guard service.status == .requiresApproval else { throw error }
        }
        defaults.set(stamp, forKey: Self.stampKey)
        return service.status
    }

    func unregister() throws {
        switch service.status {
        case .enabled, .requiresApproval:
            try service.unregister()
        case .notRegistered, .notFound:
            break
        @unknown default:
            throw SetupError.unknownServiceStatus
        }
        defaults.removeObject(forKey: Self.stampKey)
    }
}

struct LegacySwipeHelper {
    private let home = FileManager.default.homeDirectoryForCurrentUser

    @discardableResult
    func remove() throws -> Bool {
        let plist = home.appendingPathComponent("Library/LaunchAgents/\(HelperRegistration.plistName)")
        let binary = home.appendingPathComponent(".local/bin/aero-swipe")
        let descriptor: AgentPlist
        do {
            descriptor = try PropertyListDecoder().decode(AgentPlist.self, from: Data(contentsOf: plist))
        } catch CocoaError.fileReadNoSuchFile {
            return false
        } catch {
            throw SetupError.unrecognizedLegacyPlist
        }

        guard descriptor.label == HelperRegistration.label, descriptor.bundleProgram == nil,
              descriptor.programArguments?.first == binary.path || descriptor.program == binary.path,
              descriptor.program == nil || descriptor.program == binary.path else {
            throw SetupError.unrecognizedLegacyPlist
        }

        let target = "gui/\(getuid())/\(HelperRegistration.label)"
        if try isLoaded(target, plist: plist, binary: binary) {
            let result = try launchctl("bootout", target)
            if result.status != 0, try isLoaded(target, plist: plist, binary: binary) {
                throw SetupError.legacyBootoutFailed(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        for url in [binary, plist] where unlink(url.path) != 0 && errno != ENOENT {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return true
    }

    private func isLoaded(_ target: String, plist: URL, binary: URL) throws -> Bool {
        let result = try launchctl("print", target)
        guard result.status == 0 else { return false }
        let properties = result.output.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        return properties.contains("path = \(plist.path)") || properties.contains("program = \(binary.path)")
    }

    private func launchctl(_ command: String, _ target: String) throws -> (status: Int32, output: String) {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = [command, target]
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self))
    }
}

private struct AgentPlist: Decodable {
    let label: String
    let bundleProgram: String?
    let program: String?
    let programArguments: [String]?

    enum CodingKeys: String, CodingKey {
        case label = "Label"
        case bundleProgram = "BundleProgram"
        case program = "Program"
        case programArguments = "ProgramArguments"
    }
}

private enum SetupError: LocalizedError {
    case invalidEmbeddedPlist, unrecognizedLegacyPlist, unknownServiceStatus
    case legacyBootoutFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidEmbeddedPlist:
            return "The app bundle is missing a valid background helper. Replace it with a fresh copy."
        case .unrecognizedLegacyPlist:
            return "Review and remove the old ~/Library/LaunchAgents/local.aerooverview.swipe.plist before enabling the bundled helper."
        case .unknownServiceStatus:
            return "macOS returned an unknown background helper status."
        case .legacyBootoutFailed(let error):
            return "Could not stop the previous LaunchAgent. \(error)"
        }
    }
}
