import CoreGraphics
import XCTest
@testable import WatchU

final class TableTests: XCTestCase {
    private let face = CameraFace(id: 0, point: CGPoint(x: 0.3, y: 0), isVisible: true, lastMotion: nil,
                                  size: 0.01, dimensions: CGSize(width: 0.1, height: 0.12))

    private func inEyeContact(seed: UInt64) -> InteractionState {
        var state = InteractionState(cameraEnabled: true, seed: seed, at: 0)
        var time = 0.0
        while time < 2 {
            state.observeCamera(.frame([face]), at: time)
            _ = state.pose(at: time)
            time += 0.05
        }
        return state
    }

    func testAKnockStartlesItEvenInTheMiddleOfEyeContact() {
        for seed in 1...6 as ClosedRange<UInt64> {
            var state = inEyeContact(seed: seed)
            XCTAssertEqual(state.state, .eyeContact)
            state.feel(.bump, at: 2)
            let pose = state.pose(at: 2.02)
            XCTAssertEqual(state.state, .startled)
            XCTAssertEqual(pose.expression, .wide)
            XCTAssertEqual(pose.gaze, .relative(DeskReaction.startle.gaze))
            XCTAssertEqual(pose.symbol, .exclamation)
            var time = 2.05
            var back: TimeInterval?
            while time < 4, back == nil {
                state.observeCamera(.frame([face]), at: time)
                _ = state.pose(at: time)
                if state.focus == .person { back = time }
                time += 0.05
            }
            let length = try! XCTUnwrap(back) - 2
            XCTAssertTrue((0.65...1.2).contains(length), "seed \(seed): startled for \(length)")
        }
    }

    func testSomethingGoingOnEarnsOnlyAGlanceDuringEyeContact() {
        for seed in 1...6 as ClosedRange<UInt64> {
            var state = inEyeContact(seed: seed)
            state.feel(.active, at: 2)
            _ = state.pose(at: 2.02)
            XCTAssertEqual(state.state, .lookingAbout, "seed \(seed)")
            XCTAssertEqual(state.focus, .person, "only a glance: the person stays the one it watches")
            var time = 2.05
            while time < 2 + AttentionParameters.glance + 0.1 {
                state.observeCamera(.frame([face]), at: time)
                _ = state.pose(at: time)
                time += 0.05
            }
            XCTAssertEqual(state.focus, .person)
            XCTAssertNotEqual(state.state, .lookingAbout, "seed \(seed)")
        }
    }

    func testAloneItLooksAboutForAWhile() {
        var state = InteractionState(cameraEnabled: false, seed: 2, at: 0)
        _ = state.pose(at: 30)
        state.feel(.active, at: 30)
        var places: Set<String> = []
        var time = 30.02
        var lasted = 0.0
        while time < 34 {
            let pose = state.pose(at: time)
            if state.state == .lookingAbout {
                lasted += 0.02
                places.insert("\(pose.gaze)")
                XCTAssertEqual(pose.expression, .relaxed)
            }
            time += 0.02
        }
        XCTAssertTrue((1.9...3.1).contains(lasted), "\(lasted)")
        XCTAssertGreaterThan(places.count, 1, "a look held, then another")
        XCTAssertEqual(state.state, .idle)

        state.feel(.busy, at: 40)
        XCTAssertEqual(state.pose(at: 40.1).expression, .wide)
        XCTAssertEqual(state.state, .lookingAbout)
    }

    func testPickedUpItWakesWithNothingToLookAt() {
        var state = InteractionState(cameraEnabled: false, seed: 3, at: 0)
        _ = state.pose(at: 40 * 60)
        XCTAssertGreaterThanOrEqual(state.drowsiness.stage(at: 40 * 60), .asleep)
        state.feel(.pickedUp, at: 40 * 60)
        XCTAssertNotNil(state.drowsiness.wakingSpan)
        _ = state.pose(at: 40 * 60 + 2)
        XCTAssertEqual(state.state, .idle)
        XCTAssertNotEqual(state.focus, .desk)
        var sleeper = InteractionState(cameraEnabled: false, seed: 3, at: 0)
        _ = sleeper.pose(at: 30 * 60)
        XCTAssertEqual(sleeper.drowsiness.stage(at: 30 * 60), .asleep)
        sleeper.feel(.bump, at: 30 * 60)
        XCTAssertNil(sleeper.drowsiness.wakingSpan)
        XCTAssertEqual(sleeper.drowsiness.stage(at: 30 * 60), .nodding)
        XCTAssertGreaterThan(sleeper.pose(at: 30 * 60 + 0.1).drowsiness, 0.4)
    }

    func testTableEventsArePartOfTheRecording() {
        var recorded = RecordedInteraction(cameraEnabled: false, seed: 8, at: 0)
        var live: [InteractionPose] = []
        var time = 0.0
        while time < 12 {
            if abs(time - 2) < 0.01 { recorded.noteActivity(.desk(.bump), at: time) }
            if abs(time - 5) < 0.01 { recorded.noteActivity(.desk(.busy), at: time) }
            live.append(recorded.pose(at: time))
            time += 0.05
        }
        XCTAssertEqual(recorded.recording.replay().map(\.pose), live)
        XCTAssertTrue(live.contains { $0.expression == .wide })
    }
}
