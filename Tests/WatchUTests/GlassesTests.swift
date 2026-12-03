import CoreGraphics
import XCTest
@testable import WatchU

final class GlassesTests: XCTestCase {
    private func sprite(_ shape: String, _ worn: AvatarAccessory) -> AvatarManifest {
        var manifest = AvatarManifest.default
        manifest.bodyShape = shape
        manifest.accessories = [worn]
        return manifest
    }

    private func palette(body: String, ground: String? = nil) -> NativeAvatarAccessories.Palette {
        .init(body: .avatar(hex: body), eye: .avatar(hex: "#FFFFFF"), ground: ground.map { .avatar(hex: $0) })
    }

    func testSilverAndBlackStayReadableOnTheGroundTheyLieOn() {
        for hex in ["#FFFFFF", "#F1EFE9", "#2FBFA0", "#F0B429", "#7187C9", "#0A0A0C", "#000000"] {
            let tones = palette(body: hex)
            let ground = AvatarTone.luminance(.avatar(hex: hex))
            XCTAssertGreaterThan(abs(AvatarTone.luminance(tones.black) - ground), 0.15, hex)
            if ground > 0.85 { XCTAssertGreaterThan(ground - AvatarTone.luminance(tones.silver), 0.2, hex) }
        }
        XCTAssertEqual(palette(body: "#777777", ground: "#000000").black, palette(body: "#000000").black)
    }

    func testDarkGlassLetsALittleThrough() throws {
        let shade = palette(body: "#2FBFA0").shade
        XCTAssertGreaterThan(shade.alpha, 0.7)
        XCTAssertLessThan(shade.alpha, 0.9)
    }

    func testTheChainHangsStraightDownAtRest() throws {
        for shape in AvatarCatalog.shapeOptions {
            for x in [-1.0, 0, 1] {
                let frame = NativeBloubFrame.atRest(sprite(shape.id, .monocle), gaze: CGPoint(x: x, y: -0.3))
                let top = try XCTUnwrap(frame.chain.first), end = try XCTUnwrap(frame.chain.last)
                XCTAssertEqual(end.x, top.x, accuracy: 0.01, shape.id)
                XCTAssertEqual(end.y - top.y, MonocleChain.length, accuracy: 0.01, shape.id)
                XCTAssertEqual(top, NativeAvatarAccessories.monocleAnchor(try XCTUnwrap(frame.mounts)), shape.id)
            }
        }
    }

    func testOnlyAMonocleHasAChain() {
        for worn in AvatarAccessory.Slot.eyewear.choices where worn != .monocle {
            XCTAssertTrue(NativeBloubFrame.atRest(sprite("cercle", worn)).chain.isEmpty, "\(worn)")
        }
    }

