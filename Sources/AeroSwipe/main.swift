// aero-swipe — four-finger trackpad swipe daemon for AeroOverview.
// Swipe up with four fingers → show the overview (launching AeroOverview.app if needed); swipe down → hide.
import CMultitouch
import Foundation
import OverviewIPC

let version = "0.1.0"
let usage = """
usage: aero-swipe [--verbose] [--dry-run] [--list] [--print-config] [--version]
       aero-swipe --simulate up|down|left|right|tap|cancel|short

  --verbose, -v    log finger-count changes, per-contact travel and every recognized swipe
  --dry-run        recognize and log swipes but do not show/hide/launch the overview
  --list           list multitouch devices and exit
  --print-config   print the effective gesture configuration and exit
  --simulate       replay synthetic touch frames through the recognizer and the resident app's socket

Tuning: ~/.config/aerooverview/swipe.conf (key = value) or AERO_SWIPE_<KEY> environment variables.
Keys: \(SwipeConfig.keys.joined(separator: ", ")). See README.md.
"""

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "--simulate" {
    guard arguments.count == 2, let replay = GestureReplay(rawValue: arguments[1]) else {
        print(usage)
        exit(64)
    }
    exit(replay.run() ? 0 : 1)
}

var dryRun = false
var listOnly = false
var printConfig = false
for arg in arguments {
    switch arg {
    case "-v", "--verbose": Log.verbose = true
    case "--dry-run": dryRun = true
    case "--list": listOnly = true
    case "--print-config": printConfig = true
    case "--version": print("aero-swipe \(version)"); exit(0)
    case "-h", "--help": print(usage); exit(0)
    default:
        FileHandle.standardError.write("aero-swipe: unknown argument \(arg)\n\(usage)\n".data(using: .utf8)!)
        exit(64)
    }
}

if ProcessInfo.processInfo.environment["AERO_SWIPE_LOG_TO_FILE"] == "1" {
    Log.openFile()
}
let (config, configProblems) = SwipeConfig.load()
for problem in configProblems { Log.info("config: \(problem)") }
if printConfig { print(config.summary); exit(0) }

if let error = amt_load() {
    Log.info("cannot load MultitouchSupport: \(String(cString: error))")
    exit(1)
}

if listOnly {
    let n = amt_enumerate_only()
    print("\(n) multitouch device(s)")
    for line in MultitouchMonitor.describeDevices() { print("  " + line) }
    amt_stop()
    exit(0)
}

Log.info("starting v\(version) pid \(getpid())\(dryRun ? " (dry run)" : ""); \(config.summary)")

let controller = OverviewController(config: config, dryRun: dryRun)
let monitor = MultitouchMonitor.shared
monitor.onGesture = { controller.handle($0, slot: $1, timestamp: $2) }
monitor.onReset = { controller.cancel() }
monitor.start(config: config)

var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler {
        Log.info("signal \(sig), stopping")
        monitor.stop()
        exit(0)
    }
    source.resume()
    signalSources.append(source)
}

CFRunLoopRun()
