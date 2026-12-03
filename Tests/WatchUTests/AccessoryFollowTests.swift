import CoreGraphics
import XCTest
@testable import WatchU

final class AccessoryFollowTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    static let gazes: [CGPoint] = stride(from: 0.0, to: 360, by: 30).map { CGPoint(x: cos($0 * .pi / 180) * 0.9, y: sin($0 * .pi / 180) * 0.9) } + [.zero]

    static func covered(_ shape: String, _ accessory: AvatarAccessory, gaze: CGPoint) -> Double {
        var manifest = AvatarManifest.default
        manifest.glow = nil
        manifest.bodyShape = shape
        manifest.mouth = .smile
        manifest.wear(accessory, in: accessory.slot)
        let frame = NativeBloubFrame.atRest(manifest, gaze: gaze)
        let features = frame.eyes.filter { $0.paint == .eye || $0.paint == .mouth }.map { eye -> CGPath in
            var transform = eye.transform
            return eye.path.copy(using: &transform) ?? eye.path
        }
        let cover = NativeAvatarAccessories.headwearSilhouette(manifest.accessories ?? [], frame: frame)
            .reduce(CGMutablePath() as CGPath) { $0.union($1) }
        let whole = features.reduce(0) { $0 + HeadRig.area($1) }
        guard whole > 0 else { return 0 }
        return features.reduce(0) { $0 + HeadRig.area(cover.intersection($1)) } / whole
    }

    func testHeadWearTurnsWithTheFaceAsOneSolid() throws {
        func mounts(_ shape: String, _ gaze: CGPoint) throws -> NativeBloubMounts {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape
            return try XCTUnwrap(NativeBloubFrame.atRest(manifest, gaze: gaze).mounts)
        }
        for shape in AvatarCatalog.shapeOptions.map(\.id) {
            let rest = try mounts(shape, .zero)
            for x in [-0.9, -0.45, 0.45, 0.9] {
                let turned = try mounts(shape, CGPoint(x: x, y: 0))
                let face = turned.face.plane.tx - rest.face.plane.tx
                XCTAssertGreaterThan(face * x, 0, "\(shape): the face goes where it looks")
                for (name, mount, before) in [("crown", turned.crown, rest.crown), ("peak", turned.peak!, rest.peak!), ("brim", turned.brim!, rest.brim!)] {
                    let moved = mount.plane.tx - before.plane.tx
                    XCTAssertGreaterThan(moved / face, 0.1, "\(shape) \(name) looking \(x): face \(face), head wear \(moved)")
                    XCTAssertLessThan(moved / face, 1, "\(shape) \(name) looking \(x): face \(face), head wear \(moved)")
                    XCTAssertGreaterThan(mount.normal.dx * face, 0, "\(shape) \(name) looking \(x)")
                }
            }
        }
    }

    func testTheBustWearsThingsOnTheHeadItTurns() throws {
        for facing in BustCharacter.facings {
            for x in [-1.0, 0, 1] {
                let bust = BustEngine.atRest(facing: facing, gaze: CGPoint(x: x, y: 0))
                let mounts = try XCTUnwrap(NativeBloubEngine.frame(of: bust).mounts)
                let label = "facing \(facing) looking \(x)"
                if abs(bust.headYaw) > 5 {
                    XCTAssertGreaterThan(mounts.crown.normal.dx * bust.headYaw, 0, label)
                    XCTAssertLessThan(mounts.collar.plane.a, 0.999, label)
                }
                XCTAssertEqual(mounts.collar.plane.a, cos(bust.headYaw * .pi / 180), accuracy: 0.001, label)
                let brow = zip(bust.eyeCentres, bust.eyeRadii).map { $0.y - $1.height }.min() ?? 0
                let cuff = bust.crown.y + 20 + mounts.capDepth * mounts.crown.scale
                XCTAssertLessThan(cuff, brow, label)
            }
        }
    }

    func testTwoEyesFaceAndGlassesTurnWithTheEyes() throws {
        var manifest = AvatarManifest.starter(.twoEyes)
        manifest.nose = .dot
        manifest.mouth = .smile
        func frame(_ gaze: CGPoint) -> NativeBloubFrame {
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
            return engine.frame(atTime: 1.5)
        }
        let rest = frame(.zero), aside = frame(CGPoint(x: 1, y: 0))
        for paint in [NativeBloubEye.Paint.nose, .mouth] {
            let before = try XCTUnwrap(rest.eyes.first { $0.paint == paint }).transform
            let after = try XCTUnwrap(aside.eyes.first { $0.paint == paint }).transform
            XCTAssertEqual(before.b, 0, accuracy: 1e-9)
            XCTAssertGreaterThan(after.tx, before.tx)
            XCTAssertNotEqual(after.b, 0)
        }
        XCTAssertNotEqual(try XCTUnwrap(aside.mounts).face.plane.b, 0)
        XCTAssertEqual(try XCTUnwrap(rest.mounts).face.plane.b, 0, accuracy: 1e-9)
    }

    func testHeadWearNeverLiesOverTheFace() throws {
        var failures: [String] = []
        for shape in AvatarCatalog.shapeOptions.map(\.id) where shape != "robot" {
            for accessory in AvatarAccessory.Slot.head.choices {
                let worst = Self.gazes.map { ($0, Self.covered(shape, accessory, gaze: $0)) }.filter { $0.1 > 0.02 }
                if !worst.isEmpty {
                    failures.append("\(shape) \(accessory.rawValue): \(worst.count) of \(Self.gazes.count) ways of looking, worst \(Int((worst.map(\.1).max() ?? 0) * 100))%")
                }
            }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.count) contour and head wear pairs cover the face:\n" + failures.joined(separator: "\n"))
    }
}