    private func swing(_ manifest: AvatarManifest, reduceMotion: Bool = false) -> (worst: Double, atEnd: Double, longest: Double, wasLively: Bool, isLively: Bool) {
        let engine = NativeBloubEngine()
        engine.reduceMotion = reduceMotion
        var worst = 0.0, lean = 0.0, longest = 0.0, wasLively = false
        engine.update(manifest: manifest, gaze: CGPoint(x: -0.9, y: 0), expression: .relaxed, atTime: 0)
        for tick in 0..<360 {
            let now = Double(tick) / 60
            let gaze = CGPoint(x: tick < 120 ? -0.9 : 0.9, y: 0)
            engine.update(manifest: manifest, gaze: gaze, expression: .relaxed, atTime: now)
            let chain = engine.frame(atTime: now).chain
            guard tick >= 120, let top = chain.first, let end = chain.last else { continue }
            lean = abs(atan2(end.x - top.x, end.y - top.y) * 180 / .pi)
            worst = max(worst, lean)
            let length = zip(chain, chain.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
            longest = max(longest, Double(length))
            if engine.chainFrameRate != nil { wasLively = true }
        }
        return (worst, lean, longest, wasLively, engine.chainFrameRate != nil)
    }

    func testTheChainSwingsWhenTheHeadTurnsAndComesToRest() {
        var manifests = AvatarCatalog.shapeOptions.map { sprite($0.id, .monocle) }
        var eyes = AvatarManifest.starter(.twoEyes); eyes.accessories = [.monocle]
        manifests.append(eyes)
        for figure in BustCharacter.all {
            var bust = AvatarManifest.figureSample(figure); bust.accessories = [.monocle]
            manifests.append(bust)
        }
        for manifest in manifests {
            let result = swing(manifest), name = "\(manifest.avatarType) \(manifest.shownBodyShape)"
            XCTAssertGreaterThan(result.worst, 2, name)
            XCTAssertLessThan(result.worst, 75, name)
            XCTAssertLessThan(result.atEnd, 2, name)
            XCTAssertLessThan(result.longest, MonocleChain.length * 1.12, name)
            XCTAssertTrue(result.wasLively, name)
            XCTAssertFalse(result.isLively, name)
        }
    }

    func testReducedMotionKeepsTheChainStill() {
        let result = swing(sprite("cercle", .monocle), reduceMotion: true)
        XCTAssertLessThan(result.worst, 0.01)
        XCTAssertFalse(result.wasLively)
    }

    func testRoundLensesAreCirclesThatHoldTheEyeAndStayApart() throws {
        var manifests = AvatarCatalog.shapeOptions.map { sprite($0.id, .roundGlasses) }
        manifests += BustCharacter.all.map { var bust = AvatarManifest.figureSample($0); bust.accessories = [.roundGlasses]; return bust }
        for manifest in manifests {
            let frame = NativeBloubFrame.atRest(manifest), name = manifest.shownBodyShape
            let mounts = try XCTUnwrap(frame.mounts)
            let round = NativeAvatarAccessories.roundLens(mounts)
            let plane = mounts.face.plane
            XCTAssertEqual(hypot(plane.a, plane.b) / hypot(plane.c, plane.d), 1, accuracy: 0.04, name)
            let apart = hypot(mounts.lensCentres[1].x - mounts.lensCentres[0].x, mounts.lensCentres[1].y - mounts.lensCentres[0].y)
            XCTAssertGreaterThan(apart + round.spread * 2 - round.size, 0, name)
            for eye in frame.eyes where eye.paint == .eye {
                let box = eye.path.boundingBoxOfPath.applying(eye.transform)
                XCTAssertGreaterThan(round.size, max(box.width, box.height), name)
            }
        }
    }

    func testTheBridgeLeavesNoHoleInTheFrame() throws {
        let side = 900, scale: CGFloat = 3
        for worn in [AvatarAccessory.glasses, .roundGlasses, .goldGlasses, .sunglasses] {
            for x in [-0.4, 0, 0.4] {
                let frame = NativeBloubFrame.atRest(sprite("cercle", worn), gaze: CGPoint(x: x, y: -0.3))
                let centres = try XCTUnwrap(frame.mounts).lensCentres
                let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -(centres[0].x + centres[1].x) / 2, y: -(centres[0].y + centres[1].y) / 2)
                NativeAvatarAccessories.draw([worn], in: context, frame: frame, palette: palette(body: "#F0B429"))
                let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
                var clear = (0..<side * side).map { pixels[$0 * 4 + 3] < 8 }
                XCTAssertTrue(clear.contains(false), "\(worn)")
                var open = [0]
                clear[0] = false
                while let at = open.popLast() {
                    let column = at % side
                    for next in [at - side, at + side, column > 0 ? at - 1 : -1, column < side - 1 ? at + 1 : -1]
                    where next >= 0 && next < side * side && clear[next] {
                        clear[next] = false
                        open.append(next)
                    }
                }
                XCTAssertFalse(clear.contains(true), "\(worn) at \(x)")
            }
        }
    }
}
