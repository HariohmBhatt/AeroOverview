import CMultitouch
import OverviewIPC
import XCTest
@testable import AeroSwipe

final class SwipeRecognizerTests: XCTestCase {
    private func begin(_ recognizer: inout SwipeRecognizer, y: Double = 3) -> GestureEvent? {
        XCTAssertNil(recognizer.process(timestamp: 0, touching: 4, x: 0, y: 0))
        XCTAssertNil(recognizer.process(timestamp: 0.03125, touching: 4, x: 0, y: y / 2))
        return recognizer.process(timestamp: 0.0625, touching: 4, x: 0, y: y)
    }

    func testUpStreamsTravelVelocityAndReversalThroughLift() {
        var recognizer = SwipeRecognizer()
        XCTAssertEqual(begin(&recognizer), .begin(.up, travel: 3, velocity: 48))
        XCTAssertEqual(recognizer.process(timestamp: 0.125, touching: 4, x: 1, y: 11),
                       .progress(travel: 11, velocity: 128))
        XCTAssertEqual(recognizer.process(timestamp: 0.15625, touching: 4, x: 1, y: 9),
                       .progress(travel: 9, velocity: -64))
        XCTAssertEqual(recognizer.process(timestamp: 0.1875, touching: 0, x: 1, y: 9), .end(velocity: -64))
    }

    func testDownStreamsPositiveTravelAndAllowsStaggeredLift() {
        var recognizer = SwipeRecognizer()
        XCTAssertEqual(begin(&recognizer, y: -3), .begin(.down, travel: 3, velocity: 48))
        XCTAssertEqual(recognizer.process(timestamp: 0.125, touching: 4, x: 0, y: -9),
                       .progress(travel: 9, velocity: 96))
        XCTAssertNil(recognizer.process(timestamp: 0.140625, touching: 3, x: 0, y: -10))
        XCTAssertNil(recognizer.process(timestamp: 0.15625, touching: 1, x: 0, y: -10))
        XCTAssertEqual(recognizer.process(timestamp: 0.1875, touching: 0, x: 0, y: -10), .end(velocity: 96))
    }

    func testRestingBeforeLiftClearsVelocity() {
        var recognizer = SwipeRecognizer()
        XCTAssertEqual(begin(&recognizer), .begin(.up, travel: 3, velocity: 48))
        XCTAssertEqual(recognizer.process(timestamp: 0.15625, touching: 0, x: 0, y: 3), .end(velocity: 0))
    }

    func testSilenceAfterProgressEndsAndAllowsNewContact() {
        var recognizer = SwipeRecognizer()
        XCTAssertEqual(begin(&recognizer), .begin(.up, travel: 3, velocity: 48))
        XCTAssertEqual(recognizer.finishAfterSilence(), .end(velocity: 48))
        XCTAssertNil(recognizer.process(timestamp: 1, touching: 4, x: 0, y: 8))
        XCTAssertEqual(recognizer.process(timestamp: 1.0625, touching: 4, x: 0, y: 1),
                       .begin(.down, travel: 7, velocity: 112))
    }

    func testCountChangeCancelsAndBlocksUntilLift() {
        var recognizer = SwipeRecognizer()
        XCTAssertEqual(begin(&recognizer), .begin(.up, travel: 3, velocity: 48))
        XCTAssertEqual(recognizer.process(timestamp: 0.09375, touching: 5, x: 0, y: 9), .cancel)
        XCTAssertNil(recognizer.process(timestamp: 0.125, touching: 4, x: 0, y: 14))
        XCTAssertNil(recognizer.process(timestamp: 0.15625, touching: 0, x: 0, y: 14))
        XCTAssertNil(recognizer.process(timestamp: 0.1875, touching: 4, x: 0, y: 14))
        XCTAssertEqual(recognizer.process(timestamp: 0.25, touching: 4, x: 0, y: 8),
                       .begin(.down, travel: 6, velocity: 96))
    }

    func testPartialLiftThatReturnsOrLingersCancels() {
        var returns = SwipeRecognizer()
        _ = begin(&returns)
        XCTAssertNil(returns.process(timestamp: 0.09375, touching: 3, x: 0, y: 5))
        XCTAssertEqual(returns.process(timestamp: 0.125, touching: 4, x: 0, y: 9), .cancel)

        var lingers = SwipeRecognizer()
        _ = begin(&lingers)
        XCTAssertNil(lingers.process(timestamp: 0.09375, touching: 3, x: 0, y: 5))
        XCTAssertEqual(lingers.process(timestamp: 0.1875, touching: 0, x: 0, y: 5), .cancel)
    }

