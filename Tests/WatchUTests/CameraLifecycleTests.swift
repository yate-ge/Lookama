import AVFoundation
import Combine
import XCTest
@testable import WatchU

@MainActor
final class CameraLifecycleTests: XCTestCase {
    func testLockedCaptureDoesNotOpenPermissionSheetButCanStartAfterAuthorization() {
        let harness = Harness()
        let tracker = harness.tracker()
        tracker.start(requestPermissionIfNeeded: false)
        XCTAssertEqual(harness.permissionRequests, 0)
        XCTAssertTrue(harness.backend.starts.isEmpty)
        harness.authorization = .authorized
        tracker.start(requestPermissionIfNeeded: false)
        XCTAssertEqual(harness.backend.starts.count, 1)
        tracker.stop()
    }

    func testMissingDeviceDoesNotRequestPermissionAndCanRetryAfterConnection() {
        let harness = Harness()
        harness.deviceIsAvailable = false
        let tracker = harness.tracker()
        tracker.start()
        XCTAssertEqual(harness.permissionRequests, 0)
        XCTAssertTrue(harness.backend.starts.isEmpty)
        XCTAssertEqual(tracker.status, AppMessage("camera.not_found"))
        XCTAssertFalse(tracker.isRunning)

        harness.deviceIsAvailable = true
        tracker.start()
        XCTAssertEqual(harness.permissionRequests, 1)
        tracker.stop()
    }

    func testStoppingBeforePermissionReplyCannotStartCapture() async {
        let harness = Harness()
        let tracker = harness.tracker()
        tracker.start()
        XCTAssertEqual(harness.permissionRequests, 1)
        tracker.stop()

        let unexpectedStart = expectation(description: "Late permission must not start capture")
        unexpectedStart.isInverted = true
        harness.backend.onStart = { _ in unexpectedStart.fulfill() }
        harness.reply?(true)
        await fulfillment(of: [unexpectedStart], timeout: 0.15)
        XCTAssertFalse(tracker.isRunning)
        XCTAssertEqual(tracker.status, AppMessage("camera.off"))
        XCTAssertTrue(harness.backend.starts.isEmpty)
    }

    func testReactivationSharesPendingPermissionAndStartsOnlyOnce() async {
        let harness = Harness()
        let tracker = harness.tracker()
        tracker.start()
        tracker.start()
        tracker.stop()
        tracker.start()
        XCTAssertEqual(harness.permissionRequests, 1)

        let started = expectation(description: "Current active mode starts after authorization")
        started.assertForOverFulfill = true
        harness.backend.onStart = { _ in started.fulfill() }
        harness.reply?(true)
        await fulfillment(of: [started], timeout: 1)
        XCTAssertEqual(harness.backend.starts.count, 1)
    }

    func testActivationBeforePermissionCallbackDoesNotDuplicateHardwareStart() async {
        let harness = Harness()
        let tracker = harness.tracker()
        tracker.start()
        tracker.stop()
        harness.authorization = .authorized
        tracker.start()
        XCTAssertEqual(harness.backend.starts.count, 1)

        let duplicateStart = expectation(description: "Authorization callback must reuse the current hardware request")
        duplicateStart.isInverted = true
        harness.backend.onStart = { _ in duplicateStart.fulfill() }
        harness.reply?(true)
        await fulfillment(of: [duplicateStart], timeout: 0.15)
        XCTAssertEqual(harness.backend.starts.count, 1)
    }

    func testStoppedSessionCannotPublishLateReadyOrFaceFrames() async throws {
        let harness = Harness()
        harness.authorization = .authorized
        let tracker = harness.tracker()
        tracker.start()
        let oldID = try XCTUnwrap(harness.backend.starts.first)
        tracker.stop()

        let unexpectedUpdate = expectation(description: "Stopped session must not update running state or gaze")
        unexpectedUpdate.isInverted = true
        let observation = tracker.$isRunning.dropFirst().filter { $0 }.sink { _ in unexpectedUpdate.fulfill() }
        tracker.onObservation = { if case .frame = $0 { unexpectedUpdate.fulfill() } }
        harness.backend.receive?(oldID, .ready(.verbatim("late device")))
        harness.backend.receive?(oldID, .faces([], at: 1))
        await fulfillment(of: [unexpectedUpdate], timeout: 0.15)
        XCTAssertFalse(tracker.isRunning)
        XCTAssertEqual(tracker.status, AppMessage("camera.off"))
        withExtendedLifetime(observation) {}
    }

    func testNewSessionIgnoresOldSessionFrames() async throws {
        let harness = Harness()
        harness.authorization = .authorized
        let tracker = harness.tracker()
        tracker.start()
        let oldID = try XCTUnwrap(harness.backend.starts.first)
        tracker.stop()
        tracker.start()
        let currentID = try XCTUnwrap(harness.backend.starts.last)
        XCTAssertNotEqual(oldID, currentID)

        let currentFrame = expectation(description: "Current session publishes its face")
        let expected = CGRect(x: 0.3, y: 0.6, width: 0.15, height: 0.2)
        let stale = CGRect(x: 0.8, y: 0.1, width: 0.15, height: 0.2)
        tracker.onObservation = { observation in
            guard case .frame(let faces, _) = observation, !faces.isEmpty else { return }
            XCTAssertEqual(faces.map(\.point), [CameraGazeMapping.normalizedPoint(in: expected)])
            currentFrame.fulfill()
        }
        harness.backend.receive?(oldID, .faces([stale], at: 1))
        harness.backend.receive?(currentID, .faces([expected], at: 1))
        harness.backend.receive?(oldID, .faces([stale], at: 1.25))
        harness.backend.receive?(currentID, .faces([expected], at: 1.25))
        await fulfillment(of: [currentFrame], timeout: 1)
        XCTAssertTrue(tracker.isRunning)
    }

