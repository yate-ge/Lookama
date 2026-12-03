import CoreGraphics
import XCTest
@testable import WatchU

final class BodyShapeTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private func manifest(_ shape: String) -> AvatarManifest {
        var manifest = AvatarManifest.default
        manifest.bodyShape = shape
        manifest.glow = nil
        return manifest
    }

    func testTheHeapIsTwoSmoothTiers() {
        let radii = NativeBloubGeometry.radii(for: "caca"), n = radii.count
        func degrees(_ i: Int) -> Double { Double(i) / Double(n) * 360 }
        let awayFromTip = radii.indices.filter { abs(degrees($0) - 270) > 25 }
        let bends = awayFromTip.map { abs(radii[($0 + 1) % n] - 2 * radii[$0] + radii[($0 - 1 + n) % n]) }
        XCTAssertLessThan(bends.max() ?? 1, 0.03)
        let dips = radii.indices.filter { radii[$0] < radii[($0 - 1 + n) % n] && radii[$0] < radii[($0 + 1) % n] }
        XCTAssertEqual(dips.filter { (180..<245).contains(degrees($0)) }.count, 1, "left seam")
        XCTAssertEqual(dips.filter { (295..<360).contains(degrees($0)) }.count, 1, "right seam")
    }

    func testTheCatalogueOffersThem() {
        let ids = AvatarCatalog.shapeOptions.map(\.id)
        XCTAssertEqual(ids.count, 10)
        XCTAssertTrue(ids.contains("caca"))
        XCTAssertTrue(ids.contains("robot"))
        for id in ["caca", "robot"] {
            XCTAssertNoThrow(try AvatarPackLoader.validate(manifest(id)))
            XCTAssertEqual(NativeBloubGeometry.radii(for: id).count, NativeBloubGeometry.profileSamples)
            XCTAssertTrue(NativeBloubGeometry.radii(for: id).allSatisfy { $0 > 0.3 && $0 < 1.2 }, id)
        }
    }

    func testNoBodyCarriesPatches() {
        for shape in AvatarCatalog.shapeOptions {
            let frame = NativeBloubFrame.atRest(manifest(shape.id))
            XCTAssertTrue(frame.bodyMarks.isEmpty, shape.id)
            XCTAssertEqual(frame.faceShade, 0, shape.id)
        }
    }

    private func width(of path: CGPath, at y: CGFloat) -> CGFloat {
        let box = path.boundingBoxOfPath
        let inside = stride(from: box.minX, through: box.maxX, by: 0.25).filter { path.contains(CGPoint(x: $0, y: y)) }
        return (inside.max() ?? 0) - (inside.min() ?? 0)
    }

    func testTheRobotsAntennaIsPartOfItsOutline() throws {
        let head = NativeBloubGeometry.radii(for: "robot")
        let headTop = head[head.count * 3 / 4] * 100
        for gaze in [CGPoint.zero, CGPoint(x: -1, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: -1), CGPoint(x: 0, y: 1)] {
            let frame = NativeBloubFrame.atRest(manifest("robot"), gaze: gaze)
            let top = frame.bodyPath.boundingBoxOfPath.minY
            XCTAssertLessThan(top, -headTop - 20, "the antenna stands above the head looking \(gaze)")
            guard gaze == .zero else { continue }
            let ball = width(of: frame.bodyPath, at: top + 8), stalk = width(of: frame.bodyPath, at: top + 30)
            XCTAssertGreaterThan(ball, stalk * 2, "a ball wider than its stalk")
            XCTAssertGreaterThan(stalk, 4)
            if NativeBloubGeometry.RobotDesign.current.antenna.bend > 0 {
                let box = frame.bodyPath.boundingBoxOfPath
                let inside = stride(from: box.minX, through: box.maxX, by: 0.25).filter { frame.bodyPath.contains(CGPoint(x: $0, y: top + 8)) }
                XCTAssertGreaterThan(((inside.min() ?? 0) + (inside.max() ?? 0)) / 2, 5, "the stalk bends to the right")
            }
        }
        for gaze in [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1)] {
            let frame = NativeBloubFrame.atRest(manifest("robot"), gaze: gaze)
            for eye in frame.eyes where eye.paint == .eye {
                let centre = CGPoint.zero.applying(eye.transform)
                XCTAssertGreaterThan(centre.y, -headTop + 15, "looking \(gaze)")
                XCTAssertLessThan(abs(centre.x), 75, "looking \(gaze)")
            }
        }
    }

    func testTheAntennaGrowsAndSinksWithTheShape() {
        func top(_ engine: NativeBloubEngine, _ time: Double) -> CGFloat { engine.frame(atTime: time).bodyPath.boundingBoxOfPath.minY }
        let engine = NativeBloubEngine()
        engine.update(manifest: manifest("cercle"), gaze: .zero, expression: .neutral, atTime: 0)
        let circle = top(engine, 0.9)
        engine.update(manifest: manifest("robot"), gaze: .zero, expression: .neutral, atTime: 1)
        let arriving = top(engine, 1.2), arrived = top(engine, 2)
        XCTAssertLessThan(arrived, arriving - 10)
        engine.update(manifest: manifest("cercle"), gaze: .zero, expression: .neutral, atTime: 3)
        for time in stride(from: 3.0, through: 3.5, by: 0.02) {
            XCTAssertGreaterThanOrEqual(top(engine, time), arrived - 1, "no taller than the robot at \(time)")
        }
        XCTAssertEqual(top(engine, 3.4), circle, accuracy: 3, "gone")
    }

    func testTheRobotsSafeAreaHoldsItsAntenna() {
        var robot = manifest("robot")
        robot.accessories = [.glasses, .bowTie]
        let safe = AvatarComposition.footprint(of: robot).safe
        for expression in EyeExpression.allCases {
            for gaze in [CGPoint(x: -1, y: -1), CGPoint(x: 0, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 0), .zero,
                         CGPoint(x: 1, y: 0), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1)] {
                let engine = NativeBloubEngine()
                engine.update(manifest: robot, gaze: gaze, expression: .neutral, atTime: 0)
                engine.update(manifest: robot, gaze: gaze, expression: expression, atTime: 1)
                for time in stride(from: 1.0, through: 5, by: 0.5) {
                    let body = engine.frame(atTime: time).bodyPath.boundingBoxOfPath
                    XCTAssertTrue(safe.contains(body), "\(expression) looking \(gaze): \(body) outside \(safe)")
                }
            }
        }
    }

    func testTheHeapsEyesKeepAGap() throws {
        func points(_ path: CGPath) -> [CGPoint] {
            var out: [CGPoint] = []
            path.flattened(threshold: 0.3).applyWithBlock { element in
                if element.pointee.type == .moveToPoint || element.pointee.type == .addLineToPoint { out.append(element.pointee.points[0]) }
            }
            return out
        }
        for shape in EyeShape.allCases where !shape.isSingle {
            for expression in EyeExpression.allCases where expression != .wide {
                for gaze in [CGPoint.zero, CGPoint(x: -1, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: -1), CGPoint(x: 0, y: 1),
                             CGPoint(x: -0.8, y: -0.8), CGPoint(x: 0.8, y: -0.8), CGPoint(x: -0.8, y: 0.8), CGPoint(x: 0.8, y: 0.8)] {
                    var heap = manifest("caca")
                    heap.eyes = AvatarEyes(shape: shape)
                    let engine = NativeBloubEngine()
                    engine.update(manifest: heap, gaze: gaze, expression: .neutral, atTime: 0)
                    engine.update(manifest: heap, gaze: gaze, expression: expression, atTime: 1)
                    let frame = engine.frame(atTime: 5)
                    let pair = frame.eyes.filter { $0.paint == .eye }.prefix(2).map { eye -> CGPath in
                        var transform = eye.transform
                        return eye.path.copy(using: &transform) ?? eye.path
                    }
                    guard pair.count == 2 else { continue }
                    let tag = "\(shape) \(expression) looking \(gaze)"
                    let (a, b) = (points(pair[0]), points(pair[1]))
                    let gap = a.flatMap { p in b.map { hypot(p.x - $0.x, p.y - $0.y) } }.min() ?? 0
                    XCTAssertFalse(b.contains { pair[0].contains($0) }, "\(tag): the eyes overlap")
                    XCTAssertGreaterThan(gap, 3, tag)
                    XCTAssertTrue((a + b).allSatisfy { frame.bodyPath.contains($0) }, "\(tag): an eye leaves the outline")
                }
            }
        }
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_BODY_SHEET"] else {
            throw XCTSkip("Set WATCHU_BODY_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let size = CGSize(width: 220, height: 190), at = AvatarPlacement(scale: 0.9, position: AvatarPosition(x: 0, y: 0.2))
        func add(_ shape: String, expression: EyeExpression? = nil, _ edit: (inout AvatarManifest) -> Void = { _ in }) {
            var scheme = manifest(shape)
            edit(&scheme)
            cells.append(.init(manifest: scheme, placement: at, size: size, expression: expression))
        }
        for shape in AvatarCatalog.shapeOptions { add(shape.id) }
        for shape in ["caca", "robot"] {
            add(shape) { $0.bodyColor = shape == "caca" ? "#8B5E3C" : "#A3A3A3"; $0.eyeColor = shape == "caca" ? "#F1EFE9" : "#3ECF8E" }
            add(shape) { $0.bodyColor = "#E152B0"; $0.eyeColor = "#FFFFFF"; $0.eyes = AvatarEyes(shape: .round, pupils: true); $0.mouth = .smile }
            add(shape) { $0.bodyColor = "#F0B429"; $0.eyeColor = "#0A0A0C"; $0.backgroundColor = "#F1EFE9"; $0.wear(.sunglasses, in: .eyewear); $0.mouth = .line }
            add(shape) { $0.wear(.antenna, in: .head); $0.wear(.bowTie, in: .neck); $0.eyes = AvatarEyes(shape: .square); $0.mouth = .line }
            add(shape) { $0.wear(.hat, in: .head); $0.wear(.glasses, in: .eyewear) }
            add(shape) { $0.wear(.beanie, in: .head); $0.wear(.necklace, in: .neck); $0.nose = .dot; $0.mouth = .cat }
            add(shape) { $0.wear(.douli, in: .head); $0.eyes = AvatarEyes(shape: .single) }
            for mood in [EyeExpression.squint, .wide, .sleeping] { add(shape, expression: mood) { $0.mouth = .smile } }
        }
        try StageSheet.draw(cells, columns: 10, to: output, marksSafeArea: true)
    }
}
