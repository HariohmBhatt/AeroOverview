import XCTest
@testable import AeroOverview

final class OverviewTransitionTests: XCTestCase {
    func testReleaseCommitsByDistanceOrForwardVelocity() {
        let settings = OverviewSettings()
        XCTAssertFalse(settings.commits(travel: 12, velocity: 40))
        XCTAssertFalse(settings.commits(travel: 12, velocity: -250))
        XCTAssertTrue(settings.commits(travel: 25, velocity: 0))
        XCTAssertTrue(settings.commits(travel: 12, velocity: 215))
    }

    func testSpringFollowsReleaseVelocityAndSettlesAtTarget() {
        let spring = OverviewSpring(target: 0, position: 0.4, velocity: 1, start: 10)
        XCTAssertEqual(spring.sample(at: 10).position, 0.4)
        XCTAssertGreaterThan(spring.sample(at: 10.005).position, 0.4)
        let middle = spring.sample(at: 10.2)
        XCTAssertEqual(middle.position, 0.0654, accuracy: 0.001)
        XCTAssertFalse(middle.settled)
        let end = spring.sample(at: 11)
        XCTAssertEqual(end.position, 0, accuracy: 0.001)
        XCTAssertTrue(end.settled)
    }

    func testRubberBandKeepsNormalTravelLinearAndLimitsOvershoot() {
        XCTAssertEqual(rubberBandedProgress(0.4), 0.4)
        XCTAssertEqual(rubberBandedProgress(1), 1)
        XCTAssertEqual(rubberBandedProgress(1.23), 1.08, accuracy: 0.00001)
        XCTAssertEqual(rubberBandedProgress(-0.23), -0.08, accuracy: 0.00001)
    }
}
