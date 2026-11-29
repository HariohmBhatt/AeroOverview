import Darwin
import Foundation
import os

enum Log {
    nonisolated(unsafe) static var verbose = false

    private static let lock = NSLock()
    private static let logger = Logger(subsystem: "local.aerooverview.swipe", category: "Log")
    private static var file: FileHandle?
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func openFile() {
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/AeroOverview")
        let url = directory.appendingPathComponent("aero-swipe.log")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 5_000_000 {
                let archive = directory.appendingPathComponent("aero-swipe.log.1")
                if rename(url.path, archive.path) != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            }
            let descriptor = open(url.path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
            guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        } catch {
            logger.error("Could not open the helper log. \(error.localizedDescription, privacy: .public)")
        }
    }

    static func info(_ message: @autoclosure () -> String) { emit(message()) }

    static func debug(_ message: @autoclosure () -> String) {
        if verbose { emit(message()) }
    }

    private static func emit(_ message: String) {
        lock.lock()
        defer { lock.unlock() }
        let line = "\(formatter.string(from: Date())) aero-swipe: \(message)\n"
        let data = Data(line.utf8)
        if let file {
            do {
                try file.write(contentsOf: data)
                return
            } catch {
                logger.error("Could not write the helper log. \(error.localizedDescription, privacy: .public)")
                self.file = nil
            }
        }
        try? FileHandle.standardError.write(contentsOf: data)
    }
}