    func testHorizontalTurnCancelsEvenAfterLargeVerticalTravel() {
        var recognizer = SwipeRecognizer()
        XCTAssertEqual(begin(&recognizer), .begin(.up, travel: 3, velocity: 48))
        XCTAssertEqual(recognizer.process(timestamp: 0.125, touching: 4, x: 0, y: 32),
                       .progress(travel: 32, velocity: 464))
        XCTAssertEqual(recognizer.process(timestamp: 0.15625, touching: 4, x: 8, y: 32),
                       .progress(travel: 32, velocity: 0))
        XCTAssertEqual(recognizer.process(timestamp: 0.1875, touching: 4, x: 16, y: 32), .cancel)
    }

    func testReversingBelowSlopThenLiftingCancels() {
        var recognizer = SwipeRecognizer()
        XCTAssertEqual(begin(&recognizer), .begin(.up, travel: 3, velocity: 48))
        XCTAssertEqual(recognizer.process(timestamp: 0.125, touching: 4, x: 0, y: 1),
                       .progress(travel: 1, velocity: -32))
        XCTAssertEqual(recognizer.process(timestamp: 0.15625, touching: 0, x: 0, y: 1), .cancel)
    }

    func testHorizontalSwipeLocksAxisAndMeasuresSignedTravel() {
        var recognizer = SwipeRecognizer()
        XCTAssertNil(recognizer.process(timestamp: 0, touching: 4, x: 0, y: 0))
        XCTAssertEqual(recognizer.process(timestamp: 0.0625, touching: 4, x: -4, y: 1),
                       .begin(.left, travel: 4, velocity: 64))
        XCTAssertEqual(recognizer.process(timestamp: 0.125, touching: 4, x: -12, y: 40),
                       .progress(travel: 12, velocity: 128))
        XCTAssertEqual(recognizer.process(timestamp: 0.1875, touching: 4, x: -10, y: 40),
                       .progress(travel: 10, velocity: -32))
        XCTAssertEqual(recognizer.process(timestamp: 0.21875, touching: 0, x: -10, y: 40),
                       .end(velocity: -32))
    }

    func testFourFingerTapAllowsStaggeredLandingAndLift() {
        var recognizer = SwipeRecognizer()
        XCTAssertNil(recognizer.process(timestamp: 0, touching: 2, x: 0, y: 0))
        XCTAssertNil(recognizer.process(timestamp: 0.02, touching: 4, x: 0, y: 0))
        XCTAssertNil(recognizer.process(timestamp: 0.08, touching: 4, x: 1, y: 1))
        XCTAssertNil(recognizer.process(timestamp: 0.1, touching: 3, x: 1, y: 1))
        XCTAssertEqual(recognizer.process(timestamp: 0.14, touching: 0, x: 1, y: 1), .tap)
    }

    func testTapRejectsExtraFingersLongHoldTravelAndReturningFinger() {
        let sequences: [[(Double, Int, Double, Double)]] = [
            [(0, 5, 0, 0), (0.02, 4, 0, 0)],
            [(0, 4, 0, 0), (0.15, 4, 0, 0), (0.26, 4, 0, 0)],
            [(0, 4, 0, 0), (0.08, 4, 2.25, 2.25), (0.1, 4, 0, 0)],
            [(0, 4, 0, 0), (0.08, 3, 0, 0), (0.1, 4, 0, 0)],
        ]
        for sequence in sequences {
            var recognizer = SwipeRecognizer()
            for (t, n, x, y) in sequence {
                XCTAssertNil(recognizer.process(timestamp: t, touching: n, x: x, y: y))
            }
            let release = sequence.last!.0 + 0.03
            XCTAssertNil(recognizer.process(timestamp: release, touching: 0, x: 0, y: 0))
        }
    }

    func testSilentTapRequiresAnObservedLift() {
        var recognizer = SwipeRecognizer()
        _ = recognizer.process(timestamp: 0, touching: 4, x: 0, y: 0)
        XCTAssertNil(recognizer.finishAfterSilence())
        _ = recognizer.process(timestamp: 1, touching: 4, x: 0, y: 0)
        _ = recognizer.process(timestamp: 1.1, touching: 1, x: 0, y: 0)
        XCTAssertEqual(recognizer.finishAfterSilence(), .tap)
    }

    func testSlowDriftDoesNotAccumulateAndMotionAfterRestBegins() {
        var recognizer = SwipeRecognizer()
        for index in 0...128 {
            let time = Double(index) / 64
            XCTAssertNil(recognizer.process(timestamp: time, touching: 4, x: 0, y: 3 * time))
        }
        guard case .begin(.up, let travel, let velocity) = recognizer.process(
            timestamp: 2.03125, touching: 4, x: 0, y: 10
        ) else { return XCTFail("Expected a swipe after the slow drift") }
        XCTAssertEqual(travel, 5.6875)
        XCTAssertEqual(velocity, 128)
    }

