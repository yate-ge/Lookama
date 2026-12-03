import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WatchU

final class BustEngineTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private let character = BustCharacter.naiwa

    func testEveryPoseDrawsTheSameSegments() {
        for pose in character.poses {
            XCTAssertEqual(pose.front.count, 19, "yaw \(pose.yaw)")
            XCTAssertEqual(pose.back.count, 19, "yaw \(pose.yaw)")
            XCTAssertEqual(pose.front[0], pose.back[0], "both sides start at the top of the head")
        }
        XCTAssertEqual(BustShape.headWeights.count, 19)
        XCTAssertEqual(character.poses.first?.yaw, 0)
        XCTAssertEqual(character.poses.last?.yaw, BustCharacter.maxYaw)
    }

    func testTheFrontPoseIsSymmetricSoTurningThroughItIsSeamless() {
        let just = character.shape(yaw: 0.0001), past = character.shape(yaw: -0.0001)
        for (a, b) in zip(just.right + just.left, past.right + past.left) {
            XCTAssertEqual(a.x, b.x, accuracy: 0.01)
            XCTAssertEqual(a.y, b.y, accuracy: 0.01)
        }
        XCTAssertEqual(just.leftEye.center.x, past.leftEye.center.x, accuracy: 0.01)
        XCTAssertEqual(just.mouthStart.x, past.mouthStart.x, accuracy: 0.01)
    }

    func testTheOutlineNeverJumpsBetweenNeighbouringAngles() {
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

    func testFacingLeftMirrorsFacingRight() {
        for yaw in [12.0, 35, 48, 60] {
            let right = character.shape(yaw: yaw), left = character.shape(yaw: -yaw)
            for (a, b) in zip(right.right, left.left) {
                XCTAssertEqual(a.x, -b.x, accuracy: 0.001)
                XCTAssertEqual(a.y, b.y, accuracy: 0.001)
            }
            XCTAssertEqual(right.rightEye.center.x, -left.leftEye.center.x, accuracy: 0.001)
            XCTAssertEqual(right.mouthStart.x + right.mouthWidth, -left.mouthStart.x, accuracy: 0.001)
        }
    }

    func testBothEyesAndTheMouthStayInsideTheFace() {
        for facing in BustCharacter.facings {
            for gaze in [CGPoint.zero, CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: -1, y: -1)] {
                for expression in [EyeExpression.relaxed, .wide, .drowsy] {
                    let engine = BustEngine()
                    engine.update(facing: facing, gaze: gaze, expression: expression, atTime: 0)
                    let frame = engine.frame(atTime: 5.0)
                    XCTAssertEqual(frame.eyes.count, 2)
                    let widest = frame.eyeRadii.map(\.width).max() ?? 0
                    for (centre, radii) in zip(frame.eyeCentres, frame.eyeRadii) {
                        let reach = radii.width == widest ? 1.0 : 0.85
                        for step in 0..<36 {
                            let angle = Double(step) / 36 * 2 * .pi
                            let rim = CGPoint(x: centre.x + radii.width * reach * cos(angle), y: centre.y + radii.height * reach * sin(angle))
                            XCTAssertTrue(frame.body.contains(rim), "eye at \(centre) leaves the face: facing \(facing)°, gaze \(gaze), \(expression)")
                        }
                    }
                }
            }
        }
        for yaw in stride(from: -60.0, through: 60, by: 5) {
            let shape = character.shape(yaw: yaw), body = BustEngine.outline(shape)
            XCTAssertEqual(BustEngine.atRest(facing: yaw).pupils.count, 2)
            guard abs(yaw) <= 35 else { continue }
            for x in [shape.mouthStart.x - 12, shape.mouthStart.x + shape.mouthWidth + 12] {
                XCTAssertTrue(body.contains(CGPoint(x: x, y: shape.mouthStart.y + 3)), "the mouth reaches the edge of the face at \(yaw)°")
            }
            XCTAssertGreaterThan(min(shape.leftEye.radii.width, shape.rightEye.radii.width), 16)
        }
    }

    func testNothingOnTheFaceIsDrawnPastTheOutline() throws {
        func outside(_ path: CGPath, _ body: CGPath) -> Int {
            var count = 0
            path.applyWithBlock { element in
                let last: Int
                switch element.pointee.type {
                case .moveToPoint, .addLineToPoint: last = 0
                case .addQuadCurveToPoint: last = 1
                case .addCurveToPoint: last = 2
                default: return
                }
                let point = element.pointee.points[last]
                let near = [(0.0, 0.0), (0.6, 0), (-0.6, 0), (0, 0.6), (0, -0.6)].contains {
                    body.contains(CGPoint(x: point.x + $0.0, y: point.y + $0.1))
                }
                if !near { count += 1 }
            }
            return count
        }
        for facing in BustCharacter.facings {
            for mouth in MouthStyle.allCases {
                for expression in [EyeExpression.relaxed, .wide, .squint, .sleeping] {
                    for brows in EyeBrows.allCases {
                        let engine = BustEngine()
                        var eyes = AvatarEyes()
                        eyes.brows = brows
                        eyes.lashes = EyeLashes.allCases.last
                        engine.update(facing: facing, gaze: .zero, expression: expression, eyes: eyes,
                                      nose: NoseStyle.allCases.last ?? .none, mouth: mouth, atTime: 0)
                        let frame = engine.frame(atTime: 5.0)
                        for path in frame.eyes + frame.marks + [frame.mouth] + [frame.nose, frame.nostrils].compactMap({ $0 }) {
                            XCTAssertEqual(outside(path, frame.body), 0, "facing \(facing)°, \(mouth), \(expression), \(brows)")
                        }
                    }
                }
            }
            for mouth in MouthStyle.allCases {
                let front = BustEngine(), turned = BustEngine()
                front.update(facing: 0, gaze: .zero, expression: .relaxed, mouth: mouth, atTime: 0)
                turned.update(facing: facing, gaze: .zero, expression: .relaxed, mouth: mouth, atTime: 0)
                let whole = front.frame(atTime: 5.0).mouth.boundingBoxOfPath, shown = turned.frame(atTime: 5.0).mouth.boundingBoxOfPath
                guard !whole.isNull, whole.height > 1 else { continue }
                XCTAssertGreaterThan(shown.height / shown.width, whole.height / whole.width - 0.03, "\(mouth) is cut at \(facing)°")
            }
            var manifest = AvatarManifest.starter(.bust)
            manifest.facing = facing
            let stage = NativeBloubFrame.atRest(manifest)
            let mounts = try XCTUnwrap(stage.mounts)
            for (centre, scale) in zip(mounts.lensCentres, mounts.lensScale) {
                for side in [-1.0, 1.0] {
                    let edge = CGPoint(x: centre.x + side * (mounts.lensSize.width * scale / 2 - 1), y: centre.y)
                    XCTAssertTrue(stage.bodyPath.contains(edge), "a lens hangs off the face at \(facing)°")
                }
            }
        }
    }

    func testTheFaceTurnsAsOnePiece() {
        let front = character.shape(yaw: 0)
        let drop = front.mouthStart.y - front.leftEye.center.y
        var last: BustShape?
        for yaw in stride(from: 0.0, through: 60, by: 2.5) {
            let shape = character.shape(yaw: yaw)
            XCTAssertEqual(shape.leftEye.center.y, shape.rightEye.center.y, accuracy: 0.01, "the eyes are level at \(yaw)°")
            XCTAssertEqual(shape.leftEye.center.y, front.leftEye.center.y, accuracy: 0.01, "the eyes keep their height at \(yaw)°")
            XCTAssertEqual(shape.mouthStart.y - shape.leftEye.center.y, drop, accuracy: 0.01, "the mouth keeps its place under the eyes at \(yaw)°")
            let mouth = shape.mouthStart.x + shape.mouthWidth / 2
            XCTAssertGreaterThan(mouth, shape.leftEye.center.x)
            XCTAssertLessThanOrEqual(mouth, shape.rightEye.center.x + 0.01, "the mouth passes the far eye at \(yaw)°")
            if let last {
                XCTAssertGreaterThanOrEqual(shape.leftEye.center.x, last.leftEye.center.x)
                XCTAssertGreaterThanOrEqual(shape.rightEye.center.x, last.rightEye.center.x)
                XCTAssertGreaterThanOrEqual(mouth, last.mouthStart.x + last.mouthWidth / 2)
                XCTAssertLessThanOrEqual(shape.rightEye.radii.width, last.rightEye.radii.width, "the far eye only narrows")
            }
            last = shape
        }
        XCTAssertLessThan(drop + 3 - front.leftEye.radii.height, front.leftEye.radii.height * 2)
        for facing in BustCharacter.facings {
            for gaze in [-1.0, -0.5, 0, 0.5, 1] {
                let engine = BustEngine()
                engine.update(facing: facing, gaze: CGPoint(x: gaze, y: 0), expression: .relaxed, atTime: 0)
                let frame = engine.frame(atTime: 5.0)
                XCTAssertEqual(frame.eyeCentres[0].y, frame.eyeCentres[1].y, accuracy: 0.01)
                let mouth = frame.mouth.boundingBoxOfPath
                XCTAssertEqual(mouth.midY - frame.eyeCentres[0].y, drop + 3, accuracy: 2.5, "facing \(facing)°, gaze \(gaze)")
            }
        }
    }

    func testTheFaceHasNoTipAtTheMouth() {
        let pose = character.shape(yaw: 60)
        let cheek = Array(pose.right[7...12].map(\.x))
        XCTAssertLessThan(cheek.max()! - pose.right[6].x, 1, "nothing sticks out past the face under the eye")
        for (above, below) in zip(cheek, cheek.dropFirst()) { XCTAssertLessThanOrEqual(below, above, "the cheek swells out again") }
        XCTAssertLessThan(pose.right[6].x - pose.right[12].x, 36, "the neck is a shallow dip")
        let turned = character.shape(yaw: 35)
        XCTAssertLessThan(turned.right[3...12].map(\.x).max()! - turned.right[3].x, 8)
    }

    func testItsOwnMouthKeepsOffTheEdgeOfTheFace() {
        let states: [EyeExpression] = [.relaxed, .wide, .squint, .drowsy, .sleeping, .bored, .annoyed, .dizzy]
        for facing in BustCharacter.facings {
            for gaze in [-1.0, 0, 1].flatMap({ x in [-1.0, 0, 1].map { CGPoint(x: x, y: $0) } }) {
                for expression in states {
                    let engine = BustEngine()
                    engine.update(facing: facing, gaze: gaze, expression: expression, atTime: 0)
                    let frame = engine.frame(atTime: 5.0)
                    let mouth = frame.mouth.boundingBoxOfPath
                    let name = "facing \(facing)°, gaze \(gaze), \(expression)"
                    XCTAssertGreaterThan(mouth.midX, frame.eyeCentres[0].x, name)
                    XCTAssertLessThan(mouth.midX, frame.eyeCentres[1].x, name)
                    for x in [mouth.minX - 6, mouth.maxX + 6] {
                        XCTAssertTrue(frame.body.contains(CGPoint(x: x, y: mouth.midY)), "the mouth reaches the edge: \(name)")
                    }
                }
            }
        }
    }

    func testTheHeadTurnsButTheBodyStays() {
        let body = character.shape(yaw: 0)
        let turned = body.wearing(headOf: character.shape(yaw: 18))
        XCTAssertEqual(turned.right.last, body.right.last)
        XCTAssertEqual(turned.left.last, body.left.last)
        XCTAssertEqual(turned.right[16], body.right[16])
        XCTAssertNotEqual(turned.right[6], body.right[6])
        XCTAssertEqual(turned.bellyCenter, body.bellyCenter)
    }

    func testTheHeadNeverTurnsPastTheSidePose() {
        XCTAssertEqual(BustEngine.headYaw(facing: 60, gazeX: 1), 60)
        XCTAssertEqual(BustEngine.headYaw(facing: 60, gazeX: -1), 42)
        XCTAssertEqual(BustEngine.headYaw(facing: 0, gazeX: 1), 18)
        XCTAssertEqual(BustEngine.headYaw(facing: -35, gazeX: -1), -53)
    }

    func testFacingSidewaysItLooksAtYouOutOfTheCornerOfItsEyes() {
        XCTAssertEqual(BustEngine.pupilLook(gaze: .zero, headYaw: 60).x, -1)
        XCTAssertGreaterThan(BustEngine.pupilLook(gaze: CGPoint(x: 1, y: 0), headYaw: 60).x, 0)
        XCTAssertEqual(BustEngine.pupilLook(gaze: .zero, headYaw: 0).x, 0)

        let frame = BustEngine.atRest(facing: 60)
        let nearEye = frame.eyeCentres[0], pupil = frame.pupils[0].boundingBoxOfPath
        XCTAssertLessThan(pupil.midX, nearEye.x - 4)
    }

    func testTheSameTimeDrawsTheSameFrame() {
        func frame() -> BustFrame {
            let engine = BustEngine()
            engine.update(facing: 35, gaze: .zero, expression: .relaxed, atTime: 0)
            engine.update(facing: 35, gaze: CGPoint(x: 0.6, y: -0.2), expression: .squint, atTime: 1)
            return engine.frame(atTime: 1.1)
        }
        let a = frame(), b = frame()
        XCTAssertEqual(a.body.boundingBoxOfPath, b.body.boundingBoxOfPath)
        XCTAssertEqual(a.eyes.map(\.boundingBoxOfPath), b.eyes.map(\.boundingBoxOfPath))
        XCTAssertEqual(a.headYaw, b.headYaw)
    }

    func testTheHeadEasesTowardsTheGaze() {
        let engine = BustEngine()
        engine.update(facing: 0, gaze: .zero, expression: .relaxed, atTime: 0)
        engine.update(facing: 0, gaze: CGPoint(x: 1, y: 0), expression: .relaxed, atTime: 1)
        XCTAssertEqual(engine.frame(atTime: 1).headYaw, 0, accuracy: 0.001)
        let midway = engine.frame(atTime: 1.1).headYaw
        XCTAssertGreaterThan(midway, 2)
        XCTAssertLessThan(midway, 18)
        XCTAssertEqual(engine.frame(atTime: 2).headYaw, 18, accuracy: 0.001)

        engine.reduceMotion = true
        engine.update(facing: 0, gaze: CGPoint(x: -1, y: 0), expression: .relaxed, atTime: 3)
        XCTAssertEqual(engine.frame(atTime: 3).headYaw, -18, accuracy: 0.001)
    }

    func testExpressions() {
        func settled(_ expression: EyeExpression) -> BustFrame {
            let engine = BustEngine()
            engine.update(facing: 0, gaze: .zero, expression: .relaxed, atTime: 0)
            engine.update(facing: 0, gaze: .zero, expression: expression, atTime: 1)
            return engine.frame(atTime: 5.0)
        }
        let relaxed = settled(.relaxed), wide = settled(.wide), happy = settled(.squint)
        let drowsy = settled(.drowsy), asleep = settled(.sleeping)
        let open = relaxed.eyes[0].boundingBoxOfPath
        XCTAssertGreaterThan(wide.eyes[0].boundingBoxOfPath.height, open.height * 1.05)
        XCTAssertLessThanOrEqual(wide.eyes[0].boundingBoxOfPath.height, open.height * EyeRoom.ceiling + 0.5)
        XCTAssertLessThan(happy.eyes[0].boundingBoxOfPath.height, open.height * 0.7)
        XCTAssertTrue(happy.pupils.isEmpty, "a pleased arch has no pupil")
        XCTAssertLessThan(drowsy.eyes[0].boundingBoxOfPath.height, open.height * 0.6)
        XCTAssertLessThan(asleep.eyes[0].boundingBoxOfPath.height, open.height * 0.65)
        XCTAssertEqual(asleep.eyes[0].boundingBoxOfPath.maxY, open.maxY + (asleep.crown.y - relaxed.crown.y), accuracy: 1.5)
        XCTAssertEqual(asleep.eyes[0].boundingBoxOfPath.width, open.width, accuracy: open.width * 0.25)
        XCTAssertTrue(asleep.pupils.isEmpty)
        XCTAssertGreaterThan(asleep.crown.y, relaxed.crown.y + 5, "the head sinks in sleep")
        XCTAssertGreaterThan(happy.mouth.boundingBoxOfPath.height, relaxed.mouth.boundingBoxOfPath.height)
    }

    func testAsleepItStopsFollowing() {
        let engine = BustEngine()
        engine.update(facing: 0, gaze: .zero, expression: .sleeping, atTime: 0)
        engine.update(facing: 0, gaze: CGPoint(x: 1, y: 0), expression: .sleeping, atTime: 1)
        XCTAssertEqual(engine.frame(atTime: 3).headYaw, 0, accuracy: 0.001)
    }

    func testTheExtentHoldsEveryFrame() {
        for facing in BustCharacter.facings {
            let extent = character.extent(facing: facing)
            XCTAssertEqual(extent.maxY, character.artBottom)
            let engine = BustEngine()
            engine.update(facing: facing, gaze: .zero, expression: .relaxed, atTime: 0)
            var time = 0.0
            for (index, expression) in [EyeExpression.relaxed, .squint, .wide, .drowsy, .sleeping, .dizzy].enumerated() {
                for gazeX in [-1.0, 0, 1] {
                    time += 0.4
                    engine.update(facing: facing, gaze: CGPoint(x: gazeX, y: index % 2 == 0 ? -1 : 1), expression: expression, atTime: time)
                    for step in 0..<8 {
                        let frame = engine.frame(atTime: time + Double(step) * 0.05)
                        var box = frame.body.boundingBoxOfPath
                        box.size.height = character.artBottom - box.minY
                        for eye in frame.eyes { box = box.union(eye.boundingBoxOfPath) }
                        XCTAssertTrue(extent.insetBy(dx: -0.5, dy: -0.5).contains(box),
                                      "\(expression) facing \(facing)° gaze \(gazeX): \(box) outside \(extent)")
                    }
                }
            }
        }
    }

    func testTheBellyStaysInsideTheBody() {
        for yaw in stride(from: -60.0, through: 60, by: 10) {
            let frame = BustEngine.atRest(facing: yaw)
            let belly = frame.belly.boundingBoxOfPath, body = frame.body.boundingBoxOfPath
            XCTAssertTrue(body.insetBy(dx: -0.5, dy: -0.5).contains(belly), "at \(yaw)°")
        }
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_BUST_SHEET"] else {
            throw XCTSkip("Set WATCHU_BUST_SHEET to a file path to draw the sheet.")
        }
        struct Cell { var facing: Double; var gaze = CGPoint.zero; var expression = EyeExpression.relaxed; var scale = 1.0; var top = 0.3; var at = 5.0 }
        var cells: [Cell] = []
        for yaw in [-60.0, -35, 0, 35, 60] { cells.append(Cell(facing: yaw, gaze: CGPoint(x: yaw / 60, y: 0))) }
        for yaw in [-60.0, -35, 0, 35, 60] { cells.append(Cell(facing: yaw)) }
        for yaw in [-60.0, -35, 0, 35, 60] { cells.append(Cell(facing: yaw, scale: 0.5, top: 0.1)) }
        for gazeX in [-1.0, -0.5, 0, 0.5, 1] { cells.append(Cell(facing: 0, gaze: CGPoint(x: gazeX, y: gazeX * 0.6))) }
        for expression in [EyeExpression.squint, .wide, .drowsy, .sleeping, .dizzy] { cells.append(Cell(facing: 35, expression: expression)) }
        for at in [1.02, 1.08, 1.16, 1.3, 2.0] { cells.append(Cell(facing: 0, gaze: CGPoint(x: 1, y: 0), at: at)) }

        let columns = 5, width = 360, height = 202, gap = 8
        let rows = (cells.count + columns - 1) / columns
        let size = CGSize(width: columns * (width + gap) + gap, height: rows * (height + gap) + gap)
        let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.27, green: 0.27, blue: 0.27, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        for (index, cell) in cells.enumerated() {
            let origin = CGPoint(x: gap + (index % columns) * (width + gap), y: gap + (index / columns) * (height + gap))
            let frameRect = CGRect(x: origin.x, y: origin.y, width: CGFloat(width), height: CGFloat(height))
            context.saveGState()
            context.clip(to: frameRect)
            context.setFillColor(black)
            context.fill(frameRect)
            let engine = BustEngine()
            engine.update(facing: cell.facing, gaze: .zero, expression: .relaxed, atTime: 0)
            engine.update(facing: cell.facing, gaze: cell.gaze, expression: cell.expression, atTime: 1)
            context.translateBy(x: frameRect.midX, y: frameRect.minY + frameRect.height * cell.top)
            context.scaleBy(x: cell.scale, y: cell.scale)
            engine.frame(atTime: cell.at).draw(in: context, body: CGColor(srgbRed: 0.965, green: 0.725, blue: 0.169, alpha: 1),
                                               eye: CGColor(srgbRed: 0.427, green: 0.702, blue: 0.247, alpha: 1), background: black)
            context.restoreGState()
        }
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                                                                        UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}

