import CoreGraphics
import XCTest
@testable import WatchU

final class EyeRoomTests: XCTestCase {
    private static let settled = 5.0
    private static let gazes: [CGPoint] = [.zero, CGPoint(x: 0.9, y: 0), CGPoint(x: -0.9, y: 0),
                                           CGPoint(x: 0, y: 0.8), CGPoint(x: 0, y: -0.8), CGPoint(x: 0.7, y: 0.6)]

    private func manifest(_ type: AvatarType, _ shape: EyeShape, _ change: (inout AvatarManifest) -> Void = { _ in }) -> AvatarManifest {
        var manifest = AvatarManifest.starter(type)
        manifest.time = nil
        manifest.accessories = nil
        manifest.eyes = AvatarEyes(shape: shape, pupils: manifest.eyes?.pupils)
        change(&manifest)
        return manifest
    }

    private func cases() -> [(String, AvatarManifest)] {
        var result: [(String, AvatarManifest)] = []
        for outline in AvatarCatalog.offeredShapeOptions.map(\.id) {
            for shape in EyeShape.offered(for: .sprite) {
                result.append(("sprite/\(outline)/\(shape.rawValue)", manifest(.sprite, shape) { $0.bodyShape = outline }))
            }
        }
        let size = AvatarManifest.eyeSizeRange, spacing = TwoEyesEngine.spacingRange
        for shape in EyeShape.offered(for: .twoEyes) {
            for eyeSize in [size.lowerBound, 1, size.upperBound] {
                for eyeSpacing in [spacing.lowerBound, TwoEyesEngine.defaultSpacing, spacing.upperBound] {
                    result.append(("eyes/\(shape.rawValue)/size \(eyeSize)/spacing \(eyeSpacing)", manifest(.twoEyes, shape) {
                        $0.eyeSize = eyeSize
                        $0.eyeSpacing = eyeSpacing
                    }))
                }
            }
        }
        for character in BustCharacter.all {
            for facing in BustCharacter.facings {
                for shape in EyeShape.offered(for: .bust) {
                    result.append(("figure/\(character.id)/\(facing)/\(shape.rawValue)", manifest(.bust, shape) {
                        $0.character = character.id
                        $0.facing = facing
                    }))
                }
            }
        }
        return result
    }

    private func eyes(_ frame: NativeBloubFrame, shape: EyeShape, count: Int) -> (eyes: [CGPath], outline: CGPath?) {
        if let bust = frame.bust {
            let whole = zip(bust.eyeCentres, bust.eyeRadii).map { centre, radii in
                shape.path(in: CGRect(x: centre.x - radii.width, y: centre.y - radii.height, width: radii.width * 2, height: radii.height * 2))
            }
            return (whole, bust.body)
        }
        let drawn = frame.eyes.filter { $0.paint == .eye }.prefix(count).map { eye -> CGPath in
            var t = eye.transform
            return eye.path.copy(using: &t) ?? eye.path
        }
        return (Array(drawn), frame.avatarType == .twoEyes ? nil : frame.bodyPath)
    }

    private func frame(_ manifest: AvatarManifest, gaze: CGPoint, _ expression: EyeExpression) -> NativeBloubFrame {
        let engine = NativeBloubEngine()
        engine.update(manifest: manifest, gaze: gaze, expression: .relaxed, atTime: 0)
        engine.update(manifest: manifest, gaze: gaze, expression: expression, detail: ExpressionDetail(intensity: 1), atTime: 1)
        return engine.frame(atTime: Self.settled)
    }

    private func apart(_ a: CGPath, _ b: CGPath) -> Bool {
        !a.copy(strokingWithWidth: 2, lineCap: .round, lineJoin: .round, miterLimit: 1).union(a).intersects(b)
    }

    private func inside(_ eye: CGPath, _ outline: CGPath) -> Bool {
        let out = eye.subtracting(outline).boundingBoxOfPath
        return out.isNull || out.width * out.height < 1
    }