    func testEmptyFramesAndCaptureInterruptionPublishDifferentStates() async throws {
        let harness = Harness()
        harness.authorization = .authorized
        let tracker = harness.tracker()
        tracker.start()
        let id = try XCTUnwrap(harness.backend.starts.first)
        let face = CGRect(x: 0.25, y: 0.25, width: 0.2, height: 0.2)
        let processed = expectation(description: "All frames and the interruption are delivered in order")
        processed.expectedFulfillmentCount = 6
        var states: [AppMessage] = []
        tracker.onObservation = { observation in
            switch observation {
            case .frame(let faces, _):
                XCTAssertTrue(tracker.isRunning)
                XCTAssertEqual(tracker.status, AppMessage(faces.isEmpty ? "camera.no_face" : "camera.tracking"))
            case .unavailable:
                XCTAssertFalse(tracker.isRunning)
                XCTAssertEqual(tracker.status, AppMessage("camera.interrupted"))
            }
            states.append(tracker.status)
            processed.fulfill()
        }
        harness.backend.receive?(id, .faces([face], at: 1))
        harness.backend.receive?(id, .faces([face], at: 1.25))
        harness.backend.receive?(id, .faces([], at: 1.75))
        harness.backend.receive?(id, .unavailable(AppMessage("camera.interrupted")))
        harness.backend.receive?(id, .faces([face], at: 3))
        harness.backend.receive?(id, .faces([face], at: 3.25))
        await fulfillment(of: [processed], timeout: 1)
        XCTAssertEqual(states, ["camera.no_face", "camera.tracking", "camera.tracking",
                                "camera.interrupted", "camera.no_face", "camera.tracking"].map { AppMessage($0) })
    }

    func testAMovingHandAloneIsFollowedAndSetsTheRate() async throws {
        let harness = Harness()
        harness.authorization = .authorized
        let tracker = harness.tracker()
        tracker.start()
        let id = try XCTUnwrap(harness.backend.starts.first)
        func hand(_ x: CGFloat) -> CameraHandDetection {
            CameraHandDetection(bounds: CGRect(x: x - 0.05, y: 0.5, width: 0.1, height: 0.14), palm: CGPoint(x: x, y: 0.57))
        }
        let processed = expectation(description: "Three frames")
        processed.expectedFulfillmentCount = 3
        var observations: [CameraObservation] = []
        tracker.onObservation = { observation in
            observations.append(observation)
            processed.fulfill()
        }
        harness.backend.receive?(id, .faces([], hands: [hand(0.4)], at: 1))
        harness.backend.receive?(id, .faces([], hands: [hand(0.55)], at: 1.2))
        harness.backend.receive?(id, .faces([], hands: [hand(0.4)], at: 1.4))
        await fulfillment(of: [processed], timeout: 1)
        XCTAssertEqual(observations.map(\.hands.count), [0, 1, 1])
        XCTAssertEqual(harness.backend.someoneInView, [false, true, true])
        XCTAssertEqual(tracker.status, AppMessage("camera.tracking"), "Someone is there, though no face is")
    }

    func testDelayedDependenciesDoNotRetainTracker() {
        let harness = Harness()
        var tracker: CameraTracker? = harness.tracker()
        weak var weakTracker = tracker
        tracker?.start()
        tracker?.stop()
        tracker = nil
        XCTAssertNil(weakTracker)
    }

    func testFrameRotationFollowsTheInterfaceAndReachesTheCapture() {
        XCTAssertNil(CameraFrameRotation.upright.videoRotationAngle)
        XCTAssertEqual(CameraFrameRotation.portrait.videoRotationAngle, 90)
        XCTAssertEqual(CameraFrameRotation.landscapeRight.videoRotationAngle, 180)
        XCTAssertEqual(CameraFrameRotation.portraitUpsideDown.videoRotationAngle, 270)
        XCTAssertEqual(CameraFrameRotation.landscapeLeft.videoRotationAngle, 0)

        let harness = Harness()
        let tracker = harness.tracker()
        tracker.frameRotation = .landscapeLeft
        tracker.frameRotation = .landscapeLeft
        tracker.frameRotation = .portrait
        XCTAssertEqual(harness.backend.rotations, [.landscapeLeft, .portrait])
    }

    private final class Harness {
        var deviceIsAvailable = true
        var authorization: AVAuthorizationStatus = .notDetermined
        var permissionRequests = 0
        var reply: (@Sendable (Bool) -> Void)?
        let backend = Backend()

        @MainActor func tracker() -> CameraTracker {
            CameraTracker(deviceAvailable: { self.deviceIsAvailable }, authorizationStatus: { self.authorization }, requestPermission: { reply in
                self.permissionRequests += 1
                self.reply = reply
            }, makeEngine: { receive in
                self.backend.receive = receive
                return self.backend
            })
        }
    }

    private final class Backend: CameraCaptureBackend {
        var receive: ((UUID, CameraEvent) -> Void)?
        var starts: [UUID] = []
        var onStart: ((UUID) -> Void)?
        var rotations: [CameraFrameRotation] = []
        var someoneInView: [Bool] = []
        func start(id: UUID) { starts.append(id); onStart?(id) }
        func stop() {}
        func setRotation(_ rotation: CameraFrameRotation) { rotations.append(rotation) }
        func setSomeoneInView(_ seen: Bool) { someoneInView.append(seen) }
    }
}
