import CoreGraphics
import XCTest
@testable import WatchU

final class ExpressionCoverTests: XCTestCase {
    private static let states: [EyeExpression] = [.relaxed, .wide, .squint, .drowsy, .sleeping, .bored, .annoyed, .dizzy]

    private func manifests() -> [(String, AvatarManifest)] {
        var result: [(String, AvatarManifest)] = []
        for type in AvatarType.allCases {
            for shape in EyeShape.offered(for: type) {
                var manifest = AvatarManifest.starter(type)
                manifest.time = nil
                var eyes = manifest.eyes ?? AvatarEyes()
                eyes.shape = shape
                manifest.eyes = eyes
                result.append(("\(type.rawValue)/\(shape.rawValue)", manifest))
            }
        }
        return result
    }

    private func eyeBoxes(_ frame: NativeBloubFrame, count: Int) -> [CGRect] {
        if let bust = frame.bust { return bust.eyes.prefix(count).map(\.boundingBoxOfPath) }
        return frame.eyes.filter { $0.paint == .eye }.prefix(count).map { $0.path.boundingBoxOfPath.applying($0.transform) }
    }

    private static let settled = 5.0

    func testNoStateStretchesOrSwapsAnEye() {
        for (name, manifest) in manifests() {
            let count = manifest.eyeShape.isSingle ? 1 : 2
            let rest = NativeBloubEngine()
            rest.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
            let open = eyeBoxes(rest.frame(atTime: Self.settled), count: count)
            XCTAssertEqual(open.count, count, name)
            for state in Self.states {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                engine.update(manifest: manifest, gaze: .zero, expression: state, atTime: 1)
                var scale = EyeCover.of(state, shape: manifest.eyeShape).scale
                if ExpressionMotion.held(state, intensity: 1).turn != 0 { scale *= 1.05 }
                for (eye, was) in zip(eyeBoxes(engine.frame(atTime: Self.settled), count: count), open) {
                    if manifest.eyeShape == .halfMoon {
                        let circle = max(was.width, was.height / EyeShape.halfMoonOpening) * scale + 1
                        XCTAssertLessThanOrEqual(eye.width, circle, "\(name) \(state) wider")
                        XCTAssertLessThanOrEqual(eye.height, circle, "\(name) \(state) taller")
                        continue
                    }
                    XCTAssertLessThanOrEqual(eye.width, was.width * scale + 1, "\(name) \(state) wider")
                    XCTAssertLessThanOrEqual(eye.height, was.height * scale + 1, "\(name) \(state) taller")
                    if state == .wide {
                        XCTAssertEqual(eye.width / was.width, eye.height / was.height, accuracy: 0.03, "\(name) wide is uniform")
                    }
                }
            }
        }
    }

    func testSleepLeavesEachShapesOwnBottom() {
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        for shape in EyeShape.allCases {
            let extent = shape.extent(in: box)
            var left: [Double] = []
            for intensity in [0.0, 1.0] {
                let cover = EyeCover.of(.sleeping, intensity: intensity, shape: shape)
                XCTAssertNil(cover.fitPupil(diameter: 30, y: extent.maxY - 10, extent: extent), "\(shape) shows a pupil asleep")
                guard let cut = cover.cut(shape.path(in: box), extent: extent, side: 1) else { return XCTFail("\(shape) gone") }
                let kept = cut.boundingBoxOfPath
                XCTAssertEqual(kept.maxY, extent.maxY, accuracy: 0.5, "\(shape) keeps its own bottom")
                let share = kept.height / extent.height
                XCTAssertGreaterThan(share, 0.25, "\(shape) at \(intensity) is a sliver")
                XCTAssertLessThan(share, 0.67, "\(shape) at \(intensity) is barely shut")
                left.append(share)
            }
            XCTAssertLessThan(left[1], left[0], "\(shape) leaves less deeply asleep")
        }
        XCTAssertEqual(EyeCover.of(.sleeping, shape: .square).lidRound, 0, "the square's lid is level")
    }

