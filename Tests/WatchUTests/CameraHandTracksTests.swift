import CoreGraphics
import XCTest
@testable import WatchU

final class CameraHandTracksTests: XCTestCase {
    private func hand(at palm: CGPoint, width: CGFloat = 0.1) -> CameraHandDetection {
        CameraHandDetection(bounds: CGRect(x: palm.x - width / 2, y: palm.y - width * 0.7, width: width, height: width * 1.4),
                            palm: palm)
    }

    func testAHandIsReportedOnceSeenTwiceAndInMirroredCoordinates() throws {
        var tracks = CameraHandTracks()
        XCTAssertEqual(tracks.update([hand(at: CGPoint(x: 0.25, y: 0.75))], faces: [], at: 0), [])
        XCTAssertEqual(tracks.update([hand(at: CGPoint(x: 0.25, y: 0.75))], faces: [], at: 0.1), [],
                       "Not yet confirmed")
        let reported = try XCTUnwrap(tracks.update([hand(at: CGPoint(x: 0.25, y: 0.75))], faces: [], at: 0.2))
        XCTAssertEqual(reported.count, 1)
        let first = try XCTUnwrap(reported.first)
        XCTAssertEqual(first.id, 0)
        XCTAssertEqual(first.point.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(first.point.y, -0.5, accuracy: 1e-9)
        XCTAssertEqual(first.dimensions.width, 0.1, accuracy: 1e-9)
        XCTAssertEqual(first.size, 0.1 * 0.14, accuracy: 1e-9)
        XCTAssertTrue(first.isVisible)
        XCTAssertNil(first.lastMotion, "It has not moved")
    }

    func testFramesNotSearchedForHandsCarryTheTracksOn() {
        var tracks = CameraHandTracks()
        XCTAssertNil(tracks.update(nil, faces: [], at: 0), "Never searched")
        _ = tracks.update([hand(at: CGPoint(x: 0.5, y: 0.5))], faces: [], at: 1)
        _ = tracks.update([hand(at: CGPoint(x: 0.5, y: 0.5))], faces: [], at: 1.2)
        let carried = tracks.update(nil, faces: [], at: 1.4)
        XCTAssertEqual(carried?.count, 1)
        XCTAssertEqual(carried?.first?.isVisible, true)
    }

    func testALostHandIsHeldBrieflyThenLetGo() {
        var tracks = CameraHandTracks()
        _ = tracks.update([hand(at: CGPoint(x: 0.5, y: 0.5))], faces: [], at: 0)
        _ = tracks.update([hand(at: CGPoint(x: 0.5, y: 0.5))], faces: [], at: 0.2)
        XCTAssertEqual(tracks.update([], faces: [], at: 0.4)?.first?.isVisible, false)
        XCTAssertEqual(tracks.update([], faces: [], at: 0.79)?.count, 1)
        XCTAssertEqual(tracks.update([], faces: [], at: 0.81), [], "Gone after 0.6 seconds unseen")
        _ = tracks.update([hand(at: CGPoint(x: 0.5, y: 0.5))], faces: [], at: 1)
        XCTAssertEqual(tracks.update([hand(at: CGPoint(x: 0.5, y: 0.5))], faces: [], at: 1.2)?.first?.id, 1)
    }

    func testAWaveStaysOneHandAndReadsAsMuchMotion() throws {
        var tracks = CameraHandTracks()
        var result: [CameraHand]?
        for step in 0..<15 {
            let x = step.isMultiple(of: 2) ? 0.4 : 0.6
            result = tracks.update([hand(at: CGPoint(x: x, y: 0.6))], faces: [], at: Double(step) * 0.2)
        }
        let waving = try XCTUnwrap(result?.first)
        XCTAssertEqual(result?.count, 1)
        XCTAssertEqual(waving.id, 0)
        XCTAssertEqual(try XCTUnwrap(waving.lastMotion), 2.8, accuracy: 1e-9)
        XCTAssertGreaterThan(waving.motion, 0.9)
    }

    func testASlowMoveIsMotionButLessThanAWave() throws {
        var tracks = CameraHandTracks()
        var result: [CameraHand]?
        for step in 0..<25 {
            result = tracks.update([hand(at: CGPoint(x: 0.3 + Double(step) * 0.02, y: 0.5))], faces: [], at: Double(step) * 0.2)
        }
        let moving = try XCTUnwrap(result?.first)
        XCTAssertNotNil(moving.lastMotion, "A move of half its width since it last rested")
        XCTAssertGreaterThan(moving.motion, 0.05)
        XCTAssertLessThan(moving.motion, 0.3)
    }

    func testAStillHandHasNoMotion() throws {
        var tracks = CameraHandTracks()
        var result: [CameraHand]?
        for step in 0..<10 {
            let jitter = step.isMultiple(of: 2) ? 0.001 : -0.001
            result = tracks.update([hand(at: CGPoint(x: 0.5 + jitter, y: 0.5))], faces: [], at: Double(step) * 0.2)
        }
        let still = try XCTUnwrap(result?.first)
        XCTAssertNil(still.lastMotion)
        XCTAssertLessThan(still.motion, 0.05)
    }

    func testOnlyTheTwoLargestHandsAreReported() throws {
        var tracks = CameraHandTracks()
        let hands = [hand(at: CGPoint(x: 0.2, y: 0.5), width: 0.08),
                     hand(at: CGPoint(x: 0.5, y: 0.5), width: 0.12),
                     hand(at: CGPoint(x: 0.8, y: 0.5), width: 0.1)]
        _ = tracks.update(hands, faces: [], at: 0)
        let reported = try XCTUnwrap(tracks.update(hands, faces: [], at: 0.2))
        XCTAssertEqual(reported.map(\.dimensions.width), [0.12, 0.1])
    }

    func testAHandKnowsTheFaceItIsBesideOrCovering() throws {
        let face = CameraFace(id: 7, point: CGPoint(x: 0, y: -0.2), isVisible: false, lastMotion: nil,
                              dimensions: CGSize(width: 0.2, height: 0.25))
        var tracks = CameraHandTracks()
        let beside = hand(at: CGPoint(x: 0.3, y: 0.6))
        let far = hand(at: CGPoint(x: 0.95, y: 0.1))
        _ = tracks.update([beside, far], faces: [face], at: 0)
        let reported = try XCTUnwrap(tracks.update([beside, far], faces: [face], at: 0.2))
        XCTAssertEqual(reported.count, 2)
        XCTAssertEqual(reported.first { $0.point.x > 0 && $0.point.x < 0.5 }?.nearFace, 7,
                       "A face hidden behind the hand still counts")
        XCTAssertEqual(reported.first { $0.point.x < -0.5 }?.nearFace, nil)
    }

    func testAHandThatOnlyHoldsStillIsNotSomeoneForLong() throws {
        var tracks = CameraHandTracks()
        var result: [CameraHand]?
        for step in 0..<3 {
            result = tracks.update([hand(at: CGPoint(x: 0.3 + Double(step) * 0.1, y: 0.5))], faces: [], at: Double(step) * 0.2)
        }
        XCTAssertTrue(CameraObservation.frame([], hands: result).seesSomeone(at: 0.4))
        for step in 3..<60 {
            result = tracks.update([hand(at: CGPoint(x: 0.5, y: 0.5))], faces: [], at: Double(step) * 0.2)
        }
        XCTAssertFalse(CameraObservation.frame([], hands: result).seesSomeone(at: 11.8),
                       "Still for more than ten seconds")
    }
}
