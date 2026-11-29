import Foundation
import OverviewIPC

/// Pure recognizer. It consumes integrated finger coordinates in millimetres, with Y up.
/// Call finishAfterSilence() if the device stops sending frames without a zero-touch frame.
struct SwipeRecognizer {
    private struct Sample {
        let t: Double
        let x: Double
        let y: Double
    }

    private struct Tracking {
        let direction: SwipeDirection
        let origin: Sample
        var last: Sample
        var axisAnchor: Sample
        var travel: Double
        var velocity: Double
        var liftingSince: Double?
    }

    private struct TapCandidate {
        let origin: Sample
        var liftingSince: Double?
    }

    private let config: SwipeConfig
    private var ring: [Sample]
    private var head = 0
    private var count = 0
    private var tap: TapCandidate?
    private var firstTouch: Double?
    private var reachedTargetCount = false
    private var tracking: Tracking?
    private var blocked = false
    private var lastTime = -Double.infinity

    init(config: SwipeConfig = SwipeConfig()) {
        self.config = config
        ring = Array(repeating: Sample(t: 0, x: 0, y: 0), count: 1024)
    }

    mutating func process(timestamp t: Double, touching n: Int, x: Double, y: Double) -> GestureEvent? {
        let interrupted = t - lastTime > config.liftGap ? finishAfterSilence() : nil
        lastTime = t
        let sample = Sample(t: t, x: x, y: config.invertY ? -y : y)
        if n == 0 {
            checkTapTravel(at: sample)
            return interrupted ?? finish(at: t)
        }
        guard !blocked else {
            if n >= config.fingers { tap = nil }
            if tap != nil { checkTapTravel(at: sample) }
            return interrupted
        }
        if firstTouch == nil {
            firstTouch = t
            if config.fingers == 4 { tap = TapCandidate(origin: sample) }
        }
        checkTapTravel(at: sample)

        if var active = tracking {
            if n > config.fingers || (n == config.fingers && active.liftingSince != nil)
                || active.liftingSince.map({ t - $0 > config.fingerTolerance }) == true {
                return cancel()
            }
            if n < config.fingers {
                active.liftingSince = active.liftingSince ?? t
                tracking = active
                return interrupted
            }
            if !active.direction.isHorizontal {
                guard !isSideways(from: active.origin, to: sample),
                      !isSideways(from: active.axisAnchor, to: sample) else { return cancel() }
                if abs(sample.y - active.axisAnchor.y) >= abs(sample.x - active.axisAnchor.x) {
                    active.axisAnchor = sample
                }
            }
            let travel = active.direction.sign * displacement(from: active.origin, to: sample, along: active.direction)
            let dt = t - active.last.t
            if dt > 0 { active.velocity = (travel - active.travel) / dt }
            active.last = sample
            active.travel = travel
            tracking = active
            return .progress(travel: travel, velocity: active.velocity)
        }

        if n > config.fingers { return cancel() }
        guard n == config.fingers else {
            if reachedTargetCount {
                tap?.liftingSince = t
                blocked = true
            }
            return interrupted
        }
        reachedTargetCount = true

        // Sample against recent history before BEGIN so slow drift does not accumulate indefinitely.
        let previous = count > 0 ? ring[(head + count - 1) % ring.count] : sample
        append(sample)
        while count > 1 && ring[head].t < t - config.maxDuration {
            head = (head + 1) % ring.count
            count -= 1
        }
        let anchor = ring[head]
        let dx = sample.x - anchor.x
        let dy = sample.y - anchor.y
        let direction: SwipeDirection
        if abs(dy) >= config.startSlop, abs(dy) >= config.verticalRatio * abs(dx) {
            direction = dy > 0 ? .up : .down
        } else if abs(dx) >= config.startSlop, abs(dx) > abs(dy) {
            direction = dx > 0 ? .right : .left
        } else {
            return interrupted
        }

        tap = nil
        let travel = direction.sign * displacement(from: anchor, to: sample, along: direction)
        let interval = t - previous.t
        let velocity = interval > 0
            ? direction.sign * displacement(from: previous, to: sample, along: direction) / interval
            : 0
        tracking = Tracking(direction: direction, origin: anchor, last: sample, axisAnchor: sample,
                            travel: travel, velocity: velocity)
        return .begin(direction, travel: travel, velocity: velocity)
    }

    mutating func finishAfterSilence() -> GestureEvent? { finish(at: lastTime, silent: true) }

    private mutating func finish(at timestamp: Double, silent: Bool = false) -> GestureEvent? {
        defer {
            tracking = nil
            blocked = false
            resetCandidate()
            lastTime = -.infinity
        }
        guard let active = tracking else {
            guard reachedTargetCount, let tap, let firstTouch, timestamp - firstTouch <= 0.25,
                  !silent || tap.liftingSince != nil,
                  tap.liftingSince.map({ timestamp - $0 <= config.fingerTolerance }) ?? true else { return nil }
            return .tap
        }
        if let liftingSince = active.liftingSince, timestamp - liftingSince > config.fingerTolerance {
            return .cancel
        }
        let release = active.liftingSince ?? timestamp
        let velocity = release - active.last.t <= 0.05 ? active.velocity : 0
        if active.travel < config.startSlop && velocity <= 0 { return .cancel }
        return .end(velocity: velocity)
    }

    var isLiftingTap: Bool { tap?.liftingSince != nil }

    private mutating func checkTapTravel(at sample: Sample) {
        if let tap, hypot(sample.x - tap.origin.x, sample.y - tap.origin.y) >= 3 {
            self.tap = nil
        }
    }

    private func displacement(from start: Sample, to end: Sample, along direction: SwipeDirection) -> Double {
        direction.isHorizontal ? end.x - start.x : end.y - start.y
    }

    private mutating func cancel() -> GestureEvent? {
        let wasTracking = tracking != nil
        tracking = nil
        blocked = true
        resetCandidate()
        return wasTracking ? .cancel : nil
    }

    private mutating func resetCandidate() {
        tap = nil
        firstTouch = nil
        reachedTargetCount = false
        head = 0
        count = 0
    }

    private mutating func append(_ sample: Sample) {
        if count == ring.count {
            head = (head + 1) % ring.count
            count -= 1
        }
        ring[(head + count) % ring.count] = sample
        count += 1
    }

    private func isSideways(from start: Sample, to end: Sample) -> Bool {
        let dx = abs(end.x - start.x)
        return dx >= config.horizontalCancel && dx > abs(end.y - start.y)
    }
}

/// Suppresses repeated discrete fallbacks from the same contact or several devices.
struct ActionDebouncer {
    let interval: Double
    private var lastTime = -Double.infinity
    private var lastDirection: SwipeDirection?

    init(interval: Double) { self.interval = interval }

    mutating func shouldPerform(_ direction: SwipeDirection, at now: Double) -> Bool {
        if direction == lastDirection && now - lastTime < interval { return false }
        lastTime = now
        lastDirection = direction
        return true
    }
}