    private func column(_ cut: CGPath, x: Double, extent: CGRect) -> (top: Double, bottom: Double)? {
        let ys = stride(from: extent.minY, through: extent.maxY, by: extent.height / 200).filter { cut.contains(CGPoint(x: x, y: $0)) }
        guard let top = ys.first, let bottom = ys.last else { return nil }
        return (Double(top), Double(bottom))
    }

    func testACrossSingleEyeFrownsInTheMiddle() throws {
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        let shape = EyeShape.single, extent = shape.extent(in: box)
        for intensity in [0.0, 1.0] {
            let cut = try XCTUnwrap(EyeCover.of(.annoyed, intensity: intensity, shape: shape).cut(shape.path(in: box), extent: extent, side: 0))
            let middle = try XCTUnwrap(column(cut, x: extent.midX, extent: extent)).top
            let left = try XCTUnwrap(column(cut, x: extent.minX + 0.25 * extent.width, extent: extent)).top
            let right = try XCTUnwrap(column(cut, x: extent.minX + 0.75 * extent.width, extent: extent)).top
            XCTAssertGreaterThan(middle - left, 0.05 * extent.height, "cross at \(intensity), the middle comes lower")
            XCTAssertEqual(left, right, accuracy: 0.01 * extent.height, "the V is even")
        }
        let bored = try XCTUnwrap(EyeCover.of(.bored, shape: shape).cut(shape.path(in: box), extent: extent, side: 0))
        let a = try XCTUnwrap(column(bored, x: extent.midX, extent: extent)).top
        let b = try XCTUnwrap(column(bored, x: extent.minX + 0.25 * extent.width, extent: extent)).top
        XCTAssertEqual(a, b, accuracy: 0.01 * extent.height, "bored stays level")
    }

    func testPupilsOfSurpriseAndHappiness() {
        XCTAssertEqual(EyeCover.of(.wide, intensity: 0).pupil, 0.85, accuracy: 0.001)
        XCTAssertEqual(EyeCover.of(.wide, intensity: 1).pupil, 0.5, accuracy: 0.001)
        XCTAssertEqual(EyeCover.of(.relaxed).pupil, 1)
        XCTAssertEqual(TwoEyesEngine.Expression.squint.pose(intensity: 0.3).pv, 1, accuracy: 0.001)
        XCTAssertEqual(TwoEyesEngine.Expression.squint.pose(intensity: 1).pv, 0, accuracy: 0.001)
        let calm = EyeCover.of(.squint, intensity: 0.3)
        let extent = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertNotNil(calm.fitPupil(diameter: 40, y: 50, extent: extent), "a little happy, the pupil fits above the cheek")
    }

    func testCoversMixFromCalmToStrongest() {
        for state in Self.states {
            let ends = EyeCover.fallback(state)
            XCTAssertEqual(EyeCover.of(state, intensity: 0), ends.calm)
            XCTAssertEqual(EyeCover.of(state, intensity: 1), ends.strongest)
            XCTAssertEqual(EyeCover.of(state, intensity: 7), ends.strongest, "clamped")
        }
        XCTAssertGreaterThan(EyeCover.of(.squint, intensity: 1).cheek, EyeCover.of(.squint, intensity: 0).cheek)
        XCTAssertGreaterThan(EyeCover.of(.drowsy, intensity: 1).lid, EyeCover.of(.drowsy, intensity: 0).lid)
        XCTAssertGreaterThan(EyeCover.of(.wide, intensity: 1).scale, EyeCover.of(.wide, intensity: 0).scale)
        XCTAssertGreaterThan(EyeCover.of(.sleeping, intensity: 0).lid, EyeCover.of(.drowsy, intensity: 1).lid)
        XCTAssertGreaterThan(EyeCover.of(.annoyed).lidInner, EyeCover.of(.annoyed).lidOuter)
    }

