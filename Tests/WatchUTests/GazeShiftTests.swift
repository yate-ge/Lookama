import CoreGraphics
import XCTest
@testable import WatchU

final class GazeShiftTests: XCTestCase {
    private func run(_ shift: inout GazeShift, to target: CGPoint, for seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { shift.step(toward: target, elapsed: 1.0 / 60) }
    }

    func testANewTargetIsJumpedToAndTheGazeStopsThere() {
        var shift = GazeShift()
        shift.step(toward: .zero, elapsed: 1.0 / 60)
        let target = CGPoint(x: 0.4, y: 0)
        shift.step(toward: target, elapsed: 1.0 / 60)
        XCTAssertTrue(shift.isJumping)
        run(&shift, to: target, for: 0.16)
        XCTAssertFalse(shift.isJumping)
        XCTAssertEqual(shift.point.x, 0.4, accuracy: 0.0001)
    }

    func testAFartherTargetTakesLonger() {
        func time(to x: CGFloat) -> Int {
            var shift = GazeShift()
            shift.step(toward: .zero, elapsed: 1.0 / 60)
            var ticks = 0
            repeat {
                shift.step(toward: CGPoint(x: x, y: 0), elapsed: 1.0 / 60)
                ticks += 1
            } while shift.isJumping && ticks < 100
            return ticks
        }
        XCTAssertLessThan(time(to: 0.2), time(to: 1.2))
        XCTAssertLessThanOrEqual(Double(time(to: 2)) / 60, GazeShift.flightTime.longest + 0.02)
    }

    func testASlowlyMovingTargetIsFollowedWithoutJumps() {
        var shift = GazeShift()
        var jumped = false
        for tick in 0..<240 {
            let target = CGPoint(x: 0.5 * sin(Double(tick) / 60), y: 0)
            shift.step(toward: target, elapsed: 1.0 / 60)
            jumped = jumped || shift.isJumping
            XCTAssertLessThan(abs(shift.point.x - target.x), 0.12)
        }
        XCTAssertFalse(jumped)
    }

    func testFollowingAFastTargetCatchesUpOnceAndThenKeepsUp() {
        var shift = GazeShift()
        var jumps = 0, wasJumping = false
        for tick in 0..<60 {
            shift.step(toward: CGPoint(x: -1 + Double(tick) * 0.05, y: 0), elapsed: 1.0 / 60)
            if shift.isJumping && !wasJumping { jumps += 1 }
            wasJumping = shift.isJumping
        }
        XCTAssertEqual(jumps, 1)
    }

    func testALargeQuickTurnBlinksAndASmallOneDoesNot() {
        func blinks(reach: CGFloat, startingAt start: Double) -> Bool {
            var detector = GazeShiftBlink()
            var shift = GazeShift()
            var blinked = false
            var now = start
            for tick in 0..<40 {
                shift.step(toward: tick < 5 ? .zero : CGPoint(x: reach, y: 0), elapsed: 1.0 / 60)
                now += 1.0 / 60
                blinked = detector.blinks(gaze: shift.point, at: now) || blinked
            }
            return blinked
        }
        for start in stride(from: 0.0, to: 20, by: 1.3) {
            XCTAssertTrue(blinks(reach: 1.2, startingAt: start))
            XCTAssertFalse(blinks(reach: 0.25, startingAt: start))
        }
        let middling = stride(from: 0.0, to: 40, by: 1.3).map { blinks(reach: 0.6, startingAt: $0) }
        XCTAssertTrue(middling.contains(true))
        XCTAssertTrue(middling.contains(false))
    }

    func testABlinkClosesFasterThanItOpens() {
        let lid = NativeBloubEngine.blinkLid
        XCTAssertEqual(lid(-0.01), 1)
        XCTAssertEqual(lid(Blink.closing), 0, accuracy: 0.0001)
        XCTAssertEqual(lid(NativeBloubEngine.blinkDuration), 1)
        XCTAssertLessThan(Blink.closing, Blink.opening)
        XCTAssertEqual(lid(Blink.closing + Blink.shut / 2), 0)
        XCTAssertLessThan(lid(0.05), 0.6)
        XCTAssertLessThan(lid(0.2), 1)
    }

    func testABlinkMovesSmoothlyAndIsSeenShut() {
        let frame = 1.0 / 60
        var largest = 0.0
        for phase in stride(from: 0.0, to: frame, by: frame / 10) {
            var previous = Blink.closed(since: phase - frame)
            var sawShut = false
            for n in 0..<30 {
                let closed = Blink.closed(since: phase + Double(n) * frame)
                largest = max(largest, abs(closed - previous) * EyeCover.blinkLid)
                if closed > 0.999 { sawShut = true }
                previous = closed
            }
            XCTAssertTrue(sawShut, "a blink starting \(phase) s into a frame is never drawn shut")
        }
        XCTAssertLessThan(largest, 0.23)
    }

    func testABlinkIsNearFromItsLeadInUntilItEnds() {
        let schedule = [10.0, 20.0]
        XCTAssertFalse(Blink.isNear(9.85, in: schedule, stretch: 1))
        XCTAssertTrue(Blink.isNear(10 - Blink.leadIn + 0.01, in: schedule, stretch: 1))
        XCTAssertTrue(Blink.isNear(10 + Blink.duration - 0.01, in: schedule, stretch: 1))
        XCTAssertFalse(Blink.isNear(10 + Blink.duration + 0.01, in: schedule, stretch: 1))
        XCTAssertTrue(Blink.isNear(10 + Blink.duration * 2, in: schedule, stretch: 3))
        XCTAssertEqual(Blink.frameRate(stretch: 1), FramePacing.livelyRate)
        XCTAssertLessThanOrEqual(Blink.frameRate(stretch: 2.5), FramePacing.calmRate)
        XCTAssertTrue(Blink.isNear(910.05, in: schedule, stretch: 1))
    }

