import CoreGraphics
import XCTest
@testable import WatchU

final class DrowseTests: XCTestCase {
    private func manifests() -> [AvatarManifest] {
        var marshmallow = AvatarManifest.starter(.bust)
        marshmallow.character = BustCharacter.marshmallow.id
        return (AvatarType.allCases.map { AvatarManifest.starter($0) } + [marshmallow]).map {
            var manifest = $0
            manifest.time = nil
            if manifest.avatarType == .twoEyes { manifest.eyes = AvatarEyes(shape: .round, pupils: false) }
            return manifest
        }
    }

    private func shown(_ frame: NativeBloubFrame) -> CGFloat {
        let paths: [CGPath] = frame.bust?.eyes.prefix(2).map { $0 }
            ?? frame.eyes.filter { $0.paint == .eye }.prefix(2).map { eye in
                var t = eye.transform
                return eye.path.copy(using: &t)!
            }
        return paths.map { path -> CGFloat in
            let box = path.boundingBoxOfPath
            guard !path.isEmpty, box.width > 0, box.height > 0 else { return 0 }
            let n = 60
            var inside = 0
            for i in 0..<n { for j in 0..<n {
                let point = CGPoint(x: box.minX + (CGFloat(i) + 0.5) / CGFloat(n) * box.width,
                                    y: box.minY + (CGFloat(j) + 0.5) / CGFloat(n) * box.height)
                if path.contains(point) { inside += 1 }
            } }
            return CGFloat(inside) / CGFloat(n * n) * box.width * box.height
        }.reduce(0, +)
    }

    private let quiet: Double = {
        let starts = NativeBloubEngine.blinkTimes + TwoEyesEngine.blinkTimes
        var t = 20.0
        while starts.contains(where: { $0 > t - 1.2 && $0 < t + 2 }) { t += 0.05 }
        return t
    }()

    private func engine(_ manifest: AvatarManifest, _ steps: [(EyeExpression, Double, Double, Double)]) -> NativeBloubEngine {
        let engine = NativeBloubEngine()
        for (expression, intensity, drowsiness, at) in steps {
            engine.update(manifest: manifest, gaze: .zero, expression: expression,
                          detail: ExpressionDetail(intensity: intensity, drowsiness: drowsiness), atTime: at)
        }
        return engine
    }

    func testTheCalmFaceMeetsTheDrowsyOneWhereTheRulesSwitch() {
        let t = quiet
        for manifest in manifests() {
            let name = manifest.avatarType.rawValue + " " + (manifest.character ?? "")
            let awake = shown(engine(manifest, [(.relaxed, 1, 0, 0)]).frame(atTime: t))
            let settling = shown(engine(manifest, [(.relaxed, 1, 0.15, 0)]).frame(atTime: t))
            let calm = shown(engine(manifest, [(.relaxed, 1, 0.2499, 0)]).frame(atTime: t))
            let drowsy = shown(engine(manifest, [(.drowsy, 0.25, 0.25, 0)]).frame(atTime: t))
            XCTAssertLessThan(settling, awake * 0.97, "\(name): the lids grow heavy while it settles")
            XCTAssertLessThan(calm, settling, "\(name)")
            XCTAssertEqual(calm, drowsy, accuracy: drowsy * 0.03, "\(name): no jump where drowsy takes over")
        }
    }

