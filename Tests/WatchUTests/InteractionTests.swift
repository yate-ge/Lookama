import XCTest
@testable import WatchU

final class InteractionTests: XCTestCase {
    func testMouseCoordinatesMatchScreenDirectionAndClamp() {
        let frame = CGRect(x: 100, y: 200, width: 800, height: 600)
        let placement = NativeAvatarLayout.placement(in: frame, sizeMultiplier: 1.6)
        let center = placement.center(at: AvatarPosition(x: 1.8, y: 1.8))
        XCTAssertEqual(GazeCoordinates.direction(from: center, to: center, in: frame), .zero)

        let pointer = CGPoint(x: center.x - 80, y: center.y - 60)
        XCTAssertGreaterThan(pointer.x, frame.midX)
        XCTAssertGreaterThan(pointer.y, frame.midY)
        let gaze = GazeCoordinates.direction(from: center, to: pointer, in: frame)
        XCTAssertEqual(gaze.x, -0.2, accuracy: 1e-9)
        XCTAssertEqual(gaze.y, -0.2, accuracy: 1e-9)
        XCTAssertEqual(GazeCoordinates.direction(from: center, to: .zero, in: frame), CGPoint(x: -1, y: -1))
        XCTAssertEqual(GazeCoordinates.direction(from: center, to: .zero, in: .zero), .zero)
    }

    func testSpringConvergesAndSurvivesDelayedFrame() {
        var spring = GazeSpring()
        for _ in 0..<120 { spring.step(toward: CGPoint(x: -1, y: 1), elapsed: 1 / 30) }
        XCTAssertEqual(spring.point.x, -1, accuracy: 0.001)
        XCTAssertEqual(spring.point.y, 1, accuracy: 0.001)
        spring.step(toward: CGPoint(x: 1, y: -1), elapsed: 1000)
        XCTAssertTrue(spring.point.x.isFinite)
        XCTAssertLessThan(abs(spring.point.x), 2)
    }

    func testRestingGazeDriftsSmoothlyWithinAModestRange() {
        var previous = GazeDrift.point(at: 0)
        var reach = CGPoint.zero
        for step in 1...36_000 {
            let point = GazeDrift.point(at: Double(step) / 60)
            XCTAssertLessThan(hypot(point.x - previous.x, point.y - previous.y), 0.01)
            reach = CGPoint(x: max(reach.x, abs(point.x)), y: max(reach.y, abs(point.y)))
            previous = point
        }
        XCTAssertGreaterThan(reach.x, 0.15)
        XCTAssertLessThan(reach.x, 0.3)
        XCTAssertGreaterThan(reach.y, 0.08)
        XCTAssertLessThan(reach.y, 0.2)
    }

    func testScreenSaverStaysVisibleWithAStationaryPointerOrSmallJitter() {
        var trigger = ScreenSaverExitTrigger(origin: CGPoint(x: 10, y: 20))
        XCTAssertFalse(trigger.shouldExit(at: 10, pointer: CGPoint(x: 10, y: 20)))
        XCTAssertFalse(trigger.shouldExit(at: 60, pointer: CGPoint(x: 11, y: 21)))
        XCTAssertFalse(trigger.shouldExit(at: 61, pointer: CGPoint(x: 9, y: 19)))
    }

    func testScreenSaverExitDelayStartsAtFirstMovementAndDoesNotRestart() {
        var trigger = ScreenSaverExitTrigger(origin: .zero)
        XCTAssertFalse(trigger.shouldExit(at: 10, pointer: CGPoint(x: 12, y: 0)))
        XCTAssertFalse(trigger.shouldExit(at: 10.64, pointer: CGPoint(x: 30, y: 0)))
        XCTAssertTrue(trigger.shouldExit(at: 10.66, pointer: .zero))
    }
}

final class FramePacingTests: XCTestCase {
    func testCalmAndAsleepRatesWithoutActivity() {
        let pacing = FramePacing()
        XCTAssertEqual(pacing.rate(at: 10, drowsiness: 0), FramePacing.calmRate)
        XCTAssertEqual(pacing.rate(at: 10, drowsiness: 0.1), FramePacing.settlingRate)
        XCTAssertEqual(pacing.rate(at: 10, drowsiness: 0.3), FramePacing.drowsyRate)
        XCTAssertEqual(pacing.rate(at: 10, drowsiness: 0.6), FramePacing.drowsyRate)
        XCTAssertEqual(pacing.rate(at: 10, drowsiness: 0.85), FramePacing.asleepRate)
        XCTAssertEqual(pacing.rate(at: 10, drowsiness: 0.95), FramePacing.deepSleepRate)
    }

    func testActivityHoldsTheLivelyRateThenFallsBack() {
        var pacing = FramePacing()
        pacing.noteActivity(at: 10)
        XCTAssertEqual(pacing.rate(at: 10.5, drowsiness: 0.95), FramePacing.livelyRate)
        XCTAssertEqual(pacing.rate(at: 10 + FramePacing.holdDuration + 0.01, drowsiness: 0), FramePacing.calmRate)
    }

    func testLaterActivityExtendsAndEarlierDoesNotShorten() {
        var pacing = FramePacing()
        pacing.noteActivity(at: 10)
        pacing.noteActivity(at: 5)
        XCTAssertEqual(pacing.livelyUntil, 10 + FramePacing.holdDuration)
        pacing.noteActivity(at: 11)
        XCTAssertEqual(pacing.livelyUntil, 11 + FramePacing.holdDuration)
    }
}
