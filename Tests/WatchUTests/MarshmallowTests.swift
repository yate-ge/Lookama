import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WatchU

final class MarshmallowTests: XCTestCase {
    private let character = BustCharacter.marshmallow

    private var scheme: AvatarManifest {
        var manifest = AvatarManifest.starter(.bust)
        manifest.character = character.id
        return manifest
    }

    func testEveryPoseDrawsTheSameSegments() {
        XCTAssertEqual(character.headWeights.count, 19)
        for pose in character.poses {
            XCTAssertEqual(pose.front.count, 19, "yaw \(pose.yaw)")
            XCTAssertEqual(pose.back.count, 19, "yaw \(pose.yaw)")
            XCTAssertEqual(pose.front[0], pose.back[0], "both sides start at the top of the head")
        }
        XCTAssertEqual(character.poses.map(\.yaw), [0, 35, 60])
    }

    func testTheFrontPoseIsSymmetricAndTurningNeverJumps() {
        let just = character.shape(yaw: 0.0001), past = character.shape(yaw: -0.0001)
        for (a, b) in zip(just.right + just.left, past.right + past.left) {
            XCTAssertEqual(a.x, b.x, accuracy: 0.01)
            XCTAssertEqual(a.y, b.y, accuracy: 0.01)
        }
        var previous = character.shape(yaw: -60)
        for step in 1...240 {
            let shape = character.shape(yaw: -60 + Double(step) * 0.5)
            for (a, b) in zip(previous.right + previous.left, shape.right + shape.left) {
                XCTAssertLessThan(hypot(a.x - b.x, a.y - b.y), 2.2, "at \(-60 + Double(step) * 0.5)°")
            }
            XCTAssertLessThan(abs(previous.leftEye.center.x - shape.leftEye.center.x), 1.5)
            previous = shape
        }
    }

    func testTheHeadTurnsButTheBodyStays() {
        let still = BustEngine.atRest(facing: 0, character: character)
        let turned = BustEngine.atRest(facing: 0, gaze: CGPoint(x: 1, y: 0), character: character)
        XCTAssertGreaterThan(turned.eyeCentres[0].x, still.eyeCentres[0].x + 4)
        let body = CGRect(x: -400, y: 300, width: 800, height: 300)
        XCTAssertEqual(still.body.boundingBoxOfPath.intersection(body).width,
                       turned.body.boundingBoxOfPath.intersection(body).width, accuracy: 1)
    }

