import CoreGraphics
import XCTest
@testable import WatchU

final class GazeOnScreenTests: XCTestCase {
    private func lookX(_ frame: NativeBloubFrame) -> CGFloat {
        if let bust = frame.bust {
            let eyes = bust.eyes.prefix(2).map(\.boundingBoxOfPath.midX).reduce(0, +) / 2
            let pupils = bust.pupils.map(\.boundingBoxOfPath.midX)
            return pupils.isEmpty ? eyes - bust.body.boundingBoxOfPath.midX : pupils.reduce(0, +) / CGFloat(pupils.count) - eyes
        }
        func box(_ eye: NativeBloubEye) -> CGRect { eye.path.boundingBoxOfPath.applying(eye.transform) }
        let eyes = frame.eyes.filter { $0.paint == .eye }.prefix(2).map { box($0).midX }.reduce(0, +) / 2
        let pupils = frame.eyes.filter { $0.paint == .background }.map { box($0).midX }
        if frame.avatarType == .twoEyes {
            return pupils.isEmpty ? eyes : pupils.reduce(0, +) / CGFloat(pupils.count) - eyes
        }
        return eyes - frame.bodyPath.boundingBoxOfPath.midX
    }

    func testEveryTypeLooksAtAHand() {
        for type in AvatarType.allCases {
            var manifest = AvatarManifest.starter(type)
            manifest.time = nil
            var looks: [CGFloat] = []
            for side in [-1.0, 1.0] {
                var control = GazeController(followsDirectly: true)
                control.relativeScale = GazeAmplitude.scale(for: type)
                let gaze = control.step(InteractionPose(gaze: .hand(CGPoint(x: 0.7 * side, y: 0))), why: .hand, seesFace: false,
                                        at: 1, elapsed: 0.016) { _ in .zero }
                XCTAssertEqual(gaze.x, 0.7 * side * GazeController.handReach, accuracy: 0.001, "\(type): a hand is not scaled")
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: gaze, expression: .relaxed, atTime: 0)
                looks.append(lookX(engine.frame(atTime: 3)))
            }
            XCTAssertGreaterThan(looks[1] - looks[0], 2, "\(type): the eyes turn towards the hand")
        }
    }

    func testTheEyesScaleStaysWithinReach() {
        var control = GazeController(followsDirectly: true)
        control.relativeScale = GazeAmplitude.eyesScale
        let wide = control.step(InteractionPose(gaze: .relative(CGPoint(x: LookingAbout.reach.upperBound, y: 0))),
                                why: .lookingAbout, seesFace: false, at: 1, elapsed: 0.016) { _ in .zero }
        XCTAssertLessThanOrEqual(wide.x, 0.85)
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_GAZE_SHEET"] else {
            throw XCTSkip("Set WATCHU_GAZE_SHEET to a file path to draw the sheet.")
        }
        let gazes: [CGPoint] = [CGPoint(x: 0.28, y: -0.14), CGPoint(x: -0.28, y: 0.10), CGPoint(x: 0.48, y: -0.04),
                                CGPoint(x: 0.48, y: 0.12), CGPoint(x: 0.45, y: 0), CGPoint(x: 0, y: 0.2)]
        var cells: [StageSheet.Cell] = []
        for (type, scale) in [(AvatarType.sprite, 1.0), (.twoEyes, Double(GazeAmplitude.eyesScale)), (.twoEyes, 2.1), (.bust, 1.0)] {
            var manifest = AvatarManifest.starter(type)
            manifest.time = nil
            for gaze in gazes {
                let scaled = CGPoint(x: max(-1, min(1, gaze.x * scale)), y: max(-1, min(1, gaze.y * scale)))
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: scaled, expression: .relaxed, atTime: 0)
                cells.append(.init(manifest: manifest, size: CGSize(width: 240, height: 160), frame: engine.frame(atTime: 1.3)))
            }
        }
        try StageSheet.draw(cells, columns: gazes.count, to: output)
    }
}
