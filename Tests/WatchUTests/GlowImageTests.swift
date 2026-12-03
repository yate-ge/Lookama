import XCTest
import CoreGraphics
@testable import WatchU

final class GlowImageTests: XCTestCase {
    private func render(side: Int, _ body: (CGContext) -> Void) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                    bytesPerRow: side * 4, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.interpolationQuality = .medium
            body(context)
        }
        return pixels
    }

    func testStretchedBitmapMatchesDrawnGradient() throws {
        let colors = [CGColor(srgbRed: 0.40, green: 0.45, blue: 0.60, alpha: 1),
                      CGColor(srgbRed: 0.95, green: 0.95, blue: 0.95, alpha: 1),
                      CGColor(srgbRed: 1, green: 0.2, blue: 0.1, alpha: 1)]
        let side = 900
        let radius: CGFloat = 440
        let center = CGPoint(x: 450, y: 450)
        for color in colors {
            for strength in [0.05, 0.35, 1.0] as [CGFloat] {
                let gradient = try XCTUnwrap(NativeBloubFrame.glowGradient(color: color, strength: strength))
                let image = try XCTUnwrap(NativeBloubFrame.glowImage(color: color, strength: strength))
                let drawn = render(side: side) {
                    $0.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                          endRadius: radius, options: [])
                }
                let stretched = render(side: side) {
                    $0.draw(image, in: CGRect(x: center.x - radius, y: center.y - radius,
                                              width: radius * 2, height: radius * 2))
                }
                var largest = 0
                var total = 0
                for index in drawn.indices {
                    let difference = abs(Int(drawn[index]) - Int(stretched[index]))
                    largest = max(largest, difference)
                    total += difference
                }
                XCTAssertLessThanOrEqual(largest, 3, "strength \(strength)")
                XCTAssertLessThan(Double(total) / Double(drawn.count), 0.5, "strength \(strength)")
            }
        }
    }

    func testBustGlowFollowsTheWholeOutline() throws {
        for character in BustCharacter.all {
            for facing in BustCharacter.facings {
                let outline = BustGlowOutline(character: character.id, facing: facing,
                                              reach: character.headWidth * BustGlowOutline.reachPerSize * 1.3)
                let color = CGColor(srgbRed: 1, green: 0.8, blue: 0.2, alpha: 1)
                let image = try XCTUnwrap(NativeBloubFrame.outlineGlowImage(outline, color: color, strength: 1))
                let box = outline.box
                let pixels = CGFloat(image.width) / box.width
                let data = try XCTUnwrap(image.dataProvider?.data as Data?)
                func alpha(at point: CGPoint) -> CGFloat {
                    let x = min(image.width - 1, max(0, Int((point.x - box.minX) * pixels)))
                    let y = min(image.height - 1, max(0, Int((point.y - box.minY) * pixels)))
                    return CGFloat(data[y * image.bytesPerRow + x * 4 + 3]) / 255
                }
                let shape = outline.shape
                let bounds = shape.boundingBoxOfPath
                let low = CGFloat(character.artBottom) - 30
                let xs = stride(from: bounds.minX, through: bounds.maxX, by: 1).filter { shape.contains(CGPoint(x: $0, y: low)) }
                let right = try XCTUnwrap(xs.max()), left = try XCTUnwrap(xs.min())
                let step = outline.reach * 0.2
                let label = "\(character.id) facing \(facing)"
                XCTAssertGreaterThan(alpha(at: CGPoint(x: right + step, y: low)), 0.4, label)
                XCTAssertGreaterThan(alpha(at: CGPoint(x: left - step, y: low)), 0.4, label)
                XCTAssertGreaterThan(alpha(at: CGPoint(x: bounds.midX, y: bounds.minY - step)), 0.3, label)
                XCTAssertLessThan(alpha(at: CGPoint(x: box.minX + 1, y: box.minY + 1)), 0.02, label)
                XCTAssertLessThan(alpha(at: CGPoint(x: box.maxX - 1, y: box.minY + 1)), 0.02, label)
            }
        }
    }

    func testBustGlowBoxHoldsTheBust() throws {
        let manifest = AvatarManifest.starter(.bust)
        let bounds = CGRect(x: 0, y: 0, width: 480, height: 270)
        let frame = NativeBloubFrame.atRest(manifest)
        let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                             sizeMultiplier: 1, position: AvatarManifest.bustPosition)
        let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let placement = try XCTUnwrap(frame.glowPlacement(AvatarGlow(), layout: layout, bodyColor: white, eyeColor: white))
        XCTAssertNotNil(placement.outline)
        let body = frame.bodyPath.boundingBoxOfPath.applying(layout.bodyTransform)
        XCTAssertLessThan(placement.frame.minX, body.minX)
        XCTAssertGreaterThan(placement.frame.maxX, body.maxX)
        XCTAssertLessThan(placement.frame.minY, body.minY)
    }
}
