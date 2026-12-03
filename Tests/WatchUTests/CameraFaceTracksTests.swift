import XCTest
@testable import WatchU

final class CameraFaceTracksTests: XCTestCase {
    func testRequiresStableDetectionAndRetainsAnOccludedFaceUntilGraceExpires() throws {
        var tracks = CameraFaceTracks()
        let face = bounds(x: 0.35, width: 0.2)
        XCTAssertEqual(tracks.update([face], at: 0), [])
        XCTAssertEqual(tracks.update([], at: 0.125), [])
        XCTAssertEqual(tracks.update([face], at: 0.25), [])
        let initial = try XCTUnwrap(tracks.update([face], at: 0.5).first)
        let hidden = try XCTUnwrap(tracks.update([], at: 1).first)
        XCTAssertEqual(hidden.id, initial.id)
        XCTAssertFalse(hidden.isVisible)
        let returned = try XCTUnwrap(tracks.update([face], at: 1.5).first)
        XCTAssertEqual(returned, initial)
        XCTAssertEqual(tracks.update([], at: 2.7), [])
        XCTAssertEqual(tracks.update([face], at: 3), [])
        let reentered = try XCTUnwrap(tracks.update([face], at: 3.5).first)
        XCTAssertNotEqual(reentered.id, initial.id)
    }

    func testPositionAssociationIgnoresAreaRankingAndDetectionOrder() {
        var tracks = CameraFaceTracks()
        let left = bounds(x: 0.2, width: 0.15)
        let right = bounds(x: 0.8, width: 0.25)
        _ = tracks.update([right, left], at: 0)
        let first = tracks.update([left, right], at: 0.25)
        XCTAssertEqual(first.map(\.point), [left, right].map(CameraGazeMapping.normalizedPoint(in:)))
        let largerLeft = bounds(x: 0.22, width: 0.28)
        let smallerRight = bounds(x: 0.78, width: 0.14)
        let next = tracks.update([smallerRight, largerLeft], at: 0.5)
        XCTAssertEqual(next.map(\.id), first.map(\.id))
        XCTAssertEqual(next.map(\.point), [largerLeft, smallerRight].map(CameraGazeMapping.normalizedPoint(in:)))
    }

    func testVelocityMaintainsTracksAsTwoPeopleCross() {
        var tracks = CameraFaceTracks()
        func pair(_ x1: CGFloat, _ x2: CGFloat) -> [CGRect] {
            [bounds(x: x1, width: 0.18), bounds(x: x2, width: 0.18)]
        }
        _ = tracks.update(pair(0.3, 0.7), at: 0)
        _ = tracks.update(pair(0.37, 0.63), at: 0.125)
        let confirmed = tracks.update(pair(0.46, 0.54), at: 0.25)
        let crossed = tracks.update(pair(0.54, 0.46).reversed(), at: 0.375)
        XCTAssertEqual(crossed.map(\.id), confirmed.map(\.id))
        XCTAssertEqual(crossed.map(\.point), pair(0.54, 0.46).map(CameraGazeMapping.normalizedPoint(in:)))
    }

    func testMotionFiltersJitterAndDetectsDisplacementAndLeaning() throws {
        var tracks = CameraFaceTracks()
        _ = tracks.update([bounds(x: 0.35, width: 0.2)], at: 0)
        let jitter = try XCTUnwrap(tracks.update([bounds(x: 0.36, width: 0.21)], at: 0.25).first)
        XCTAssertNil(jitter.lastMotion)
        let moved = try XCTUnwrap(tracks.update([bounds(x: 0.44, width: 0.2)], at: 0.5).first)
        XCTAssertEqual(moved.id, jitter.id)
        XCTAssertEqual(moved.lastMotion, 0.5)
        let leaned = try XCTUnwrap(tracks.update([bounds(x: 0.44, width: 0.26)], at: 0.75).first)
        XCTAssertEqual(leaned.id, moved.id)
        XCTAssertEqual(leaned.lastMotion, 0.75)
    }

    private func bounds(x: CGFloat, width: CGFloat) -> CGRect {
        CGRect(x: x - width / 2, y: 0.5 - width / 2, width: width, height: width)
    }
}
