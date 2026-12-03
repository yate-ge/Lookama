import XCTest
@testable import WatchU

final class TwoEyesEngineTests: XCTestCase {
    private let D = TwoEyesEngine.baseDiameter

    private func engine(_ expression: EyeExpression = .relaxed, at time: Double = 0, gaze: CGPoint = .zero,
                        spacing: Double? = nil, pupil: Double? = nil, reduceMotion: Bool = false) -> TwoEyesEngine {
        let engine = TwoEyesEngine()
        engine.reduceMotion = reduceMotion
        engine.update(expression: .relaxed, gaze: .zero, eyeSize: 1, spacing: spacing, pupilSize: pupil, atTime: -10)
        engine.update(expression: expression, gaze: gaze, eyeSize: 1, spacing: spacing, pupilSize: pupil, atTime: time)
        return engine
    }

    private func boxes(_ eyes: [NativeBloubEye]) -> [CGRect] { eyes.map(\.path.boundingBoxOfPath) }

    private func quiet(after time: Double, length: Double = 0.1) -> Double {
        var candidate = time
        for start in TwoEyesEngine.blinkTimes {
            if start + 0.25 <= candidate { continue }
            if start >= candidate + length { return candidate }
            candidate = start + 0.25
        }
        return candidate
    }

    private func painted(_ frame: NativeBloubFrame, _ index: Int, _ dx: Double, _ dy: Double,
                         spacing: Double = TwoEyesEngine.defaultSpacing) -> Bool {
        let side = index == 0 ? -1.0 : 1.0
        return frame.eyes[index].path.contains(CGPoint(x: (side * spacing / 2 + dx) * D, y: dy * D))
    }

    private func onEye(_ frame: NativeBloubFrame, _ index: Int, _ dx: Double, _ dy: Double) -> Bool {
        let box = frame.eyes[index].path.boundingBoxOfPath
        return frame.eyes[index].path.contains(CGPoint(x: box.midX + dx * box.width, y: box.midY + dy * box.height))
    }

    func testRestingEyesAreRoundWithAPupilCutOutOfTheMiddle() {
        let frame = engine().frame(atTime: quiet(after: 1))
        XCTAssertTrue(frame.bodyPath.isEmpty)
        XCTAssertEqual(frame.eyes.count, 2)
        for (index, eye) in boxes(frame.eyes).enumerated() {
            XCTAssertEqual(eye.width, D, accuracy: 0.01)
            XCTAssertEqual(eye.height, D, accuracy: 0.01)
            XCTAssertFalse(painted(frame, index, 0, 0))
            XCTAssertFalse(painted(frame, index, 0.19, 0))
            XCTAssertTrue(painted(frame, index, 0.24, 0))
        }
        let centres = boxes(frame.eyes).map(\.midX)
        XCTAssertEqual(centres[1] - centres[0], TwoEyesEngine.defaultSpacing * D, accuracy: 0.01)
    }

    func testThePupilsFollowTheGazeAndTheHeadTurnsALittle() {
        let t = quiet(after: 1)
        let resting = boxes(engine().frame(atTime: t).eyes)
        let looking = engine(gaze: CGPoint(x: 1, y: 0)).frame(atTime: t)
        for index in 0..<2 {
            XCTAssertTrue(onEye(looking, index, 0, 0))
            XCTAssertFalse(onEye(looking, index, TwoEyesEngine.pupilReach.dx, 0))
            XCTAssertTrue(onEye(looking, index, -0.2, 0))
            let shift = (boxes(looking.eyes)[index].midX - resting[index].midX) / D
            XCTAssertEqual(shift, 0.25, accuracy: 0.02)
            XCTAssertEqual(boxes(looking.eyes)[index].midY, resting[index].midY, accuracy: 0.03 * D)
        }
        let widths = boxes(looking.eyes).map { $0.width / D }
        XCTAssertEqual(widths[0], 1.026, accuracy: 0.005)
        XCTAssertEqual(widths[1], 0.962, accuracy: 0.005)
        let up = boxes(engine(gaze: CGPoint(x: 0, y: -1)).frame(atTime: t).eyes)
        XCTAssertEqual((up[0].midY - resting[0].midY) / D, -0.2, accuracy: 0.02)
        XCTAssertEqual(up[1].midX - up[0].midX, resting[1].midX - resting[0].midX, accuracy: 0.02 * D)
    }

