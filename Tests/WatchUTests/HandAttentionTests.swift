import CoreGraphics
import XCTest
@testable import WatchU

final class HandAttentionTests: XCTestCase {
    private let size = CGSize(width: 0.15, height: 0.2)
    private let person = CameraFace(id: 0, point: CGPoint(x: 0.1, y: 0), isVisible: true, lastMotion: nil,
                                    size: 0.012, dimensions: CGSize(width: 0.1, height: 0.12))

    private func hand(_ point: CGPoint, movedAt: TimeInterval?, motion: CGFloat, id: Int = 0) -> CameraHand {
        CameraHand(id: id, point: point, isVisible: true, lastMotion: movedAt, size: 0.03, dimensions: size, motion: motion)
    }

    func testAMovingHandIsFollowedAndLeftOnceItStops() {
        var state = InteractionState(cameraEnabled: true, seed: 1, at: 0)
        state.observeCamera(.frame([], hands: []), at: 0)
        _ = state.pose(at: 30)
        var time = 30.0
        var followed = 0
        while time < 32 {
            let point = CGPoint(x: -0.5 + (time - 30) * 0.4, y: 0.1)
            state.observeCamera(.frame([], hands: [hand(point, movedAt: time, motion: 0.4)]), at: time)
            let pose = state.pose(at: time)
            if case .hand(let seen) = pose.gaze {
                followed += 1
                XCTAssertEqual(seen, point)
                XCTAssertEqual(state.why, .hand)
            }
            time += 0.05
        }
        XCTAssertGreaterThan(followed, 30)
        let still = hand(CGPoint(x: 0.3, y: 0.1), movedAt: 32, motion: 0)
        state.observeCamera(.frame([], hands: [still]), at: 32.1)
        XCTAssertEqual(state.focus, .hand(0))
        while time < 34 {
            state.observeCamera(.frame([], hands: [still]), at: time)
            _ = state.pose(at: time)
            time += 0.05
        }
        XCTAssertEqual(state.focus, .ownBusiness)
    }

    func testABigMoveTakesOverFromEyeContactAndAGentleOneOnlyEarnsAGlance() {
        for (motion, takesOver) in [(CGFloat(0.9), true), (CGFloat(0.15), false)] {
            var state = InteractionState(cameraEnabled: true, seed: 2, at: 0)
            var time = 0.0
            while time < 2 {
                state.observeCamera(.frame([person], hands: []), at: time)
                _ = state.pose(at: time)
                time += 0.05
            }
            XCTAssertEqual(state.focus, .person)
            var seen = false
            while time < 3.5 {
                let point = CGPoint(x: -0.6 + (time - 2) * 0.3, y: 0.2)
                state.observeCamera(.frame([person], hands: [hand(point, movedAt: time, motion: motion)]), at: time)
                if case .hand = state.pose(at: time).gaze { seen = true }
                time += 0.05
            }
            XCTAssertEqual(state.focus == .hand(0), takesOver, "motion \(motion)")
            if !takesOver { XCTAssertEqual(state.focus, .person) }
            XCTAssertTrue(seen || !takesOver)
        }
    }

    func testFollowedLongWithoutBeingPlayedWithItTiresOfTheHand() throws {
        var state = InteractionState(cameraEnabled: true, seed: 3, at: 0)
        state.observeCamera(.frame([], hands: []), at: 0)
        var time = 0.0
        var stopped: TimeInterval?
        while time < 15 {
            let point = CGPoint(x: -0.8 + time * 0.1, y: 0)
            state.observeCamera(.frame([], hands: [hand(point, movedAt: time, motion: 0.5)]), at: time)
            _ = state.pose(at: time)
            if time > 0.5, stopped == nil, state.focus != .hand(0) { stopped = time }
            time += 0.05
        }
        let tired = try XCTUnwrap(stopped)
        XCTAssertTrue((4.5...9.6).contains(tired), "tired after \(tired)")
    }

