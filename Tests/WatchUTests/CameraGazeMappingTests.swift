import XCTest
@testable import WatchU

final class CameraGazeMappingTests: XCTestCase {

    func testUnmirroredCameraCoordinatesMapToMirroredScreen() {
        let upperLeftInCamera = CameraGazeMapping.normalizedPoint(in: CGRect(x: 0, y: 0.8, width: 0.2, height: 0.2))
        XCTAssertEqual(upperLeftInCamera.x, 0.8, accuracy: 0.0001)
        XCTAssertEqual(upperLeftInCamera.y, -0.8, accuracy: 0.0001)
    }

    func testOutOfRangeFaceCannotDriveEyesOutsideBounds() {
        let point = CameraGazeMapping.normalizedPoint(in: CGRect(x: -2, y: 2, width: 0.2, height: 0.2))
        XCTAssertEqual(point, CGPoint(x: 1, y: -1))
    }

    private let face = CGSize(width: 0.2, height: 0.25)

    private func target(_ x: CGFloat, _ y: CGFloat = 0, face: CGSize? = nil) -> CameraGazeTarget {
        CameraGazeTarget(point: CGPoint(x: x, y: y), faceSize: face ?? self.face)
    }

    func testWhereThePersonUsuallyIsReadsAsEyeContact() {
        var gaze = EyeContactGaze()
        XCTAssertEqual(gaze.gaze(for: target(0.4, 0.3), at: 0), .zero)
        XCTAssertEqual(gaze.gaze(for: target(0.4, 0.3), at: 0.1), .zero)
        let sway = gaze.gaze(for: target(0.4 + 0.25 * 2 * face.width, 0.3), at: 0.2)
        XCTAssertEqual(sway.x, 0, accuracy: 1e-9)
    }

    func testAClearMoveTurnsTheEyesInProportionButNeverFar() {
        var gaze = EyeContactGaze()
        _ = gaze.gaze(for: target(0), at: 0)
        let one = gaze.gaze(for: target(1 * 2 * face.width), at: 0.05).x
        var later = EyeContactGaze()
        _ = later.gaze(for: target(0), at: 0)
        let three = later.gaze(for: target(3 * 2 * face.width), at: 0.05).x
        XCTAssertGreaterThan(one, 0)
        XCTAssertGreaterThan(three, one)
        XCTAssertLessThan(three, EyeContactGaze.reach.width)
        var left = EyeContactGaze()
        _ = left.gaze(for: target(0), at: 0)
        XCTAssertLessThan(left.gaze(for: target(-0.5), at: 0.05).x, 0)
    }

    func testTheSameHeadMoveReadsTheSameNearOrFar() {
        var far = EyeContactGaze(), near = EyeContactGaze()
        let nearFace = CGSize(width: face.width * 2, height: face.height * 2)
        _ = far.gaze(for: target(0), at: 0)
        _ = near.gaze(for: target(0, face: nearFace), at: 0)
        let a = far.gaze(for: target(0.3, 0.2), at: 0.05)
        let b = near.gaze(for: target(0.6, 0.4, face: nearFace), at: 0.05)
        XCTAssertEqual(a.x, b.x, accuracy: 1e-6)
        XCTAssertEqual(a.y, b.y, accuracy: 1e-6)
    }

    func testUpAndDownTurnsLessThanAcross() {
        var across = EyeContactGaze(), upDown = EyeContactGaze()
        _ = across.gaze(for: target(0), at: 0)
        _ = upDown.gaze(for: target(0), at: 0)
        let x = across.gaze(for: target(2 * 2 * face.width), at: 0.05).x
        let y = upDown.gaze(for: target(0, -2 * 2 * face.height), at: 0.05).y
        XCTAssertLessThan(y, 0)
        XCTAssertLessThan(abs(y), x)
    }