    func testACalmStageDrawsEveryBlinkSmoothly() {
        for (name, schedule) in [("Sprite", NativeBloubEngine.blinkTimes), ("Eyes", TwoEyesEngine.blinkTimes)] {
            for offset in stride(from: 0.0, to: 1 / 24, by: 1 / 240) {
                var time = offset, rate = Double(FramePacing.calmRate)
                var previous = 0.0, largest = 0.0, boosted = 0.0
                while time < 300 {
                    time += 1 / rate
                    var closed = 0.0
                    for start in schedule where start <= time && time < start + Blink.duration {
                        closed = max(closed, Blink.closed(since: time - start))
                    }
                    largest = max(largest, abs(closed - previous) * EyeCover.blinkLid)
                    previous = closed
                    let near = Blink.isNear(time, in: schedule, stretch: 1)
                    rate = Double(near ? Blink.frameRate(stretch: 1) : FramePacing.calmRate)
                    if near { boosted += 1 / rate }
                }
                XCTAssertLessThan(largest, 0.23, "\(name), clock offset \(offset)")
                XCTAssertLessThan(boosted / 300, 0.2, name)
            }
        }
    }

    func testTheBustsEyesGetThereBeforeItsHead() {
        let engine = BustEngine()
        engine.update(facing: 0, gaze: .zero, expression: .relaxed, atTime: 0)
        engine.update(facing: 0, gaze: CGPoint(x: 0.4, y: 0), expression: .relaxed, atTime: 1)
        let early = engine.frame(atTime: 1.08), settled = engine.frame(atTime: 3)
        XCTAssertEqual(settled.headYaw, 0.4 * BustEngine.headTurn, accuracy: 0.01)
        XCTAssertLessThan(early.headYaw, settled.headYaw * 0.6)
        let offset = { (frame: BustFrame) in frame.pupils[0].boundingBoxOfPath.midX - frame.eyeCentres[0].x }
        XCTAssertGreaterThan(offset(early), offset(settled))
    }

    func testAMovingTargetIsFollowedTheSameAtAnyTickRateAndThroughALateTick() {
        for rate in [60.0, 30, 15] {
            var shift = GazeShift()
            shift.step(toward: CGPoint(x: -0.5, y: 0), elapsed: 1 / rate)
            for _ in 0..<Int(rate) { shift.step(toward: CGPoint(x: -0.5, y: 0), elapsed: 1 / rate) }
            var jumped = false
            for tick in 1...Int(rate / 3) {
                shift.step(toward: CGPoint(x: -0.5 + 3 * Double(tick) / rate, y: 0), elapsed: 1 / rate)
                jumped = jumped || shift.isJumping
            }
            XCTAssertFalse(jumped, "hopped at \(rate) ticks a second")
        }
        var shift = GazeShift()
        var x = 0.0
        var jumped = false
        for tick in 0..<60 {
            let dt = tick == 30 ? 0.045 : 1.0 / 60
            x += 2 * dt
            shift.step(toward: CGPoint(x: x - 1, y: 0), elapsed: dt)
            if tick > 20 { jumped = jumped || shift.isJumping }
        }
        XCTAssertFalse(jumped)
    }

    func testABadNumberDoesNotStickInTheGaze() {
        var shift = GazeShift()
        shift.step(toward: CGPoint(x: 0.2, y: 0), elapsed: 1.0 / 60)
        shift.step(toward: CGPoint(x: CGFloat.nan, y: 0), elapsed: 1.0 / 60)
        for _ in 0..<60 { shift.step(toward: CGPoint(x: 0.2, y: 0), elapsed: 1.0 / 60) }
        XCTAssertEqual(shift.point.x, 0.2, accuracy: 0.001)

        var controller = GazeController()
        var gaze = CGPoint.zero
        for tick in 0..<60 {
            gaze = controller.step(InteractionPose(gaze: .pointer(.zero)), why: .pointer, seesFace: false, at: Double(tick) / 60,
                                   elapsed: 1.0 / 60) { _ in tick == 5 ? CGPoint(x: CGFloat.nan, y: CGFloat.infinity) : CGPoint(x: 0.3, y: 0) }
        }
        XCTAssertEqual(gaze.x, 0.3, accuracy: 0.001)
    }

    func testTheTurnBlinkSurvivesFramesThatShareATimeOrBringNoNewGaze() {
        var blinked = 0
        for start in stride(from: 0.0, to: 40, by: 1.3) {
            var detector = GazeShiftBlink()
            var shift = GazeShift()
            var now = start
            var did = false
            for tick in 0..<40 {
                shift.step(toward: tick < 5 ? .zero : CGPoint(x: 1.2, y: 0), elapsed: 1.0 / 60)
                if tick % 4 != 3 { now += 1.0 / 60 * 4 / 3 }
                did = detector.blinks(gaze: shift.point, at: now) || did
            }
            if did { blinked += 1 }
        }
        XCTAssertEqual(blinked, 31)
    }
}