@MainActor
final class BustSchemeTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private var bust: AvatarManifest { AvatarManifest.starter(.bust) }
    private let screen = CGRect(x: 0, y: 0, width: 1600, height: 900)

    func testANewBustSchemeIsSavedAndReadBack() throws {
        let store = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: store) }
        let suite = UserDefaults.testSuite("bust")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removeTestDomain(suite) }
        let library = AvatarLibrary(store: store, defaults: defaults)
        library.createScheme(named: "奶娃", type: .bust)
        library.customize { $0.facing = 35 }
        let saved = library.selectedAvatar
        XCTAssertEqual(saved.manifest.type, .bust)
        XCTAssertEqual(saved.manifest.character, "naiwa")
        XCTAssertEqual(saved.manifest.facing, 35)
        XCTAssertFalse(saved.hasBody, "no shapes or accessories")
        XCTAssertTrue(ColorTarget.available(for: saved.manifest).contains(.body))

        let reopened = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertEqual(reopened.availableAvatars.first { $0.id == saved.id }?.manifest.facing, 35)
    }

    func testAFacingOffTheListIsRefused() {
        var manifest = bust
        manifest.facing = 20
        XCTAssertThrowsError(try AvatarPackLoader.validate(manifest))
        manifest.facing = -60
        XCTAssertNoThrow(try AvatarPackLoader.validate(manifest))
        manifest.character = "someone-else"
        XCTAssertThrowsError(try AvatarPackLoader.validate(manifest))
    }

    func testOnlyTheFrontAndTheTwoSidesCanBeChosen() {
        XCTAssertEqual(BustCharacter.facings, [-35, 0, 35])
        XCTAssertEqual(AvatarManifest.facingNameKey(-35), "appearance.facing.left")
        XCTAssertEqual(AvatarManifest.facingNameKey(0), "appearance.facing.front")
        XCTAssertEqual(AvatarManifest.facingNameKey(35), "appearance.facing.right")
    }

    func testARetiredFacingReadsAsTheSideOnItsOwnHand() {
        var manifest = bust
        for (saved, shown) in [(-60.0, -35.0), (60, 35), (-35, -35), (35, 35), (0, 0), (20, 0)] {
            manifest.facing = saved
            XCTAssertEqual(manifest.bustFacing, shown, "saved \(saved)")
        }
        manifest.facing = nil
        XCTAssertEqual(manifest.bustFacing, 0)
        manifest.facing = 60
        XCTAssertEqual(NativeBloubFrame.atRest(manifest).bust?.headYaw ?? 0, 35, accuracy: 0.001)
        XCTAssertEqual(BustEngine.headYaw(facing: 35, gazeX: 1), 53)
    }

    func testTheEngineHandsTheStageABustFrame() {
        var manifest = bust
        manifest.facing = 35
        let frame = NativeBloubFrame.atRest(manifest)
        XCTAssertEqual(frame.avatarType, .bust)
        XCTAssertNotNil(frame.bust)
        XCTAssertEqual(frame.bust?.headYaw ?? 0, 35, accuracy: 0.001)
        let box = frame.bodyPath.boundingBoxOfPath
        XCTAssertEqual(box.maxY, BustCharacter.naiwa.artBottom - BustCharacter.headCentre, accuracy: 0.5)
        XCTAssertEqual(box.minY, -BustCharacter.headCentre, accuracy: 2.5)
    }

    func testItNeverLiftsOffTheBottomOfTheScreen() {
        for scale in [0.2, 0.6, 1, 2] {
            for y in [-2.0, -1, 0, 1, 2] {
                let composition = AvatarComposition.resolve(manifest: bust, placement: AvatarPlacement(scale: scale, position: AvatarPosition(x: 0, y: y)), in: screen)
                let layout = NativeAvatarLayout.placement(in: screen, sizeMultiplier: composition.placement.scale, type: .bust)
                let floor = composition.center.y + (BustCharacter.naiwa.artBottom - BustCharacter.headCentre) * layout.scale
                XCTAssertGreaterThanOrEqual(floor, screen.maxY - 0.5, "scale \(scale), y \(y)")
                let eyes = AvatarComposition.footprint(of: bust).eyes
                XCTAssertLessThanOrEqual(composition.center.y + eyes.maxY * layout.scale, screen.maxY + 0.5, "scale \(scale), y \(y)")
            }
        }
    }

    func testTheTimeKeepsOutOfTheBust() throws {
        var manifest = bust
        manifest.time = AvatarTimeDisplay(isEnabled: true)
        let composition = AvatarComposition.resolve(manifest: manifest, placement: AvatarPlacement(scale: 0.7, position: AvatarPosition(x: -0.6, y: 0.4)), in: screen)
        let time = try XCTUnwrap(composition.time)
        XCTAssertFalse(time.frame.intersects(composition.safeArea))
    }

    func testStageSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_BUST_STAGE"] else {
            throw XCTSkip("Set WATCHU_BUST_STAGE to a file path to draw the sheet.")
        }
        var cells: [(AvatarManifest, AvatarPlacement, CGSize)] = []
        let wide = CGSize(width: 480, height: 270), tall = CGSize(width: 200, height: 270)
        for facing in BustCharacter.facings {
            var manifest = bust; manifest.facing = facing
            cells.append((manifest, AvatarPlacement(scale: 1, position: AvatarManifest.bustPosition), wide))
        }
        for (scale, position) in [(0.5, AvatarPosition(x: 0, y: -1)), (0.5, AvatarPosition(x: -0.7, y: 0.2)), (1.6, AvatarPosition(x: 0, y: 0)),
                                  (0.3, AvatarPosition(x: 0.8, y: -2)), (1, AvatarPosition(x: 0, y: 2))] {
            var manifest = bust; manifest.facing = position.x < 0 ? 35 : 0
            manifest.time = AvatarTimeDisplay(isEnabled: true)
            cells.append((manifest, AvatarPlacement(scale: scale, position: position), wide))
        }
        var light = bust; light.backgroundColor = "#F1EFE9"; light.bodyColor = "#3B93F0"; light.eyeColor = "#FFFFFF"; light.facing = -35
        cells.append((light, AvatarPlacement(scale: 1, position: AvatarManifest.bustPosition), wide))
        var portrait = bust; portrait.time = AvatarTimeDisplay(isEnabled: true)
        cells.append((portrait, AvatarPlacement(scale: 1, position: AvatarManifest.bustPosition), tall))
        cells.append((portrait, AvatarPlacement(scale: 0.5, position: AvatarPosition(x: 0, y: -1)), tall))

        let columns = 5, gap: CGFloat = 8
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
            let (manifest, placement, cellSize) = cell
            let bounds = CGRect(x: gap + CGFloat(index % columns) * (wide.width + gap), y: gap + CGFloat(index / columns) * (wide.height + gap),
                                width: cellSize.width, height: cellSize.height)
            let composition = AvatarComposition.resolve(manifest: manifest, placement: placement, in: bounds)
            let frame = NativeBloubFrame.atRest(manifest, gaze: NativeBloubFrame.restGaze(at: composition.placement.position))
            let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                 sizeMultiplier: composition.placement.scale, position: composition.placement.position)
            let background = CGColor.avatar(hex: manifest.backgroundColor)
            context.saveGState()
            context.clip(to: bounds)
            context.setFillColor(background)
            context.fill(bounds)
            frame.draw(in: context, layout: layout, bodyColor: .avatar(hex: manifest.bodyColor), eyeColor: .avatar(hex: manifest.eyeColor),
                       glow: AvatarGlow(), backgroundColor: background)
            context.setStrokeColor(CGColor(srgbRed: 0.2, green: 0.83, blue: 0.6, alpha: 0.9))
            context.setLineDash(phase: 0, lengths: [4, 4])
            context.stroke(composition.safeArea, width: 1)
            if let time = composition.time {
                context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.25))
                context.fill(time.frame)
            }
            context.restoreGState()
        }
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                                                                        UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    func testItReactsByTheSpriteRules() {
        var state = InteractionState(cameraEnabled: false, avatar: bust, at: 0)
        XCTAssertEqual(state.pose(at: 1).expression, InteractionState(cameraEnabled: false, avatar: .default, at: 0).poseCopy(at: 1).expression)
    }
}

private extension InteractionState {
    func poseCopy(at now: TimeInterval) -> InteractionPose {
        var copy = self
        return copy.pose(at: now)
    }
}