    func testStayingInANewPlaceSettlesBackToEyeContact() {
        var gaze = EyeContactGaze()
        _ = gaze.gaze(for: target(0), at: 0)
        let moved = gaze.gaze(for: target(0.8), at: 0.1).x
        var settled = moved
        var time = 0.1
        while time < 90 { time += 0.5; settled = gaze.gaze(for: target(0.8), at: time).x }
        XCTAssertGreaterThan(moved, 0.1)
        XCTAssertLessThan(settled, 0.01)
    }

    func testAFaceAfterAnEmptyViewStartsAgainFromEyeContact() {
        var gaze = EyeContactGaze()
        _ = gaze.gaze(for: target(-0.6), at: 0)
        gaze.notePresence(false, at: 0.1)
        gaze.notePresence(false, at: 0.2 + EyeContactGaze.restartGap)
        gaze.notePresence(true, at: 0.1 + EyeContactGaze.restartGap + 1)
        XCTAssertEqual(gaze.gaze(for: target(0.6), at: 0.1 + EyeContactGaze.restartGap + 1), .zero)
    }

    func testLookingElsewhereWhileThePersonStaysKeepsWhereTheyUsuallyAre() {
        var gaze = EyeContactGaze()
        _ = gaze.gaze(for: target(0), at: 0)
        var time: TimeInterval = 0.1
        while time < 5 {
            gaze.notePresence(true, at: time)
            time += 0.1
        }
        XCTAssertGreaterThan(gaze.gaze(for: target(3 * 2 * face.width), at: 5).x, 0.1)
    }

    func testALongLookElsewhereDoesNotMoveTheRestingPlaceToThePerson() {
        var gaze = EyeContactGaze()
        let size = CGSize(width: 0.2, height: 0.25)
        for tick in 0..<60 { _ = gaze.gaze(for: CameraGazeTarget(point: CGPoint(x: 0.5, y: 0), faceSize: size), at: Double(tick) / 30) }
        let moved = CameraGazeTarget(point: CGPoint(x: 0.1, y: 0), faceSize: size)
        let first = gaze.gaze(for: moved, at: 62)
        let next = gaze.gaze(for: moved, at: 62.1)
        XCTAssertLessThan(first.x, -0.1)
        XCTAssertEqual(next.x, first.x, accuracy: 0.02)
    }

    func testABriefDropoutDoesNotRestartEyeContact() {
        var gaze = EyeContactGaze()
        _ = gaze.gaze(for: target(0), at: 0)
        gaze.notePresence(false, at: 0.1)
        gaze.notePresence(false, at: 0.1 + EyeContactGaze.restartGap - 0.5)
        gaze.notePresence(true, at: 0.1 + EyeContactGaze.restartGap)
        XCTAssertGreaterThan(gaze.gaze(for: target(3 * 2 * face.width), at: 0.2 + EyeContactGaze.restartGap).x, 0.1)
    }

    func testTurningTheScreenHoldsTheGazeThenStartsAgain() {
        var settle = CameraRotationSettle()
        XCTAssertEqual(settle.step(at: 0), .steady)
        settle.rotationChanged(at: 1)
        XCTAssertEqual(settle.step(at: 1.1), .holding)
        XCTAssertEqual(settle.step(at: 1 + CameraRotationSettle.hold - 0.01), .holding)
        XCTAssertEqual(settle.step(at: 1 + CameraRotationSettle.hold), .settled)
        XCTAssertEqual(settle.step(at: 1 + CameraRotationSettle.hold + 0.1), .steady)
        settle.rotationChanged(at: 3)
        settle.rotationChanged(at: 3.4)
        XCTAssertEqual(settle.step(at: 3.4 + CameraRotationSettle.hold - 0.1), .holding)
    }

    func testSeededRandomRepeatsAndStaysInRange() {
        var a = GazeRandom(seed: 42), b = GazeRandom(seed: 42), c = GazeRandom(seed: 43)
        let first = (0..<8).map { _ in a.unit() }
        XCTAssertEqual(first, (0..<8).map { _ in b.unit() })
        XCTAssertNotEqual(first, (0..<8).map { _ in c.unit() })
        for _ in 0..<500 {
            XCTAssertTrue((0..<1).contains(a.unit()))
            XCTAssertTrue((2.0...5.0).contains(a.normal(mean: 3.3, deviation: 0.7, in: 2.0...5.0)))
        }
    }

