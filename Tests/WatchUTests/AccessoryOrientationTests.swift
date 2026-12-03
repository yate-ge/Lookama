import XCTest
import CoreGraphics
@testable import WatchU

final class AccessoryOrientationTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private static let side = 260
    private let bodyColor = CGColor(srgbRed: 0.40, green: 0.45, blue: 0.60, alpha: 1)
    private let eyeColor = CGColor(srgbRed: 0.95, green: 0.95, blue: 0.95, alpha: 1)

    private struct Footprint {
        var count = 0
        var onBody = 0
        var center = CGPoint.zero
    }

    private func render(_ frame: NativeBloubFrame, accessories: [AvatarAccessory]) throws -> [UInt32] {
        let side = Self.side
        let context = try XCTUnwrap(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: 1, y: -1)
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .windowed)
        frame.draw(in: context, layout: layout, bodyColor: bodyColor, eyeColor: eyeColor, accessories: accessories)
        return Array(UnsafeBufferPointer(start: try XCTUnwrap(context.data).assumingMemoryBound(to: UInt32.self),
                                         count: side * side))
    }

    private func footprint(of accessory: AvatarAccessory, on frame: NativeBloubFrame, plain: [UInt32]) throws -> Footprint {
        let decorated = try render(frame, accessories: [accessory])
        var result = Footprint()
        var sum = CGPoint.zero
        for y in 0..<Self.side {
            for x in 0..<Self.side {
                let index = y * Self.side + x
                guard decorated[index] != plain[index] else { continue }
                result.count += 1
                let half = CGFloat(Self.side) / 2
                if frame.bodyPath.contains(CGPoint(x: CGFloat(x) + 0.5 - half, y: CGFloat(y) + 0.5 - half)) { result.onBody += 1 }
                sum.x += CGFloat(x)
                sum.y += CGFloat(y)
            }
        }
        if result.count > 0 {
            let half = CGFloat(Self.side) / 2
            result.center = CGPoint(x: sum.x / CGFloat(result.count) - half, y: sum.y / CGFloat(result.count) - half)
        }
        return result
    }

    func testAccessoriesStayVisibleAndInPlaceInEveryOrientation() throws {
        let steps: [CGFloat] = [-1, -0.5, 0, 0.5, 1]
        for shape in AvatarCatalog.shapeOptions {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape.id
            func frame(lookingAt gaze: CGPoint) -> NativeBloubFrame {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
                return engine.frame(atTime: 1.3)
            }
            let resting = frame(lookingAt: .zero)
            let restingPlain = try render(resting, accessories: [])
            var atRest: [AvatarAccessory: Footprint] = [:]
            for accessory in AvatarAccessory.allCases {
                atRest[accessory] = try footprint(of: accessory, on: resting, plain: restingPlain)
            }

            let restingHat = try XCTUnwrap(atRest[.hat])
            XCTAssertGreaterThan(restingHat.onBody, restingHat.count * 8 / 100, shape.id)
            XCTAssertLessThan(restingHat.onBody, restingHat.count * 75 / 100, shape.id)
            for accessory in [AvatarAccessory.glasses, .bowTie] {
                let mark = try XCTUnwrap(atRest[accessory])
                XCTAssertGreaterThan(mark.onBody, mark.count * 95 / 100, "\(shape.id) \(accessory)")
            }

            for y in steps {
                for x in steps {
                    let label = "\(shape.id) looking at (\(x), \(y))"
                    let frame = frame(lookingAt: CGPoint(x: x, y: y))
                    let plain = try render(frame, accessories: [])
                    let face = try XCTUnwrap(frame.mounts).face.plane
                    let hat = try footprint(of: .hat, on: frame, plain: plain)
                    let glasses = try footprint(of: .glasses, on: frame, plain: plain)
                    let bowTie = try footprint(of: .bowTie, on: frame, plain: plain)

                    XCTAssertGreaterThan(hat.count, try XCTUnwrap(atRest[.hat]).count / 3, label)
                    XCTAssertGreaterThan(glasses.count, try XCTUnwrap(atRest[.glasses]).count / 2, label)
                    XCTAssertGreaterThan(bowTie.count, try XCTUnwrap(atRest[.bowTie]).count / 4, label)

                    XCTAssertLessThan(hat.center.y, face.ty - 12, label)
                    XCTAssertGreaterThan(bowTie.center.y, face.ty + 10, label)
                    XCTAssertEqual(glasses.center.x, face.tx, accuracy: 12, label)
                    XCTAssertEqual(glasses.center.y, face.ty, accuracy: 6, label)

                    if x != 0 {
                        var turning = [(AvatarAccessory.glasses, glasses), (.bowTie, bowTie)]
                        if shape.id == "cercle", y >= 0 { turning.append((.hat, hat)) }
                        for (accessory, mark) in turning {
                            let shift = mark.center.x - (try XCTUnwrap(atRest[accessory])).center.x
                            XCTAssertGreaterThan(shift * x, -2, "\(label) \(accessory)")
                        }
                    }
                }
            }

            let down = try XCTUnwrap(frame(lookingAt: CGPoint(x: 0, y: 1)).mounts).crown
            let up = try XCTUnwrap(frame(lookingAt: CGPoint(x: 0, y: -1)).mounts).crown
            XCTAssertGreaterThan(down.depth, 0.2, shape.id)
            XCTAssertLessThan(up.depth, 0.05, shape.id)
        }
    }

    func testEachContourSeatsItsAccessoriesOnItsOutline() throws {
        for shape in AvatarCatalog.shapeOptions where shape.id != "cercle" {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape.id
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0)
            let frame = engine.frame(atTime: 1.3)
            let mounts = try XCTUnwrap(frame.mounts)
            let fit = NativeBloubAccessoryFit.fit(for: shape.id)
            let outline = frame.bodyPath.boundingBoxOfPath

            XCTAssertTrue((0.5...1.2).contains(fit.hatScale), shape.id)
            XCTAssertTrue((0.6...1.2).contains(fit.tieScale), shape.id)
            XCTAssertLessThanOrEqual(abs(fit.hatTilt), 0.3, shape.id)

            let brim = CGPoint(x: mounts.crown.plane.tx, y: mounts.crown.plane.ty)
            XCTAssertTrue(frame.bodyPath.contains(CGPoint(x: brim.x, y: brim.y + 3)), "\(shape.id) brim at \(brim)")
            if shape.id != "robot" {
                XCTAssertLessThan(brim.y, outline.minY + NativeBloubAccessoryFit.crownHeight * mounts.crown.rise, shape.id)
            }
            XCTAssertLessThan(abs(mounts.crown.normal.dx), 0.35, shape.id)
            XCTAssertLessThan(mounts.crown.normal.dy, -0.9, shape.id)

            let half = NativeBloubAccessoryFit.tieHalfSize
            for corner in [CGPoint(x: -half.width, y: -half.height), CGPoint(x: half.width, y: -half.height),
                           CGPoint(x: -half.width, y: half.height), CGPoint(x: half.width, y: half.height)] {
                let point = CGPoint(x: corner.x * mounts.collar.scale * 0.9, y: corner.y * mounts.collar.scale * 0.9)
                    .applying(mounts.collar.plane)
                XCTAssertTrue(frame.bodyPath.contains(point), "\(shape.id) bow tie corner at \(point)")
            }
            let lensBottom = mounts.face.plane.ty + mounts.lensSize.height / 2
            XCTAssertGreaterThan(mounts.collar.plane.ty - half.height * mounts.collar.scale, lensBottom, shape.id)
        }
    }

    func testHatOcclusionMatchesADepthBuffer() throws {
        let side = Self.side, half = Double(side) / 2
        for shape in AvatarCatalog.shapeOptions {
          let steps: [CGFloat] = shape.id == "cercle" ? [-1, -0.5, 0, 0.5, 1] : [-1, 0, 1]
          for y in steps {
            for x in steps {
                var manifest = AvatarManifest.default
                manifest.bodyShape = shape.id
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: CGPoint(x: x, y: y), expression: .neutral, atTime: 0)
                let frame = engine.frame(atTime: 1.3)
                let crown = try XCTUnwrap(frame.mounts).crown
                let sphere = shape.id == "cercle"
                let radius = NativeBloubAccessoryFit.crownRadius * crown.scale
                let brim = NativeBloubAccessoryFit.brimRadius * crown.scale
                let height = NativeBloubAccessoryFit.crownHeight * crown.scale * crown.rise
                let reach = (100 * 100 - radius * radius).squareRoot()
                let plain = try render(frame, accessories: [])
                let decorated = try render(frame, accessories: [.hat])

                let n = SIMD3<Double>(Double(crown.normal.dx), Double(crown.normal.dy), crown.depth)
                let u = SIMD3<Double>(Double(crown.plane.a), Double(crown.plane.b), Double(crown.planeDepth.dx))
                let v = SIMD3<Double>(Double(crown.plane.c), Double(crown.plane.d), Double(crown.planeDepth.dy))
                let c = SIMD3<Double>(Double(crown.plane.tx), Double(crown.plane.ty), crown.anchorDepth)
                let head = c - n * reach
                func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }

                func hatDepth(_ px: Double, _ py: Double) -> Double? {
                    var nearest: Double?
                    func consider(_ z: Double, brim: Bool = false) {
                        let z = brim && !sphere && crown.depth >= 0 ? Double.greatestFiniteMagnitude : z
                        if z > (nearest ?? -.infinity) { nearest = z }
                    }
                    let thickness = NativeBloubAccessoryFit.brimThickness * crown.scale
                    for (lift, inner, outer) in [(0.0, radius, brim), (thickness, radius, brim), (height, 0.0, radius)]
                    where abs(n.z) > 1e-6 {
                        let centre = c + n * lift
                        let z = centre.z - (n.x * (px - centre.x) + n.y * (py - centre.y)) / n.z
                        let offset = SIMD3(px, py, z) - centre
                        let distance = hypot(dot(offset, u), dot(offset, v))
                        if distance >= inner, distance <= outer { consider(z, brim: lift < height) }
                    }
                    let w0 = SIMD3(px - c.x, py - c.y, -c.z)
                    for (r, tall) in [(radius, height), (brim, thickness)] {
                        let a = 1 - n.z * n.z
                        let b = 2 * (w0.z - dot(w0, n) * n.z)
                        let k = dot(w0, w0) - dot(w0, n) * dot(w0, n) - r * r
                        let discriminant = b * b - 4 * a * k
                        guard a > 1e-9, discriminant >= 0 else { continue }
                        for sign in [-1.0, 1.0] {
                            let z = (-b + sign * discriminant.squareRoot()) / (2 * a)
                            let lift = dot(SIMD3(px, py, z) - c, n)
                            if lift >= 0, lift <= tall { consider(z, brim: r == brim) }
                        }
                    }
                    return nearest
                }

                var expected = [Bool](repeating: false, count: side * side)
                var drawn = [Bool](repeating: false, count: side * side)
                let extent = brim + height + 4
                for row in 0..<side {
                    for column in 0..<side {
                        let px = Double(column) + 0.5 - half, py = Double(row) + 0.5 - half
                        let index = row * side + column
                        drawn[index] = decorated[index] != plain[index]
                        guard abs(px - c.x) <= extent, abs(py - c.y) <= extent else {
                            XCTAssertFalse(drawn[index], "\(shape.id) looking at (\(x), \(y))")
                            continue
                        }
                        guard let hat = hatDepth(px, py) else { continue }
                        let surface: Double
                        if sphere {
                            let fromCentre = (px - head.x) * (px - head.x) + (py - head.y) * (py - head.y)
                            surface = fromCentre < 100 * 100 ? head.z + (100 * 100 - fromCentre).squareRoot() : -.infinity
                        } else {
                            let slope = try XCTUnwrap(frame.mounts).bodySlope
                            surface = frame.bodyPath.contains(CGPoint(x: px, y: py))
                                ? c.z + Double(slope.dx) * (px - c.x) + Double(slope.dy) * (py - c.y) : -.infinity
                        }
                        expected[index] = hat > surface
                    }
                }
                var wrong = 0, area = 0
                var marks = [UInt8](repeating: 0, count: side * side)
                let rows = max(4, Int(c.y + half - extent) - 3)..<min(side - 4, Int(c.y + half + extent) + 4)
                let columns = max(4, Int(c.x + half - extent) - 3)..<min(side - 4, Int(c.x + half + extent) + 4)
                for row in rows {
                    for column in columns {
                        let index = row * side + column
                        if expected[index] { area += 1 }
                        guard drawn[index] != expected[index] else { continue }
                        var agrees = false
                        for dy in -2...2 { for dx in -2...2 where expected[(row + dy) * side + column + dx] == drawn[index] {
                            agrees = true
                        } }
                        if !agrees { wrong += 1; marks[index] = drawn[index] ? 1 : 2 }
                    }
                }
                if let directory = ProcessInfo.processInfo.environment["WATCHU_DEPTH_DUMP"] {
                    var text = "P3\n\(side) \(side)\n255\n"
                    for index in 0..<(side * side) {
                        let pixel = decorated[index]
                        switch marks[index] {
                        case 1: text += "255 0 0 "
                        case 2: text += "0 255 0 "
                        default: text += "\(pixel & 255) \((pixel >> 8) & 255) \((pixel >> 16) & 255) "
                        }
                    }
                    try text.write(toFile: "\(directory)/depth_\(shape.id)_\(x)_\(y).ppm", atomically: true, encoding: .utf8)
                    print("DEPTH \(shape.id) \(x) \(y) wrong=\(wrong) area=\(area)")
                }
                XCTAssertGreaterThan(area, 400, "\(shape.id) looking at (\(x), \(y))")
                XCTAssertLessThan(wrong, area / 12 + 4, "\(shape.id) looking at (\(x), \(y)): \(wrong) of \(area) pixels")
            }
          }
        }
    }

    func testSphereMountsAreRigidFramesOnItsSurface() throws {
        let steps: [CGFloat] = [-1, -0.5, 0, 0.5, 1]
        for y in steps {
            for x in steps {
                let label = "looking at (\(x), \(y))"
                let engine = NativeBloubEngine()
                engine.update(manifest: .default, gaze: CGPoint(x: x, y: y), expression: .neutral, atTime: 0)
                let mounts = try XCTUnwrap(engine.frame(atTime: 1.3).mounts)
                for (name, mount) in [("face", mounts.face), ("crown", mounts.crown), ("collar", mounts.collar)] {
                    let plane = mount.plane, normal = mount.normal
                    XCTAssertEqual(plane.a * plane.a + plane.c * plane.c + normal.dx * normal.dx, 1, accuracy: 0.01, "\(name) \(label)")
                    XCTAssertEqual(plane.b * plane.b + plane.d * plane.d + normal.dy * normal.dy, 1, accuracy: 0.01, "\(name) \(label)")
                    XCTAssertEqual(plane.a * plane.b + plane.c * plane.d + normal.dx * normal.dy, 0, accuracy: 0.01, "\(name) \(label)")
                    XCTAssertEqual(hypot(normal.dx, normal.dy), (1 - mount.depth * mount.depth).squareRoot(), accuracy: 0.01,
                                   "\(name) \(label)")
                }
                XCTAssertLessThan(mounts.crown.plane.ty, mounts.face.plane.ty, label)
                XCTAssertGreaterThan(mounts.collar.plane.ty, mounts.face.plane.ty, label)
            }
        }
    }

    func testAccessoriesDoNotMoveTheFaceOrEachOther() throws {
        let steps: [CGFloat] = [-1, 0, 1]
        for shape in AvatarCatalog.shapeOptions {
            for y in steps {
                for x in steps {
                    func frame(wearing accessories: [AvatarAccessory]) throws -> (NativeBloubFrame, NativeBloubMounts) {
                        var manifest = AvatarManifest.default
                        manifest.bodyShape = shape.id
                        manifest.accessories = accessories
                        let engine = NativeBloubEngine()
                        engine.update(manifest: manifest, gaze: CGPoint(x: x, y: y), expression: .neutral, atTime: 0)
                        let frame = engine.frame(atTime: 1.3)
                        return (frame, try XCTUnwrap(frame.mounts))
                    }
                    let label = "\(shape.id) looking at (\(x), \(y))"
                    let (bare, bareMounts) = try frame(wearing: [])
                    for accessories in [[AvatarAccessory.glasses], [.bowTie], [.hat], AvatarAccessory.allCases] {
                        let (worn, mounts) = try frame(wearing: accessories)
                        XCTAssertEqual(worn.eyes.map(\.transform), bare.eyes.map(\.transform), label)
                        XCTAssertEqual(mounts.collar.plane, bareMounts.collar.plane, label)
                        XCTAssertEqual(mounts.crown.plane, bareMounts.crown.plane, label)
                        XCTAssertEqual(mounts.face.plane, bareMounts.face.plane, label)
                    }
                }
            }
        }
    }

    func testBowTieStaysOnTheBodyUnderTheFace() throws {
        let steps: [CGFloat] = [-1, -0.5, 0, 0.5, 1]
        let half = NativeBloubAccessoryFit.tieHalfSize
        for shape in AvatarCatalog.shapeOptions {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape.id
            for y in steps {
                for x in steps {
                    let label = "\(shape.id) looking at (\(x), \(y))"
                    let engine = NativeBloubEngine()
                    engine.update(manifest: manifest, gaze: CGPoint(x: x, y: y), expression: .neutral, atTime: 0)
                    let frame = engine.frame(atTime: 1.3)
                    let mounts = try XCTUnwrap(frame.mounts)
                    let collar = mounts.collar, face = mounts.face
                    XCTAssertGreaterThan(collar.plane.ty, face.plane.ty, label)
                    if x != 0 {
                        XCTAssertGreaterThan(collar.plane.tx * x, -2, label)
                    }
                    guard shape.id != "cercle" else { continue }
                    for corner in [CGPoint(x: -half.width, y: -half.height), CGPoint(x: half.width, y: -half.height),
                                   CGPoint(x: -half.width, y: half.height), CGPoint(x: half.width, y: half.height)] {
                        let point = CGPoint(x: corner.x * collar.scale * 0.9, y: corner.y * collar.scale * 0.9)
                            .applying(collar.plane)
                        XCTAssertTrue(frame.bodyPath.contains(point), "\(label) bow tie corner at \(point)")
                    }
                }
            }
        }
    }

    func testGlassesKeepTheirShapeThroughEveryExpressionAndAngle() throws {
        for shape in AvatarCatalog.shapeOptions {
            for rest in AvatarCatalog.legacyRestExpressions.sorted() {
                var manifest = AvatarManifest.default
                manifest.bodyShape = shape.id
                manifest.restExpression = rest
                func mounts(_ expression: EyeExpression, gaze: CGPoint = .zero) throws -> (NativeBloubFrame, NativeBloubMounts) {
                    let engine = NativeBloubEngine()
                    engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0)
                    engine.update(manifest: manifest, gaze: gaze, expression: expression, atTime: 2)
                    let frame = engine.frame(atTime: 3.3)
                    return (frame, try XCTUnwrap(frame.mounts))
                }
                let (resting, atRest) = try mounts(.neutral)
                let label = "\(shape.id) \(rest)"
                for expression in EyeExpression.allCases {
                    XCTAssertEqual(try mounts(expression).1.lensSize, atRest.lensSize, "\(label) \(expression)")
                }
                for gaze in [CGPoint(x: 1, y: 0), CGPoint(x: -1, y: -1), CGPoint(x: 0, y: 1)] {
                    XCTAssertEqual(try mounts(.neutral, gaze: gaze).1.lensSize, atRest.lensSize, "\(label) \(gaze)")
                }
                XCTAssertEqual(resting.eyes.count, 2, label)
                for (eye, centre) in zip(resting.eyes, atRest.lensCentres) {
                    let middle = CGPoint.zero.applying(eye.transform)
                    XCTAssertEqual(middle.x, centre.x, accuracy: atRest.lensSize.width / 4, label)
                    XCTAssertEqual(middle.y, centre.y, accuracy: atRest.lensSize.height / 4, label)
                }
            }
        }
    }

    func testGlassesAreNotCutByTheOutline() throws {
        for shape in AvatarCatalog.shapeOptions {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape.id
            func frame(lookingAt gaze: CGPoint) -> NativeBloubFrame {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
                return engine.frame(atTime: 1.3)
            }
            let resting = frame(lookingAt: .zero)
            let atRest = try footprint(of: .glasses, on: resting, plain: try render(resting, accessories: []))
            for gaze in [CGPoint(x: 1, y: -1), CGPoint(x: -1, y: -1), CGPoint(x: 1, y: 1), CGPoint(x: -1, y: 1)] {
                let turned = frame(lookingAt: gaze)
                let mark = try footprint(of: .glasses, on: turned, plain: try render(turned, accessories: []))
                XCTAssertGreaterThan(mark.count, atRest.count * 55 / 100, "\(shape.id) looking at \(gaze)")
            }
        }
    }

    func testHatStaysInsideTheViewAndIsPartOfTheCharacter() throws {
        for shape in AvatarCatalog.shapeOptions {
            var manifest = AvatarManifest.default
            manifest.bodyShape = shape.id
            for y in stride(from: -1.0, through: 1.0, by: 0.25) {
                for x in stride(from: -1.0, through: 1.0, by: 0.25) {
                    let label = "\(shape.id) looking at (\(x), \(y))"
                    let engine = NativeBloubEngine()
                    engine.update(manifest: manifest, gaze: CGPoint(x: x, y: y), expression: .neutral, atTime: 0)
                    let frame = engine.frame(atTime: 1.3)
                    let pieces = NativeAvatarAccessories.headwearSilhouette([.hat], frame: frame)
                    XCTAssertFalse(pieces.isEmpty, label)
                    for piece in pieces {
                        let box = piece.boundingBoxOfPath
                        XCTAssertGreaterThan(box.minY, -126, label)
                        XCTAssertLessThan(max(abs(box.minX), abs(box.maxX)), 126, label)
                    }
                    let crown = try XCTUnwrap(frame.mounts).crown
                    let lift = NativeBloubAccessoryFit.crownHeight * crown.scale * crown.rise * 0.8
                    let middle = CGPoint(x: crown.plane.tx + crown.normal.dx * lift, y: crown.plane.ty + crown.normal.dy * lift)
                    XCTAssertTrue(pieces.contains { $0.contains(middle) }, label)
                }
            }
            XCTAssertTrue(NativeAvatarAccessories.headwearSilhouette([.glasses, .bowTie], frame: NativeBloubEngine().frame(atTime: 1)).isEmpty)
        }
    }

    func testAccessoryColoursComeFromTheScheme() throws {
        func rgb(_ hex: String) -> CGColor {
            let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
            return CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        }
        func hex(_ color: CGColor) -> String {
            let parts = color.components ?? []
            return "#" + parts.prefix(3).map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
        }
        let onDark = NativeAvatarAccessories.Palette(body: rgb("#677498"), eye: rgb("#F2EDFF"), background: rgb("#000000"))
        XCTAssertEqual(hex(onDark.hatWall), "#9BA3BB")
        XCTAssertEqual(hex(onDark.hatTop), "#AFB6C9")
        XCTAssertEqual(hex(onDark.hatUnder), "#6F7687")
        XCTAssertEqual(hex(onDark.hatLining), "#545865")
        XCTAssertEqual(hex(onDark.hatBand), "#F2EDFF")
        XCTAssertEqual(hex(onDark.frame), "#2B3140")
        XCTAssertEqual(hex(onDark.frameBack), "#1E222D")
        XCTAssertEqual(hex(onDark.tie), "#F2EDFF")
        XCTAssertEqual(hex(onDark.tieShade), "#ADB1CC")
        XCTAssertEqual(hex(onDark.tieKnot), "#CECEE4")
        XCTAssertEqual(onDark.lens.alpha, 0.16, accuracy: 0.001)

        let unknown = NativeAvatarAccessories.Palette(body: rgb("#677498"), eye: rgb("#F2EDFF"))
        XCTAssertEqual(hex(unknown.hatWall), hex(onDark.hatWall))

        let onLight = NativeAvatarAccessories.Palette(body: rgb("#16161A"), eye: rgb("#F4F4F6"), background: rgb("#D9DCE3"))
        XCTAssertEqual(hex(onLight.hatWall), "#0D0D0F")
        XCTAssertEqual(hex(onLight.frame), "#8B8B8D")
    }
}