    func testAPupilKeepsWholeUnderALid() {
        for type in [AvatarType.sprite, .bust] {
            for shape in EyeShape.offered(for: type) where shape.holdsPupil && !shape.isSingle {
                var manifest = AvatarManifest.starter(type)
                manifest.time = nil
                if type == .bust { manifest.facing = 0 }
                manifest.eyes = AvatarEyes(shape: shape, pupils: true)
                for state in [EyeExpression.drowsy, .sleeping, .bored, .annoyed, .squint] {
                    for intensity in [0.3, 1.0] {
                        let engine = NativeBloubEngine()
                        engine.update(manifest: manifest, gaze: CGPoint(x: 0.3, y: -0.6), expression: .relaxed, atTime: 0)
                        engine.update(manifest: manifest, gaze: CGPoint(x: 0.3, y: -0.6), expression: state,
                                      detail: ExpressionDetail(intensity: intensity), atTime: 1)
                        let frame = engine.frame(atTime: Self.settled)
                        let name = "\(type.rawValue)/\(shape.rawValue) \(state) \(intensity)"
                        let eyes: [CGPath], pupils: [CGPath]
                        if let bust = frame.bust {
                            eyes = bust.eyes; pupils = bust.pupils
                        } else {
                            eyes = frame.eyes.filter { $0.paint == .eye }.prefix(2).map(\.path)
                            pupils = frame.eyes.filter { $0.paint == .background }.map(\.path)
                        }
                        if state == .sleeping { XCTAssertTrue(pupils.allSatisfy { $0.boundingBoxOfPath.isEmpty || $0.isEmpty }, "\(name): asleep, no pupil") }
                        for pupil in pupils where !pupil.isEmpty {
                            let box = pupil.boundingBoxOfPath
                            XCTAssertEqual(box.height, box.width, accuracy: max(0.6, box.width * 0.08), "\(name): a cut pupil")
                            XCTAssertTrue(eyes.contains { $0.boundingBoxOfPath.insetBy(dx: -0.5, dy: -0.5).contains(box) }, "\(name)")
                        }
                    }
                }
            }
        }
    }

    func testTheLinkHoldsOnToWhatIsLeftOfTheDots() {
        var eyes = AvatarManifest.starter(.twoEyes)
        eyes.eyes = AvatarEyes(shape: .linked)
        var sprite = AvatarManifest.starter(.sprite)
        sprite.eyes = AvatarEyes(shape: .linked)
        var marshmallow = AvatarManifest.starter(.bust)
        marshmallow.character = BustCharacter.marshmallow.id
        for var manifest in [eyes, sprite, marshmallow] {
            manifest.time = nil
            for state in [EyeExpression.relaxed, .drowsy, .sleeping] {
                for intensity in [0.0, 1.0] {
                    let engine = NativeBloubEngine()
                    engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                    engine.update(manifest: manifest, gaze: .zero, expression: state, detail: ExpressionDetail(intensity: intensity), atTime: 1)
                    let frame = engine.frame(atTime: Self.settled)
                    let name = "\(manifest.avatarType.rawValue) \(state) \(intensity)"
                    let paths: [CGPath] = frame.bust?.eyes ?? frame.eyes.filter { $0.paint == .eye }.map { e in var t = e.transform; return e.path.copy(using: &t)! }
                    guard paths.count >= 3 else { XCTFail("\(name): no line"); continue }
                    let dots = paths.prefix(2).map(\.boundingBoxOfPath), line = paths[2].boundingBoxOfPath
                    XCTAssertGreaterThanOrEqual(line.minY, min(dots[0].minY, dots[1].minY) - 0.5, "\(name): the line floats above")
                    XCTAssertLessThanOrEqual(line.minY, max(dots[0].maxY, dots[1].maxY), "\(name): the line hangs off the dots")
                }
            }
        }
    }