    func testTheCameraLooksAFewTimesASecondAndLessWhenNobodyIsThere() {
        XCTAssertEqual(CameraGazeMapping.supportedFrameRate(minimum: 1, maximum: 30), CameraRate.capture)
        XCTAssertEqual(CameraGazeMapping.supportedFrameRate(minimum: 15, maximum: 30), 15)
        XCTAssertLessThan(CameraRate.analysisInterval(sinceSomeone: 0.1, thermal: .nominal), 1 / CameraRate.capture)
        XCTAssertGreaterThan(CameraRate.analysisInterval(sinceSomeone: 3, thermal: .nominal), 2 / CameraRate.capture)
        XCTAssertEqual(CameraRate.analysisInterval(sinceSomeone: 0.1, thermal: .serious), CameraRate.idle)
    }

    func testHandsAreLookedForAtEveryOtherLookWhileSomeoneIsThere() {
        let frame = 1 / CameraRate.capture
        XCTAssertFalse(CameraRate.searchesHands(sinceHands: frame * 1.2, thermal: .nominal))
        XCTAssertTrue(CameraRate.searchesHands(sinceHands: frame * 2 * 0.9, thermal: .nominal))
        XCTAssertTrue(CameraRate.searchesHands(sinceHands: CameraRate.idle, thermal: .nominal))
        XCTAssertLessThan(frame * 2, CameraHandTracks.occlusionGrace)
        XCTAssertLessThan(frame * 2, CameraHandTracks.motionWindow)
        XCTAssertFalse(CameraRate.searchesHands(sinceHands: 10, thermal: .serious))
    }

    func testTheFaceGlidesBetweenLooksInsteadOfJumping() {
        var glide = CameraFaceGlide()
        XCTAssertEqual(glide.target(target(0), at: 0).point.x, 0)
        XCTAssertEqual(glide.target(target(0.4), at: 0.2).point.x, 0, accuracy: 1e-9)
        XCTAssertEqual(glide.target(target(0.4), at: 0.3).point.x, 0.2, accuracy: 1e-9)
        XCTAssertEqual(glide.target(target(0.4), at: 0.4).point.x, 0.4, accuracy: 1e-9)
        XCTAssertEqual(glide.target(target(0.4), at: 0.5).point.x, 0.4, accuracy: 1e-9)
    }

    func testAnEarlierLookTurnsTheGlideFromWhereTheFaceIsShown() {
        var glide = CameraFaceGlide()
        _ = glide.target(target(0), at: 0)
        _ = glide.target(target(0.4), at: 0.2)
        let halfway = glide.target(target(0.4), at: 0.3).point.x
        XCTAssertEqual(glide.target(target(-0.2), at: 0.3).point.x, halfway, accuracy: 1e-9)
    }

    func testAfterLookingElsewhereOrAtSomeoneElseTheFaceIsTakenWhereItIs() {
        var glide = CameraFaceGlide()
        _ = glide.target(target(0), at: 0)
        _ = glide.target(target(0), at: 0.1)
        XCTAssertEqual(glide.target(target(0.4), at: 1.2).point.x, 0.4, accuracy: 1e-9)
        var other = target(-0.3)
        other.person = 9
        XCTAssertEqual(glide.target(other, at: 1.3).point.x, -0.3, accuracy: 1e-9)
    }

    func testAFaceAfterAGapIsShownWhereItIs() {
        var glide = CameraFaceGlide()
        _ = glide.target(target(0), at: 0)
        XCTAssertEqual(glide.target(target(0.6), at: EyeContactGaze.restartGap + 1).point.x, 0.6)
        glide.reset()
        XCTAssertEqual(glide.target(target(-0.3), at: 4).point.x, -0.3)
    }
}