    func testAHeadFacingForwardLeavesTheEyesAsTheyWere() {
        for spacing in [1.1, 1.3, 1.6] {
            let places = TwoEyesEngine.placements(head: .zero, spacing: spacing)
            XCTAssertEqual(places[0].center.x, -spacing / 2, accuracy: 1e-9)
            XCTAssertEqual(places[1].center.x, spacing / 2, accuracy: 1e-9)
            for place in places {
                XCTAssertEqual(place.center.y, 0, accuracy: 1e-9)
                XCTAssertEqual(place.shape.a, 1, accuracy: 1e-9)
                XCTAssertEqual(place.shape.d, 1, accuracy: 1e-9)
                XCTAssertEqual(place.shape.b, 0, accuracy: 1e-9)
                XCTAssertEqual(place.shape.c, 0, accuracy: 1e-9)
            }
        }
    }

    func testTheLargestEyesTurnLessSoTheyStayInTheViewBox() {
        XCTAssertEqual(TwoEyesEngine.headRoom(diameter: D, spacing: TwoEyesEngine.defaultSpacing), 1)
        XCTAssertEqual(TwoEyesEngine.headRoom(diameter: D * 1.5, spacing: TwoEyesEngine.defaultSpacing), 1)
        let tight = TwoEyesEngine.headRoom(diameter: D * 1.6, spacing: 1.6)
        XCTAssertGreaterThan(tight, 0)
        XCTAssertLessThan(tight, 0.5)
    }

    func testTheHeadLandsAfterThePupilsAndFacesForwardAsleep() {
        let t = quiet(after: 2, length: 0.5)
        let e = engine()
        let rest = boxes(e.frame(atTime: t).eyes)[1].midX
        e.update(expression: .relaxed, gaze: CGPoint(x: 1, y: 0), eyeSize: 1, atTime: t)
        func shift(_ time: Double, _ engine: TwoEyesEngine) -> Double { (boxes(engine.frame(atTime: time).eyes)[1].midX - rest) / D }
        XCTAssertLessThan(shift(t + 0.02, e), 0.12)
        XCTAssertLessThan(shift(t + 0.07, e), shift(t + 0.24, e) - 0.005)
        for step in stride(from: t, to: t + 0.4, by: 0.01) { XCTAssertLessThanOrEqual(shift(step, e), shift(t + 0.3, e) + 1e-6) }
        let still = engine(reduceMotion: true)
        still.update(expression: .relaxed, gaze: CGPoint(x: 1, y: 0), eyeSize: 1, atTime: t)
        XCTAssertEqual(shift(t + 0.001, still), shift(t + 0.3, e), accuracy: 0.001)
        let asleep = engine(.sleeping, gaze: CGPoint(x: 1, y: 0)).frame(atTime: 3)
        XCTAssertEqual(asleep.eyes[1].path.boundingBoxOfPath.midX, rest, accuracy: 0.01)
    }

    func testABigMoveIsASaccadeThatOvershootsAndASmallOneGlides() {
        let t = quiet(after: 2, length: 0.4)
        let e = engine()
        e.update(expression: .relaxed, gaze: CGPoint(x: 1, y: 0), eyeSize: 1, atTime: t)
        XCTAssertFalse(onEye(e.frame(atTime: t + 0.07), 1, 0.46, 0))
        XCTAssertTrue(onEye(e.frame(atTime: t + 0.2), 1, 0.46, 0))
        XCTAssertFalse(onEye(e.frame(atTime: t + 0.2), 1, 0.44, 0))

        let small = engine(at: t - 1, gaze: CGPoint(x: 0.9, y: 0))
        small.update(expression: .relaxed, gaze: CGPoint(x: 1, y: 0), eyeSize: 1, atTime: t)
        for step in stride(from: t, to: t + 0.2, by: 0.01) {
            XCTAssertTrue(onEye(small.frame(atTime: step), 1, 0.46, 0), "no overshoot at \(step - t)")
        }
    }

    private func followed(to end: CGPoint, reduceMotion: Bool = false) -> TwoEyesEngine {
        let e = engine(at: -0.6, gaze: CGPoint(x: -0.2, y: 0), reduceMotion: reduceMotion)
        for (time, x) in [(-0.4, -0.12), (-0.2, -0.04), (-0.1, 0.03)] {
            e.update(expression: .relaxed, gaze: CGPoint(x: x, y: 0), eyeSize: 1, atTime: time)
        }
        e.update(expression: .relaxed, gaze: end, eyeSize: 1, atTime: 0)
        return e
    }