    func testWideEyesGrowALittleAndKeepClear() {
        var checked = 0, crowdedAtRest = 0, heldBack = 0
        for (name, manifest) in cases() {
            let shape = manifest.eyeShape
            let count = shape.isSingle ? 1 : 2
            for gaze in Self.gazes {
                let label = "\(name) gaze \(gaze)"
                let rest = eyes(frame(manifest, gaze: gaze, .relaxed), shape: shape, count: count)
                let wide = eyes(frame(manifest, gaze: gaze, .wide), shape: shape, count: count)
                XCTAssertEqual(rest.eyes.count, wide.eyes.count, label)
                guard rest.eyes.count == wide.eyes.count, !rest.eyes.isEmpty else { continue }
                checked += 1
                for (was, now) in zip(rest.eyes, wide.eyes) {
                    let grew = now.boundingBoxOfPath.width / was.boundingBoxOfPath.width
                    XCTAssertLessThanOrEqual(grew, EyeRoom.ceiling + 0.01, "\(label) wider than the ceiling")
                    XCTAssertGreaterThanOrEqual(grew, 0.99, "\(label) shrank")
                    if grew < EyeCover.of(.wide, intensity: 1).scale - 0.01 { heldBack += 1 }
                }
                var clearAtRest = true
                if rest.eyes.count == 2 {
                    if apart(rest.eyes[0], rest.eyes[1]) {
                        XCTAssertTrue(apart(wide.eyes[0], wide.eyes[1]), "\(label): the wide eyes touch")
                    } else { clearAtRest = false }
                }
                if let outline = rest.outline, let grown = wide.outline {
                    for (was, now) in zip(rest.eyes, wide.eyes) {
                        if inside(was, outline) {
                            XCTAssertTrue(inside(now, grown), "\(label): a wide eye leaves the outline")
                        } else { clearAtRest = false }
                    }
                }
                if !clearAtRest {
                    crowdedAtRest += 1
                    for (was, now) in zip(rest.eyes, wide.eyes) {
                        XCTAssertLessThanOrEqual(now.boundingBoxOfPath.width / was.boundingBoxOfPath.width, 1.01, "\(label) grew with no room")
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 500)
        print("EyeRoom: \(checked) checked, \(crowdedAtRest) already crowded at rest, \(heldBack) eyes held back")
    }

    func testTheRoomItself() {
        let box = CGRect(x: -10, y: -10, width: 20, height: 20)
        let left = EyeRoom.eye(.round, in: box.offsetBy(dx: -12, dy: 0)), right = EyeRoom.eye(.round, in: box.offsetBy(dx: 12, dy: 0))
        XCTAssertEqual(EyeRoom.scale(wanted: 1.1, eyes: [left], outline: nil), 1.1, accuracy: 0.001)
        XCTAssertEqual(EyeRoom.scale(wanted: 1.5, eyes: [left], outline: nil), EyeRoom.ceiling, accuracy: 0.001)
        let pair = EyeRoom.scale(wanted: 1.12, eyes: [left, right], outline: nil)
        XCTAssertLessThan(pair, 1.12)
        XCTAssertGreaterThan(pair, 1.0)
        XCTAssertEqual(24 - 20 * pair, EyeRoom.gap * 20, accuracy: 0.3)
        let close = EyeRoom.eye(.round, in: box.offsetBy(dx: 10.5, dy: 0))
        XCTAssertEqual(EyeRoom.scale(wanted: 1.12, eyes: [EyeRoom.eye(.round, in: box.offsetBy(dx: -10.5, dy: 0)), close], outline: nil), 1)
        let ring = CGPath(ellipseIn: CGRect(x: -10.8, y: -10.8, width: 21.6, height: 21.6), transform: nil)
        XCTAssertEqual(EyeRoom.scale(wanted: 1.12, eyes: [EyeRoom.eye(.round, in: box)], outline: ring), 1)
        XCTAssertEqual(EyeRoom.scale(wanted: 0.9, eyes: [left, close], outline: ring), 0.9)
        XCTAssertLessThanOrEqual(EyeCover.of(.wide, intensity: 1).scale, EyeRoom.ceiling)
        XCTAssertLessThan(EyeCover.of(.wide, intensity: 0.5).scale, EyeCover.of(.wide, intensity: 1).scale)
    }
}
