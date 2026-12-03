import XCTest
@testable import WatchU

final class AvatarRoomTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private static let gazes = [-1.0, -0.5, 0, 0.5, 1].flatMap { x in [-1.0, -0.5, 0, 0.5, 1].map { CGPoint(x: x, y: $0) } }

    private func ink(_ manifest: AvatarManifest) throws -> CGRect {
        let side = 400
        let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let layout = NativeAvatarLayout(bodyTransform: CGAffineTransform(translationX: 200, y: 200),
                                        eyeTransform: CGAffineTransform(translationX: 200, y: 200),
                                        safeEyeBounds: CGRect(x: 0, y: 0, width: side, height: side), center: CGPoint(x: 200, y: 200))
        for gaze in Self.gazes {
            NativeBloubFrame.atRest(manifest, gaze: gaze)
                .draw(in: context, layout: layout, bodyColor: CGColor(gray: 1, alpha: 1), eyeColor: CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1),
                      accessories: manifest.accessories ?? [], glow: AvatarGlow(isEnabled: false), backgroundColor: CGColor(gray: 0.5, alpha: 0))
        }
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        var box = CGRect.null
        for row in 0..<side {
            for column in 0..<side where data[(row * side + column) * 4 + 3] > 24 {
                box = box.union(CGRect(x: column - 200, y: side - row - 1 - 200, width: 1, height: 1))
            }
        }
        return box
    }

    private func manifests() -> [(String, AvatarManifest)] {
        var all: [(String, AvatarManifest)] = []
        for shape in AvatarCatalog.shapeOptions.map(\.id) {
            for worn in [nil] + AvatarAccessory.allCases.map(Optional.some) {
                var manifest = AvatarManifest.starter(.sprite)
                manifest.bodyShape = shape
                manifest.accessories = worn.map { [$0] }
                all.append(("\(shape) \(worn?.rawValue ?? "-")", manifest))
            }
        }
        for shape in EyeShape.allCases {
            for pupils in [true, false] {
                for brow in [nil] + EyeBrows.allCases.map(Optional.some) {
                    var manifest = AvatarManifest.starter(.twoEyes)
                    manifest.eyes = AvatarEyes(shape: shape, pupils: pupils)
                    manifest.eyes?.brows = brow
                    all.append(("eyes \(shape) \(pupils) \(brow?.rawValue ?? "-")", manifest))
                }
            }
        }
        return all
    }

    func testTheRoomHoldsTheCharacterLookingAroundAndLittleMore() throws {
        for (name, manifest) in manifests() {
            let room = AvatarComposition.footprint(of: manifest).room, ink = try ink(manifest)
            XCTAssertTrue(room.insetBy(dx: -2, dy: -2).contains(ink) || manifest.worn(.head) == .beanie && room.insetBy(dx: -4, dy: -4).contains(ink),
                          "\(name): drawn in \(ink), room is \(room)")
            let slack: CGFloat = manifest.worn(.head) == nil ? 5 : 8
            XCTAssertTrue(ink.insetBy(dx: -slack, dy: -slack).contains(room), "\(name): drawn in \(ink), room is \(room)")
        }
    }

    func testTheRoomIsSmallerThanTheWholeReach() {
        for type in [AvatarType.sprite, .twoEyes] {
            let footprint = AvatarComposition.footprint(of: .starter(type))
            XCTAssertLessThan(footprint.room.height, footprint.safe(symbolOnLeft: false).height, "\(type)")
        }
    }
}
