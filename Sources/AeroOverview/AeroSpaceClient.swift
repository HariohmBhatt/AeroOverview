import Foundation
import os
import OverviewIPC

struct AeroSpaceClient {
    enum WindowAction: Equatable {
        case move(CardDirection)
        case join(CardDirection)
        case send(String)
        case sendToOtherMonitor
        case tiles
        case accordion
        case float
        case fullscreen
        case shrink
        case grow
        case close

        func arguments(for id: UInt32) -> [String] {
            let target = ["--window-id", String(id)]
            switch self {
            case .move(let direction): return ["move"] + target + [direction.rawValue]
            case .join(let direction): return ["join-with"] + target + [direction.rawValue]
            case .send(let workspace): return ["move-node-to-workspace"] + target + ["--", workspace]
            case .sendToOtherMonitor: return ["move-node-to-monitor"] + target + ["next", "--wrap-around"]
            case .tiles: return ["layout"] + target + ["tiles", "horizontal", "vertical"]
            case .accordion: return ["layout"] + target + ["accordion", "horizontal", "vertical"]
            case .float: return ["layout"] + target + ["floating", "tiling"]
            case .fullscreen: return ["fullscreen"] + target
            case .shrink: return ["resize"] + target + ["smart", "-50"]
            case .grow: return ["resize"] + target + ["smart", "+50"]
            case .close: return ["close"] + target
            }
        }
    }

    enum Action {
        case workspace(String)
        case focus(workspace: String, window: UInt32)
        case window(UInt32, WindowAction)
        case relativeWorkspace(next: Bool)
        case backAndForth

        var commands: [[String]] {
            switch self {
            case .workspace(let name):
                return [["workspace", "--", name]]
            case .focus(let name, let id):
                return Action.workspace(name).commands + [["focus", "--window-id", String(id)]]
            case .window(let id, let action):
                return [action.arguments(for: id)]
            case .relativeWorkspace(let next):
                return [["workspace", next ? "next" : "prev", "--wrap-around"]]
            case .backAndForth:
                return [["workspace-back-and-forth"]]
            }
        }
    }

    private let dryRunActions: Bool
    private let queue = DispatchQueue(label: "local.aerooverview.aerospace")
    private static let logger = Logger(subsystem: OverviewIPC.bundleIdentifier, category: "AeroSpace")

    init(dryRunActions: Bool = false) { self.dryRunActions = dryRunActions }

    func snapshot() async throws -> WorkspaceSnapshot {
        try await onQueue {
            let binary = try Self.resolveBinary()
            let monitors = try Self.run(binary, Self.list("list-monitors", fields: [
                "monitor-id", "monitor-appkit-nsscreen-screens-id",
            ]))
            let workspaces = try Self.run(binary, Self.list("list-workspaces", all: true, fields: [
                "workspace", "monitor-id", "workspace-is-focused", "workspace-is-visible",
            ]))
            let windowFields = ["window-id", "app-name", "app-bundle-id", "window-title", "workspace"]
            let windows: Data
            do {
                windows = try Self.run(binary, Self.list("list-windows", all: true, fields:
                    windowFields + ["window-layout", "window-is-fullscreen"]))
            } catch CLIError.failed(_, let detail) where detail.contains("output-format") {
                windows = try Self.run(binary, Self.list("list-windows", all: true, fields: windowFields))
            }
            return try WorkspaceSnapshot.decode(monitors: monitors, workspaces: workspaces, windows: windows)
        }
    }

    /// The workspace a closed-state swipe should land on: the next/previous workspace on the focused monitor that has
    /// windows (in AeroSpace's order), wrapping around. Empty workspaces are skipped; the focused one anchors the step.
    static func adjacentWorkspace(ordered: [String], nonEmpty: Set<String>, focused: String, next: Bool) -> String? {
        let candidates = ordered.filter { nonEmpty.contains($0) || $0 == focused }
        guard candidates.count > 1, let index = candidates.firstIndex(of: focused) else { return nil }
        let step = next ? 1 : candidates.count - 1
        return candidates[(index + step) % candidates.count]
    }

