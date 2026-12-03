import XCTest
import CoreGraphics
@testable import WatchU

final class NativeBloubEngineTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private func coordinates(_ path: CGPath) -> [Double] {
        var result: [Double]=[]
        path.applyWithBlock { pointer in
            let element=pointer.pointee
            let count: Int
            switch element.type {
            case .moveToPoint,.addLineToPoint: count=1
            case .addQuadCurveToPoint: count=2
            case .addCurveToPoint: count=3
            case .closeSubpath: count=0
            @unknown default: count=0
            }
            for i in 0..<count { result += [element.points[i].x,element.points[i].y] }
        }
        return result
    }

    func testWideEyesOnlyGrowAndStayOnTheGaze() {
        for shape in AvatarCatalog.shapeOptions.map(\.id) {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape
            func eyes(_ expression: EyeExpression) -> [CGRect] {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                engine.update(manifest: manifest, gaze: .zero, expression: expression, atTime: 1)
                let frame = engine.frame(atTime: 2.5)
                return frame.eyes.map { $0.path.boundingBoxOfPath.applying($0.transform) }
            }
            let calm = eyes(.relaxed), wide = eyes(.wide)
            XCTAssertEqual(wide.count, 2, shape)
            let grew = wide[0].width / calm[0].width
            XCTAssertEqual(wide[0].height / calm[0].height, grew, accuracy: 0.03, shape)
            XCTAssertLessThanOrEqual(grew, EyeCover.of(.wide).scale + 0.01, shape)
            XCTAssertGreaterThanOrEqual(grew, 0.99, shape)
            if shape == "cercle" { XCTAssertEqual(grew, EyeCover.of(.wide).scale, accuracy: 0.03) }
            XCTAssertEqual((wide[0].midX + wide[1].midX) / 2, (calm[0].midX + calm[1].midX) / 2, accuracy: 6, shape)
            XCTAssertEqual(wide[0].midY, wide[1].midY, accuracy: 1, shape)
            XCTAssertEqual((wide[0].midY + wide[1].midY) / 2, (calm[0].midY + calm[1].midY) / 2, accuracy: 2, shape)
        }
    }

    func testSleepingEyesStayClosedAndOpenOnWake() {
        let engine = NativeBloubEngine()
        func eyeHeights(at time: TimeInterval) -> [CGFloat] {
            engine.frame(atTime: time).eyes.map { $0.path.boundingBoxOfPath.applying($0.transform).height }
        }

        engine.update(manifest: .default, gaze: .zero, expression: .relaxed, atTime: 0)
        let open = eyeHeights(at: 0.5)
        engine.update(manifest: .default, gaze: .zero, expression: .drowsy, atTime: 0.5)
        let drowsy = eyeHeights(at: 1.3)
        XCTAssertEqual(drowsy.count, 2)
        XCTAssertTrue(drowsy.allSatisfy { $0 > 12 })
        engine.update(manifest: .default, gaze: .zero, expression: .sleeping, atTime: 2)
        for time: TimeInterval in [3, 5.3, 15] {
            let closed = eyeHeights(at: time)
            XCTAssertEqual(closed.count, 2)
            XCTAssertTrue(zip(closed, open).allSatisfy { $0 < $1 * 0.65 && $0 > 2 }, "\(closed)")
        }
        engine.update(manifest: .default, gaze: .zero, expression: .relaxed, atTime: 16)
        XCTAssertTrue(eyeHeights(at: 16.6).allSatisfy { $0 > 30 })
    }

    func testTwoEyesCloseDuringInteractionSleepAndReopenOnWake() {
        let engine = NativeBloubEngine()
        var manifest = AvatarManifest.default
        manifest.type = .twoEyes
        engine.update(manifest: manifest, gaze: .zero, expression: .sleeping, atTime: 0)
        let asleep = engine.frame(atTime: 1.4)
        engine.update(manifest: manifest, gaze: .zero, expression: .wide, atTime: 2)
        let awake = engine.frame(atTime: 2.6)

        XCTAssertEqual(asleep.avatarType, .twoEyes)
        XCTAssertEqual(awake.eyes.count, 2)
        for (closed, open) in zip(asleep.eyes.prefix(2), awake.eyes) {
            let closedHeight = closed.path.boundingBoxOfPath.applying(closed.transform).height
            let openHeight = open.path.boundingBoxOfPath.applying(open.transform).height
            XCTAssertGreaterThan(openHeight, closedHeight * 1.5)
        }
    }

    func testLiveRestingExpressionUsesSameEyesForDifferentSavedPresets() {
        let engine = NativeBloubEngine()
        var manifest = AvatarManifest.default
        manifest.restExpression = "colere"
        engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 1)
        let first = engine.frame(atTime: 2).eyes
        manifest.restExpression = "surpris"
        engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 2)
        let second = engine.frame(atTime: 2).eyes
        XCTAssertEqual(first.map(\.transform), second.map(\.transform))
        XCTAssertEqual(first.map { $0.path.boundingBoxOfPath }, second.map { $0.path.boundingBoxOfPath })
    }

    func testRepeatedInputsDoNotRestartGazeInterpolation() {
        let engine=NativeBloubEngine()
        let reference=NativeBloubEngine()
        let manifest=AvatarManifest.default
        let gaze=CGPoint(x:0.8,y:-0.5)
        engine.update(manifest:manifest,gaze:gaze,expression:.neutral,atTime:0)
        reference.update(manifest:manifest,gaze:gaze,expression:.neutral,atTime:0)
        for frame in 1...20 {
            engine.update(manifest:manifest,gaze:gaze,expression:.neutral,atTime:Double(frame)/120)
        }
        let actual=engine.frame(atTime:0.3).eyes
        let expected=reference.frame(atTime:0.3).eyes
        XCTAssertEqual(actual.map(\.transform),expected.map(\.transform))
    }

    func testDefaultEyesAreUprightAtLaunchAndAfterTrackingBackToCenter() throws {
        let engine = NativeBloubEngine()
        let manifest = AvatarManifest.default
        let initial = engine.frame(atTime: 0).eyes.map(\.transform)
        engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0)
        let centered = engine.frame(atTime: 0.6).eyes.map(\.transform)

        engine.update(manifest: manifest, gaze: CGPoint(x: 0.8, y: -0.5), expression: .neutral, atTime: 1)
        let lookingAside = engine.frame(atTime: 1.3).eyes.map(\.transform)
        XCTAssertGreaterThan(try XCTUnwrap(lookingAside.first).tx, try XCTUnwrap(centered.first).tx)

        engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 2)
        let recentered = engine.frame(atTime: 2.3).eyes.map(\.transform)
        for eyes in [initial, centered, recentered] {
            XCTAssertEqual(eyes.count, 2)
            let left = try XCTUnwrap(eyes.first)
            let right = try XCTUnwrap(eyes.last)
            XCTAssertLessThan(left.tx, 0)
            XCTAssertGreaterThan(right.tx, 0)
            XCTAssertEqual(left.ty, right.ty)
            XCTAssertEqual(left.c, 0)
            XCTAssertEqual(right.c, 0)
        }
    }

    func testNonCircularContoursTurnWithTheirEyesAndCircleKeepsItsOutline() {
        for shape in AvatarCatalog.shapeOptions {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape.id
            func frame(lookingAt gaze: CGPoint) -> NativeBloubFrame {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
                return engine.frame(atTime: 1.3)
            }

            let centered = frame(lookingAt: .zero)
            let left = frame(lookingAt: CGPoint(x: -1, y: 0))
            let right = frame(lookingAt: CGPoint(x: 1, y: 0))
            let up = frame(lookingAt: CGPoint(x: 0, y: -1))
            if shape.id == "cercle" {
                for turned in [left, right, up] {
                    XCTAssertEqual(turned.bodyPath.boundingBoxOfPath.width, centered.bodyPath.boundingBoxOfPath.width, accuracy: 0.5)
                    XCTAssertEqual(turned.bodyPath.boundingBoxOfPath.height, centered.bodyPath.boundingBoxOfPath.height, accuracy: 0.5)
                }
                XCTAssertLessThan(left.bodyPath.boundingBoxOfPath.midX, centered.bodyPath.boundingBoxOfPath.midX)
                XCTAssertGreaterThan(right.bodyPath.boundingBoxOfPath.midX, centered.bodyPath.boundingBoxOfPath.midX)
            } else if shape.id == "robot" {
                func tip(_ frame: NativeBloubFrame) -> Double {
                    let points = coordinates(frame.bodyPath)
                    let ys = stride(from: 1, to: points.count, by: 2).map { points[$0] }
                    return points[(ys.indices.min { ys[$0] < ys[$1] } ?? 0) * 2]
                }
                XCTAssertLessThan(tip(left), tip(centered) - 1, shape.id)
                XCTAssertGreaterThan(tip(right), tip(centered) + 1, shape.id)
                XCTAssertLessThan(up.bodyPath.boundingBoxOfPath.height,
                                  centered.bodyPath.boundingBoxOfPath.height, shape.id)
            } else {
                let centerY = coordinates(centered.bodyPath)[1]
                XCTAssertLessThan(coordinates(left.bodyPath)[1], centerY - 1, shape.id)
                XCTAssertGreaterThan(coordinates(right.bodyPath)[1], centerY + 1, shape.id)
                XCTAssertLessThan(up.bodyPath.boundingBoxOfPath.height,
                                  centered.bodyPath.boundingBoxOfPath.height, shape.id)
            }
            for frame in [left, centered, right, up] {
                XCTAssertEqual(frame.eyes.count, 2, shape.id)
                for eye in frame.eyes {
                    let center = CGPoint.zero.applying(eye.transform)
                    XCTAssertTrue(frame.bodyPath.contains(center), "\(shape.id) eye at \(center)")
                    if shape.id != "cercle" {
                        let eyeBounds = eye.path.boundingBoxOfPath
                        for point in [CGPoint(x: 0, y: eyeBounds.minY), CGPoint(x: 0, y: eyeBounds.maxY),
                                      CGPoint(x: eyeBounds.minX, y: 0), CGPoint(x: eyeBounds.maxX, y: 0)] {
                            XCTAssertTrue(frame.bodyPath.contains(point.applying(eye.transform)), shape.id)
                        }
                    }
                }
            }
        }
    }

    func testAttentiveHexagonReturnsToAnUprightRestingPose() throws {
        var manifest = AvatarManifest.default
        manifest.bodyShape = "hexagone"
        manifest.restExpression = "attentif"
        let centered = NativeBloubEngine()
        centered.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0)
        let expected = centered.frame(atTime: 1.3).eyes.map(\.transform)
        XCTAssertEqual(expected.count, 2)
        let left = try XCTUnwrap(expected.first)
        let right = try XCTUnwrap(expected.last)
        XCTAssertEqual(left.c, 0)
        XCTAssertEqual(right.c, 0)
        XCTAssertEqual(left.ty, right.ty)

        let tracked = NativeBloubEngine()
        tracked.update(manifest: manifest, gaze: CGPoint(x: 0.8, y: 0), expression: .neutral, atTime: 0)
        XCTAssertNotEqual(tracked.frame(atTime: 0.5).eyes.map(\.transform), expected)
        tracked.update(manifest: manifest, gaze: CGPoint(x: 0.0008, y: 0), expression: .neutral, atTime: 0.7)
        tracked.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0.95)
        XCTAssertEqual(tracked.frame(atTime: 1.3).eyes.map(\.transform), expected)
    }

    func testAccessoryMountsTurnWithTheHeadAndStayOnEveryContour() throws {
        for shape in AvatarCatalog.shapeOptions {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape.id
            func frame(lookingAt gaze: CGPoint) throws -> (NativeBloubFrame, NativeBloubMounts) {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
                let frame = engine.frame(atTime: 1.3)
                return (frame, try XCTUnwrap(frame.mounts))
            }
            let centered = try frame(lookingAt: .zero).1
            XCTAssertLessThan(centered.crown.plane.ty, centered.face.plane.ty, shape.id)
            XCTAssertGreaterThan(centered.collar.plane.ty, centered.face.plane.ty, shape.id)

            for gaze in [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1), .zero] {
                let (frame, mounts) = try frame(lookingAt: gaze)
                let eyes = frame.eyes.map { CGPoint.zero.applying($0.transform) }
                XCTAssertEqual(mounts.face.plane.tx, (eyes[0].x + eyes[1].x) / 2, accuracy: 0.02, shape.id)
                XCTAssertEqual(mounts.face.plane.ty, (eyes[0].y + eyes[1].y) / 2, accuracy: 0.02, shape.id)
                for mount in [mounts.crown, mounts.collar] {
                    let foot = CGPoint(x: mount.plane.tx * 0.97, y: mount.plane.ty * 0.97)
                    XCTAssertTrue(frame.bodyPath.contains(foot), "\(shape.id) mount at \(foot)")
                }
            }

            let right = try frame(lookingAt: CGPoint(x: 1, y: 0)).1
            if shape.id == "cercle" {
                XCTAssertGreaterThan(right.crown.plane.tx, centered.crown.plane.tx + 5)
                XCTAssertGreaterThan(right.collar.plane.tx, centered.collar.plane.tx + 20)
            }
            XCTAssertLessThan(right.face.plane.a, centered.face.plane.a - 0.1, shape.id)
            XCTAssertGreaterThan(right.crown.normal.dx, centered.crown.normal.dx + 0.05, shape.id)
            XCTAssertLessThan(try frame(lookingAt: CGPoint(x: 0, y: -1)).1.crown.depth, 0.25, shape.id)
            XCTAssertGreaterThan(try frame(lookingAt: CGPoint(x: 0, y: 1)).1.crown.depth, 0.2, shape.id)
        }
    }

    func testStillLooksUpAndInTowardsTheMiddle() {
        XCTAssertGreaterThan(NativeBloubFrame.restGaze(at: .center).x, 0)
        XCTAssertGreaterThan(NativeBloubFrame.restGaze(at: AvatarPosition(x: -0.6, y: 0)).x, 0)
        XCTAssertLessThan(NativeBloubFrame.restGaze(at: AvatarPosition(x: 0.6, y: 0.4)).x, 0)
        for position in [AvatarPosition.center, AvatarPosition(x: 0.6, y: -0.4)] {
            XCTAssertLessThan(NativeBloubFrame.restGaze(at: position).y, 0, "looks up")
        }
    }

    func testStillGazeMovesTheEyesOfBothTypes() {
        func eyeBox(_ frame: NativeBloubFrame) -> CGRect {
            frame.eyes.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath.applying($1.transform)) }
        }
        let right = NativeBloubFrame.restGaze(at: .center)
        let left = NativeBloubFrame.restGaze(at: AvatarPosition(x: 0.6, y: 0))
        let forward = eyeBox(NativeBloubFrame.atRest(.default))
        let upRight = eyeBox(NativeBloubFrame.atRest(.default, gaze: right))
        let upLeft = eyeBox(NativeBloubFrame.atRest(.default, gaze: left))
        XCTAssertGreaterThan(upRight.midX, forward.midX + 1)
        XCTAssertLessThan(upLeft.midX, forward.midX - 1)
        XCTAssertLessThan(upRight.midY, forward.midY - 1, "y points down, so up is smaller")

        var twoEyes = AvatarManifest.default
        twoEyes.type = .twoEyes
        let still = NativeBloubFrame.atRest(twoEyes, gaze: right)
        let ahead = NativeBloubFrame.atRest(twoEyes)
        XCTAssertEqual(still.eyes.count, ahead.eyes.count)
        XCTAssertTrue(zip(still.eyes, ahead.eyes).contains { coordinates($0.path) != coordinates($1.path) },
                      "the pupils turn")
    }

    func testOlderRestingExpressionsRestWithTheDefaultEyes() {
        let plain = NativeBloubFrame.atRest(.default, gaze: NativeBloubFrame.restGaze(at: .center))
        for rest in AvatarCatalog.legacyRestExpressions.sorted() {
            var manifest = AvatarManifest.default
            manifest.restExpression = rest
            let frame = NativeBloubFrame.atRest(manifest, gaze: NativeBloubFrame.restGaze(at: .center))
            XCTAssertEqual(frame.eyes.map(\.transform), plain.eyes.map(\.transform), rest)
            XCTAssertEqual(frame.eyes.map { coordinates($0.path) }, plain.eyes.map { coordinates($0.path) }, rest)
        }
    }
}
