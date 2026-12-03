import CoreGraphics
import XCTest
@testable import WatchU

final class ExpressionMotionTests: XCTestCase {
    private static let types: [AvatarType] = [.sprite, .twoEyes, .bust]
    private static let start = 2.8

    private func manifest(_ type: AvatarType) -> AvatarManifest {
        var manifest = AvatarManifest.starter(type)
        manifest.time = nil
        return manifest
    }

    private func engine(_ type: AvatarType, _ expression: EyeExpression, variant: Int = 0, intensity: Double = 1,
                        from start: EyeExpression = .neutral, at: Double = ExpressionMotionTests.start) -> NativeBloubEngine {
        let engine = NativeBloubEngine()
        engine.update(manifest: manifest(type), gaze: .zero, expression: start, atTime: 0)
        engine.update(manifest: manifest(type), gaze: .zero, expression: expression,
                      detail: ExpressionDetail(intensity: intensity, variant: variant), atTime: at)
        return engine
    }

    private func eyeBoxes(_ frame: NativeBloubFrame) -> [CGRect] {
        if let bust = frame.bust { return bust.eyes.prefix(2).map(\.boundingBoxOfPath) }
        return frame.eyes.filter { $0.paint == .eye }.prefix(2).map { $0.path.boundingBoxOfPath.applying($0.transform) }
    }

    private func middleY(_ frame: NativeBloubFrame) -> Double {
        let boxes = eyeBoxes(frame)
        return boxes.map(\.midY).reduce(0, +) / Double(boxes.count)
    }

    func testSurpriseBouncesStaresOrTiltsByVariant() {
        for type in Self.types {
            let bounce = engine(type, .wide, variant: 0), stare = engine(type, .wide, variant: 1), tilt = engine(type, .wide, variant: 2)
            let at = Self.start + 0.15
            XCTAssertGreaterThan(abs(middleY(bounce.frame(atTime: at)) - middleY(stare.frame(atTime: at))), 1, "\(type) bounce")
            XCTAssertEqual(middleY(stare.frame(atTime: at)), middleY(stare.frame(atTime: Self.start + 0.6)), accuracy: 2, "\(type) stare")
            XCTAssertGreaterThan(abs(middleY(bounce.frame(atTime: at)) - middleY(stare.frame(atTime: at))), 2.5, "\(type) bounce")
            let tilted = eyeBoxes(tilt.frame(atTime: Self.start + 0.3)), level = eyeBoxes(stare.frame(atTime: Self.start + 0.3))
            XCTAssertGreaterThan(abs(tilted[0].midY - tilted[1].midY), abs(level[0].midY - level[1].midY) + 1, "\(type) tilt")
            let back = eyeBoxes(tilt.frame(atTime: Self.start + 1.2))
            XCTAssertEqual(back[0].midY, back[1].midY, accuracy: 1, "\(type) tilt comes back")
        }
    }

    func testHappyHopsRocksOrFlashesWideFirst() {
        for type in Self.types {
            let calm = eyeBoxes(engine(type, .neutral).frame(atTime: Self.start + 0.05))
            let flash = engine(type, .squint, variant: 2)
            let first = eyeBoxes(flash.frame(atTime: Self.start + 0.1))
            XCTAssertGreaterThan(first[0].width, calm[0].width + 1, "\(type) flashes wide")
            let then = eyeBoxes(flash.frame(atTime: Self.start + 0.8))
            XCTAssertLessThan(then[0].height, calm[0].height - 1, "\(type) then squints")
            let rock = eyeBoxes(engine(type, .squint, variant: 1).frame(atTime: Self.start + 0.15))
            let hop = eyeBoxes(engine(type, .squint, variant: 0).frame(atTime: Self.start + 0.15))
            XCTAssertGreaterThan(abs(rock[0].midY - rock[1].midY), abs(hop[0].midY - hop[1].midY) + 0.5, "\(type) rocks")
        }
    }

