import XCTest
import CoreGraphics
@testable import WatchU

final class NativeAvatarLayoutTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    func testPreviewPositionScalesToTheSameDisplayComposition() {
        let preview = CGRect(x: 0, y: 0, width: 480, height: 270)
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let previewPlacement = NativeAvatarLayout.placement(in: preview, sizeMultiplier: 0.8)
        let translation = CGSize(width: 252, height: -146)
        let position = previewPlacement.moving(.center, by: translation)
        let frame = NativeBloubEngine().frame(atTime: 0)
        let small = NativeAvatarLayout.make(frame: frame, in: preview, presentation: .windowed, sizeMultiplier: 0.8, position: position)
        let large = NativeAvatarLayout.make(frame: frame, in: screen, presentation: .immersive, sizeMultiplier: 0.8, position: position)
        XCTAssertEqual(small.bodyTransform.tx, preview.midX + translation.width, accuracy: 1e-9)
        XCTAssertEqual(small.bodyTransform.ty, preview.midY + translation.height, accuracy: 1e-9)
        XCTAssertEqual(large.bodyTransform.tx, small.bodyTransform.tx * 4, accuracy: 1e-9)
        XCTAssertEqual(large.bodyTransform.ty, small.bodyTransform.ty * 4, accuracy: 1e-9)
        XCTAssertEqual(large.bodyTransform.a, small.bodyTransform.a * 4, accuracy: 1e-9)
    }

    func testWindowedAndImmersiveUseTheSameWholeCharacterFraming() {
        let frame = NativeBloubEngine().frame(atTime: 1)
        for bounds in [CGRect(x: 0, y: 0, width: 440, height: 380),
                       CGRect(x: 12, y: 18, width: 1200, height: 800)] {
            for size in [0.6, 0.9, 1, 1.1] {
                let windowed = NativeAvatarLayout.make(frame: frame, in: bounds,
                                                       presentation: .windowed, sizeMultiplier: size)
                let immersive = NativeAvatarLayout.make(frame: frame, in: bounds,
                                                        presentation: .immersive, sizeMultiplier: size)
                XCTAssertEqual(windowed.bodyTransform, immersive.bodyTransform)
                XCTAssertEqual(windowed.eyeTransform, immersive.eyeTransform)
                for layout in [windowed, immersive] {
                    XCTAssertEqual(layout.bodyTransform, layout.eyeTransform)
                    XCTAssertGreaterThan(layout.bodyTransform.a, 0)
                    XCTAssertEqual(layout.bodyTransform.a, layout.bodyTransform.d)
                    XCTAssertEqual(layout.bodyTransform.b, 0)
                    XCTAssertEqual(layout.bodyTransform.c, 0)
                    XCTAssertEqual(CGPoint.zero.applying(layout.bodyTransform),
                                   CGPoint(x: bounds.midX, y: bounds.midY))
                }
            }
        }
    }

    func testPositionCanCrossDisplayEdgesWithoutMovingSavedInFrameOffsets() {
        let bounds = CGRect(x: 12, y: 18, width: 480, height: 270)
        let existing = NativeAvatarLayout.placement(in: bounds, sizeMultiplier: 1.1)
        let oldPosition = AvatarPosition(x: 0.6, y: -0.8)
        let oldCenter = existing.center(at: oldPosition)
        XCTAssertEqual(oldCenter.x, bounds.midX + 0.6 * (bounds.width / 2 - existing.radius), accuracy: 1e-9)
        XCTAssertEqual(oldCenter.y, bounds.midY - 0.8 * (bounds.height / 2 - existing.radius), accuracy: 1e-9)

        for scale in [AvatarManifest.scaleRange.lowerBound, 1, AvatarManifest.scaleRange.upperBound] {
            let placement = NativeAvatarLayout.placement(in: bounds, sizeMultiplier: scale)
            let edge = placement.moving(.center, by: CGSize(width: bounds.width / 2, height: -bounds.height / 2))
            let center = placement.center(at: edge)
            XCTAssertEqual(center.x, bounds.maxX, accuracy: 1e-9)
            XCTAssertEqual(center.y, bounds.minY, accuracy: 1e-9)

            let pastEdge = placement.moving(edge, by: CGSize(width: 1_000, height: -1_000))
            XCTAssertEqual(pastEdge, AvatarPosition(x: 2, y: -2))
            let outside = placement.center(at: pastEdge)
            XCTAssertGreaterThan(outside.x, bounds.maxX)
            XCTAssertLessThan(outside.y, bounds.minY)
            XCTAssertLessThan(outside.x - bounds.maxX, placement.radius)
            XCTAssertLessThan(bounds.minY - outside.y, placement.radius)

            let back = placement.moving(pastEdge, by: CGSize(width: bounds.midX - outside.x, height: bounds.midY - outside.y))
            XCTAssertEqual(placement.center(at: back).x, bounds.midX, accuracy: 1e-9)
            XCTAssertEqual(placement.center(at: back).y, bounds.midY, accuracy: 1e-9)
        }
    }

    func testDifferentDisplaysKeepTheSameProportionOfTheirShortEdge() {
        let frame = NativeBloubEngine().frame(atTime: 1.2)
        let displays = [CGSize(width: 720, height: 450), CGSize(width: 1440, height: 900),
                        CGSize(width: 2880, height: 1800), CGSize(width: 900, height: 1600),
                        CGSize(width: 3440, height: 1440)]
        var reference: CGSize?
        for presentation in [AvatarPresentation.windowed, .immersive] {
            for size in displays {
                let bounds = CGRect(origin: .zero, size: size)
                let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: presentation)
                let body = frame.bodyPath.boundingBoxOfPath.applying(layout.bodyTransform)
                let shortEdge = min(size.width, size.height)
                let relativeSize = CGSize(width: body.width / shortEdge, height: body.height / shortEdge)
                if let reference {
                    XCTAssertEqual(relativeSize.width, reference.width, accuracy: 1e-10)
                    XCTAssertEqual(relativeSize.height, reference.height, accuracy: 1e-10)
                } else {
                    reference = relativeSize
                }
            }
        }
    }

    func testCompleteCharacterRemainsInViewportWithoutAnimationZoom() throws {
        let displays = [CGSize(width: 3440, height: 1440), CGSize(width: 900, height: 1600),
                        CGSize(width: 512, height: 512)]
        let gazes: [CGFloat] = [-1, 0, 1]
        for (shapeIndex, shape) in AvatarCatalog.shapeOptions.enumerated() {
            for expression in EyeExpression.allCases {
                for x in gazes {
                    for y in gazes {
                        var manifest = AvatarManifest.default
                        manifest.bodyShape = shape.id
                        let engine = NativeBloubEngine()
                        let gaze = CGPoint(x: x, y: y)
                        engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
                        var frames = [("initial morph", engine.frame(atTime: 0.12)),
                                      ("rest", engine.frame(atTime: 1.2)),
                                      ("blink", engine.frame(atTime: 1.45))]
                        engine.update(manifest: manifest, gaze: gaze, expression: expression, atTime: 2)
                        frames.append(("reaction morph", engine.frame(atTime: 2.08)))
                        frames.append(("reaction", engine.frame(atTime: 2.7)))
                        manifest.bodyShape = AvatarCatalog.shapeOptions[(shapeIndex + 1) % AvatarCatalog.shapeOptions.count].id
                        engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 3)
                        frames.append(("customization morph", engine.frame(atTime: 3.12)))
                        frames.append(("customization settled", engine.frame(atTime: 3.7)))
                        for size in displays {
                            let bounds = CGRect(origin: .zero, size: size)
                            for multiplier in [0.9, 1, 1.1] {
                                let fixedCamera = NativeAvatarLayout.make(frame: frames[0].1, in: bounds,
                                                                          presentation: .immersive, sizeMultiplier: multiplier)
                                for (phase, frame) in frames {
                                    let layout = NativeAvatarLayout.make(frame: frame, in: bounds,
                                                                        presentation: .immersive, sizeMultiplier: multiplier)
                                    let label = "\(shape.id)/\(expression) gaze \(x),\(y) \(phase) \(size) scale \(multiplier)"
                                    XCTAssertEqual(layout.bodyTransform, fixedCamera.bodyTransform, "\(label): animation must not change camera scale")
                                    XCTAssertEqual(layout.bodyTransform, layout.eyeTransform, label)
                                    let bodyBounds = frame.bodyPath.boundingBoxOfPath.applying(layout.bodyTransform)
                                    assertInsideViewport(bodyBounds, viewport: bounds, label: "\(label): body")
                                    for eye in frame.eyes where eye.alpha > 0.001 {
                                        var projection = eye.transform
                                        let projected = try XCTUnwrap(eye.path.copy(using: &projection))
                                        let eyeBounds = projected.boundingBoxOfPath.applying(layout.eyeTransform)
                                        let visibleEyeBounds = eyeBounds.intersection(bodyBounds)
                                        if !visibleEyeBounds.isNull {
                                            assertInsideViewport(visibleEyeBounds, viewport: bounds, label: "\(label): visible eye")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func testSizeControlScalesWholeCharacterAndClampsLegacyValues() {
        let frame = NativeBloubEngine().frame(atTime: 1)
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        for presentation in [AvatarPresentation.windowed, .immersive] {
            func layout(_ multiplier: Double) -> NativeAvatarLayout {
                NativeAvatarLayout.make(frame: frame, in: bounds, presentation: presentation, sizeMultiplier: multiplier)
            }
            let small = layout(0.2), normal = layout(1), large = layout(2)
            XCTAssertLessThan(small.bodyTransform.a, normal.bodyTransform.a)
            XCTAssertGreaterThan(large.bodyTransform.a, normal.bodyTransform.a)
            XCTAssertEqual(small.bodyTransform, small.eyeTransform)
            XCTAssertEqual(large.bodyTransform, large.eyeTransform)
            XCTAssertEqual(layout(0.1).bodyTransform, small.bodyTransform)
            XCTAssertEqual(layout(4).bodyTransform, large.bodyTransform)
        }
    }

    func testTwoEyesFitTheViewAtEverySizeAndFollowTheirComposition() throws {
        let engine = NativeBloubEngine()
        var manifest = AvatarManifest.default
        manifest.type = .twoEyes
        manifest.eyeSize = AvatarManifest.eyeSizeRange.lowerBound
        engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0)
        let small = engine.frame(atTime: 1)
        manifest.eyeSize = AvatarManifest.eyeSizeRange.upperBound
        engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 1)
        let large = engine.frame(atTime: 1.2)
        XCTAssertTrue(large.bodyPath.isEmpty)
        XCTAssertEqual(large.eyes.count, 2)
        XCTAssertGreaterThan(large.eyes[0].path.boundingBoxOfPath.height, small.eyes[0].path.boundingBoxOfPath.height * 3)
        XCTAssertEqual(large.eyes[0].path.boundingBoxOfPath.midX, -large.eyes[1].path.boundingBoxOfPath.midX, accuracy: 0.01)

        manifest.eyeSpacing = AvatarManifest.eyeSpacingRange.upperBound
        engine.update(manifest: manifest, gaze: CGPoint(x: 1, y: 1), expression: .wide,
                      detail: ExpressionDetail(variant: 1), atTime: 2)
        let reaction = engine.frame(atTime: 2.09)
        for (eye, resting) in zip(reaction.eyes, large.eyes) {
            XCTAssertGreaterThan(eye.path.boundingBoxOfPath.width, resting.path.boundingBoxOfPath.width)
            XCTAssertGreaterThan(abs(eye.path.boundingBoxOfPath.midX), abs(resting.path.boundingBoxOfPath.midX))
            XCTAssertGreaterThan(eye.path.boundingBoxOfPath.midY, resting.path.boundingBoxOfPath.midY, "looking down")
        }

        for bounds in [CGRect(x: 0, y: 0, width: 480, height: 270),
                       CGRect(x: 12, y: 18, width: 270, height: 480)] {
            let window = NativeAvatarLayout.make(frame: reaction, in: bounds, presentation: .windowed)
            let moved = NativeAvatarLayout.make(frame: reaction, in: bounds, presentation: .windowed,
                                                sizeMultiplier: 0.5, position: .init(x: 1, y: -1))
            XCTAssertEqual(moved.eyeTransform.a * 2, window.eyeTransform.a, accuracy: 1e-9)
            XCTAssertEqual(moved.eyeTransform.tx, bounds.midX, accuracy: 1e-9)
            XCTAssertLessThan(moved.eyeTransform.ty, bounds.midY)
            let fullscreenBounds = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width * 4, height: bounds.height * 4)
            let fullscreen = NativeAvatarLayout.make(frame: reaction, in: fullscreenBounds, presentation: .immersive)
            XCTAssertEqual(window.eyeTransform.tx, bounds.midX)
            XCTAssertEqual(window.eyeTransform.ty, bounds.midY)
            XCTAssertEqual(window.eyeTransform.a * 4, fullscreen.eyeTransform.a, accuracy: 1e-9)
            for eye in reaction.eyes {
                var transform = eye.transform.concatenating(window.eyeTransform)
                let path = try XCTUnwrap(eye.path.copy(using: &transform))
                assertInsideViewport(path.boundingBoxOfPath, viewport: bounds, label: "Two Eyes")
            }
        }
    }

    func testEachAccessoryDrawsAndTwoEyesIgnoreAccessories() throws {
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 180)
        let engine = NativeBloubEngine()
        let bodyColor = CGColor(gray: 0.4, alpha: 1)
        let eyeColor = CGColor(gray: 0.9, alpha: 1)
        let pixels = Int(bounds.width * bounds.height) * 4

        func render(_ frame: NativeBloubFrame, accessories: [AvatarAccessory],
                    presentation: AvatarPresentation) throws -> Data {
            let context = try XCTUnwrap(CGContext(data: nil, width: Int(bounds.width), height: Int(bounds.height),
                                                  bitsPerComponent: 8, bytesPerRow: Int(bounds.width) * 4,
                                                  space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.clear(bounds)
            let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: presentation)
            frame.draw(in: context, layout: layout, bodyColor: bodyColor, eyeColor: eyeColor, accessories: accessories)
            return Data(bytes: try XCTUnwrap(context.data), count: pixels)
        }

        engine.update(manifest: .default, gaze: CGPoint(x: 0.9, y: 0.5), expression: .neutral, atTime: 0)
        let blink = engine.frame(atTime: 1.48)
        let all = AvatarAccessory.allCases
        let outfit: [AvatarAccessory] = [.hat, .glasses, .bowTie]
        XCTAssertEqual(try render(blink, accessories: outfit, presentation: .windowed),
                       try render(blink, accessories: outfit, presentation: .immersive))
        let bare = try render(blink, accessories: [], presentation: .windowed)
        var seen: [Data] = []
        for accessory in all {
            let worn = try render(blink, accessories: [accessory], presentation: .windowed)
            XCTAssertNotEqual(bare, worn, "\(accessory)")
            XCTAssertFalse(seen.contains(worn), "\(accessory) looks like another accessory")
            seen.append(worn)
        }

        var manifest = AvatarManifest.default
        manifest.type = .twoEyes
        engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 2)
        let eyes = engine.frame(atTime: 2.5)
        let eyesOnly = try render(eyes, accessories: [], presentation: .windowed)
        let notGlasses = all.filter { $0.slot != .eyewear }
        XCTAssertEqual(eyesOnly, try render(eyes, accessories: notGlasses, presentation: .immersive))
        for glasses in AvatarAccessory.Slot.eyewear.choices {
            XCTAssertNotEqual(eyesOnly, try render(eyes, accessories: [glasses], presentation: .windowed), "\(glasses)")
        }
        XCTAssertTrue(eyesOnly.prefix(4).allSatisfy { $0 == 0 })
        XCTAssertTrue(eyesOnly.contains { $0 != 0 })
    }

    private func assertInsideViewport(_ content: CGRect, viewport: CGRect, label: String,
                                      file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(content.isNull, label, file: file, line: line)
        XCTAssertTrue(viewport.insetBy(dx: -0.0001, dy: -0.0001).contains(content), label, file: file, line: line)
        XCTAssertLessThan(content.width, viewport.width, "\(label): retain a horizontal margin", file: file, line: line)
        XCTAssertLessThan(content.height, viewport.height, "\(label): retain a vertical margin", file: file, line: line)
    }
}
