import CoreGraphics
import XCTest
@testable import WatchU

final class CameraPowerTests: XCTestCase {
    private let face = CameraFace(id: 1, point: .zero, isVisible: true, lastMotion: nil)
    private let hiddenFace = CameraFace(id: 2, point: .zero, isVisible: false, lastMotion: nil)

    private func hand(movedAt time: TimeInterval?, visible: Bool = true) -> CameraHand {
        CameraHand(id: 1, point: CGPoint(x: 0.4, y: -0.2), isVisible: visible, lastMotion: time)
    }

    func testAVisibleFaceIsSomeoneAndAHiddenOneIsNot() {
        XCTAssertTrue(CameraObservation.frame([face]).seesSomeone(at: 0))
        XCTAssertFalse(CameraObservation.frame([hiddenFace]).seesSomeone(at: 0))
        XCTAssertFalse(CameraObservation.frame([]).seesSomeone(at: 0))
        XCTAssertFalse(CameraObservation.unavailable.seesSomeone(at: 0))
    }

    func testOnlyAHandThatMovedLatelyIsSomeone() {
        XCTAssertTrue(CameraObservation.frame([], hands: [hand(movedAt: 95)]).seesSomeone(at: 100))
        XCTAssertTrue(CameraObservation.frame([], hands: [hand(movedAt: 90)]).seesSomeone(at: 100))
        XCTAssertFalse(CameraObservation.frame([], hands: [hand(movedAt: 89)]).seesSomeone(at: 100),
                       "A hand still for more than ten seconds may be a glove on a chair")
        XCTAssertFalse(CameraObservation.frame([], hands: [hand(movedAt: nil)]).seesSomeone(at: 100))
        XCTAssertFalse(CameraObservation.frame([], hands: [hand(movedAt: 99, visible: false)]).seesSomeone(at: 100))
    }

    func testEachSignSaysWhatKindItWas() {
        var sense = ActivitySense()
        XCTAssertEqual(sense.observe(.frame([face], hands: [hand(movedAt: 4)]), at: 5), [.person, .hand])
        XCTAssertTrue(sense.seesSomeone)
        XCTAssertEqual(sense.lastActivity, 5)

        sense.note(.desk(.bump), at: 6)
        XCTAssertEqual(sense.lastStir, .desk(.bump))
        sense.note(.click, at: 5.5)
        XCTAssertEqual(sense.lastActivity, 6)
        XCTAssertEqual(sense.lastStir, .desk(.bump))

        XCTAssertEqual(sense.observe(.frame([]), at: 7), [])
        XCTAssertFalse(sense.seesSomeone)
        XCTAssertEqual(sense.lastActivity, 6)
        sense.observe(.frame([face]), at: 8)
        sense.observe(.unavailable, at: 9)
        XCTAssertFalse(sense.seesSomeone, "A camera that stopped delivering sees nobody")
    }

    func testRecordingsMadeBeforeHandsStillDecode() throws {
        let json = """
        {"seed":7,"cameraEnabled":true,"start":0,"steps":[
          {"time":1,"event":{"camera":{"_0":{"frame":{"_0":[
            {"id":3,"point":[0.1,-0.2],"isVisible":true,"size":0.04,"dimensions":[0.2,0.2]}]}}}}},
          {"time":1,"event":{"camera":{"_0":{"unavailable":{}}}}},
          {"time":1,"event":{"pose":{}}}
        ]}
        """
        let recording = try JSONDecoder().decode(InteractionRecording.self, from: Data(json.utf8))
        guard case .camera(let observation) = recording.steps[0].event else { return XCTFail("Not a camera step") }
        let expected = CameraFace(id: 3, point: CGPoint(x: 0.1, y: -0.2), isVisible: true, lastMotion: nil,
                                  size: 0.04, dimensions: CGSize(width: 0.2, height: 0.2))
        XCTAssertEqual(observation, .frame([expected]))
        XCTAssertEqual(observation.hands, [])
        XCTAssertEqual(recording.replay().count, 1)
    }

    func testHandsActivityAndCameraPowerSurviveARecording() throws {
        var live = RecordedInteraction(cameraEnabled: true, seed: 3, at: 0)
        live.observeCamera(.frame([face], hands: [hand(movedAt: 0.9)]), at: 1)
        live.noteActivity(.systemInput, at: 2)
        live.noteCameraPower(.off, at: 3)
        live.noteCameraPower(.on, at: 4)
        live.noteActivity(.desk(.pickedUp), at: 4)
        let pose = live.pose(at: 5)

        let stored = try JSONDecoder().decode(InteractionRecording.self, from: JSONEncoder().encode(live.recording))
        XCTAssertEqual(stored, live.recording)
        XCTAssertEqual(stored.replay().map(\.pose), [pose])
        XCTAssertEqual(live.lastActivity, 4)
    }