    func testADazedWakingBlinksTwice() {
        for type in Self.types {
            let e = engine(type, .relaxed, variant: 2, from: .wide)
            let open = eyeBoxes(engine(type, .relaxed, variant: 0, from: .wide).frame(atTime: Self.start + 0.45))[0].height
            for shut in [Self.start + 0.21, Self.start + 0.61] {
                XCTAssertLessThan(eyeBoxes(e.frame(atTime: shut)).first?.height ?? 0, open * 0.4, "\(type) blinks at \(shut)")
            }
            XCTAssertEqual(eyeBoxes(e.frame(atTime: Self.start + 0.45))[0].height, open, accuracy: open * 0.15, "\(type) opens between")
        }
    }

    func testWakingFromDeepSleepOpensSlowly() {
        for type in Self.types {
            let slow = engine(type, .drowsy, variant: 1, from: .sleeping)
            let quick = engine(type, .drowsy, variant: 0, from: .sleeping)
            let held = eyeBoxes(quick.frame(atTime: Self.start + 2))[0].height
            XCTAssertLessThan(eyeBoxes(slow.frame(atTime: Self.start + 0.5)).first?.height ?? 0, held * 0.8, "\(type) still opening")
            XCTAssertEqual(eyeBoxes(slow.frame(atTime: Self.start + 2))[0].height, held, accuracy: max(1, held * 0.1), "\(type) open")
        }
    }

    func testMotionsAreQuietWithReduceMotionOff() {
        XCTAssertEqual(ExpressionMotion.entering(.wide, variant: 0, intensity: 1, since: 5), .still)
        XCTAssertEqual(ExpressionMotion.entering(.squint, variant: 2, intensity: 1, since: -1), .still)
        XCTAssertEqual(ExpressionMotion.lidsClosed(.relaxed, variant: 2, since: 2), 0)
        XCTAssertNil(ExpressionMotion.shakingOff(since: ExpressionMotion.shakeOff + 0.01))
        XCTAssertTrue(ExpressionMotion.flashesWide(.squint, variant: 2, since: 0.05))
        XCTAssertFalse(ExpressionMotion.flashesWide(.squint, variant: 0, since: 0.05))
    }

    func testBrowsRiseFallAndKnit() {
        let eye = CGRect(x: 10, y: 100, width: 40, height: 40)
        func brow(_ expression: EyeExpression, side: Double = -1) -> CGPath {
            EyeMarks.brow(.thick, eye: eye, side: side, unit: 40, pose: ExpressionMotion.brow(expression, intensity: 1, side: side))
        }
        let calm = brow(.neutral).boundingBoxOfPath
        XCTAssertLessThan(brow(.wide).boundingBoxOfPath.midY, calm.midY - 3, "surprised lifts")
        XCTAssertGreaterThan(brow(.sleeping).boundingBoxOfPath.midY, calm.midY + 2, "asleep droops")
        let knit = brow(.annoyed)
        func y(atX x: Double) -> Double {
            stride(from: eye.minY - 40, to: eye.minY, by: 0.25).first { knit.contains(CGPoint(x: x, y: $0)) } ?? .nan
        }
        let box = knit.boundingBoxOfPath
        XCTAssertGreaterThan(y(atX: box.maxX - 3), y(atX: box.minX + 3) + 3)
    }