    func testABlinkLeavesTheEyesOwnBottomEdge() throws {
        let box = CGRect(x: -20, y: -20, width: 40, height: 40)
        for shape in EyeShape.allCases {
            let extent = shape.extent(in: box)
            let whole = shape.path(in: box)
            let shut = try XCTUnwrap(EyeCover.open.blinking(1).cut(whole, extent: extent, side: -1), "\(shape)")
            XCTAssertEqual(shut.boundingBoxOfPath.maxY, whole.boundingBoxOfPath.maxY, accuracy: 0.5, "\(shape)")
            XCTAssertLessThan(shut.boundingBoxOfPath.height, extent.height * 0.2, "\(shape)")
        }
        XCTAssertEqual(EyeCover.open.blinking(0), .open)
    }

    func testTheSameShareOfGazeOnEveryType() {
        XCTAssertEqual(ExpressionFollow.share(.relaxed), 1)
        XCTAssertEqual(ExpressionFollow.share(.bored), 1, "a look aside shows in full")
        XCTAssertEqual(ExpressionFollow.share(.sleeping), 0)
        XCTAssertEqual(ExpressionFollow.share(.drowsy, intensity: 0), 0.6, accuracy: 0.001)
        XCTAssertEqual(ExpressionFollow.share(.drowsy, intensity: 1), 0.3, accuracy: 0.001)
        let bust = BustEngine()
        bust.update(facing: 0, gaze: .zero, expression: .sleeping, atTime: 0)
        bust.update(facing: 0, gaze: CGPoint(x: 1, y: 0), expression: .sleeping, atTime: 1)
        XCTAssertEqual(bust.frame(atTime: 3).headYaw, 0, accuracy: 0.001)
        let blob = NativeBloubEngine()
        blob.update(manifest: .default, gaze: .zero, expression: .sleeping, atTime: 0)
        let still = blob.frame(atTime: 3).turn
        blob.update(manifest: .default, gaze: CGPoint(x: 1, y: 0), expression: .sleeping, atTime: 3)
        XCTAssertEqual(blob.frame(atTime: 4).turn.dx, still.dx, accuracy: 0.02)
    }

    func testAResponseNeedsTheIntensityToRise() {
        var response = ExpressionResponse()
        response.note(.bored, intensity: 0.5, at: 0)
        XCTAssertEqual(response.slowBlinkClosed(0.1), 0)
        response.note(.bored, intensity: 0.55, at: 1)
        XCTAssertEqual(response.slowBlinkClosed(1.1), 0, "a small drift is not an answer")
        response.note(.bored, intensity: 0.8, at: 2)
        XCTAssertEqual(response.slowBlinkClosed(2.5), 1, "shut in 0.45 s")
        XCTAssertEqual(response.slowBlinkClosed(3.01), 0, "open again after a second")
        response.note(.annoyed, intensity: 1, at: 2.5)
        XCTAssertEqual(response.slowBlinkClosed(2.6), 0, "a new face is not an answer")
    }

