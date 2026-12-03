import CoreGraphics
import XCTest
@testable import WatchU

final class HalfMoonTests: XCTestCase {
    private static let states: [EyeExpression] = [.relaxed, .wide, .squint, .drowsy, .sleeping, .bored, .annoyed, .dizzy]
    private let box = CGRect(x: 0, y: 0, width: 100, height: 100)

    private func pixels(_ paths: [CGPath], holes: [CGPath] = [], in area: CGRect, side: Int = 160) throws -> [Bool] {
        let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        let k = Double(side) / max(area.width, area.height)
        context.scaleBy(x: k, y: k)
        context.translateBy(x: -area.minX, y: -area.minY)
        context.setFillColor(gray: 1, alpha: 1)
        for path in paths { context.addPath(path); context.fillPath() }
        context.setFillColor(gray: 0, alpha: 1)
        for path in holes { context.addPath(path); context.fillPath() }
        let bytes = try XCTUnwrap(context.data).bindMemory(to: UInt8.self, capacity: side * side)
        return (0..<(side * side)).map { bytes[$0] > 127 }
    }

    private func differing(_ a: [Bool], _ b: [Bool]) -> Int { zip(a, b).filter { $0 != $1 }.count }

    private func cut(_ cover: EyeCover, side: Double = 1) throws -> CGPath {
        let shape = EyeShape.halfMoon
        return try XCTUnwrap(cover.cut(shape.path(in: box, raise: cover.raise), extent: shape.extent(in: box, raise: cover.raise), side: side))
    }

    func testAHalfMoonOnlyLiftsItsLidAndTurns() throws {
        let rest = try cut(.open).boundingBoxOfPath
        for state in Self.states {
            for intensity in [0.0, 0.5, 1.0] {
                var cover = EyeCover.of(state, intensity: intensity, shape: .halfMoon)
                let name = "\(state) \(intensity)"
                XCTAssertEqual(cover.scale, 1, name)
                cover.tilt = 0; cover.spin = 0
                let kept = try cut(cover).boundingBoxOfPath
                XCTAssertTrue(box.insetBy(dx: -0.5, dy: -0.5).contains(kept), "\(name) leaves its circle")
                XCTAssertLessThanOrEqual(kept.width, rest.width + 0.5, "\(name) wider")
                if state != .wide { XCTAssertLessThanOrEqual(kept.height, rest.height + 0.5, "\(name) taller") }
            }
        }
        XCTAssertGreaterThan(try cut(EyeCover.of(.wide, shape: .halfMoon)).boundingBoxOfPath.height, rest.height + 10, "surprise opens it")
    }

    func testHappyIsTheHalfMoonTurnedRound() throws {
        let extent = EyeShape.halfMoon.extent(in: box)
        var turn = CGAffineTransform(translationX: -extent.midX, y: -extent.midY)
            .concatenating(CGAffineTransform(rotationAngle: .pi))
            .concatenating(CGAffineTransform(translationX: extent.midX, y: extent.midY))
        let rest = try cut(.open)
        let turned = try XCTUnwrap(rest.copy(using: &turn))
        let area = box.insetBy(dx: -10, dy: -10)
        let expected = try pixels([turned], in: area), whole = expected.filter { $0 }.count
        for intensity in [0.0, 0.5, 1.0] {
            let happy = try pixels([try cut(EyeCover.of(.squint, intensity: intensity, shape: .halfMoon))], in: area)
            XCTAssertLessThan(Double(differing(happy, expected)), Double(whole) * 0.01, "happy at \(intensity)")
        }
        XCTAssertGreaterThan(Double(differing(try pixels([rest], in: area), expected)), Double(whole) * 0.2, "the measure tells the two apart")
    }

    private func manifest(_ type: AvatarType, pupils: Bool) -> AvatarManifest {
        var manifest = AvatarManifest.starter(type)
        if type == .bust { manifest.facing = 0 }
        manifest.time = nil
        var eyes = manifest.eyes ?? AvatarEyes()
        eyes.shape = .halfMoon
        eyes.pupils = pupils
        manifest.eyes = eyes
        return manifest
    }

    private func eyes(_ frame: NativeBloubFrame) -> (eyes: [CGPath], pupils: [CGPath]) {
        if let bust = frame.bust { return (bust.eyes, bust.pupils) }
        func drawn(_ paint: NativeBloubEye.Paint) -> [CGPath] {
            frame.eyes.filter { $0.paint == paint }.compactMap { eye in
                var transform = eye.transform
                return eye.path.copy(using: &transform)
            }
        }
        return (drawn(.eye), drawn(.background))
    }

    func testTheEightStatesAllLookDifferent() throws {
        for type in [AvatarType.sprite, .twoEyes, .bust] {
            for pupils in [true, false] {
                let manifest = manifest(type, pupils: pupils)
                let at = 4.8
                var drawn: [(EyeExpression, (eyes: [CGPath], pupils: [CGPath]))] = []
                for state in Self.states {
                    let engine = NativeBloubEngine()
                    engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                    engine.update(manifest: manifest, gaze: .zero, expression: state, detail: ExpressionDetail(intensity: 1), atTime: 1)
                    drawn.append((state, eyes(engine.frame(atTime: at))))
                }
                let area = drawn.flatMap(\.1.eyes).reduce(CGRect.null) { $0.union($1.boundingBoxOfPath) }.insetBy(dx: -4, dy: -4)
                let images = try drawn.map { try pixels($0.1.eyes, holes: $0.1.pupils, in: area) }
                let rest = images[0].filter { $0 }.count
                for i in images.indices {
                    for j in images.indices where j > i {
                        XCTAssertGreaterThan(Double(differing(images[i], images[j])), Double(rest) * 0.04,
                                             "\(type.rawValue) pupils \(pupils): \(drawn[i].0) and \(drawn[j].0) look alike")
                    }
                }
            }
        }
    }

    func testTheFlipNeverStandsAnEyeOnItsSide() throws {
        guard EyeCover.flip == .blink else { throw XCTSkip("the flip turns the eye straight round") }
        for t in stride(from: 0.0, through: 1.0, by: 0.01) {
            let mix = EyeCover.open.mixed(with: EyeCover.of(.squint, shape: .halfMoon), t)
            XCTAssertTrue(mix.spin == 0 || mix.spin == 180, "turned \(mix.spin) at \(t)")
        }
        for type in [AvatarType.sprite, .twoEyes, .bust] {
            for pupils in [true, false] {
                let manifest = manifest(type, pupils: pupils)
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                engine.update(manifest: manifest, gaze: .zero, expression: .squint, detail: ExpressionDetail(intensity: 1), atTime: 1)
                engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 3)
                for window in [1.0...1.6, 3.0...3.6] {
                    var t = window.lowerBound
                    while t < window.upperBound {
                        for eye in eyes(engine.frame(atTime: t)).eyes where !eye.isEmpty {
                            let bounds = eye.boundingBoxOfPath
                            XCTAssertLessThan(bounds.height, bounds.width * 0.75,
                                              "\(type.rawValue) pupils \(pupils): an eye on its side at \(t)")
                        }
                        t += 1.0 / 240
                    }
                }
            }
        }
    }
}