    func testOnceThingsGoQuietThePupilsRollRoundTheRimsOnce() {
        let nudge = CGPoint(x: 0.1, y: 0)
        let e = followed(to: nudge)
        let rest = e.frame(atTime: quiet(after: 3))
        XCTAssertFalse(painted(rest, 0, 0.2, 0))
        XCTAssertTrue(painted(rest, 0, -0.2, 0))
        let halfway = stride(from: TwoEyesEngine.rollAfter + 0.4, to: TwoEyesEngine.rollAfter + 0.6, by: 0.02).map(e.frame(atTime:))
        XCTAssertTrue(halfway.contains { !painted($0, 0, -0.2, 0) && painted($0, 0, 0.2, 0) })
        for t in stride(from: TwoEyesEngine.rollAfter + 2, to: TwoEyesEngine.rollAfter + 30, by: 0.1) {
            XCTAssertFalse(painted(e.frame(atTime: quiet(after: t, length: 0.05)), 0, 0.2, 0), "rolled again at \(t)")
        }
        let still = followed(to: nudge, reduceMotion: true)
        XCTAssertFalse(painted(still.frame(atTime: quiet(after: TwoEyesEngine.rollAfter + 0.4)), 0, 0.2, 0))
    }

    func testASingleLookElsewhereDoesNotSetOffARoll() {
        let e = engine(gaze: CGPoint(x: 0.1, y: 0))
        for t in stride(from: TwoEyesEngine.rollAfter, to: TwoEyesEngine.rollAfter + 1.2, by: 0.05) {
            XCTAssertFalse(painted(e.frame(atTime: quiet(after: t, length: 0.05)), 0, 0.2, 0), "rolled at \(t)")
        }
    }

    func testABlinkIsALidThatHidesThePupil() throws {
        let start = try XCTUnwrap(TwoEyesEngine.blinkTimes.first)
        let e = engine()
        let open = boxes(e.frame(atTime: start - 0.01).eyes)[0]
        let closed = e.frame(atTime: start + 0.09)
        let closedBox = boxes(closed.eyes)[0]
        XCTAssertLessThan(closedBox.height, open.height * 0.2)
        XCTAssertEqual(closedBox.maxY, open.maxY, accuracy: 0.5)
        XCTAssertGreaterThan(closedBox.width, open.width * 0.6)
        XCTAssertLessThanOrEqual(closedBox.width, open.width + 0.01, "never widened")
        XCTAssertTrue(closed.eyes[0].path.contains(CGPoint(x: closedBox.midX, y: closedBox.midY)))
        XCTAssertEqual(boxes(e.frame(atTime: start + 0.4).eyes)[0].height, open.height, accuracy: 0.01)
    }

    func testBlinksComeEveryThreeToSixSeconds() {
        let gaps = zip(TwoEyesEngine.blinkTimes.dropFirst(), TwoEyesEngine.blinkTimes).map { $0 - $1 }
        XCTAssertTrue(gaps.allSatisfy { abs($0 - 0.32) < 0.001 || ($0 >= 3 && $0 <= 6) })
        XCTAssertTrue(gaps.contains { abs($0 - 0.32) < 0.001 }, "an occasional double blink")
    }

    func testEachStateHasItsOwnShape() {
        let t = quiet(after: 5)
        func settled(_ expression: EyeExpression) -> NativeBloubFrame { engine(expression, at: t - 3.5).frame(atTime: t) }
        let open = boxes(settled(.relaxed).eyes)[0]

        XCTAssertEqual(boxes(settled(.wide).eyes)[0].width, D * EyeCover.of(.wide).scale, accuracy: 0.01)

        let drowsy = boxes(settled(.drowsy).eyes)[0]
        XCTAssertLessThan(drowsy.height, open.height * 0.6)
        XCTAssertGreaterThan(drowsy.minY, open.minY + 0.4 * D)

        XCTAssertLessThan(boxes(settled(.squint).eyes)[0].maxY, open.midY + 0.2 * D)

        let asleep = settled(.sleeping)
        let cups = asleep.eyes.prefix(2).map(\.path.boundingBoxOfPath)
        XCTAssertTrue(cups.allSatisfy { $0.minY > open.midY - 0.2 * D && $0.height < 0.7 * D })
        XCTAssertFalse(painted(asleep, 0, 0, 0.1))
        XCTAssertTrue(painted(asleep, 0, 0, 0.35))
        XCTAssertEqual(asleep.eyes.count, 2, "no Z's of its own")

        let left = settled(.drowsy).eyes[0].path
        func top(_ dx: Double) -> Double {
            let x = (-TwoEyesEngine.defaultSpacing / 2 + dx) * D
            return stride(from: -0.6 * D, to: 0.6 * D, by: 0.5).first { left.contains(CGPoint(x: x, y: $0)) } ?? .infinity
        }
        XCTAssertGreaterThan(top(-0.3), top(0.3) + 2)

        XCTAssertEqual(TwoEyesEngine.Expression(.bored), .bored)
        XCTAssertEqual(TwoEyesEngine.Expression(.annoyed), .annoyed)
        let bored = boxes(settled(.bored).eyes)[0]
        XCTAssertGreaterThan(bored.minY, open.minY + 0.3 * D)
        let cross = settled(.annoyed).eyes[0].path
        func crossTop(_ dx: Double) -> Double {
            let x = (-TwoEyesEngine.defaultSpacing / 2 + dx) * D
            return stride(from: -0.6 * D, to: 0.6 * D, by: 0.5).first { cross.contains(CGPoint(x: x, y: $0)) } ?? .infinity
        }
        XCTAssertGreaterThan(crossTop(0.3), crossTop(-0.3) + 4)
    }