    func testInteractionStateCountsEveryInputItIsGiven() {
        var state = InteractionState(cameraEnabled: true, seed: 1, at: 0)
        XCTAssertNil(state.activity.lastActivity)

        state.observeCamera(.frame([], hands: [hand(movedAt: 0.5)]), at: 1)
        XCTAssertEqual(state.activity.lastStir, .hand)
        XCTAssertTrue(state.seesSomeone)
        XCTAssertFalse(state.seesFace, "Faces alone still drive the face rules")

        state.sampleMouse(MouseGazeSampler.Sample(point: CGPoint(x: 10, y: 10), didInteract: true), dragging: false, at: 2)
        XCTAssertEqual(state.activity.lastStir, .pointer)
        state.sampleMouse(MouseGazeSampler.Sample(point: CGPoint(x: 10, y: 10), didInteract: false), dragging: false,
                          holding: true, at: 3)
        XCTAssertEqual(state.activity.lastStir, .finger)
        state.click(at: CGPoint(x: 5, y: 5), time: 4)
        XCTAssertEqual(state.activity.lastStir, .click)
        state.noteActivity(.desk(.busy), at: 5)
        XCTAssertEqual(state.activity.lastActivity, 5)

        state.sampleMouse(MouseGazeSampler.Sample(point: CGPoint(x: 10, y: 10), didInteract: false), dragging: false, at: 6)
        XCTAssertEqual(state.activity.lastActivity, 5)

        state.noteCameraPower(.off, at: 7)
        XCTAssertEqual(state.cameraPower?.change, .off)
        XCTAssertEqual(state.cameraPower?.time, 7)
    }

    func testTurnsOffOnlyAfterTheDelayWithNothingStirring() {
        var power = CameraPower(at: 0)
        power.observe(.frame([]), at: 1)
        XCTAssertNil(power.update(delay: 60, at: 60.9))
        XCTAssertEqual(power.update(delay: 60, at: 61), .off, "Quiet is counted from the first frame")
        XCTAssertTrue(power.isOff)

        power = CameraPower(at: 0)
        power.observe(.frame([]), at: 0)
        power.note(.systemInput, at: 30)
        XCTAssertNil(power.update(delay: 60, at: 89))
        power.observe(.frame([face]), at: 80)
        XCTAssertNil(power.update(delay: 60, at: 139))
        power.observe(.frame([]), at: 139)
        XCTAssertEqual(power.update(delay: 60, at: 140), .off)
    }

    func testACameraThatIsNotDeliveringIsNeverTurnedOff() {
        var power = CameraPower(at: 0)
        XCTAssertNil(power.update(delay: 60, at: 600), "Still connecting")
        power.observe(.frame([]), at: 1)
        power.observe(.unavailable, at: 2)
        XCTAssertNil(power.update(delay: 60, at: 600), "Failing")
        power.observe(.frame([]), at: 601)
        XCTAssertNil(power.update(delay: 60, at: 660.9))
        XCTAssertEqual(power.update(delay: 60, at: 661), .off)
    }

    func testTheFirstStirAfterTurningOffTurnsItBackOnThenTheFirstFrameIsMarked() {
        var power = CameraPower(at: 0)
        power.observe(.frame([]), at: 0)
        power.note(.click, at: 5)
        XCTAssertEqual(power.update(delay: 60, at: 65), .off)
        power.observe(.unavailable, at: 65)
        XCTAssertNil(power.update(delay: 60, at: 300))

        power.note(.desk(.bump), at: 301)
        XCTAssertEqual(power.update(delay: 60, at: 301.1), .on)
        XCTAssertFalse(power.isOff)
        XCTAssertNil(power.update(delay: 60, at: 301.2))
        XCTAssertNil(power.observe(.unavailable, at: 301.3))
        XCTAssertEqual(power.observe(.frame([]), at: 302), .firstFrame)
        XCTAssertNil(power.observe(.frame([face]), at: 302.2), "Only the first frame is marked")
        XCTAssertNil(power.update(delay: 60, at: 362.1))
        XCTAssertEqual(power.update(delay: 60, at: 362.3), .off)
    }

    func testWithoutADelayItStaysOnOrComesBackOn() {
        var power = CameraPower(at: 0)
        power.observe(.frame([]), at: 0)
        XCTAssertNil(power.update(delay: nil, at: 10_000))
        XCTAssertEqual(power.update(delay: 60, at: 10_000), .off)
        XCTAssertEqual(power.update(delay: nil, at: 10_001), .on, "Turning the setting off wakes the camera")
    }

    func testAFreshStartIsOnWithoutAFirstFrameMark() {
        var power = CameraPower(at: 0)
        power.observe(.frame([]), at: 0)
        XCTAssertEqual(power.update(delay: 60, at: 60), .off)
        power.reset(at: 100)
        XCTAssertFalse(power.isOff)
        XCTAssertNil(power.observe(.frame([]), at: 101))
        XCTAssertNil(power.update(delay: 60, at: 160.9))
        XCTAssertEqual(power.update(delay: 60, at: 161), .off)
    }
}