    private static func resolveRelative(_ binary: URL, next: Bool) throws -> String? {
        let all = try run(binary, ["list-workspaces", "--monitor", "focused", "--format",
                                   "%{workspace}|%{workspace-is-focused}"])
        let nonEmpty = try run(binary, ["list-workspaces", "--monitor", "focused", "--empty", "no"])
        var ordered: [String] = []
        var focused: String?
        for line in String(decoding: all, as: UTF8.self).split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false)
            guard let name = parts.first.map(String.init), !name.isEmpty else { continue }
            ordered.append(name)
            if parts.count > 1, parts[1].trimmingCharacters(in: .whitespaces) == "true" { focused = name }
        }
        guard let focused else { return nil }
        let filled = Set(String(decoding: nonEmpty, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init))
        return adjacentWorkspace(ordered: ordered, nonEmpty: filled, focused: focused, next: next)
    }

    func perform(_ action: Action) async throws {
        try await onQueue {
            if case .relativeWorkspace(let next) = action {
                // Resolve against live state so empty workspaces are skipped; then a plain `workspace <name>`.
                let binary = try Self.resolveBinary()
                guard let target = try Self.resolveRelative(binary, next: next) else { return }
                if dryRunActions {
                    Self.logger.notice("Dry run: aerospace workspace -- \(target, privacy: .public)")
                } else {
                    _ = try Self.run(binary, Action.workspace(target).commands[0])
                }
                return
            }
            if dryRunActions {
                for command in action.commands {
                    let arguments = command.joined(separator: " ")
                    Self.logger.notice("Dry run: aerospace \(arguments, privacy: .public)")
                }
                return
            }
            let binary = try Self.resolveBinary()
            for command in action.commands { _ = try Self.run(binary, command) }
        }
    }

    func subscribe(onChange: @escaping () -> Void, onExit: @escaping () -> Void) throws -> Process {
        let process = Process()
        let output = Pipe()
        process.executableURL = try Self.resolveBinary()
        process.arguments = ["subscribe", "--no-send-initial", "focus-changed", "focused-workspace-changed",
                             "focused-monitor-changed", "window-detected"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { handle in
            if handle.availableData.isEmpty {
                handle.readabilityHandler = nil
            } else {
                onChange()
            }
        }
        process.terminationHandler = { _ in onExit() }
        do {
            try process.run()
            return process
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            throw error
        }
    }

    private func onQueue<T>(_ operation: @escaping () throws -> T) async throws -> T {
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result(catching: operation))
            }
        }
    }

    private static func list(_ command: String, all: Bool = false, fields: [String]) -> [String] {
        let flags = all ? ["--all", "--json"] : ["--json"]
        return [command] + flags + ["--format", fields.map { "%{\($0)}" }.joined(separator: " ")]
    }

    static func resolveBinary() throws -> URL {
        let homeBin = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin").path
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let searchPath = ["/opt/homebrew/bin", "/usr/local/bin", homeBin] + path.split(separator: ":").map(String.init)
        for directory in searchPath {
            let candidate = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent("aerospace")
            if FileManager.default.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        throw CLIError.missingBinary
    }

    private static func run(_ binary: URL, _ arguments: [String]) throws -> Data {
        let process = Process()
        let output = Pipe()
        process.executableURL = binary
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        try process.run()

        let timeout = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: timeout)
        defer { timeout.cancel() }

        let bytes = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let detail = String(decoding: bytes.prefix(300), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw CLIError.failed(command: arguments[0], detail: detail)
        }
        return bytes
    }

    private enum CLIError: LocalizedError {
        case missingBinary
        case failed(command: String, detail: String)

        var errorDescription: String? {
            switch self {
            case .missingBinary:
                return "The AeroSpace executable was not found."
            case .failed(let command, let detail):
                return detail.isEmpty ? "AeroSpace \(command) failed." : detail
            }
        }
    }
}