    func testANodDroopsShutAndSpringsOpen() {
        let t = quiet
        for manifest in manifests() {
            let name = manifest.avatarType.rawValue + " " + (manifest.character ?? "")
            let open = shown(engine(manifest, [(.drowsy, 0.6, 0.6, 0)]).frame(atTime: t + 0.6))
            let shut = shown(engine(manifest, [(.sleeping, 1, 0.6, 0)]).frame(atTime: t + 0.6))
            let nod = engine(manifest, [(.drowsy, 0.6, 0.6, 0), (.sleeping, 1, 0.6, t)])
            let early = shown(nod.frame(atTime: t + 0.1)), half = shown(nod.frame(atTime: t + 0.25))
            XCTAssertGreaterThan(early, half, "\(name): still on its way down")
            XCTAssertGreaterThan(half, shut * 1.1, "\(name): not shut in a quarter of a second")
            XCTAssertEqual(shown(nod.frame(atTime: t + 0.55)), shut, accuracy: shut * 0.05, "\(name): shut by half a second")
            nod.update(manifest: manifest, gaze: .zero, expression: .drowsy,
                       detail: ExpressionDetail(intensity: 0.6, drowsiness: 0.6), atTime: t + 0.6)
            XCTAssertGreaterThan(shown(nod.frame(atTime: t + 0.66)), (open + shut) / 2, "\(name): it springs open")
            XCTAssertEqual(shown(nod.frame(atTime: t + 0.8)), open, accuracy: open * 0.05, "\(name): open again in a fifth of a second")
        }
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_DROWSE_SHEET"] else {
            throw XCTSkip("Set WATCHU_DROWSE_SHEET to a file path to draw the sheet.")
        }
        let t = quiet
        var cells: [StageSheet.Cell] = []
        for var manifest in manifests() {
            if manifest.avatarType == .twoEyes { manifest.eyes = AvatarEyes() }
            let still: [(EyeExpression, Double, Double)] = [(.relaxed, 1, 0), (.relaxed, 1, 0.12), (.relaxed, 1, 0.2499),
                                                             (.drowsy, 0.25, 0.25), (.drowsy, 0.6, 0.6)]
            for (expression, intensity, drowsiness) in still {
                cells.append(.init(manifest: manifest, size: CGSize(width: 200, height: 150),
                                   frame: engine(manifest, [(expression, intensity, drowsiness, 0)]).frame(atTime: t)))
            }
            let nod = engine(manifest, [(.drowsy, 0.6, 0.6, 0), (.sleeping, 1, 0.6, t)])
            for at in [0.1, 0.25, 0.5] { cells.append(.init(manifest: manifest, size: CGSize(width: 200, height: 150), frame: nod.frame(atTime: t + at))) }
            nod.update(manifest: manifest, gaze: .zero, expression: .drowsy, detail: ExpressionDetail(intensity: 0.6, drowsiness: 0.6), atTime: t + 0.6)
            for at in [0.66, 0.8] { cells.append(.init(manifest: manifest, size: CGSize(width: 200, height: 150), frame: nod.frame(atTime: t + at))) }
        }
        try StageSheet.draw(cells, columns: 10, to: output)
    }

    func testTheBreathSlowsWithoutAJump() {
        var breath = BreathCount()
        XCTAssertEqual(breath.breaths(at: 6.8), 2, accuracy: 1e-9, "awake, one breath in 3.4 s")
        let before = breath.wave(at: 10)
        breath.note(drowsiness: 1, at: 10)
        XCTAssertEqual(breath.wave(at: 10), before, accuracy: 1e-9)
        XCTAssertEqual(breath.breaths(at: 15.4) - breath.breaths(at: 10), 1, accuracy: 1e-9, "5.4 s a breath")
        XCTAssertGreaterThan(breath.depth, 2)
    }

    func testBlinksSlowAsItGetsSleepier() {
        XCTAssertEqual(Drowse.blinkStretch(drowsiness: 0, drowsyFace: false), 1)
        XCTAssertGreaterThan(Drowse.blinkStretch(drowsiness: 0.6, drowsyFace: true), Drowse.blinkStretch(drowsiness: 0.2, drowsyFace: false))
        let start = NativeBloubEngine.blinkTimes[3]
        let awake = NativeBloubEngine.liveliness(atTime: start + 0.3)
        let sleepy = NativeBloubEngine.liveliness(atTime: start + 0.3, blinkStretch: Drowse.blinkStretch(drowsiness: 0.8, drowsyFace: true))
        XCTAssertEqual(awake.lid, 1)
        XCTAssertLessThan(sleepy.lid, 0.9)
    }
}
