import CoreGraphics
import XCTest
@testable import WatchU

final class AvatarEyesTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private var blob: AvatarManifest { var manifest = AvatarManifest.default; manifest.glow = nil; return manifest }
    private var twoEyes: AvatarManifest { AvatarManifest.starter(.twoEyes) }
    private var bust: AvatarManifest { AvatarManifest.starter(.bust) }

    private func with(_ manifest: AvatarManifest, _ edit: (inout AvatarEyes) -> Void) -> AvatarManifest {
        var manifest = manifest
        var eyes = manifest.eyes ?? AvatarEyes()
        edit(&eyes)
        manifest.eyes = eyes
        return manifest
    }

    private func boxes(_ manifest: AvatarManifest, paint: NativeBloubEye.Paint = .eye) -> [CGRect] {
        NativeBloubFrame.atRest(manifest).eyes.filter { $0.paint == paint }.map { $0.path.boundingBoxOfPath.applying($0.transform) }
    }

    func testEveryShapeStaysInsideItsBox() {
        let box = CGRect(x: 10, y: 20, width: 60, height: 60)
        for shape in EyeShape.allCases {
            let drawn = shape.path(in: box).boundingBoxOfPath
            XCTAssertTrue(box.insetBy(dx: -0.01, dy: -0.01).contains(drawn), "\(shape)")
            XCTAssertEqual(drawn.midX, box.midX, accuracy: 0.01, "\(shape) is centred")
            let covered = shape.extent(in: box)
            XCTAssertEqual(drawn.minY, covered.minY, accuracy: 0.6, "\(shape)")
            XCTAssertEqual(drawn.width, covered.width, accuracy: 0.6, "\(shape)")
        }
    }

    func testASchemeWithoutEyesKeepsItsTypesOwn() {
        XCTAssertEqual(boxes(blob), boxes(with(blob) { $0.shape = .round }))
        XCTAssertEqual(boxes(twoEyes), boxes(with(twoEyes) { $0.shape = .round }))
        let plain = NativeBloubFrame.atRest(bust).bust, round = NativeBloubFrame.atRest(with(bust) { $0.shape = .round }).bust
        XCTAssertEqual(plain?.eyes.map(\.boundingBoxOfPath), round?.eyes.map(\.boundingBoxOfPath))
    }

    func testChangingTheShapeNeverMovesTheEyes() {
        let reference = boxes(blob)
        for shape in EyeShape.allCases where !shape.isSingle {
            let drawn = boxes(with(blob) { $0.shape = shape })
            XCTAssertEqual(drawn.count, shape.linksEyes ? 3 : 2, "\(shape)")
            for (a, b) in zip(reference, drawn) {
                XCTAssertEqual(a.midX, b.midX, accuracy: 0.6, "\(shape)")
                XCTAssertLessThanOrEqual(b.height, a.height + 0.01, "\(shape) is no taller than the round eye")
            }
        }
    }

    func testASingleEyeSitsInTheMiddleAndIsLarger() {
        let pair = boxes(with(blob) { $0.shape = .round }), single = boxes(with(blob) { $0.shape = .single })
        XCTAssertEqual(single.count, 1)
        XCTAssertEqual(single[0].midX, (pair[0].midX + pair[1].midX) / 2, accuracy: 1.5)
        XCTAssertEqual(single[0].height, pair[0].height * AvatarEyes.singleScale, accuracy: 1.5)

        XCTAssertEqual(boxes(with(twoEyes) { $0.shape = .single }).count, 1)
        XCTAssertEqual(TwoEyesEngine.pairSize(eyeSize: 1, spacing: 1.3, single: true).width, 96 * AvatarEyes.singleScale)
        XCTAssertEqual(NativeBloubFrame.atRest(with(bust) { $0.shape = .single }).bust?.eyes.count, 2, "a Bust has no single eye: it keeps its pair")
    }

    func testASingleEyeWearsASingleLens() {
        var manifest = with(blob) { $0.shape = .single }
        manifest.accessories = [.glasses]
        let frame = NativeBloubFrame.atRest(manifest)
        XCTAssertEqual(frame.mounts?.lensCentres.count, 1)
        let eye = boxes(manifest)[0]
        XCTAssertEqual(frame.mounts?.lensCentres[0].x ?? 0, eye.midX, accuracy: 2)
        manifest.eyes?.shape = .round
        XCTAssertEqual(NativeBloubFrame.atRest(manifest).mounts?.lensCentres.count, 2)
    }

    func testExpressionsNeverBlowAnEyeUp() {
        func height(_ shape: EyeShape, _ expression: EyeExpression) -> CGFloat {
            let manifest = with(blob) { $0.shape = shape }
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
            engine.update(manifest: manifest, gaze: .zero, expression: expression, atTime: 1)
            let eye = engine.frame(atTime: 5).eyes[0]
            return max(eye.path.boundingBoxOfPath.width, eye.path.boundingBoxOfPath.height)
        }
        for shape in EyeShape.allCases {
            let rest = height(shape, .relaxed)
            XCTAssertLessThan(height(shape, .wide), rest * 2.2, "\(shape)")
            XCTAssertGreaterThan(height(shape, .squint), rest * 0.45, "\(shape)")
        }
    }

    func testPupilsThatCannotBeSeenAreFlaggedOnEveryType() {
        var pale = with(blob) { $0.pupils = true; $0.shape = .round }
        pale.eyeColor = "#FFFFFF"; pale.backgroundColor = "#F1EFE9"
        XCTAssertTrue(pale.pupilsHardToSee)
        pale.eyes?.pupils = false
        XCTAssertFalse(pale.pupilsHardToSee, "no pupils, nothing to miss")
        var bust = AvatarManifest.starter(.bust)
        XCTAssertFalse(bust.pupilsHardToSee)
        bust.eyeColor = "#FFFFFF"; bust.backgroundColor = "#F1EFE9"
        XCTAssertTrue(bust.pupilsHardToSee)
    }

    func testPupilsAreBackgroundColouredAndInsideTheirEyes() {
        XCTAssertTrue(boxes(blob, paint: .background).isEmpty, "the Sprite eyes have none unless asked")
        for shape in EyeShape.allCases {
            let manifest = with(blob) { $0.shape = shape; $0.pupils = true }
            let eyes = boxes(manifest), pupils = boxes(manifest, paint: .background)
            XCTAssertEqual(pupils.count, shape.holdsPupil ? eyes.count : 0, "\(shape)")
            for (eye, pupil) in zip(eyes, pupils) {
                XCTAssertTrue(eye.insetBy(dx: -0.5, dy: -0.5).contains(pupil), "\(shape)")
            }
        }
    }

    func testLashesAndBrowsAreExtraPiecesAboveTheEye() {
        let plain = boxes(blob)
        for lashes in EyeLashes.allCases {
            let drawn = boxes(with(blob) { $0.lashes = lashes })
            XCTAssertEqual(drawn.count, 4, "\(lashes)")
            XCTAssertLessThan(drawn[1].minY, plain[0].minY, "\(lashes) rise above the eye")
        }
        for brows in EyeBrows.allCases {
            let drawn = boxes(with(blob) { $0.brows = brows })
            XCTAssertEqual(drawn.count, 4, "\(brows)")
            XCTAssertLessThan(drawn[1].maxY, plain[0].minY + 1, "\(brows) sit clear of the eye")
        }
        XCTAssertEqual(boxes(with(twoEyes) { $0.brows = .arched }).count, 4)
        XCTAssertEqual(NativeBloubFrame.atRest(with(bust) { $0.lashes = .three; $0.brows = .thick }).bust?.marks.count, 4)
    }

    func testBrowsStayInEveryStateAndOffTheEye() {
        for base in [blob, twoEyes, bust] + BustCharacter.all.map(AvatarManifest.figureSample) {
            for shape in EyeShape.offered(for: base.avatarType) {
                for brows in EyeBrows.allCases {
                    for expression in [EyeExpression.relaxed, .wide, .squint, .drowsy, .sleeping, .bored, .annoyed, .dizzy] {
                        for time in expression == .dizzy ? [6.0, 6.2, 6.4, 6.6] : [6.0] {
                            func drawn(_ manifest: AvatarManifest) -> [CGPath] {
                                let engine = NativeBloubEngine()
                                engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                                engine.update(manifest: manifest, gaze: .zero, expression: expression, atTime: 1)
                                let frame = engine.frame(atTime: time)
                                if let bust = frame.bust { return bust.eyes + bust.marks }
                                return frame.eyes.filter { $0.paint != .background }.map { eye in
                                    var move = eye.transform
                                    return eye.path.copy(using: &move) ?? eye.path
                                }
                            }
                            let plain = drawn(with(base) { $0.shape = shape; $0.lashes = nil; $0.brows = nil })
                            let all = drawn(with(base) { $0.shape = shape; $0.lashes = nil; $0.brows = brows })
                            let label = "\(base.avatarType) \(shape) \(brows) \(expression)"
                            XCTAssertEqual(all.count - plain.count, shape == .single ? 1 : 2, label)
                            let plainBoxes = plain.map(\.boundingBoxOfPath)
                            let marks = all.filter { !plainBoxes.contains($0.boundingBoxOfPath) }
                            for mark in marks where !mark.boundingBoxOfPath.isNull {
                                for eye in plain {
                                    XCTAssertTrue(mark.intersection(eye).boundingBoxOfPath.isNull, label)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func testTheThickBrowKeepsTheNameTheFlatOneWasSavedUnder() throws {
        let decoded = try JSONDecoder().decode(AvatarEyes.self, from: Data(#"{"brows":"flat"}"#.utf8))
        XCTAssertEqual(decoded.brows, .thick)
        XCTAssertTrue(String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self).contains(#""brows":"flat""#))
        XCTAssertEqual(EyeBrows.allCases.map(\.rawValue), ["flat", "arched", "dot"])
    }

    func testEverythingStaysInsideTheSafeArea() {
        for base in [blob, twoEyes] {
            for shape in EyeShape.allCases {
                for pupils in [false, true] {
                    let manifest = with(base) { $0.shape = shape; $0.pupils = pupils; $0.lashes = .flick }
                    for brows in EyeBrows.allCases {
                        let manifest = with(manifest) { $0.brows = brows }
                        let safe = AvatarComposition.footprint(of: manifest).safe
                        for box in boxes(manifest) {
                            XCTAssertTrue(safe.insetBy(dx: -0.5, dy: -0.5).contains(box), "\(manifest.avatarType) \(shape) \(brows) pupils \(pupils): \(box) outside \(safe)")
                        }
                    }
                }
            }
        }
    }

    func testAnOldOneEyedSchemeComesBackAsTheSingleShape() throws {
        let decode = { (json: String) in try JSONDecoder().decode(AvatarEyes.self, from: Data(json.utf8)) }
        XCTAssertEqual(try decode(#"{"count":1,"shape":"half-moon","brows":"flat"}"#), AvatarEyes(shape: .single, brows: .thick))
        XCTAssertEqual(try decode(#"{"count":2,"shape":"oval"}"#), AvatarEyes(shape: .oval))
        XCTAssertThrowsError(try decode(#"{"count":3}"#))
        XCTAssertThrowsError(try decode(#"{"shape":"star"}"#))
        XCTAssertEqual(try decode(#"{"shape":"capsule"}"#), AvatarEyes(shape: .round))
        XCTAssertFalse(EyeShape.allCases.map(\.rawValue).contains("capsule"))
        let written = String(decoding: try JSONEncoder().encode(AvatarEyes(shape: .single)), as: UTF8.self)
        XCTAssertFalse(written.contains("count"), written)
        XCTAssertNoThrow(try AvatarPackLoader.validate(with(blob) { $0.shape = .single; $0.lashes = .flick }))
    }

    func testEveryTypeOffersPupilsAndDefaultsByType() {
        XCTAssertFalse(blob.showsPupils, "the Sprite looks with its body")
        XCTAssertTrue(twoEyes.showsPupils)
        XCTAssertTrue(bust.showsPupils)
        let off = with(twoEyes) { $0.pupils = false }
        XCTAssertTrue(boxes(off, paint: .background).isEmpty)
        func eyeX(_ manifest: AvatarManifest) -> CGFloat {
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0)
            engine.update(manifest: manifest, gaze: CGPoint(x: 1, y: 0), expression: .neutral, atTime: 1)
            return engine.frame(atTime: 3).eyes[0].path.boundingBoxOfPath.midX
        }
        let restX = boxes(twoEyes)[0].midX
        XCTAssertGreaterThan(eyeX(off) - restX, (eyeX(twoEyes) - restX) * 1.5, "the head turns further without pupils")
        let bustOff = with(bust) { $0.pupils = false }
        XCTAssertEqual(NativeBloubFrame.atRest(bustOff).bust?.pupils.count, 0)
        XCTAssertEqual(NativeBloubFrame.atRest(bust).bust?.pupils.count, 2)
    }

    func testABustNeverDrawsTheSingleEye() {
        XCTAssertFalse(EyeShape.offered(for: .bust).contains(.single))
        XCTAssertEqual(EyeShape.offered(for: .sprite), EyeShape.allCases)
        XCTAssertEqual(with(bust) { $0.shape = .single }.eyeShape, .round)
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_EYES_SHEET"] else {
            throw XCTSkip("Set WATCHU_EYES_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let bases: [(AvatarManifest, AvatarPlacement)] = [
            (blob, AvatarPlacement(scale: 1.1, position: .center)),
            (twoEyes, AvatarPlacement(scale: 0.8, position: .center)),
            (bust, AvatarPlacement(scale: 1.2, position: AvatarPosition(x: 0, y: 0.3)))
        ]
        for (base, placement) in bases {
            for shape in EyeShape.allCases {
                cells.append(.init(manifest: with(base) { $0.shape = shape; $0.pupils = true }, placement: placement))
            }
            cells.append(.init(manifest: with(base) { $0.shape = .single }, placement: placement))
            cells.append(.init(manifest: with(base) { $0.shape = .single; $0.pupils = false; $0.brows = .arched }, placement: placement))
            cells.append(.init(manifest: with(base) { $0.lashes = .flick; $0.shape = .round; $0.pupils = true }, placement: placement))
            cells.append(.init(manifest: with(base) { $0.lashes = .three; $0.shape = .round; $0.pupils = true }, placement: placement))
            cells.append(.init(manifest: with(base) { $0.brows = .thick; $0.shape = .round; $0.pupils = true }, placement: placement))
            cells.append(.init(manifest: with(base) { $0.brows = .arched; $0.lashes = .flick }, placement: placement))
            cells.append(.init(manifest: with(base) { $0.brows = .dot; $0.shape = .square; $0.pupils = true }, placement: placement))
            cells.append(.init(manifest: with(base) { $0.shape = .single; $0.lashes = .flick; $0.pupils = true }, placement: placement))
        }
        try StageSheet.draw(cells, columns: 7, to: output)
    }

    func testMoodSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_EYES_MOODS"] else {
            throw XCTSkip("Set WATCHU_EYES_MOODS to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let moods: [EyeExpression] = [.relaxed, .wide, .squint, .drowsy, .sleeping, .annoyed, .bored]
        for (base, placement) in [(blob, AvatarPlacement(scale: 1.1, position: .center)), (twoEyes, AvatarPlacement(scale: 0.8, position: .center))] {
            for shape in EyeShape.allCases {
                for mood in moods {
                    cells.append(.init(manifest: with(base) { $0.shape = shape; $0.pupils = true; $0.brows = .arched; $0.lashes = .flick },
                                       placement: placement, size: CGSize(width: 180, height: 135), expression: mood))
                }
            }
        }
        try StageSheet.draw(cells, columns: moods.count, to: output)
    }

    func testBrowSheets() throws {
        guard let folder = ProcessInfo.processInfo.environment["WATCHU_BROWS_SHEET"] else {
            throw XCTSkip("Set WATCHU_BROWS_SHEET to a folder to draw the sheets.")
        }
        let moods: [EyeExpression] = [.relaxed, .wide, .squint, .drowsy, .sleeping, .bored, .annoyed, .dizzy]
        var kinds: [(name: String, manifest: AvatarManifest, placement: AvatarPlacement)] = [
            ("blob", with(blob) { $0.shape = .round; $0.pupils = true }, AvatarPlacement(scale: 1.55, position: .center)),
            ("two-eyes", with(twoEyes) { $0.shape = .round; $0.pupils = true }, AvatarPlacement(scale: 1.05, position: .center))
        ]
        for figure in BustCharacter.all {
            kinds.append((figure.id, .figureSample(figure), AvatarPlacement(scale: 1.55, position: AvatarPosition(x: 0, y: 0.5))))
        }
        let size = CGSize(width: 320, height: 240)
        for kind in kinds {
            func draw(_ name: String, _ cells: (EyeBrows) -> [StageSheet.Cell]) throws {
                let rows = EyeBrows.allCases.map(cells)
                try StageSheet.draw(rows.flatMap { $0 }, columns: rows[0].count, to: "\(folder)/\(kind.name)-\(name).png")
            }
            try draw("moods") { brow in moods.map {
                .init(manifest: with(kind.manifest) { $0.brows = brow }, placement: kind.placement, size: size, expression: $0)
            } }
            try draw("shapes") { brow in EyeShape.offered(for: kind.manifest.avatarType).map { shape in
                .init(manifest: with(kind.manifest) { $0.brows = brow; $0.shape = shape }, placement: kind.placement, size: size)
            } }
            if kind.manifest.avatarType == .bust {
                try draw("facings") { brow in BustCharacter.facings.map { facing in
                    var manifest = with(kind.manifest) { $0.brows = brow }
                    manifest.facing = facing
                    return .init(manifest: manifest, placement: kind.placement, size: size)
                } }
            }
        }
    }
}
