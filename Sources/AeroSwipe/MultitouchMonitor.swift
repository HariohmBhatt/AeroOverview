import CMultitouch
import Foundation
import IOKit
import IOKit.pwr_mgt
import OverviewIPC

/// Owns the MultitouchSupport devices, one SwipeRecognizer per device, and the re-enumeration triggers
/// (IOKit trackpad arrival/removal notifications and system wake). No polling.
final class MultitouchMonitor {
    static let shared = MultitouchMonitor()

    var onGesture: ((GestureEvent, Int, UInt64) -> Void)?
    var onReset: (() -> Void)?
    private(set) var config = SwipeConfig()

    enum IdleContact {
        case waiting(until: DispatchTime)
        case finished(GestureEvent?)
    }

    // The callback and the main queue's idle deadline can both finish a contact.
    private let frameLock = NSLock()
    private var generation: UInt64 = 0
    private var lastFrames = Array(repeating: DispatchTime(uptimeNanoseconds: 0), count: Int(AMT_MAX_DEVICES))
    private let recognizers = UnsafeMutablePointer<SwipeRecognizer>.allocate(capacity: Int(AMT_MAX_DEVICES))
    private let lastCounts = UnsafeMutablePointer<Int>.allocate(capacity: Int(AMT_MAX_DEVICES))
    private let gestureStart = UnsafeMutablePointer<(t: Double, x: Double, y: Double)>.allocate(capacity: Int(AMT_MAX_DEVICES))

    private var notifyPort: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var powerPort: IONotificationPortRef?
    private var powerNotifier: io_object_t = 0
    private var rootPowerPort: io_connect_t = 0
    private var pendingRestart: DispatchWorkItem?

    private init() {
        for i in 0..<Int(AMT_MAX_DEVICES) {
            (recognizers + i).initialize(to: SwipeRecognizer())
            (lastCounts + i).initialize(to: 0)
            (gestureStart + i).initialize(to: (0, 0, 0))
        }
    }

    func start(config: SwipeConfig) {
        self.config = config
        restartDevices(reason: "startup")
        installHotplugNotifications()
        installPowerNotifications()
    }

    func stop() {
        amt_stop()
        frameLock.lock()
        generation &+= 1
        frameLock.unlock()
        onReset?()
    }

    // MARK: Devices

    private func restartDevices(reason: String) {
        stop()
        for i in 0..<Int(AMT_MAX_DEVICES) {
            recognizers[i] = SwipeRecognizer(config: config)
            lastCounts[i] = 0
        }
        let n = Int(amt_start(multitouchFrameHandler))
        if n == 0 {
            Log.info("no multitouch devices found (\(reason)); waiting for a trackpad to appear")
        } else {
            Log.info("listening on \(n) multitouch device(s) (\(reason))")
            for line in Self.describeDevices() { Log.info("  " + line) }
        }
    }

    static func describeDevices() -> [String] {
        (0..<amt_device_count()).map { slot in
            var info = AMTDeviceInfo()
            guard amt_device_info(slot, &info) else { return "[\(slot)] ?" }
            let kind = info.builtIn ? "built-in" : "external"
            let size = String(format: "%.0fx%.0f mm", info.widthMM, info.heightMM)
            return "[\(slot)] \(kind) family=\(info.familyID) id=0x\(String(info.deviceID, radix: 16)) "
                + "surface=\(size) (raw \(info.rawWidth)x\(info.rawHeight)) running=\(info.running)"
        }
    }

    /// Debounced: several IOKit notifications usually arrive together for one plug event, and devices need a
    /// moment after wake before they can be started.
    private func scheduleRestart(reason: String, delay: Double) {
        pendingRestart?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.restartDevices(reason: reason) }
        pendingRestart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func finishIfIdle(slot: Int) -> IdleContact {
        frameLock.lock()
        defer { frameLock.unlock() }
        let deadline = lastFrames[slot] + config.liftGap
        guard DispatchTime.now() >= deadline else { return .waiting(until: deadline) }
        return .finished(recognizers[slot].finishAfterSilence())
    }