    func testAnswersCarryOnWhenTheyComeAgain() {
        var response = ExpressionResponse()
        response.note(.bored, intensity: 0.7, at: 0)
        var lastLevel = 0.0, lastShake = 0.0
        var t = 0.0
        for tap in 0..<8 {
            let at = 1 + Double(tap) * 0.25
            while t < at + 0.25 {
                let rising = t >= at && t < at + 0.15
                response.note(.bored, intensity: rising ? 1 : 0.7, at: t)
                let level = response.slowBlinkClosed(t)
                XCTAssertLessThan(abs(level - lastLevel), 0.08, "the lid jumped at \(t)")
                lastLevel = level
                t += 1.0 / 60
            }
        }
        XCTAssertEqual(response.rises.count, 8, "every tap answered")
        XCTAssertEqual(response.slowBlinkClosed(2.9), 1, accuracy: 0.001, "held shut while the taps go on")
        XCTAssertEqual(response.slowBlinkClosed(4), 0, "and open once they stop")

        var annoyed = ExpressionResponse()
        annoyed.note(.annoyed, intensity: 0.7, at: 0)
        t = 1
        while t < 2 {
            let phase = (t - 1).truncatingRemainder(dividingBy: 0.25)
            annoyed.note(.annoyed, intensity: phase < 0.15 ? 1 : 0.7, at: t)
            let shake = annoyed.shakeOffset(t)
            XCTAssertLessThan(abs(shake - lastShake), 0.2, "the shake jumped at \(t)")
            lastShake = shake
            t += 1.0 / 240
        }
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_EXPRESSION_SHEET"] else {
            throw XCTSkip("Set WATCHU_EXPRESSION_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let environment = ProcessInfo.processInfo.environment
        let width = environment["WATCHU_EXPRESSION_CELL"].flatMap(Double.init) ?? 150
        let size = CGSize(width: width, height: width * 0.75)
        let only = environment["WATCHU_EXPRESSION_TYPE"]
        let shape = environment["WATCHU_EXPRESSION_SHAPE"]
        let body = environment["WATCHU_EXPRESSION_BODY"]
        let character = environment["WATCHU_EXPRESSION_CHARACTER"]
        for (_, starter) in manifests() where (only == nil || starter.avatarType.rawValue == only)
            && (shape == nil || starter.eyes?.shape?.rawValue == shape) {
            var manifest = starter
            if let body, manifest.avatarType == .sprite { manifest.bodyShape = body }
            if let character, manifest.avatarType == .bust {
                manifest.switchType(to: .bust, figure: BustCharacter.named(character))
            }
            let placement: AvatarPlacement
            switch manifest.avatarType {
            case .sprite: placement = AvatarPlacement(scale: 1.1, position: .center)
            case .twoEyes: placement = AvatarPlacement(scale: 0.8, position: .center)
            case .bust: placement = manifest.bustCharacter.tilePlacement
            }
            for intensity in [0.3, 1.0] {
                for state in Self.states {
                    let engine = NativeBloubEngine()
                    engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                    engine.update(manifest: manifest, gaze: .zero, expression: state, detail: ExpressionDetail(intensity: intensity), atTime: 1)
                    cells.append(.init(manifest: manifest, placement: placement, size: size,
                                       frame: engine.frame(atTime: state == .dizzy ? 1.2 : Self.settled)))
                }
            }
        }
        try StageSheet.draw(cells, columns: Self.states.count, to: output)
    }

    func testHappyAndAsleepLeaveRoundEnds() {
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        for shape in [EyeShape.round, .oval, .square] {
            let eye = shape.path(in: box), extent = shape.extent(in: box)
            for state in [EyeExpression.squint, .sleeping] {
                let cover = EyeCover.of(state, shape: shape)
                XCTAssertEqual(cover.soft, 1, "\(shape) \(state)")
                var sharp = cover
                sharp.soft = 0
                guard let round = cover.cut(eye, extent: extent, side: -1)?.boundingBoxOfPath,
                      let pointed = sharp.cut(eye, extent: extent, side: -1)?.boundingBoxOfPath else {
                    return XCTFail("\(shape) \(state) leaves nothing")
                }
                XCTAssertLessThanOrEqual(round.width, pointed.width + 0.01, "\(shape) \(state)")
                XCTAssertLessThanOrEqual(round.height, pointed.height + 0.01, "\(shape) \(state)")
                XCTAssertGreaterThan(round.width, pointed.width * 0.7, "\(shape) \(state)")
            }
            XCTAssertLessThan(EyeCover.of(.squint, shape: shape).cheek, 0.5, "\(shape)")
        }
        let eye = EyeShape.round.path(in: box)
        var sharp = EyeCover.of(.squint)
        sharp.soft = 0
        let round = EyeCover.of(.squint).cut(eye, extent: box, side: -1)!.boundingBoxOfPath
        XCTAssertLessThan(round.maxY, sharp.cut(eye, extent: box, side: -1)!.boundingBoxOfPath.maxY - 1)
        for state in [EyeExpression.relaxed, .drowsy, .bored, .annoyed] { XCTAssertEqual(EyeCover.of(state).soft, 0) }
        XCTAssertEqual(EyeCover.of(.squint).blinking(1).soft, 0)
        let sliver = CGPath(rect: CGRect(x: 0, y: 0, width: 40, height: 2), transform: nil)
        XCTAssertEqual(EyeCover.rounded(sliver, radius: 5).boundingBoxOfPath, sliver.boundingBoxOfPath)
    }

    func testAVeryHappyDollKeepsItsPupilAwayThroughABlink() {
        var manifest = AvatarManifest.starter(.bust)
        manifest.time = nil
        let blink = NativeBloubEngine.blinkTimes.first { $0 > 4 } ?? 5
        let engine = NativeBloubEngine()
        engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
        engine.update(manifest: manifest, gaze: .zero, expression: .squint, atTime: blink - 2)
        for step in 0..<40 {
            let time = blink - 0.1 + Double(step) * 0.01
            XCTAssertEqual(engine.frame(atTime: time).bust?.pupils.filter { !$0.isEmpty }.count, 0, "a pupil at \(time - blink) s into the blink")
        }
    }

    func testChangeSheet() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let output = environment["WATCHU_EXPRESSION_CHANGE_SHEET"] else {
            throw XCTSkip("Set WATCHU_EXPRESSION_CHANGE_SHEET to a file path to draw the sheet.")
        }
        let width = environment["WATCHU_EXPRESSION_CELL"].flatMap(Double.init) ?? 150
        let size = CGSize(width: width, height: width * 0.75)
        let only = environment["WATCHU_EXPRESSION_TYPE"], shape = environment["WATCHU_EXPRESSION_SHAPE"] ?? "round"
        let columns = 12
        var cells: [StageSheet.Cell] = []
        for (_, manifest) in manifests() where (only == nil || manifest.avatarType.rawValue == only)
            && manifest.eyes?.shape?.rawValue == shape {
            let placement: AvatarPlacement
            switch manifest.avatarType {
            case .sprite: placement = AvatarPlacement(scale: 1.1, position: .center)
            case .twoEyes: placement = AvatarPlacement(scale: 0.8, position: .center)
            case .bust: placement = manifest.bustCharacter.tilePlacement
            }
            let schedule = manifest.avatarType == .twoEyes ? TwoEyesEngine.blinkTimes : NativeBloubEngine.blinkTimes
            let blink = schedule.first { $0 > 4 } ?? 5
            let rows: [(EyeExpression, Double, Double, Double)] = [
                (.squint, 1, 1, 0.04), (.sleeping, 1, 1, 0.08), (.squint, blink - 2, blink - 0.03, 0.03),
            ]
            for (state, from, first, step) in rows {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
                engine.update(manifest: manifest, gaze: .zero, expression: state, atTime: from)
                for column in 0..<columns {
                    cells.append(.init(manifest: manifest, placement: placement, size: size,
                                       frame: engine.frame(atTime: first + Double(column) * step)))
                }
            }
        }
        try StageSheet.draw(cells, columns: columns, to: output)
    }