    func testInvertY() {
        var config = SwipeConfig()
        config.invertY = true
        var recognizer = SwipeRecognizer(config: config)
        XCTAssertEqual(begin(&recognizer), .begin(.down, travel: 3, velocity: 48))
    }

    // MARK: Debouncer

    func testDebouncer() {
        var d = ActionDebouncer(interval: 0.4)
        XCTAssertTrue(d.shouldPerform(.up, at: 10))
        XCTAssertFalse(d.shouldPerform(.up, at: 10.2))
        XCTAssertTrue(d.shouldPerform(.down, at: 10.3), "a different direction is never debounced")
        XCTAssertTrue(d.shouldPerform(.up, at: 10.35))
        XCTAssertTrue(d.shouldPerform(.up, at: 10.8))
    }

    // MARK: Config

    func testConfigFileAndEnvironment() {
        var c = SwipeConfig()
        let problems = c.apply(fileContents: """
        # comment
        min_travel = 9.5
        fingers=3   # trailing comment
        bogus = 1
        vertical_ratio = abc
        invert_y = yes
        """)
        XCTAssertEqual(c.minTravel, 9.5)
        XCTAssertEqual(c.fingers, 3)
        XCTAssertTrue(c.invertY)
        XCTAssertEqual(c.verticalRatio, SwipeConfig().verticalRatio)
        XCTAssertEqual(problems.count, 2)

        let envProblems = c.apply(environment: ["AERO_SWIPE_MIN_TRAVEL": "15", "AERO_SWIPE_MAX_DURATION": "-1"])
        XCTAssertEqual(c.minTravel, 15)
        XCTAssertEqual(envProblems.count, 1)
    }

    func testConfigLoadOrder() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("swipe.conf")
        try "min_travel = 20\ndebounce = 1\n".write(to: file, atomically: true, encoding: .utf8)
        let (c, problems) = SwipeConfig.load(environment: ["AERO_SWIPE_CONFIG": file.path, "AERO_SWIPE_DEBOUNCE": "0.2"])
        XCTAssertEqual(problems, [])
        XCTAssertEqual(c.minTravel, 20)
        XCTAssertEqual(c.debounce, 0.2, "environment overrides the file")
    }
}

/// Tests for the C per-finger tracker that turns raw touches into a continuous "average finger travel" position.
final class TrackerTests: XCTestCase {
    func update(_ t: inout AMTTracker, _ samples: [(Int32, Double, Double)]) -> AMTReduced {
        let arr = samples.map { AMTSample(identifier: $0.0, x: $0.1, y: $0.2) }
        return arr.withUnsafeBufferPointer { amt_tracker_update(&t, $0.baseAddress, Int32($0.count)) }
    }

    func testAverageDisplacement() {
        var t = AMTTracker()
        amt_tracker_reset(&t)
        _ = update(&t, [(1, 10, 10), (2, 20, 10)])
        let r = update(&t, [(1, 10, 14), (2, 20, 16)])
        XCTAssertEqual(r.touching, 2)
        XCTAssertEqual(r.x, 0, accuracy: 1e-9)
        XCTAssertEqual(r.y, 5, accuracy: 1e-9)  // mean of +4 and +6
    }

    func testFingerLandingDoesNotJump() {
        var t = AMTTracker()
        amt_tracker_reset(&t)
        _ = update(&t, [(1, 10, 10), (2, 20, 10), (3, 30, 10)])
        // A 4th finger lands far away: a centroid would jump, the tracker must not.
        let r = update(&t, [(1, 10, 10), (2, 20, 10), (3, 30, 10), (4, 60, 60)])
        XCTAssertEqual(r.touching, 4)
        XCTAssertEqual(r.y, 0, accuracy: 1e-9)
        XCTAssertEqual(r.x, 0, accuracy: 1e-9)
        let r2 = update(&t, [(1, 10, 12), (2, 20, 12), (3, 30, 12), (4, 60, 62)])
        XCTAssertEqual(r2.y, 2, accuracy: 1e-9)
    }

    func testEmptyFrame() {
        var t = AMTTracker()
        amt_tracker_reset(&t)
        _ = update(&t, [(1, 10, 10)])
        let r = update(&t, [])
        XCTAssertEqual(r.touching, 0)
        XCTAssertEqual(t.prevCount, 0)
    }
}