    func testTheEyesStayInsideTheHead() {
        for facing in BustCharacter.facings {
            for gaze in [CGPoint.zero, CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: -1, y: -1)] {
                for expression in [EyeExpression.relaxed, .wide, .drowsy] {
                    let engine = BustEngine()
                    engine.update(facing: facing, gaze: gaze, expression: expression, eyes: AvatarEyes(shape: .round),
                                  character: character, atTime: 0)
                    let frame = engine.frame(atTime: 5.0)
                    let widest = frame.eyeRadii.map(\.width).max() ?? 0
                    for (centre, radii) in zip(frame.eyeCentres, frame.eyeRadii) {
                        let reach = radii.width == widest ? 1.0 : 0.85
                        for step in 0..<36 {
                            let angle = Double(step) / 36 * 2 * .pi
                            let rim = CGPoint(x: centre.x + radii.width * reach * cos(angle), y: centre.y + radii.height * reach * sin(angle))
                            XCTAssertTrue(frame.body.contains(rim), "eye at \(centre) leaves the head: facing \(facing)°, gaze \(gaze), \(expression)")
                        }
                    }
                }
            }
        }
    }

    func testTheExtentHoldsEveryFrame() {
        for facing in BustCharacter.facings {
            let extent = character.extent(facing: facing)
            let engine = BustEngine()
            var time = 0.0
            for expression in [EyeExpression.relaxed, .squint, .wide, .drowsy, .sleeping, .dizzy] {
                for gazeX in [-1.0, 0, 1] {
                    time += 0.4
                    engine.update(facing: facing, gaze: CGPoint(x: gazeX, y: -1), expression: expression, character: character, atTime: time)
                    let frame = engine.frame(atTime: time + 0.3)
                    var box = frame.body.boundingBoxOfPath
                    box.size.height = character.artBottom - box.minY
                    for eye in frame.eyes { box = box.union(eye.boundingBoxOfPath) }
                    XCTAssertTrue(extent.insetBy(dx: -0.5, dy: -0.5).contains(box), "\(expression) facing \(facing)°: \(box) outside \(extent)")
                }
            }
        }
    }

    func testItHasNoMouthOrBellyOfItsOwn() {
        let frame = BustEngine.atRest(facing: 0, character: character)
        XCTAssertTrue(frame.mouth.isEmpty)
        XCTAssertTrue(frame.belly.boundingBoxOfPath.isEmpty || frame.belly.boundingBoxOfPath.width < 0.5)
        let engine = BustEngine()
        engine.update(facing: 0, gaze: .zero, expression: .relaxed, mouth: .smile, character: character, atTime: 0)
        XCTAssertFalse(engine.frame(atTime: 5).mouth.isEmpty)
    }

    func testTheSchemeDefaultsToTheCharactersOwnFace() throws {
        XCTAssertEqual(scheme.bustCharacter.id, "marshmallow")
        XCTAssertEqual(scheme.eyeShape, .linked)
        XCTAssertEqual(scheme.mouthStyle, MouthStyle.none)
        XCTAssertEqual(AvatarManifest.starter(.bust).eyeShape, .round)
        XCTAssertEqual(AvatarManifest.starter(.bust).mouthStyle, .line)
        var chosen = AvatarManifest.starter(.bust)
        chosen.eyes = AvatarEyes(shape: .oval)
        chosen.mouth = .smile
        chosen.character = character.id
        XCTAssertEqual(chosen.eyeShape, .oval)
        XCTAssertEqual(chosen.mouthStyle, .smile)
    }

    func testTheCharacterIsSavedAndUnknownOnesAreRefused() throws {
        let data = try JSONEncoder().encode(scheme)
        let read = try JSONDecoder().decode(AvatarManifest.self, from: data)
        XCTAssertNoThrow(try AvatarPackLoader.validate(read))
        var unknown = scheme
        unknown.character = "someone-else"
        XCTAssertThrowsError(try AvatarPackLoader.validate(unknown))
        XCTAssertEqual(BustCharacter.named("someone-else").id, BustCharacter.naiwa.id)
    }

    func testItIsSizedByItsBodySoItFitsAPortraitScreen() {
        let frame = NativeBloubFrame.atRest(scheme)
        XCTAssertEqual(frame.bust?.character, character.id)
        let portrait = CGRect(x: 0, y: 0, width: 900, height: 1600)
        let layout = NativeAvatarLayout.make(frame: frame, in: portrait, presentation: .immersive)
        let body = frame.bodyPath.boundingBoxOfPath.applying(layout.bodyTransform)
        XCTAssertLessThan(body.width, portrait.width)
        XCTAssertGreaterThan(body.width, portrait.width * 0.8)
        let footprint = AvatarComposition.footprint(of: scheme)
        XCTAssertEqual(footprint.floor ?? 0, (character.artBottom - character.centre) * character.stageScale, accuracy: 0.01)
        XCTAssertEqual(frame.bodyPath.boundingBoxOfPath.minY, -character.centre * character.stageScale, accuracy: 2.5)
    }

    func testLinkedEyesHaveNoPupilsAndKeepTheirLine() {
        XCTAssertFalse(EyeShape.linked.holdsPupil)
        XCTAssertTrue(EyeShape.offered(for: .bust).contains(.linked))
        XCTAssertTrue(EyeShape.offered(for: .twoEyes).contains(.linked))
        XCTAssertTrue(EyeShape.offered(for: .sprite).contains(.linked))
        let link = EyeShape.link(from: CGPoint(x: -30, y: 0), to: CGPoint(x: 30, y: 0), unit: 40).boundingBoxOfPath
        XCTAssertGreaterThan(link.maxY, 3)
        XCTAssertLessThan(link.minY, 0)
        let open = BustEngine.atRest(facing: 0, character: character)
        XCTAssertEqual(open.eyes.count, 3)
        XCTAssertTrue(open.pupils.isEmpty)
        for expression in [EyeExpression.sleeping, .squint] {
            let engine = BustEngine()
            engine.update(facing: 0, gaze: .zero, expression: expression, character: character, atTime: 0)
            XCTAssertEqual(engine.frame(atTime: 5).eyes.count, 3, "\(expression)")
        }
        for type in [AvatarType.sprite, .twoEyes] {
            var manifest = AvatarManifest.starter(type)
            manifest.eyes = AvatarEyes(shape: .linked)
            let plain = NativeBloubFrame.atRest({ var m = manifest; m.eyes = AvatarEyes(shape: .dot); return m }())
            let linked = NativeBloubFrame.atRest(manifest)
            XCTAssertEqual(linked.eyes.count, plain.eyes.count + 1, "\(type)")
        }
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_MARSHMALLOW_SHEET"] else {
            throw XCTSkip("Set WATCHU_MARSHMALLOW_SHEET to a file path to draw the sheet.")
        }
        var white = scheme
        white.bodyColor = "#F3F2EF"; white.eyeColor = "#26282B"; white.backgroundColor = "#3D8A8C"
        struct Cell { var manifest: AvatarManifest; var placement = AvatarPlacement(scale: 1, position: AvatarManifest.bustPosition)
                      var gaze = CGPoint.zero; var expression = EyeExpression.neutral; var size = CGSize(width: 480, height: 270) }
        var cells: [Cell] = []
        for facing in BustCharacter.facings {
            var manifest = white; manifest.facing = facing
            cells.append(Cell(manifest: manifest, gaze: CGPoint(x: facing / 60, y: 0)))
        }
        for gaze in [CGPoint(x: -1, y: 0), CGPoint(x: 1, y: -1), CGPoint(x: 0, y: 1)] { cells.append(Cell(manifest: white, gaze: gaze)) }
        for expression in [EyeExpression.squint, .wide, .drowsy, .sleeping, .dizzy] { cells.append(Cell(manifest: white, expression: expression)) }
        var glasses = white; glasses.accessories = [.roundGlasses, .bowTie]
        cells.append(Cell(manifest: glasses))
        for (glassesKind, facing) in [(AvatarAccessory.glasses, 35.0), (.sunglasses, -35), (.goldGlasses, 0)] {
            var worn = white; worn.accessories = [glassesKind, .bowTie]; worn.facing = facing
            cells.append(Cell(manifest: worn, placement: AvatarPlacement(scale: 1.8, position: AvatarPosition(x: 0, y: 0.6))))
        }
        var round = white; round.eyes = AvatarEyes(shape: .round); round.mouth = .smile; round.facing = 35
        cells.append(Cell(manifest: round))
        var palette = scheme; AvatarCatalog.palettes[0].apply(to: &palette)
        cells.append(Cell(manifest: palette))
        cells.append(Cell(manifest: white, placement: AvatarPlacement(scale: 1, position: AvatarManifest.bustPosition), size: CGSize(width: 200, height: 270)))
        cells.append(Cell(manifest: white, placement: AvatarPlacement(scale: 2, position: AvatarPosition(x: 0, y: 0))))
        for type in [AvatarType.sprite, .twoEyes] {
            var manifest = AvatarManifest.starter(type)
            manifest.eyes = AvatarEyes(shape: .linked)
            manifest.bodyColor = "#F3F2EF"; manifest.eyeColor = "#26282B"; manifest.backgroundColor = "#3D8A8C"
            if type == .twoEyes { manifest.eyeColor = "#F3F2EF"; manifest.backgroundColor = "#111214" }
            cells.append(Cell(manifest: manifest, placement: AvatarPlacement(scale: 1, position: .center)))
            cells.append(Cell(manifest: manifest, placement: AvatarPlacement(scale: 1, position: .center), gaze: CGPoint(x: 1, y: -0.6)))
        }

        let columns = 5, gap: CGFloat = 8, wide = CGSize(width: 480, height: 270)
        let rows = (cells.count + columns - 1) / columns
        let size = CGSize(width: CGFloat(columns) * (wide.width + gap) + gap, height: CGFloat(rows) * (wide.height + gap) + gap)
        let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.27, green: 0.27, blue: 0.27, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        for (index, cell) in cells.enumerated() {
            let bounds = CGRect(x: gap + CGFloat(index % columns) * (wide.width + gap), y: gap + CGFloat(index / columns) * (wide.height + gap),
                                width: cell.size.width, height: cell.size.height)
            let composition = AvatarComposition.resolve(manifest: cell.manifest, placement: cell.placement, in: bounds)
            let engine = NativeBloubEngine()
            engine.update(manifest: cell.manifest, gaze: cell.gaze, expression: .neutral, atTime: 0)
            engine.update(manifest: cell.manifest, gaze: cell.gaze, expression: cell.expression, atTime: 1)
            let frame = engine.frame(atTime: 4)
            let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                 sizeMultiplier: composition.placement.scale, position: composition.placement.position)
            let background = CGColor.avatar(hex: cell.manifest.backgroundColor)
            context.saveGState()
            context.clip(to: bounds)
            context.setFillColor(background)
            context.fill(bounds)
            frame.draw(in: context, layout: layout, bodyColor: .avatar(hex: cell.manifest.bodyColor), eyeColor: .avatar(hex: cell.manifest.eyeColor),
                       accessories: cell.manifest.accessories ?? [], glow: AvatarGlow(), backgroundColor: background)
            context.setStrokeColor(CGColor(srgbRed: 0.2, green: 0.83, blue: 0.6, alpha: 0.9))
            context.setLineDash(phase: 0, lengths: [4, 4])
            context.stroke(composition.safeArea, width: 1)
            context.restoreGState()
        }
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                                                                        UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    func testPoseSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_MARSHMALLOW_POSES"] else {
            throw XCTSkip("Set WATCHU_MARSHMALLOW_POSES to a file path to draw the poses.")
        }
        var white = scheme
        white.bodyColor = "#F3F2EF"; white.eyeColor = "#26282B"; white.backgroundColor = "#3D8A8C"
        let gazes = [CGPoint(x: -1, y: 0), CGPoint(x: -0.5, y: 0), .zero, CGPoint(x: 0.5, y: 0), CGPoint(x: 1, y: 0),
                     CGPoint(x: 0, y: -1), CGPoint(x: 0, y: 1)]
        let cell = CGSize(width: 260, height: 260), gap: CGFloat = 6
        let facings = BustCharacter.facings
        let size = CGSize(width: CGFloat(gazes.count) * (cell.width + gap) + gap, height: CGFloat(facings.count) * (cell.height + gap) + gap)
        let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.27, green: 0.27, blue: 0.27, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        for (row, facing) in facings.enumerated() {
            for (column, gaze) in gazes.enumerated() {
                var manifest = white; manifest.facing = facing
                let bounds = CGRect(x: gap + CGFloat(column) * (cell.width + gap), y: gap + CGFloat(row) * (cell.height + gap),
                                    width: cell.width, height: cell.height)
                let placement = AvatarPlacement(scale: 2.2, position: AvatarPosition(x: 0, y: 0.75))
                let composition = AvatarComposition.resolve(manifest: manifest, placement: placement, in: bounds)
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
                engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 1)
                let frame = engine.frame(atTime: 4)
                let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                     sizeMultiplier: composition.placement.scale, position: composition.placement.position)
                let background = CGColor.avatar(hex: manifest.backgroundColor)
                context.saveGState()
                context.clip(to: bounds)
                context.setFillColor(background)
                context.fill(bounds)
                frame.draw(in: context, layout: layout, bodyColor: .avatar(hex: manifest.bodyColor), eyeColor: .avatar(hex: manifest.eyeColor),
                           accessories: [], glow: AvatarGlow(isEnabled: false), backgroundColor: background)
                context.restoreGState()
            }
        }
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                                                                        UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
