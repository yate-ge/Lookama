import CoreGraphics
import XCTest
@testable import WatchU

final class AvatarFaceTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private var blob: AvatarManifest { var manifest = AvatarManifest.default; manifest.glow = nil; return manifest }
    private var twoEyes: AvatarManifest { AvatarManifest.starter(.twoEyes) }
    private var bust: AvatarManifest { AvatarManifest.starter(.bust) }

    private func pieces(_ manifest: AvatarManifest, _ paint: NativeBloubEye.Paint, expression: EyeExpression? = nil) -> [CGRect] {
        let frame: NativeBloubFrame
        if let expression {
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
            engine.update(manifest: manifest, gaze: .zero, expression: expression, atTime: 1)
            frame = engine.frame(atTime: 5)
        } else {
            frame = NativeBloubFrame.atRest(manifest)
        }
        return frame.eyes.filter { $0.paint == paint }.map { $0.path.boundingBoxOfPath.applying($0.transform) }
    }

    func testASchemeWithoutThemHasNeither() {
        for manifest in [blob, twoEyes] {
            XCTAssertTrue(pieces(manifest, .nose).isEmpty)
            XCTAssertTrue(pieces(manifest, .mouth).isEmpty)
        }
        XCTAssertEqual(bust.mouthStyle, .line, "a drawn Bust comes with its mouth")
        XCTAssertNil(NativeBloubFrame.atRest(bust).bust?.nose)
    }

    func testAddingThemNeverMovesTheEyes() {
        for base in [blob, twoEyes] {
            var full = base
            full.nose = .snout; full.mouth = .smile
            XCTAssertEqual(pieces(base, .eye), pieces(full, .eye), "\(base.avatarType)")
        }
        var full = bust
        full.nose = .dot; full.mouth = .cat
        XCTAssertEqual(NativeBloubFrame.atRest(bust).bust?.eyes.map(\.boundingBoxOfPath),
                       NativeBloubFrame.atRest(full).bust?.eyes.map(\.boundingBoxOfPath))
    }

    func testTheyHangBelowTheEyesNoseAboveMouth() {
        for base in [blob, twoEyes] {
            for nose in NoseStyle.choices {
                for mouth in MouthStyle.choices {
                    var manifest = base
                    manifest.nose = nose; manifest.mouth = mouth
                    let eyes = pieces(manifest, .eye).reduce(CGRect.null) { $0.union($1) }
                    let drawnNose = pieces(manifest, .nose)[0], drawnMouth = pieces(manifest, .mouth)[0]
                    XCTAssertGreaterThan(drawnNose.midY, eyes.midY, "\(base.avatarType) \(nose)")
                    XCTAssertGreaterThan(drawnMouth.midY, drawnNose.midY, "\(base.avatarType) \(nose) \(mouth)")
                    XCTAssertFalse(drawnMouth.intersects(drawnNose), "\(base.avatarType) \(nose) \(mouth)")
                    XCTAssertEqual(drawnNose.midX, eyes.midX, accuracy: 4, "\(base.avatarType) \(nose)")
                }
            }
        }
    }

    func testOnlyTheSnoutHasNostrils() {
        for nose in NoseStyle.choices {
            var manifest = blob
            manifest.nose = nose
            XCTAssertEqual(pieces(manifest, .nostrils).count, nose == .snout ? 1 : 0, "\(nose)")
        }
    }

    func testTheMouthFollowsTheExpression() {
        XCTAssertEqual(MouthStyle.smile.shown(for: .squint), .open)
        XCTAssertEqual(MouthStyle.smile.shown(for: .wide), .round)
        XCTAssertEqual(MouthStyle.cat.shown(for: .sleeping), .line)
        XCTAssertEqual(MouthStyle.cat.shown(for: .relaxed), .cat)
        XCTAssertEqual(MouthStyle.none.shown(for: .squint), MouthStyle.none, "no mouth, none grows")

        var manifest = blob
        manifest.mouth = .smile
        let rest = pieces(manifest, .mouth, expression: .relaxed)[0]
        XCTAssertGreaterThan(pieces(manifest, .mouth, expression: .squint)[0].height, rest.height, "open when pleased")
        XCTAssertLessThan(pieces(manifest, .mouth, expression: .sleeping)[0].height, rest.height, "a line when asleep")
        XCTAssertTrue(pieces(blob, .mouth, expression: .squint).isEmpty)
    }

    func testABustKeepsItsOwnMouthUnlessGivenAnother() throws {
        func mouth(_ manifest: AvatarManifest, _ expression: EyeExpression) throws -> CGRect {
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
            engine.update(manifest: manifest, gaze: .zero, expression: expression, atTime: 1)
            return try XCTUnwrap(engine.frame(atTime: 5).bust).mouth.boundingBoxOfPath
        }
        var gone = bust
        gone.mouth = MouthStyle.none
        XCTAssertTrue(try mouth(gone, .relaxed).isNull || mouth(gone, .relaxed).isEmpty)
        var cat = bust
        cat.mouth = .cat
        XCTAssertGreaterThan(try mouth(cat, .relaxed).height, try mouth(bust, .relaxed).height)
        XCTAssertGreaterThan(try mouth(cat, .squint).height, try mouth(cat, .relaxed).height)
    }

    func testTheyStayInsideTheSafeAreaAndOffTheEyesRule() {
        for base in [blob, twoEyes] {
            var manifest = base
            manifest.nose = .snout; manifest.mouth = .open
            let footprint = AvatarComposition.footprint(of: manifest)
            for box in pieces(manifest, .nose) + pieces(manifest, .mouth) {
                XCTAssertTrue(footprint.safe.insetBy(dx: -0.5, dy: -0.5).contains(box), "\(base.avatarType): \(box) outside \(footprint.safe)")
            }
            XCTAssertEqual(footprint.eyes, AvatarComposition.footprint(of: base).eyes, "only the eyes have to stay on screen")
        }
    }

    func testUnknownNamesAreRefused() {
        XCTAssertThrowsError(try JSONDecoder().decode(NoseStyle.self, from: Data(#""beak""#.utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(MouthStyle.self, from: Data(#""grin""#.utf8)))
        XCTAssertEqual(try JSONDecoder().decode(MouthStyle.self, from: Data(#""cat""#.utf8)), .cat)
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_FACE_SHEET"] else {
            throw XCTSkip("Set WATCHU_FACE_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let bases: [(AvatarManifest, AvatarPlacement)] = [
            (blob, AvatarPlacement(scale: 1.1, position: .center)),
            (twoEyes, AvatarPlacement(scale: 0.8, position: .center)),
            (bust, AvatarPlacement(scale: 1.2, position: AvatarPosition(x: 0, y: 0.3)))
        ]
        let size = CGSize(width: 200, height: 150)
        for (base, placement) in bases {
            for nose in NoseStyle.choices {
                var manifest = base; manifest.nose = nose; manifest.mouth = .smile
                cells.append(.init(manifest: manifest, placement: placement, size: size))
            }
            var single = base; single.eyes = AvatarEyes(shape: .single); single.nose = .dot; single.mouth = .smile
            cells.append(.init(manifest: single, placement: placement, size: size))
            for mouth in MouthStyle.choices {
                var manifest = base; manifest.mouth = mouth
                cells.append(.init(manifest: manifest, placement: placement, size: size))
            }
            for mood in [EyeExpression.relaxed, .squint, .wide, .drowsy, .sleeping] {
                var manifest = base; manifest.mouth = .smile; manifest.nose = .dot
                cells.append(.init(manifest: manifest, placement: placement, size: size, expression: mood))
            }
        }
        var light = blob; light.bodyColor = "#F0B429"; light.eyeColor = "#0A0A0C"; light.backgroundColor = "#F1EFE9"; light.nose = .snout; light.mouth = .cat
        cells.append(.init(manifest: light, placement: bases[0].1, size: size))
        var dark = blob; dark.bodyColor = "#0A0A0C"; dark.eyeColor = "#F0B429"; dark.nose = .triangle; dark.mouth = .open
        cells.append(.init(manifest: dark, placement: bases[0].1, size: size))
        var worn = blob; worn.accessories = [.glasses, .hat, .bowTie]; worn.nose = .dot; worn.mouth = .smile
        cells.append(.init(manifest: worn, placement: bases[0].1, size: size))
        try StageSheet.draw(cells, columns: 5, to: output)
    }
}
