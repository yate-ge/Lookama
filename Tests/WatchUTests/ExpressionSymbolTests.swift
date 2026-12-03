import CoreGraphics
import ImageIO
import XCTest
@testable import WatchU

final class ExpressionSymbolTests: XCTestCase {
    static let pairs: [(ExpressionSymbol, EyeExpression)] = [
        (.exclamation, .wide), (.question, .relaxed), (.surprisedQuestion, .wide), (.heart, .squint),
        (.sparkle, .squint), (.puff, .drowsy), (.z, .drowsy), (.snores, .sleeping), (.dots, .bored),
        (.steam, .annoyed), (.stars, .dizzy),
    ]

    private func manifests() -> [AvatarManifest] {
        var result = AvatarType.allCases.map { type -> AvatarManifest in
            var manifest = AvatarManifest.starter(type)
            manifest.time = nil
            return manifest
        }
        var marshmallow = AvatarManifest.starter(.bust)
        marshmallow.time = nil
        marshmallow.character = BustCharacter.marshmallow.id
        result.append(marshmallow)
        return result
    }

    private func engine(_ manifest: AvatarManifest, _ expression: EyeExpression, _ symbol: ExpressionSymbol?,
                        intensity: Double = 1, reduceMotion: Bool = false) -> NativeBloubEngine {
        let engine = NativeBloubEngine()
        engine.reduceMotion = reduceMotion
        engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, atTime: 0)
        engine.update(manifest: manifest, gaze: .zero, expression: expression,
                      detail: ExpressionDetail(intensity: intensity, symbol: symbol), atTime: 1)
        return engine
    }

    func testTheShapesAreTheDesignsSizes() {
        let bang = ExpressionSymbolArt.parts(.exclamation, extra: false)[0].path.boundingBoxOfPath
        XCTAssertEqual(bang.height, 71, accuracy: 2)
        XCTAssertEqual(ExpressionSymbolArt.parts(.heart, extra: true).count, 3)
        XCTAssertEqual(ExpressionSymbolArt.parts(.heart, extra: false).count, 1, "a weak expression brings one heart")
        XCTAssertEqual(ExpressionSymbolArt.parts(.sparkle, extra: false).count, 2)
        XCTAssertEqual(ExpressionSymbolArt.parts(.dots, extra: false).count, 3)
        for symbol in ExpressionSymbol.allCases {
            let parts = ExpressionSymbolArt.parts(symbol, extra: true)
            XCTAssertEqual(parts.map(\.tone).max(), 1, "\(symbol)")
            for part in parts {
                XCTAssertFalse(part.path.isEmpty, "\(symbol)")
                XCTAssertGreaterThanOrEqual(part.tone, ExpressionSymbolArt.faint, "\(symbol)")
            }
            for reduceMotion in [false, true] {
                XCTAssertEqual(ExpressionSymbolArt.poses(symbol, parts: parts.count, at: 0.5, reduceMotion: reduceMotion).count, parts.count)
            }
        }
    }

    func testTheFaceComesFirstAndAReactionPlaysOutOnce() {
        for manifest in manifests() {
            let name = manifest.avatarType.rawValue
            let engine = engine(manifest, .wide, .exclamation)
            XCTAssertTrue(engine.frame(atTime: 1.05).symbol.isEmpty, "\(name): the symbol waits for the face")
            XCTAssertFalse(engine.frame(atTime: 1.5).symbol.isEmpty, "\(name): then it shows")
            engine.update(manifest: manifest, gaze: .zero, expression: .wide, detail: ExpressionDetail(), atTime: 1.6)
            XCTAssertFalse(engine.frame(atTime: 1.8).symbol.isEmpty, "\(name): a reaction plays out")
            XCTAssertTrue(engine.frame(atTime: 2.5).symbol.isEmpty, "\(name): and ends")
        }
    }

    func testALastingSymbolKeepsGoingAndFadesWithItsState() {
        for manifest in manifests() {
            let name = manifest.avatarType.rawValue
            let engine = engine(manifest, .bored, .dots)
            XCTAssertFalse(engine.frame(atTime: 9.0).symbol.isEmpty, "\(name): still there while bored")
            engine.update(manifest: manifest, gaze: .zero, expression: .relaxed, detail: ExpressionDetail(), atTime: 10)
            XCTAssertTrue(engine.frame(atTime: 10.4).symbol.isEmpty, "\(name): gone soon after")
        }
    }

    func testReduceMotionShowsTheStillFrame() {
        for manifest in manifests() {
            let calm = engine(manifest, .wide, .exclamation, reduceMotion: true)
            let a = calm.frame(atTime: 1.15).symbol.map(\.path.boundingBoxOfPath)
            let b = calm.frame(atTime: 1.9).symbol.map(\.path.boundingBoxOfPath)
            XCTAssertEqual(a.count, 3)
            XCTAssertEqual(a.count, b.count)
            for (x, y) in zip(a, b) {
                XCTAssertEqual(x.width, y.width, accuracy: 0.01)
                XCTAssertEqual(x.height, y.height, accuracy: 0.01)
                XCTAssertEqual(x.minX, y.minX, accuracy: 1, "\(manifest.avatarType.rawValue)")
                XCTAssertEqual(x.minY, y.minY, accuracy: 1, "\(manifest.avatarType.rawValue)")
            }
        }
    }

    func testStillsDrawNoSymbol() {
        for manifest in manifests() {
            XCTAssertTrue(NativeBloubFrame.atRest(manifest).symbol.isEmpty)
        }
    }

    func testWhereItSits() throws {
        for manifest in manifests() {
            let frame = engine(manifest, .wide, .exclamation, reduceMotion: true).frame(atTime: 1.5)
            let mark = frame.symbol.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }
            let seat = try XCTUnwrap(NativeBloubEngine.symbolSeat(frame))
            switch seat {
            case .beside(let head, _):
                XCTAssertEqual(mark.minX, head.maxX, accuracy: head.width * 0.03)
                XCTAssertLessThan(mark.minY, head.minY + head.height * 0.25)
                XCTAssertEqual(mark.height, head.width * ExpressionSymbolArt.headShare * 1.1, accuracy: head.width * 0.02)
            case .overHead, .besideEyes:
                XCTFail("a symbol starts beside the head")
            case .above(let eyes, _):
                XCTAssertEqual(mark.midX, eyes.midX, accuracy: eyes.width * 0.03)
                XCTAssertLessThanOrEqual(mark.maxY, eyes.minY)
                XCTAssertLessThanOrEqual(mark.width, eyes.width + 0.5)
            }
            if case .above(let eyes, _) = seat {
                for symbol in ExpressionSymbol.allCases {
                    let box = ExpressionSymbolArt.mark(symbol, intensity: 1, at: 0.5, reduceMotion: true, seat: seat)
                        .reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }
                    XCTAssertLessThanOrEqual(box.width, eyes.width + 0.5, "\(symbol)")
                }
            }
        }
    }

    func testTheSymbolKeepsClearOfTheTime() throws {
        let bounds = CGRect(x: 0, y: 0, width: 960, height: 540)
        for (manifest, position) in timeCases() {
            let composition = AvatarComposition.resolve(manifest: manifest, placement: AvatarPlacement(scale: 1, position: position), in: bounds)
            let time = try XCTUnwrap(composition.time, "\(manifest.avatarType.rawValue)")
            if manifest.avatarType == .sprite { XCTAssertEqual(time.side, .right, "the time keeps its usual place") }
            for (symbol, expression) in Self.pairs {
                let engine = engine(manifest, expression, symbol, reduceMotion: true)
                engine.symbolOnLeft = composition.symbolOnLeft
                var frame = engine.frame(atTime: 1.3)
                let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                     sizeMultiplier: composition.placement.scale, position: composition.placement.position)
                frame.symbolPick = frame.pickSymbolPlace(layout: layout, clearOf: time.frame)
                let toView: CGAffineTransform
                switch manifest.avatarType {
                case .sprite: toView = layout.bodyTransform
                case .twoEyes: toView = layout.eyeTransform
                case .bust: toView = manifest.bustCharacter.toStage.concatenating(layout.bodyTransform)
                }
                for piece in ([frame.symbol] + frame.symbolElsewhere)[frame.symbolPick ?? 0] {
                    let box = piece.path.boundingBoxOfPath.applying(toView)
                    XCTAssertFalse(box.intersects(time.frame), "\(manifest.avatarType.rawValue) \(symbol) on the time")
                }
            }
        }
    }

    func testASymbolKeepsItsPlaceWhileItShows() throws {
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        let cases: [(ExpressionSymbol, EyeExpression)] = [(.snores, .sleeping), (.z, .drowsy), (.exclamation, .wide), (.stars, .dizzy), (.steam, .annoyed)]
        for manifest in manifests() {
            for scale in [1.0, 1.6, 2.2] {
                for (symbol, expression) in cases {
                    let engine = engine(manifest, expression, symbol)
                    var picked: (start: Double, place: Int, fits: Bool)?
                    var t = 1.2
                    while t < 7 {
                        var frame = engine.frame(atTime: t)
                        t += 0.1
                        guard let start = frame.symbolStart else { continue }
                        let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                             sizeMultiplier: scale, position: .center)
                        let toView: CGAffineTransform
                        switch manifest.avatarType {
                        case .sprite: toView = layout.bodyTransform
                        case .twoEyes: toView = layout.eyeTransform
                        case .bust: toView = manifest.bustCharacter.toStage.concatenating(layout.bodyTransform)
                        }
                        let name = "\(manifest.avatarType.rawValue) \(manifest.character ?? "") \(scale) \(symbol)"
                        if picked == nil {
                            let place = frame.pickSymbolPlace(layout: layout)
                            let room = layout.safeEyeBounds.insetBy(dx: bounds.width * 0.02, dy: bounds.width * 0.02)
                            picked = (start, place, room.contains(frame.symbolReach[place].applying(toView)))
                        }
                        guard let picked else { continue }
                        XCTAssertEqual(start, picked.start, "\(name): one showing all along")
                        frame.symbolPick = picked.place
                        XCTAssertEqual(frame.pickSymbolPlace(layout: layout), picked.place, "\(name): the place it started at still fits")
                        guard picked.fits else { continue }
                        let places = [frame.symbol] + frame.symbolElsewhere
                        let box = places[picked.place].reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }.applying(toView)
                        XCTAssertTrue(layout.safeEyeBounds.insetBy(dx: -2, dy: -2).contains(box), "\(name) at \(t): leaves the view")
                    }
                    XCTAssertNotNil(picked, "\(manifest.avatarType.rawValue) \(symbol) shows")
                }
            }
        }
    }

    func testASymbolPicksAPlaceClearOfTheTime() throws {
        let bounds = CGRect(x: 0, y: 0, width: 834, height: 1194)
        for manifest in manifests() where manifest.avatarType != .twoEyes {
            let engine = engine(manifest, .sleeping, .snores)
            var t = 1.2
            var frame = engine.frame(atTime: t)
            while frame.symbolStart == nil, t < 7 { t += 0.1; frame = engine.frame(atTime: t) }
            let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                 sizeMultiplier: 1.6, position: .center)
            let toView = manifest.avatarType == .bust
                ? manifest.bustCharacter.toStage.concatenating(layout.bodyTransform) : layout.bodyTransform
            let name = "\(manifest.avatarType.rawValue) \(manifest.character ?? "")"
            let first = frame.pickSymbolPlace(layout: layout)
            let time = frame.symbolReach[first].applying(toView)
            let picked = frame.pickSymbolPlace(layout: layout, clearOf: time)
            XCTAssertNotEqual(picked, first, "\(name): moves off the time")
            XCTAssertFalse(frame.symbolReach[picked].applying(toView).intersects(time), "\(name): clear of the time")
            XCTAssertNotEqual(frame.pickSymbolPlace(layout: layout, preferring: first, clearOf: time), first, "\(name): the recent place gives way")
        }
    }

    func testTheCanvasHoldsAllOfASymbolsMovement() throws {
        let bounds = CGRect(x: 0, y: 0, width: 402, height: 874)
        let cases: [(ExpressionSymbol, EyeExpression)] = [(.snores, .sleeping), (.z, .drowsy), (.stars, .dizzy)]
        for manifest in manifests() {
            for (symbol, expression) in cases {
                let engine = engine(manifest, expression, symbol)
                var extent: CGRect?
                var picked: Int?
                var t = 1.2
                while t < 7 {
                    var frame = engine.frame(atTime: t)
                    t += 0.05
                    guard frame.symbolStart != nil else { continue }
                    let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                         sizeMultiplier: 1.6, position: .center)
                    let toView: CGAffineTransform
                    switch manifest.avatarType {
                    case .sprite: toView = layout.bodyTransform
                    case .twoEyes: toView = layout.eyeTransform
                    case .bust: toView = manifest.bustCharacter.toStage.concatenating(layout.bodyTransform)
                    }
                    if picked == nil { picked = frame.pickSymbolPlace(layout: layout) }
                    guard let place = picked else { continue }
                    let previous = extent
                    extent = frame.symbolCanvasExtent(layout: layout, place: place)
                    frame.symbolPick = place
                    let pieces = ([frame.symbol] + frame.symbolElsewhere)[place]
                    let box = pieces.filter { $0.alpha > 0.01 }.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }.applying(toView)
                    guard !box.isNull, let extent = previous ?? extent else { continue }
                    let room = layout.safeEyeBounds.insetBy(dx: bounds.width * 0.02, dy: bounds.width * 0.02)
                    let dx = box.minX < room.minX ? room.minX - box.minX : (box.maxX > room.maxX ? room.maxX - box.maxX : 0)
                    let dy = box.minY < room.minY ? room.minY - box.minY : (box.maxY > room.maxY ? room.maxY - box.maxY : 0)
                    XCTAssertTrue(extent.insetBy(dx: -12, dy: -12).contains(box.offsetBy(dx: dx, dy: dy)),
                                  "\(manifest.avatarType.rawValue) \(symbol) at \(t) runs past the canvas")
                }
                XCTAssertNotNil(extent, "\(manifest.avatarType.rawValue) \(symbol) shows")
            }
        }
    }

    func testABlinkDoesNotMoveTheEyesSymbol() throws {
        let manifest = try XCTUnwrap(manifests().first { $0.avatarType == .twoEyes })
        for (symbol, expression) in [(ExpressionSymbol.z, EyeExpression.drowsy), (.dots, .bored)] {
            let engine = engine(manifest, expression, symbol)
            var last: CGPoint?
            var shown = 0
            for step in 0..<(8 * 120) {
                let frame = engine.frame(atTime: 1.5 + Double(step) / 120)
                guard case .above(let eyes, let eye)? = NativeBloubEngine.symbolSeat(frame) else { continue }
                let anchor = CGPoint(x: eyes.midX, y: eyes.minY)
                if let last {
                    XCTAssertLessThan(abs(anchor.y - last.y), 0.02 * eye, "\(symbol) at \(step): the seat jumps")
                }
                last = anchor
                shown += 1
            }
            XCTAssertGreaterThan(shown, 0)
        }
    }

    private func timeCases() -> [(AvatarManifest, AvatarPosition)] {
        manifests().map { manifest in
            var shown = manifest
            shown.time = AvatarTimeDisplay(isEnabled: true)
            return (shown, manifest.avatarType == .twoEyes ? AvatarPosition(x: 0, y: 0.5) : .center)
        }
    }

    func testTimeSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_SYMBOL_TIME_SHEET"] else {
            throw XCTSkip("Set WATCHU_SYMBOL_TIME_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let size = CGSize(width: 480, height: 270)
        for (manifest, position) in timeCases() {
            for (symbol, expression) in [(ExpressionSymbol.exclamation, EyeExpression.wide), (.snores, .sleeping), (.stars, .dizzy)] {
                let placement = AvatarPlacement(scale: 1, position: position)
                let composition = AvatarComposition.resolve(manifest: manifest, placement: placement,
                                                            in: CGRect(origin: .zero, size: size))
                let engine = engine(manifest, expression, symbol, reduceMotion: true)
                engine.symbolOnLeft = composition.symbolOnLeft
                cells.append(.init(manifest: manifest, placement: placement, size: size, frame: engine.frame(atTime: ExpressionSymbolArt.isLasting(symbol) ? 4.3 : 1.3)))
            }
        }
        try StageSheet.draw(cells, columns: 3, to: output, marksSafeArea: true)
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_SYMBOL_SHEET"] else {
            throw XCTSkip("Set WATCHU_SYMBOL_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        for manifest in manifests() {
            let placement: AvatarPlacement
            switch manifest.avatarType {
            case .sprite: placement = AvatarPlacement(scale: 1.1, position: .center)
            case .twoEyes: placement = AvatarPlacement(scale: 0.8, position: .center)
            case .bust: placement = manifest.bustCharacter.tilePlacement
            }
            for (symbol, expression) in Self.pairs {
                let frame = engine(manifest, expression, symbol, reduceMotion: true).frame(atTime: 1.3)
                cells.append(.init(manifest: manifest, placement: placement, size: CGSize(width: 150, height: 112), frame: frame))
            }
        }
        try StageSheet.draw(cells, columns: Self.pairs.count, to: output)
    }

    func testMotionSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_SYMBOL_MOTION_SHEET"] else {
            throw XCTSkip("Set WATCHU_SYMBOL_MOTION_SHEET to a file path to draw the sheet.")
        }
        let step = 0.1, columns = 16, cell = CGSize(width: 150, height: 130)
        let symbols = ExpressionSymbol.allCases
        let size = CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(symbols.count))
        let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        for (row, symbol) in symbols.enumerated() {
            for column in 0..<columns {
                let origin = CGPoint(x: cell.width * CGFloat(column), y: cell.height * CGFloat(row))
                let head = CGRect(x: origin.x - 150, y: origin.y + 70, width: 220, height: 220)
                let color = CGColor(red: 0.41, green: 0.47, blue: 0.63, alpha: 1)
                context.saveGState()
                context.clip(to: CGRect(origin: origin, size: cell).insetBy(dx: 1, dy: 1))
                context.setFillColor(color)
                context.fillEllipse(in: head)
                let pieces = ExpressionSymbolArt.mark(symbol, intensity: 1, at: step * Double(column), reduceMotion: false,
                                                      seat: .beside(head: head, left: false))
                for piece in pieces {
                    context.setAlpha(piece.alpha)
                    context.addPath(piece.path)
                    context.fillPath()
                }
                context.restoreGState()
            }
        }
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                                                                        "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
