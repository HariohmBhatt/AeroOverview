import AppKit
import Darwin
import Foundation
import OverviewIPC

/// Turns gestures into AeroOverview actions. Main queue only.
final class OverviewController {
    private struct Contact {
        let slot: Int
        let id: UInt64
        let direction: SwipeDirection
        let streaming: Bool
        var travel: Double
    }

    private var contact: Contact?
    private var expiration: DispatchWorkItem?
    private var debouncer: ActionDebouncer
    private let config: SwipeConfig
    private let dryRun: Bool
    private let sender = GestureSender()

    init(config: SwipeConfig, dryRun: Bool) {
        debouncer = ActionDebouncer(interval: config.debounce)
        self.config = config
        self.dryRun = dryRun
    }

    func handle(_ event: GestureEvent, slot: Int, timestamp: UInt64) {
        if event == .tap {
            Log.debug("device[\(slot)] four-finger tap")
            guard !dryRun, contact == nil else { return }
            _ = send(event, id: UInt64.random(in: 1...UInt64.max), timestamp: timestamp)
            return
        }
        if case .begin(let direction, let travel, _) = event {
            guard contact == nil else { return }
            Log.debug("device[\(slot)] swipe \(direction.rawValue) began")
            guard !dryRun else { return }
            let id = UInt64.random(in: 1...UInt64.max)
            let streaming = send(event, id: id, timestamp: timestamp)
            contact = Contact(slot: slot, id: id, direction: direction, streaming: streaming,
                              travel: travel)
            scheduleExpiration(id: id, at: DispatchTime(uptimeNanoseconds: timestamp) + config.liftGap)
            return
        }

        guard var active = contact, slot == active.slot else { return }
        if active.streaming { _ = send(event, id: active.id, timestamp: timestamp) }
        switch event {
        case .progress(let travel, _):
            active.travel = travel
            contact = active
        case .end:
            clearContact()
            if !active.streaming, !active.direction.isHorizontal, active.travel >= config.minTravel {
                performFallback(active.direction)
            }
            Log.debug("device[\(slot)] swipe ended at \(active.travel) mm")
        case .cancel:
            clearContact()
            Log.debug("device[\(slot)] swipe cancelled")
        case .begin, .tap:
            break
        }
    }

    func cancel() {
        if let contact, contact.streaming {
            _ = send(.cancel, id: contact.id, timestamp: DispatchTime.now().uptimeNanoseconds)
        }
        clearContact()
    }

    private func clearContact() {
        expiration?.cancel()
        expiration = nil
        contact = nil
    }

    private func scheduleExpiration(id: UInt64, at deadline: DispatchTime) {
        let work = DispatchWorkItem { [weak self] in
            guard let self, let active = self.contact, active.id == id else { return }
            switch MultitouchMonitor.shared.finishIfIdle(slot: active.slot) {
            case .waiting(let next):
                self.scheduleExpiration(id: id, at: next)
            case .finished(let event):
                self.handle(event ?? .cancel, slot: active.slot, timestamp: DispatchTime.now().uptimeNanoseconds)
            }
        }
        expiration = work
        DispatchQueue.main.asyncAfter(deadline: deadline, execute: work)
    }

    private func send(_ event: GestureEvent, id: UInt64, timestamp: UInt64) -> Bool {
        sender?.send(GestureFrame(id: id, timestamp: timestamp, event: event)) ?? false
    }

    private func performFallback(_ direction: SwipeDirection) {
        guard debouncer.shouldPerform(direction, at: ProcessInfo.processInfo.systemUptime) else { return }
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: OverviewIPC.bundleIdentifier).isEmpty
        if direction == .up && !running {
            Log.info("swipe up → launching \(OverviewIPC.appName) through LaunchServices")
            launchApp()
        } else if running {
            OverviewIPC.post(direction == .up ? OverviewIPC.showNotification : OverviewIPC.hideNotification)
        }
    }

    /// Launch through LaunchServices so the app is *not* our child process: macOS then attributes its Screen
    /// Recording permission to AeroOverview.app itself rather than to this daemon.
    private func launchApp() {
        guard let url = enclosingApp() ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: OverviewIPC.bundleIdentifier) else {
            Log.info("cannot find bundle id \(OverviewIPC.bundleIdentifier); falling back to `open -b`")
            openFallback()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = [OverviewIPC.showFlag]
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] _, error in
            if let error {
                Log.info("launching \(url.path) failed: \(error.localizedDescription)")
                self?.openFallback()
            }
        }
    }

    private func enclosingApp() -> URL? {
        // launchd can set argv[0] to the relative BundleProgram even though it runs the embedded executable.
        var path = [CChar](repeating: 0, count: Int(4 * MAXPATHLEN))
        guard proc_pidpath(getpid(), &path, UInt32(path.count)) > 0 else { return nil }
        let executable = URL(fileURLWithPath: String(cString: path)).resolvingSymlinksInPath()
        let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return Bundle(url: app)?.bundleIdentifier == OverviewIPC.bundleIdentifier ? app : nil
    }

    /// `open` asks LaunchServices too, so the app is still not attributed to us (only /usr/bin/open is our child).
    private func openFallback() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-b", OverviewIPC.bundleIdentifier, "--args", OverviewIPC.showFlag]
        do { try p.run() } catch { Log.info("open -b failed: \(error.localizedDescription)") }
    }
}