    // Called on the MultitouchSupport thread for every frame.
    fileprivate func handleFrame(slot: Int, timestamp: Double, touching: Int, x: Double, y: Double) {
        guard slot >= 0 && slot < Int(AMT_MAX_DEVICES) else { return }
        let received = DispatchTime.now()
        frameLock.lock()
        defer { frameLock.unlock() }
        lastFrames[slot] = received
        if Log.verbose { traceFrame(slot: slot, timestamp: timestamp, touching: touching, x: x, y: y) }
        let wasLiftingTap = recognizers[slot].isLiftingTap
        let event = recognizers[slot].process(timestamp: timestamp, touching: touching, x: x, y: y)
        let generation = generation
        if let event {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == generation else { return }
                self.onGesture?(event, slot, received.uptimeNanoseconds)
            }
        }
        if !wasLiftingTap, recognizers[slot].isLiftingTap {
            scheduleTapLift(slot: slot, generation: generation, deadline: received + config.liftGap)
        }
    }

    private func scheduleTapLift(slot: Int, generation: UInt64, deadline: DispatchTime) {
        DispatchQueue.main.asyncAfter(deadline: deadline) { [weak self] in
            guard let self else { return }
            self.frameLock.lock()
            guard self.generation == generation, self.recognizers[slot].isLiftingTap else {
                self.frameLock.unlock()
                return
            }
            let next = self.lastFrames[slot] + self.config.liftGap
            guard DispatchTime.now() >= next else {
                self.frameLock.unlock()
                self.scheduleTapLift(slot: slot, generation: generation, deadline: next)
                return
            }
            let event = self.recognizers[slot].finishAfterSilence()
            self.frameLock.unlock()
            if let event { self.onGesture?(event, slot, DispatchTime.now().uptimeNanoseconds) }
        }
    }

    /// Verbose-only: log finger-count changes and, when a `fingers`-finger contact ends, how far it travelled —
    /// handy for tuning thresholds.
    private func traceFrame(slot: Int, timestamp: Double, touching: Int, x: Double, y: Double) {
        let last = lastCounts[slot]
        guard touching != last else { return }
        lastCounts[slot] = touching
        let f = config.fingers
        if touching == f {
            gestureStart[slot] = (timestamp, x, y)
        } else if last == f {
            let s = gestureStart[slot]
            let dy = config.invertY ? -(y - s.y) : (y - s.y)
            Log.debug(String(format: "device[%d] %d-finger contact: dx=%+.1f mm dy=%+.1f mm (y up) in %.2f s",
                             slot, f, x - s.x, dy, timestamp - s.t))
        }
        Log.debug("device[\(slot)] touching=\(touching)")
    }

    // MARK: IOKit hotplug

    private func installHotplugNotifications() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            Log.info("IONotificationPortCreate failed; trackpad hotplug will not be detected")
            return
        }
        notifyPort = port
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .defaultMode)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        // AppleMultitouchDevice: built-in + Magic Trackpad nubs. The HID event driver class covers Bluetooth/USB
        // Magic Trackpads whose nub naming differs between macOS versions. Extra triggers are harmless (debounced).
        for cls in ["AppleMultitouchDevice", "AppleMultitouchTrackpadHIDEventDriver"] {
            for type in [kIOFirstMatchNotification, kIOTerminatedNotification] {
                var iterator: io_iterator_t = 0
                let kr = IOServiceAddMatchingNotification(port, type, IOServiceMatching(cls), { refcon, iterator in
                    let monitor = Unmanaged<MultitouchMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                    var changed = false
                    while case let obj = IOIteratorNext(iterator), obj != 0 { IOObjectRelease(obj); changed = true }
                    if changed { monitor.scheduleRestart(reason: "trackpad added/removed", delay: 1.0) }
                }, refcon, &iterator)
                guard kr == KERN_SUCCESS else { continue }
                // Drain once to arm the notification (existing devices are already enumerated).
                while case let obj = IOIteratorNext(iterator), obj != 0 { IOObjectRelease(obj) }
                iterators.append(iterator)
            }
        }
    }

    // MARK: Sleep/wake

    private static let msgCanSystemSleep: UInt32 = 0xE000_0270
    private static let msgSystemWillSleep: UInt32 = 0xE000_0280
    private static let msgSystemHasPoweredOn: UInt32 = 0xE000_0300

    private func installPowerNotifications() {
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        var port: IONotificationPortRef?
        rootPowerPort = IORegisterForSystemPower(refcon, &port, { refcon, _, messageType, argument in
            let monitor = Unmanaged<MultitouchMonitor>.fromOpaque(refcon!).takeUnretainedValue()
            switch messageType {
            case MultitouchMonitor.msgCanSystemSleep, MultitouchMonitor.msgSystemWillSleep:
                IOAllowPowerChange(monitor.rootPowerPort, Int(bitPattern: argument))
            case MultitouchMonitor.msgSystemHasPoweredOn:
                // MultitouchSupport devices often stop delivering frames after sleep; re-create them.
                monitor.scheduleRestart(reason: "wake", delay: 2.0)
            default:
                break
            }
        }, &powerNotifier)
        guard rootPowerPort != 0, let port else {
            Log.info("IORegisterForSystemPower failed; devices will not be restarted on wake")
            return
        }
        powerPort = port
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .defaultMode)
    }
}

/// C function pointer handed to CMultitouch (cannot capture context).
private let multitouchFrameHandler: AMTFrameHandler = { slot, timestamp, touching, x, y in
    MultitouchMonitor.shared.handleFrame(slot: Int(slot), timestamp: timestamp, touching: Int(touching), x: x, y: y)
}