    func testWavingIsTeasing() throws {
        for (swings, dizzies) in [(2.0, false), (4.0, true)] {
            var state = InteractionState(cameraEnabled: true, seed: 4, at: 0)
            state.observeCamera(.frame([person], hands: []), at: 0)
            var time = 0.0
            var side: CGFloat = -0.3
            var next = 0.0
            var lastMove = 0.0
            var states: Set<BehaviorState> = []
            var dizzyAt: TimeInterval?
            while time < 14 {
                if time >= next {
                    side = -side
                    next += 1 / swings
                    lastMove = time
                }
                let wave = hand(CGPoint(x: side, y: -0.2), movedAt: lastMove, motion: 0.9)
                state.observeCamera(.frame([person], hands: [wave]), at: time)
                _ = state.pose(at: time)
                states.insert(state.state)
                if dizzyAt == nil, state.state == .dizzy { dizzyAt = time }
                time += 0.02
            }
            XCTAssertTrue(states.contains(.wild) || states.contains(.eager), "\(swings): \(states)")
            if dizzies {
                let at = try XCTUnwrap(dizzyAt, "\(states)")
                XCTAssertTrue((4...12).contains(at), "dizzy after \(at)")
            } else {
                XCTAssertNil(dizzyAt)
            }
        }
    }

    func testAWatchedHandThatGoesIsSeenOff() {
        var state = InteractionState(cameraEnabled: true, seed: 5, at: 0)
        state.observeCamera(.frame([], hands: []), at: 0)
        var time = 10.0
        var last = CGPoint.zero
        while time < 11 {
            last = CGPoint(x: -0.4 + (time - 10) * 0.5, y: 0)
            state.observeCamera(.frame([], hands: [hand(last, movedAt: time, motion: 0.8)]), at: time)
            _ = state.pose(at: time)
            time += 0.05
        }
        XCTAssertEqual(state.focus, .hand(0))
        state.observeCamera(.frame([], hands: []), at: 11)
        XCTAssertEqual(state.pose(at: 11).gaze, .hand(last))
        XCTAssertEqual(state.state, .seeingOff)
        state.observeCamera(.frame([], hands: []), at: 11.9)
        XCTAssertNotEqual(state.pose(at: 11.9).gaze, .hand(last))
    }

    func testThePointerWinsOverAHand() {
        var state = InteractionState(cameraEnabled: true, seed: 6, at: 0)
        state.observeCamera(.frame([], hands: []), at: 0)
        var time = 5.0
        while time < 7 {
            let point = CGPoint(x: -0.5 + (time - 5) * 0.3, y: 0)
            state.observeCamera(.frame([], hands: [hand(point, movedAt: time, motion: 0.9)]), at: time)
            state.sampleMouse(.init(point: CGPoint(x: 100 + time * 10, y: 50), didInteract: true), dragging: false, at: time)
            _ = state.pose(at: time)
            time += 0.05
        }
        XCTAssertEqual(state.focus, .pointer)
    }

    func testEyesTakeAMadeUpGazeFartherButNeverPastTheRim() {
        XCTAssertEqual(GazeAmplitude.scale(for: .sprite), 1)
        XCTAssertEqual(GazeAmplitude.scale(for: .twoEyes), 1.75, accuracy: 1e-9)
        var control = GazeController(followsDirectly: true)
        control.relativeScale = GazeAmplitude.scale(for: .twoEyes)
        let rest = control.step(InteractionPose(gaze: .relative(CGPoint(x: 0.28, y: 0.1))), why: .resting,
                                seesFace: false, at: 1, elapsed: 0.016) { _ in .zero }
        XCTAssertEqual(rest.x, 0.28 * 1.75, accuracy: 1e-6)
        let far = control.step(InteractionPose(gaze: .relative(CGPoint(x: -0.48, y: 0))), why: .lookingAbout,
                               seesFace: false, at: 2, elapsed: 0.016) { _ in .zero }
        XCTAssertGreaterThanOrEqual(far.x, -1)
    }

    func testAHandIsLookedAtDirectlyNotAsEyeContact() {
        var control = GazeController(followsDirectly: true)
        let point = CGPoint(x: 0.5, y: -0.25)
        let gaze = control.step(InteractionPose(gaze: .hand(point)), why: .hand, seesFace: true, at: 1, elapsed: 0.016) { _ in .zero }
        XCTAssertEqual(gaze.x, 0.5 * GazeController.handReach, accuracy: 1e-9)
        XCTAssertEqual(gaze.y, -0.25 * GazeController.handReach, accuracy: 1e-9)
    }
}