    func testTheLinkedLineBendsWithTheState() {
        let a = CGPoint(x: 0, y: 0), b = CGPoint(x: 100, y: 0)
        func line(_ expression: EyeExpression) -> CGRect {
            EyeShape.link(from: a, to: b, unit: 40, bend: ExpressionMotion.link(expression, intensity: 1)).boundingBoxOfPath
        }
        let calm = line(.neutral)
        XCTAssertLessThan(line(.wide).height, calm.height - 2, "surprised pulls it straight")
        XCTAssertLessThan(line(.wide).midY, calm.midY - 2, "and lifts it")
        XCTAssertGreaterThan(line(.squint).maxY, calm.maxY + 3, "happy curves into a smile")
        let boredBend = ExpressionMotion.link(.bored, intensity: 1)
        let flatter = EyeShape.link(from: a, to: b, unit: 40, bend: ExpressionMotion.Link(sag: boredBend.sag)).boundingBoxOfPath
        XCTAssertLessThan(flatter.height, calm.height, "bored pulls it flatter")
        let tipped = EyeShape.link(from: a, to: b, unit: 40, bend: boredBend)
        func top(_ path: CGPath, atX x: Double) -> Double {
            stride(from: -20.0, to: 40, by: 0.25).first { path.contains(CGPoint(x: x, y: $0)) } ?? .nan
        }
        XCTAssertGreaterThan(abs(top(tipped, atX: 4) - top(tipped, atX: 96)), 1.5, "and tips it")
        let vee = EyeShape.link(from: a, to: b, unit: 40, bend: ExpressionMotion.link(.annoyed, intensity: 1))
        let curve = EyeShape.link(from: a, to: b, unit: 40, bend: ExpressionMotion.Link(sag: ExpressionMotion.link(.annoyed, intensity: 1).sag))
        func depth(_ path: CGPath, atX x: Double) -> Double {
            stride(from: 40.0, to: -10, by: -0.25).first { path.contains(CGPoint(x: x, y: $0)) } ?? .nan
        }
        XCTAssertEqual(depth(vee, atX: 50), depth(curve, atX: 50), accuracy: 1)
        XCTAssertLessThan(depth(vee, atX: 25), depth(curve, atX: 25) - 0.5, "a V's sides are straight, so higher at a quarter")
    }

    func testTheFiguresMouthFollowsTheState() {
        func mouth(_ expression: EyeExpression) -> CGRect {
            engine(.bust, expression).frame(atTime: 8).bust!.mouth.boundingBoxOfPath
        }
        let calm = mouth(.neutral)
        let round = mouth(.wide)
        XCTAssertGreaterThan(round.height, round.width * 0.6, "surprised: a round mouth")
        XCTAssertGreaterThan(mouth(.squint).height, calm.height + 2, "happy: a deeper, fuller smile")
        XCTAssertLessThan(mouth(.bored).width, calm.width, "bored: a short line")
        XCTAssertFalse(mouth(.dizzy).isEmpty)
        XCTAssertEqual(BustEngine.MouthPose.of(.squint, intensity: 1), BustEngine.MouthPose.of(.squint, intensity: 7), "clamped")
    }
}

final class ExpressionPreviewTests: XCTestCase {
    func testTheFaceComesFirstThenTheSymbolThenCalm() {
        let preview = ExpressionPreview(expression: .wide, startedAt: 10, scheme: "a")
        XCTAssertEqual(preview.pose(at: 10.05)?.expression, .wide)
        XCTAssertNil(preview.pose(at: 10.05)?.detail.symbol, "the face first")
        XCTAssertEqual(preview.pose(at: 10.15)?.detail.symbol, .exclamation, "surprised always shows its symbol")
        XCTAssertEqual(ExpressionPreview(expression: .squint, startedAt: 0, scheme: "a").pose(at: 0.2)?.detail.symbol, .heart)
        XCTAssertEqual(preview.pose(at: 10 + preview.holds + 0.1)?.expression, .relaxed, "then back to calm")
        XCTAssertNil(preview.pose(at: 10 + preview.length), "and over")
        XCTAssertNil(preview.pose(at: 9.9))
    }

    func testALastingStateHoldsThreeSeconds() {
        for expression in [EyeExpression.drowsy, .sleeping, .bored, .annoyed] {
            let preview = ExpressionPreview(expression: expression, startedAt: 0, scheme: "a")
            XCTAssertEqual(preview.pose(at: 2.9)?.expression, expression)
            XCTAssertNotNil(preview.pose(at: 2.9)?.detail.symbol, "\(expression) brings its symbol")
            XCTAssertEqual(preview.pose(at: 3.1)?.expression, .relaxed)
        }
    }
}