    private func eyePaths(_ frame: NativeBloubFrame) -> [CGPath] {
        if let bust = frame.bust { return bust.eyes }
        return frame.eyes.filter { $0.paint == .eye }.compactMap { eye in
            var transform = eye.transform
            return eye.path.copy(using: &transform)
        }
    }

    private func pieces(_ paths: [CGPath], in box: CGRect, side: Int = 240) throws -> (filled: [Int], holes: [Int]) {
        let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        let k = Double(side) / max(box.width, box.height)
        context.scaleBy(x: k, y: k)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.setFillColor(gray: 1, alpha: 1)
        for path in paths { context.addPath(path); context.fillPath() }
        let bytes = try XCTUnwrap(context.data).bindMemory(to: UInt8.self, capacity: side * side)
        var seen = [Bool](repeating: false, count: side * side)
        var filled: [Int] = [], holes: [Int] = []
        for start in 0..<(side * side) where !seen[start] {
            let on = bytes[start] > 127
            var stack = [start], size = 0, border = false
            seen[start] = true
            while let i = stack.popLast() {
                size += 1
                let x = i % side, y = i / side
                if x == 0 || y == 0 || x == side - 1 || y == side - 1 { border = true }
                for (nx, ny) in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] where nx >= 0 && ny >= 0 && nx < side && ny < side {
                    let j = ny * side + nx
                    if !seen[j], (bytes[j] > 127) == on { seen[j] = true; stack.append(j) }
                }
            }
            if on { filled.append(size) } else if !border { holes.append(size) }
        }
        return (filled, holes)
    }

    func testABlinkNeverHidesTheEyes() throws {
        var marshmallow = AvatarManifest.starter(.bust)
        marshmallow.switchType(to: .bust, figure: .marshmallow)
        for manifest in AvatarType.allCases.map(AvatarManifest.starter) + [marshmallow] {
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
            let open = eyePaths(engine.frame(atTime: 0.3))
            let box = open.reduce(CGRect.null) { $0.union($1.boundingBoxOfPath) }.insetBy(dx: -8, dy: -8)
            let whole = try pieces(open, in: box, side: 140).filled.reduce(0, +)
            var least = Int.max
            for window in [1.3...1.6, 2.1...2.4, 5.15...5.45, 6.75...7.0] {
                var t = window.lowerBound
                while t < window.upperBound {
                    let shown = try pieces(eyePaths(engine.frame(atTime: t)), in: box, side: 140).filled
                    XCTAssertGreaterThanOrEqual(shown.count, manifest.eyeShape.linksEyes ? 1 : 2,
                                                "\(manifest.avatarType.rawValue) \(manifest.character ?? ""): an eye gone at \(t)")
                    least = min(least, shown.reduce(0, +))
                    t += 1.0 / 120
                }
            }
            XCTAssertGreaterThan(Double(least), Double(whole) * 0.02, "\(manifest.avatarType.rawValue) \(manifest.character ?? "")")
            XCTAssertLessThan(Double(least), Double(whole) * 0.6, "\(manifest.avatarType.rawValue) blinks at all")
        }
    }

    func testASquintLeavesNoSpecks() throws {
        let manifest = AvatarManifest.starter(.twoEyes)
        for intensity in [0.3, 0.55, 1.0] {
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
            engine.update(manifest: manifest, gaze: .zero, expression: .squint, detail: ExpressionDetail(intensity: intensity), atTime: 1)
            engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 2.5)
            for t in stride(from: 0.95, to: 1.6, by: 1.0 / 60) + [2.0] + stride(from: 2.45, to: 3.1, by: 1.0 / 60) {
                let eyes = eyePaths(engine.frame(atTime: t))
                let box = eyes.reduce(CGRect.null) { $0.union($1.boundingBoxOfPath) }.insetBy(dx: -4, dy: -4)
                let shown = try pieces(eyes, in: box, side: 240)
                let name = String(format: "squint %.1f at %.3f", intensity, t)
                XCTAssertEqual(shown.filled.count, 2, "\(name): \(shown.filled)")
                XCTAssertFalse(shown.filled.contains { $0 < 60 }, "\(name): a speck of eye \(shown.filled)")
                XCTAssertFalse(shown.holes.contains { $0 < 60 }, "\(name): a speck of pupil \(shown.holes)")
            }
        }
    }
}
