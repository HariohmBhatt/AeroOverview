import AppKit
import Darwin
import OverviewIPC

@MainActor
private func run() {
    let arguments = Array(CommandLine.arguments.dropFirst())
    let invocation = arguments.compactMap(Invocation.init(flag:)).first
    var options: [String: String] = [:]
    let designs = OverviewDesign.allCases.map(\.rawValue).joined(separator: "|")
    if arguments.contains("--help") {
        print("usage: AeroOverview [--show|--hide|--toggle] [--design \(designs)] [--style zoom|rise|depth|fade|config] [--debug-latency|--no-debug-latency] [--dry-run-actions] [--replay-key <character>]")
        print("       AeroOverview --uninstall-helper")
        return
    }
    if arguments == ["--uninstall-helper"] || arguments == ["--migrate-legacy-helper"] {
        guard Bundle.main.bundleIdentifier == OverviewIPC.bundleIdentifier else {
            fputs("AeroOverview: run this command from inside AeroOverview.app\n", stderr)
            exit(EXIT_FAILURE)
        }
        do {
            if try LegacySwipeHelper().remove() { print("Removed the previous standalone swipe helper.") }
            if arguments == ["--uninstall-helper"] { try HelperRegistration.embedded.unregister() }
        } catch {
            fputs("AeroOverview: \(error.localizedDescription)\n", stderr)
            exit(EXIT_FAILURE)
        }
        return
    }
    if let index = arguments.firstIndex(of: "--design") {
        guard let value = arguments.dropFirst(index + 1).first, let design = OverviewDesign(name: value) else {
            fputs("AeroOverview: --design expects \(designs)\n", stderr)
            exit(64)
        }
        options[OverviewDesign.notificationOption] = design.rawValue
    }
    if let index = arguments.firstIndex(of: "--style") {
        guard let value = arguments.dropFirst(index + 1).first,
              AnimationStyle(rawValue: value) != nil || value == "config" else {
            fputs("AeroOverview: --style expects zoom, rise, depth, fade, or config\n", stderr)
            exit(64)
        }
        options[OverviewIPC.styleOption] = value
    }
    if let debug = arguments.last(where: { $0 == "--debug-latency" || $0 == "--no-debug-latency" }) {
        options[OverviewIPC.debugLatencyOption] = debug == "--debug-latency" ? "true" : "false"
    }

    if let index = arguments.firstIndex(of: "--replay-key") {
        guard let key = arguments.dropFirst(index + 1).first, key.utf8.count == 1,
              let byte = key.utf8.first, (32...126).contains(byte),
              invocation == nil, options.isEmpty, !arguments.contains("--dry-run-actions") else {
            fputs("AeroOverview: --replay-key expects one printable ASCII character and no other options\n", stderr)
            exit(64)
        }
        OverviewIPC.post(OverviewIPC.configureNotification, options: [OverviewIPC.replayKeyOption: key])
        return
    }

    // Register the notification listeners before acquiring the lock.
    let controller = OverviewController(initial: invocation, options: options,
                                        dryRunActions: arguments.contains("--dry-run-actions"))
    let lockPath = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(OverviewIPC.bundleIdentifier).lock")
        .path
    let lock = open(lockPath, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
    guard lock >= 0 else {
        perror("AeroOverview instance lock")
        exit(EXIT_FAILURE)
    }
    defer { close(lock) }
    if flock(lock, LOCK_EX | LOCK_NB) != 0 {
        guard errno == EWOULDBLOCK else {
            perror("AeroOverview instance lock")
            exit(EXIT_FAILURE)
        }
        if arguments.contains("--dry-run-actions") {
            fputs("AeroOverview: quit the resident instance before starting with --dry-run-actions\n", stderr)
            exit(1)
        }
        if let invocation {
            OverviewIPC.post(invocation.notification, options: options)
        } else if !options.isEmpty {
            OverviewIPC.post(OverviewIPC.configureNotification, options: options)
        }
        return
    }

    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.delegate = controller

    // Let AppKit terminate the subscription child during reinstall. A caught signal resets on exec.
    signal(SIGTERM) { _ in }
    let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
    termination.setEventHandler { MainActor.assumeIsolated { app.terminate(nil) } }
    termination.resume()
    withExtendedLifetime((controller, termination)) { app.run() }
}

MainActor.assumeIsolated { run() }