    private func pupilOffset(_ frame: NativeBloubFrame, _ index: Int) -> CGPoint {
        let box = frame.eyes[index].path.boundingBoxOfPath
        let r = min(box.width, box.height) / 2 * 0.9
        var sum = CGPoint.zero, count = 0.0
        for gx in stride(from: -r, through: r, by: 0.5) {
            for gy in stride(from: -r, through: r, by: 0.5) where gx * gx + gy * gy < r * r {
                if !frame.eyes[index].path.contains(CGPoint(x: box.midX + gx, y: box.midY + gy)) {
                    sum.x += gx; sum.y += gy; count += 1
                }
            }
        }
        guard count > 0 else { return CGPoint(x: Double.nan, y: Double.nan) }
        return CGPoint(x: sum.x / count / box.width, y: sum.y / count / box.width)
    }

    func testDizzyEyesSeeSawAndThePupilsRollDownhill() {
        let t = quiet(after: 3, length: 2)
        let e = engine(.dizzy, at: t)
        let rightDown = e.frame(atTime: t + 0.2)
        let a = boxes(rightDown.eyes)
        XCTAssertGreaterThan(a[1].midY, a[0].midY + 1, "the right eye is low")
        for index in 0..<2 { XCTAssertGreaterThan(pupilOffset(rightDown, index).x, 0.05, "rolled right") }
        let leftDown = e.frame(atTime: t + 0.6)
        let b = boxes(leftDown.eyes)
        XCTAssertGreaterThan(b[0].midY, b[1].midY + 1, "the left eye is low")
        for index in 0..<2 { XCTAssertLessThan(pupilOffset(leftDown, index).x, -0.05, "rolled left") }

        let ended = t + 1
        e.update(expression: .relaxed, gaze: .zero, eyeSize: 1, atTime: ended)
        let shaking = e.frame(atTime: ended + 0.1)
        XCTAssertLessThan(boxes(shaking.eyes)[0].height, a[0].height * 0.5, "shut while it shakes")
        let after = e.frame(atTime: quiet(after: ended + ExpressionMotion.shakeOff + 0.5))
        let level = boxes(after.eyes)
        XCTAssertEqual(level[0].midY, level[1].midY, accuracy: 0.01)
        XCTAssertEqual(pupilOffset(after, 0).x, 0, accuracy: 0.03)
    }

    func testSpacingAndPupilSizeAreConfigurable() {
        let frame = engine(spacing: 1.6, pupil: 0.6).frame(atTime: quiet(after: 1))
        let centres = boxes(frame.eyes).map(\.midX)
        XCTAssertEqual(centres[1] - centres[0], 1.6 * D, accuracy: 0.01)
        XCTAssertFalse(painted(frame, 0, 0.27, 0, spacing: 1.6))
        XCTAssertTrue(painted(engine().frame(atTime: quiet(after: 1)), 0, 0.27, 0))
        let clamped = boxes(engine(spacing: 9).frame(atTime: quiet(after: 1)).eyes).map(\.midX)
        XCTAssertEqual(clamped[1] - clamped[0], TwoEyesEngine.spacingRange.upperBound * D, accuracy: 0.01)
    }

    func testEveryStateKeepsTheEyesRound() {
        let open = boxes(engine().frame(atTime: quiet(after: 3)).eyes)
        for expression in EyeExpression.allCases {
            let e = engine(expression, at: 1)
            let settled = quiet(after: 6)
            let eyes = boxes(e.frame(atTime: settled).eyes)
            let cover = EyeCover.of(expression)
            for (eye, rest) in zip(eyes.prefix(2), open) {
                var round = rest.insetBy(dx: -rest.width * (cover.scale - 1) / 2 - 0.5, dy: -rest.height * (cover.scale - 1) / 2 - 0.5)
                if expression == .dizzy { round = round.offsetBy(dx: eye.midX - round.midX, dy: eye.midY - round.midY) }
                XCTAssertTrue(round.insetBy(dx: -8, dy: -8).contains(eye), "\(expression): \(eye) outside \(round)")
                XCTAssertLessThanOrEqual(eye.height, rest.height * cover.scale + 0.5, "\(expression) is never stretched taller")
            }
        }
    }

    func testABoredFaceAnswersWithASlowBlink() {
        let e = engine(.bored, at: 1)
        let t = quiet(after: 6, length: 1.4)
        e.update(expression: .bored, gaze: .zero, eyeSize: 1, detail: ExpressionDetail(intensity: 0.5), atTime: t - 0.5)
        let before = boxes(e.frame(atTime: t).eyes)[0]
        e.update(expression: .bored, gaze: .zero, eyeSize: 1, detail: ExpressionDetail(intensity: 0.8), atTime: t)
        let shut = boxes(e.frame(atTime: t + 0.5).eyes)[0]
        XCTAssertLessThan(shut.height, before.height * 0.6, "the lid comes down slowly")
        XCTAssertEqual(boxes(e.frame(atTime: t + 1.05).eyes)[0].maxY, before.maxY, accuracy: 0.5)
    }

    func testTiredEyesDrawNoPuffOfTheirOwn() {
        let e = engine(.drowsy, at: 1)
        for t in [2.0, 2.5, 6.0] { XCTAssertEqual(e.frame(atTime: t).eyes.count, 2) }
    }

    func testChangesStartFromWhatIsOnScreen() {
        let e = engine(.wide, at: 1)
        let before = boxes(e.frame(atTime: 1.05).eyes)
        e.update(expression: .squint, gaze: .zero, eyeSize: 1, atTime: 1.05)
        let after = boxes(e.frame(atTime: 1.05).eyes)
        for (a, b) in zip(before, after) {
            XCTAssertEqual(a.width, b.width, accuracy: 0.01)
            XCTAssertEqual(a.height, b.height, accuracy: 0.01)
        }
    }

    func testReducedMotionDropsTheOvershoot() {
        let e = TwoEyesEngine()
        e.reduceMotion = true
        e.update(expression: .relaxed, gaze: .zero, eyeSize: 1, atTime: 0)
        let t = quiet(after: 3, length: 0.4)
        e.update(expression: .wide, gaze: .zero, eyeSize: 1, atTime: t)
        let wide = TwoEyesEngine.baseDiameter * EyeCover.of(.wide).scale
        for step in stride(from: t, to: t + 0.3, by: 0.02) {
            guard let eye = boxes(e.frame(atTime: step).eyes).first else { continue }
            XCTAssertLessThanOrEqual(eye.width, wide + 0.01)
        }
        e.update(expression: .relaxed, gaze: .zero, eyeSize: 1, atTime: quiet(after: 6))
        let s = quiet(after: 8, length: 0.3)
        e.update(expression: .relaxed, gaze: CGPoint(x: 1, y: 0), eyeSize: 1, atTime: s)
        XCTAssertFalse(onEye(e.frame(atTime: s + 0.01), 1, 0.44, 0))
        XCTAssertTrue(onEye(e.frame(atTime: s + 0.07), 1, 0.46, 0))
    }

    func testPupilsAreHardToSeeOnlyWhenEyeAndBackgroundAreClose() {
        var manifest = AvatarManifest.default
        manifest.type = .twoEyes
        manifest.eyeColor = AvatarManifest.twoEyesColor
        XCTAssertFalse(manifest.pupilsHardToSee)
        manifest.backgroundColor = "#3AB0A8"
        XCTAssertTrue(manifest.pupilsHardToSee)
        manifest.type = .sprite
        XCTAssertFalse(manifest.pupilsHardToSee)
    }

    func testManifestRejectsSpacingAndPupilsOutOfRange() throws {
        var manifest = AvatarManifest.default
        manifest.type = .twoEyes
        manifest.eyeSpacing = 1.6
        manifest.pupilSize = 0.3
        XCTAssertNoThrow(try AvatarPackLoader.validate(manifest))
        manifest.eyeSpacing = 2
        XCTAssertThrowsError(try AvatarPackLoader.validate(manifest))
        manifest.eyeSpacing = nil
        manifest.pupilSize = 0.8
        XCTAssertThrowsError(try AvatarPackLoader.validate(manifest))
    }
}
