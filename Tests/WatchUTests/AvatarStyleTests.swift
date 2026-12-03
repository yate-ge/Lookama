import CoreGraphics
import XCTest
@testable import WatchU

final class AvatarStyleTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private static let side = 240
    private let bodyColor = CGColor.avatar(hex: "#677498")

    private func manifest(_ shape: String = "cercle", style: AvatarStyle? = nil) -> AvatarManifest {
        var manifest = AvatarManifest.default
        manifest.bodyShape = shape
        manifest.style = style
        manifest.glow = nil
        return manifest
    }

    private func pixels(_ style: AvatarStyle, body: CGPath, background: CGColor? = nil) throws -> [UInt8] {
        let side = Self.side
        var data = [UInt8](repeating: 0, count: side * side * 4)
        try data.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                  bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
            context.scaleBy(x: 1, y: -1)
            style.fill(body, in: context, color: bodyColor, background: background)
        }
        return data
    }

    func testASchemeWithoutAStyleIsFlat() throws {
        XCTAssertEqual(manifest().bodyStyle, .flat)
        let old = try JSONDecoder().decode(AvatarManifest.self, from: try JSONEncoder().encode(manifest()))
        XCTAssertNil(old.style)
        XCTAssertEqual(old.bodyStyle, .flat)
        let newer = try JSONDecoder().decode(AvatarManifest.self, from: Data(String(decoding: try JSONEncoder().encode(manifest(style: .jelly)), as: UTF8.self).replacingOccurrences(of: "\"jelly\"", with: "\"velvet\"").utf8))
        XCTAssertEqual(newer.bodyStyle, .flat)
        for style in AvatarStyle.allCases {
            let saved = try JSONEncoder().encode(manifest(style: style))
            XCTAssertEqual(try JSONDecoder().decode(AvatarManifest.self, from: saved).bodyStyle, style)
            XCTAssertNoThrow(try AvatarPackLoader.validate(manifest(style: style)))
        }
    }

    func testTwoEyesHaveNoBodyToFill() {
        var eyes = manifest(style: .jelly)
        eyes.type = .twoEyes
        XCTAssertEqual(eyes.bodyStyle, .flat)
        XCTAssertEqual(NativeBloubFrame.atRest(eyes).style, .flat)
    }

    func testTheFrameCarriesTheSchemesStyle() {
        for style in AvatarStyle.allCases {
            XCTAssertEqual(NativeBloubFrame.atRest(manifest(style: style)).style, style)
            var bust = manifest(style: style)
            bust.type = .bust
            XCTAssertEqual(NativeBloubFrame.atRest(bust).style, AvatarStyle.offered(for: .bust).contains(style) ? style : .flat)
        }
        let flat = NativeBloubFrame.atRest(manifest()), jelly = NativeBloubFrame.atRest(manifest(style: .jelly))
        XCTAssertEqual(flat.bodyPath.boundingBoxOfPath, jelly.bodyPath.boundingBoxOfPath)
        XCTAssertEqual(flat.eyes.map(\.transform), jelly.eyes.map(\.transform))
    }

    func testEveryStyleStaysInsideTheOutline() throws {
        for shape in AvatarCatalog.shapeOptions {
            let body = NativeBloubFrame.atRest(manifest(shape.id)).bodyPath
            let near = body.copy(strokingWithWidth: 3, lineCap: .round, lineJoin: .round, miterLimit: 1)
            for style in AvatarStyle.allCases {
                let data = try pixels(style, body: body)
                var painted = 0
                for y in 0..<Self.side {
                    for x in 0..<Self.side where data[(y * Self.side + x) * 4 + 3] > 0 {
                        painted += 1
                        let point = CGPoint(x: Double(x) + 0.5 - Double(Self.side) / 2, y: Double(y) + 0.5 - Double(Self.side) / 2)
                        if !body.contains(point) && !near.contains(point) {
                            return XCTFail("\(style) paints outside \(shape.id) at \(point)")
                        }
                    }
                }
                XCTAssertGreaterThan(painted, style == .line ? 2000 : 5000, "\(style) on \(shape.id)")
            }
        }
    }

    func testTheStylesLookDifferent() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        let drawn = try AvatarStyle.allCases.map { try pixels($0, body: body) }
        for a in drawn.indices {
            for b in drawn.indices where a < b { XCTAssertNotEqual(drawn[a], drawn[b]) }
        }
        let flat = drawn[0], middle = (Self.side / 2 * Self.side + Self.side / 2) * 4
        XCTAssertEqual(Array(flat[middle..<middle + 4]), [0x67, 0x74, 0x98, 0xFF])
        let quarter = (Self.side / 3 * Self.side + Self.side / 3) * 4
        XCTAssertEqual(Array(flat[quarter..<quarter + 4]), [0x67, 0x74, 0x98, 0xFF])
    }

    func testGlassShowsWhatIsBehindIt() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        let middle = (Self.side / 2 * Self.side + Self.side / 2) * 4
        XCTAssertLessThan(try pixels(.glass, body: body)[middle + 3], 100)
        for style in [AvatarStyle.flat, .jelly, .crystal, .softGlow] {
            XCTAssertEqual(try pixels(style, body: body)[middle + 3], 255, "\(style)")
        }
    }

    func testGlassTurnsItsEdgeDarkOnALightBackground() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        func brightest(_ background: CGColor) throws -> Int {
            let data = try pixels(.glass, body: body, background: background)
            var most = 0
            for at in stride(from: 0, to: data.count, by: 4) where data[at + 3] > 200 {
                let sum: Int = Int(data[at]) + Int(data[at + 1]) + Int(data[at + 2])
                most = max(most, sum)
            }
            return most
        }
        XCTAssertGreaterThan(try brightest(.avatar(hex: "#000000")), 600)
        XCTAssertLessThan(try brightest(.avatar(hex: "#F4F1EA")), 400)
    }

    func testAJellyBodyIsLightAboveAndDeepBelow() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        let data = try pixels(.jelly, body: body)
        func tone(_ x: Int, _ y: Int) -> Int {
            let at = (y * Self.side + x) * 4
            return Int(data[at]) + Int(data[at + 1]) + Int(data[at + 2])
        }
        let middle = Self.side / 2
        XCTAssertGreaterThan(tone(middle, 26), tone(middle, middle) + 60)
        XCTAssertLessThan(tone(middle + 80, middle + 45), tone(middle, middle) - 30)
        XCTAssertGreaterThan(tone(middle, Self.side - 30), tone(middle + 60, Self.side - 55) + 30)
    }

    func testABustsJellyIsLaidOverWhatIsOnScreen() throws {
        let side = Self.side
        var body = CGAffineTransform(translationX: 0, y: 0)
        let tall = CGPath(roundedRect: CGRect(x: -80, y: -100, width: 160, height: 1000), cornerWidth: 70, cornerHeight: 70, transform: &body)
        func tones(drawn: Bool) throws -> (top: Int, bottom: Int) {
            var data = [UInt8](repeating: 0, count: side * side * 4)
            try data.withUnsafeMutableBytes { bytes in
                let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                      bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
                context.scaleBy(x: 1, y: -1)
                context.clip(to: CGRect(x: -CGFloat(side) / 2, y: -CGFloat(side) / 2, width: CGFloat(side), height: CGFloat(side)))
                AvatarStyle.jelly.fill(tall, in: context, color: bodyColor, background: nil, isDrawnCharacter: drawn)
            }
            func tone(_ x: Int, _ y: Int) -> Int {
                let at = (y * side + x) * 4
                return Int(data[at]) + Int(data[at + 1]) + Int(data[at + 2])
            }
            return (tone(side / 2, 60), tone(side / 2 + 60, side - 12))
        }
        let bust = try tones(drawn: true), whole = try tones(drawn: false)
        XCTAssertGreaterThan(bust.top - bust.bottom, 90)
        XCTAssertGreaterThan(bust.top - bust.bottom, (whole.top - whole.bottom) + 40)
    }

    func testALineBustIsOneColourAndNotFilled() throws {
        var scheme = AvatarManifest.starter(.bust)
        scheme.style = .line
        scheme.glow = nil
        let frame = NativeBloubFrame.atRest(scheme)
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
        let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive, sizeMultiplier: 1,
                                             position: AvatarManifest.bustPosition)
        let width = Int(bounds.width), height = Int(bounds.height)
        var data = [UInt8](repeating: 0, count: width * height * 4)
        try data.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                                  bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: 0, y: bounds.height)
            context.scaleBy(x: 1, y: -1)
            frame.draw(in: context, layout: layout, bodyColor: .avatar(hex: "#F5B82E"), eyeColor: .avatar(hex: "#6DB33F"),
                       backgroundColor: .avatar(hex: "#000000"))
        }
        var painted = 0, clear = 0, green = 0
        for at in stride(from: 0, to: data.count, by: 4) {
            if data[at + 3] > 200 {
                painted += 1
                if Int(data[at + 1]) > Int(data[at]) + 30 { green += 1 }
            } else if data[at + 3] == 0 { clear += 1 }
        }
        XCTAssertGreaterThan(painted, 300)
        XCTAssertEqual(green, 0)
        XCTAssertGreaterThan(clear, width * height * 8 / 10)
    }

    func testPatchesOnAFlatBodyKeepTheirTone() {
        let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        XCTAssertEqual(AvatarStyle.flat.shadeColor(onBody: bodyColor, shade: 0.2), AvatarTone.mixed(bodyColor, with: black, 0.2))
        XCTAssertEqual(AvatarStyle.flat.patchColor(onBody: bodyColor), AvatarTone.patch(onBody: bodyColor))
        XCTAssertEqual(AvatarStyle.jelly.shadeColor(onBody: bodyColor, shade: 0.2).alpha, 0.2, accuracy: 0.001)
    }

    func testAStyledBodyIsCheapToDraw() throws {
        guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] != "true" else {
            throw XCTSkip("Drawing speed is not measured on GitHub.")
        }
        let body = NativeBloubFrame.atRest(manifest("etoile")).bodyPath
        var scale = CGAffineTransform(scaleX: 8, y: 8)
        let large = try XCTUnwrap(body.copy(using: &scale))
        let side = 2000
        let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
        for style in AvatarStyle.allCases {
            let start = CFAbsoluteTimeGetCurrent()
            for _ in 0..<20 { style.fill(large, in: context, color: bodyColor, background: nil) }
            let each = (CFAbsoluteTimeGetCurrent() - start) / 20 * 1000
            print("style \(style.rawValue): \(String(format: "%.2f", each)) ms for a 1600 px body")
            XCTAssertLessThan(each, 30, "\(style)")
        }
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_STYLE_SHEET"] else {
            throw XCTSkip("Set WATCHU_STYLE_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let size = CGSize(width: 220, height: 190)
        func row(_ placement: AvatarPlacement = AvatarPlacement(scale: 0.95, position: .center), _ edit: (inout AvatarManifest) -> Void) {
            for style in AvatarStyle.allCases {
                var scheme = manifest(style: style)
                edit(&scheme)
                cells.append(.init(manifest: scheme, placement: placement, size: size))
            }
        }
        for shape in AvatarCatalog.shapeOptions { row { $0.bodyShape = shape.id } }
        row { $0.bodyColor = "#E8604C"; $0.glow = AvatarGlow() }
        row { $0.bodyColor = "#3ECF8E"; $0.backgroundColor = "#F4F1EA"; $0.eyeColor = "#1F2A24" }
        row { $0.bodyColor = "#EDEBE6"; $0.eyeColor = "#22252B" }
        row { $0.bodyShape = "nuage"; $0.accessories = [.beanie, .roundGlasses, .bowTie]; $0.nose = .dot; $0.mouth = .smile }
        let bust = AvatarPlacement(scale: 1, position: AvatarManifest.bustPosition)
        row(bust) { $0 = AvatarManifest.starter(.bust); $0.glow = nil }
        row(bust) { $0 = AvatarManifest.starter(.bust); $0.glow = nil; $0.facing = 35; $0.backgroundColor = "#F4F1EA" }
        let styles = AvatarStyle.allCases
        for index in cells.indices { cells[index].manifest.style = styles[index % styles.count] }
        try StageSheet.draw(cells, columns: styles.count, to: output)
    }

    func testJellySheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_JELLY_SHEET"] else {
            throw XCTSkip("Set WATCHU_JELLY_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let size = CGSize(width: 330, height: 186)
        func cell(_ gaze: CGPoint? = nil, _ edit: (inout AvatarManifest) -> Void) {
            var scheme = manifest(style: .jelly)
            scheme.glow = AvatarGlow()
            edit(&scheme)
            var cell = StageSheet.Cell(manifest: scheme, placement: AvatarPlacement(scale: 0.95, position: .center), size: size)
            if let gaze {
                let engine = NativeBloubEngine()
                engine.update(manifest: scheme, gaze: gaze, expression: .neutral, atTime: 0)
                engine.update(manifest: scheme, gaze: gaze, expression: .neutral, atTime: 3)
                cell.frame = engine.frame(atTime: 5)
            }
            cells.append(cell)
        }
        cell { _ in }
        cell { $0.bodyColor = "#3ECF8E"; $0.backgroundColor = "#06140F"; $0.eyeColor = "#0A1A14" }
        cell { $0.bodyColor = "#F0B429"; $0.backgroundColor = "#17100C"; $0.eyeColor = "#22180A"; $0.bodyShape = "capsule" }
        cell { $0.bodyColor = "#3B93F0"; $0.bodyShape = "squircle" }
        cell { $0.bodyColor = "#F1EFE9"; $0.eyeColor = "#111114" }
        cell { $0.bodyColor = "#0A0A0C"; $0.backgroundColor = "#F0EFEA"; $0.bodyShape = "squircle"; $0.glow = nil }
        cell { $0.bodyColor = "#E83FB8"; $0.backgroundColor = "#F4F1EA"; $0.glow = nil }
        cell { $0.bodyShape = "nuage"; $0.accessories = [.beanie, .roundGlasses, .bowTie]; $0.nose = .dot; $0.mouth = .smile }
        for shape in AvatarCatalog.shapeOptions { cell { $0.bodyShape = shape.id } }
        while cells.count % 4 != 0 { cell { _ in } }
        for y in [-1.0, 0, 1] {
            for x in [-1.0, -0.5, 0.5, 1] { cell(CGPoint(x: x, y: y)) { _ in } }
        }
        for x in [-1.0, -0.5, 0.5, 1] { cell(CGPoint(x: x, y: -0.4)) { $0.bodyShape = "triangle" } }
        for x in [-1.0, -0.5, 0.5, 1] { cell(CGPoint(x: x, y: 0.4)) { $0.bodyShape = "capsule"; $0.bodyColor = "#F0B429" } }
        let bust = AvatarPlacement(scale: 1, position: AvatarManifest.bustPosition)
        for style in [AvatarStyle.jelly, .softGlow, .line] {
            for (facing, background) in [(0.0, "#000000"), (35, "#000000"), (-35, "#F4F1EA"), (0, "#F4F1EA")] {
                var scheme = AvatarManifest.starter(.bust)
                scheme.style = style
                scheme.facing = facing
                scheme.backgroundColor = background
                cells.append(StageSheet.Cell(manifest: scheme, placement: bust, size: size))
            }
        }
        for (facing, background, wears) in [(0.0, "#000000", [AvatarAccessory.roundGlasses, .bowTie]), (35, "#F4F1EA", [.sunglasses]),
                                             (-35, "#000000", [.goldGlasses, .bowTie]), (60, "#F4F1EA", [])] {
            var scheme = AvatarManifest.starter(.bust)
            scheme.style = .line
            scheme.glow = nil
            scheme.facing = facing
            scheme.backgroundColor = background
            scheme.accessories = wears
            scheme.nose = .dot
            cells.append(StageSheet.Cell(manifest: scheme, placement: bust, size: size))
        }
        try StageSheet.draw(cells, columns: 4, to: output)
    }

    private func softGlow(_ body: CGPath, side: Int = AvatarStyleTests.side, turn: CGVector = .zero) throws -> [UInt8] {
        var data = [UInt8](repeating: 0, count: side * side * 4)
        try data.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                  bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
            context.scaleBy(x: 1, y: -1)
            AvatarStyle.softGlow.fill(body, in: context, color: bodyColor, background: nil, turn: turn)
        }
        return data
    }

    func testSoftGlowIsBrightestInsideItsEdge() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        let side = Self.side, data = try softGlow(body)
        func light(_ x: Int, _ y: Int) -> Int {
            let at = ((y + side / 2) * side + x + side / 2) * 4
            return Int(data[at]) + Int(data[at + 1]) + Int(data[at + 2])
        }
        let middle = light(-12, -16)
        for (x, y) in [(-92, 0), (92, 0), (0, -92), (0, 92)] { XCTAssertGreaterThan(light(x, y), middle + 60, "\(x), \(y)") }
        XCTAssertLessThan(light(40, 0), light(92, 0) - 40)
        XCTAssertGreaterThan(light(64, 64), light(-64, -64) + 15)
    }

    func testSoftGlowsMiddleSlidesAgainstTheTurn() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        let side = Self.side
        func deepest(_ turn: CGVector) throws -> Double {
            let data = try softGlow(body, turn: turn)
            var least = Int.max, sum = 0.0, count = 0.0
            for pass in 0..<2 {
                for x in -80...80 {
                    let at = ((side / 2 - 16) * side + x + side / 2) * 4
                    let value = Int(data[at]) + Int(data[at + 1]) + Int(data[at + 2])
                    if pass == 0 { least = min(least, value) } else if value <= least + 2 { sum += Double(x); count += 1 }
                }
            }
            return sum / max(count, 1)
        }
        let ahead = try deepest(.zero)
        XCTAssertLessThan(try deepest(CGVector(dx: 0.5, dy: 0)), ahead - 4)
        XCTAssertGreaterThan(try deepest(CGVector(dx: -0.5, dy: 0)), ahead + 4)
        func frame(_ gaze: CGPoint) -> NativeBloubFrame {
            let engine = NativeBloubEngine()
            engine.update(manifest: manifest(style: .softGlow), gaze: gaze, expression: .neutral, atTime: 0)
            engine.update(manifest: manifest(style: .softGlow), gaze: gaze, expression: .neutral, atTime: 3)
            return engine.frame(atTime: 5)
        }
        XCTAssertGreaterThan(frame(CGPoint(x: 1, y: 0)).turn.dx, 0.3)
        XCTAssertLessThan(frame(CGPoint(x: -1, y: 0)).turn.dx, -0.3)
        XCTAssertGreaterThan(frame(CGPoint(x: 0, y: 1)).turn.dy, frame(CGPoint(x: 0, y: -1)).turn.dy + 0.3)
    }

    func testSoftGlowsGrainStaysOnePixelFine() throws {
        func changes(scale: CGFloat) throws -> Int {
            var grow = CGAffineTransform(scaleX: scale, y: scale)
            let body = try XCTUnwrap(NativeBloubFrame.atRest(manifest()).bodyPath.copy(using: &grow))
            let side = Int(240 * scale), data = try softGlow(body, side: side)
            var count = 0
            for x in 0..<100 {
                let at = ((side / 2) * side + side / 2 - 50 + x) * 4
                if data[at..<at + 3] != data[at + 4..<at + 7] { count += 1 }
            }
            return count
        }
        XCTAssertGreaterThan(try changes(scale: 1), 40)
        XCTAssertGreaterThan(try changes(scale: 6), 40)
    }

    func testSoftGlowsGrainDoesNotPaleTheBody() throws {
        let grain = try XCTUnwrap(AvatarStyle.grain)
        let bytes = try XCTUnwrap(grain.dataProvider?.data as Data?)
        var lighter = 0.0, darker = 0.0, strongest = 0
        for index in 0..<grain.width * grain.height {
            let tone = Int(bytes[index * 4]), alpha = Int(bytes[index * 4 + 3])
            if tone > 0 { lighter += Double(alpha) } else { darker += Double(alpha) }
            strongest = max(strongest, alpha)
        }
        XCTAssertEqual(lighter / darker, 1, accuracy: 0.03)
        XCTAssertLessThanOrEqual(CGFloat(strongest), AvatarStyle.grainStrength * 255 + 1)
    }

    func testSoftGlowSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_GLOW_SHEET"] else {
            throw XCTSkip("Set WATCHU_GLOW_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let size = CGSize(width: 330, height: 186)
        func cell(_ gaze: CGPoint? = nil, _ edit: (inout AvatarManifest) -> Void) {
            var scheme = manifest(style: .softGlow)
            scheme.glow = AvatarGlow()
            edit(&scheme)
            var cell = StageSheet.Cell(manifest: scheme, placement: AvatarPlacement(scale: 0.95, position: .center), size: size)
            if let gaze {
                let engine = NativeBloubEngine()
                engine.update(manifest: scheme, gaze: gaze, expression: .neutral, atTime: 0)
                engine.update(manifest: scheme, gaze: gaze, expression: .neutral, atTime: 3)
                cell.frame = engine.frame(atTime: 5)
            }
            cells.append(cell)
        }
        cell { _ in }
        cell { $0.bodyColor = "#4E8EF7"; $0.backgroundColor = "#050B16"; $0.eyeColor = "#FFFFFF" }
        cell { $0.bodyColor = "#F1EFE9"; $0.eyeColor = "#111114" }
        cell { $0.bodyColor = "#23263A" }
        cell { $0.bodyColor = "#E83FB8"; $0.backgroundColor = "#F4F1EA"; $0.eyeColor = "#FFFFFF"; $0.glow = nil }
        cell { $0.bodyColor = "#0A0A0C"; $0.backgroundColor = "#F0EFEA"; $0.glow = nil }
        cell { $0.bodyColor = "#F0B429"; $0.backgroundColor = "#17100C"; $0.eyeColor = "#22180A" }
        cell { $0.bodyShape = "nuage"; $0.accessories = [.roundGlasses, .bowTie]; $0.nose = .dot; $0.mouth = .smile }
        for shape in AvatarCatalog.shapeOptions { cell { $0.bodyShape = shape.id } }
        while cells.count % 4 != 0 { cell { _ in } }
        for y in [-1.0, 0, 1] {
            for x in [-1.0, -0.5, 0.5, 1] { cell(CGPoint(x: x, y: y)) { $0.bodyColor = "#4E8EF7"; $0.eyeColor = "#FFFFFF" } }
        }
        try StageSheet.draw(cells, columns: 4, to: output)
    }

    private func lineScheme(_ shape: String = "cercle", _ edit: (inout AvatarManifest) -> Void = { _ in }) -> AvatarManifest {
        var scheme = manifest(shape, style: .line)
        edit(&scheme)
        return scheme
    }

    func testALineBodyIsOnlyItsOutline() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        let data = try pixels(.line, body: body)
        let side = Self.side, middle = (side / 2 * side + side / 2) * 4
        XCTAssertEqual(data[middle + 3], 0)
        let edge = (side / 2 * side + (side / 2 - 95)) * 4
        XCTAssertEqual(Array(data[edge..<edge + 4]), [0x67, 0x74, 0x98, 0xFF])
        XCTAssertEqual(data[(side / 2 * side + (side / 2 - 85)) * 4 + 3], 0)
    }

    func testALineNeverGetsThinnerThanItsFloor() throws {
        let body = NativeBloubFrame.atRest(manifest()).bodyPath
        let side = Self.side
        var data = [UInt8](repeating: 0, count: side * side * 4)
        try data.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                  bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
            AvatarStyle.line.fill(body, in: context, color: bodyColor, background: nil, lineFloor: 30)
        }
        XCTAssertEqual(data[(side / 2 * side + (side / 2 - 75)) * 4 + 3], 255)
    }

    func testOnlyABlobCanBeALine() {
        for type in [AvatarType.sprite, .bust] {
            XCTAssertTrue(AvatarStyle.offered(for: type).contains(.line))
            var scheme = manifest(style: .line)
            scheme.type = type
            XCTAssertEqual(scheme.bodyStyle, .line)
        }
        XCTAssertFalse(AvatarStyle.offered(for: .twoEyes).contains(.line))
        var eyes = manifest(style: .line)
        eyes.type = .twoEyes
        XCTAssertEqual(eyes.bodyStyle, .flat)
        XCTAssertEqual(lineScheme().bodyStyle, .line)
    }

    func testChoosingTheLineSwitchesTheGlowOff() {
        var scheme = manifest()
        scheme.glow = AvatarGlow(isEnabled: true)
        scheme.choose(.jelly)
        XCTAssertEqual(scheme.glow?.isEnabled, true)
        scheme.choose(.line)
        XCTAssertEqual(scheme.bodyStyle, .line)
        XCTAssertEqual(scheme.glow?.isEnabled, false)
        scheme.glow?.isEnabled = true
        XCTAssertEqual(scheme.bodyStyle, .line)
        scheme.choose(.flat)
        XCTAssertNil(scheme.style)
        XCTAssertEqual(scheme.glow?.isEnabled, true)
    }

    func testALineBodyHasOneColour() throws {
        let scheme = lineScheme { $0.eyeColor = "#FF0000"; $0.nose = .snout; $0.mouth = .open; $0.accessories = [.roundGlasses, .bowTie] }
        let frame = NativeBloubFrame.atRest(scheme)
        let side = 400
        var data = [UInt8](repeating: 0, count: side * side * 4)
        try data.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                  bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: 0, y: CGFloat(side))
            context.scaleBy(x: 1, y: -1)
            let bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive, sizeMultiplier: 1, position: .center)
            frame.draw(in: context, layout: layout, bodyColor: bodyColor, eyeColor: .avatar(hex: scheme.eyeColor),
                       accessories: scheme.accessories ?? [], glow: nil, backgroundColor: .avatar(hex: "#000000"))
        }
        var solid = 0
        for at in stride(from: 0, to: data.count, by: 4) where data[at + 3] == 255 {
            solid += 1
            if abs(Int(data[at]) - 0x67) > 2 || abs(Int(data[at + 1]) - 0x74) > 2 || abs(Int(data[at + 2]) - 0x98) > 2 {
                return XCTFail("a pixel of another colour: \(data[at]), \(data[at + 1]), \(data[at + 2])")
            }
        }
        XCTAssertGreaterThan(solid, 1500)
    }

    func testALineBodyHasNothingInsideItsOutline() throws {
        for shape in ["robot"] {
            let frame = NativeBloubFrame.atRest(lineScheme(shape))
            let side = 400
            var data = [UInt8](repeating: 0, count: side * side * 4)
            try data.withUnsafeMutableBytes { bytes in
                let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                      bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.translateBy(x: 0, y: CGFloat(side))
                context.scaleBy(x: 1, y: -1)
                let bounds = CGRect(x: 0, y: 0, width: side, height: side)
                let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive, sizeMultiplier: 1, position: .center)
                frame.draw(in: context, layout: layout, bodyColor: bodyColor, eyeColor: bodyColor, backgroundColor: nil)
            }
            var other = 0
            for at in stride(from: 0, to: data.count, by: 4) where data[at + 3] > 200 {
                let alpha = Double(data[at + 3]) / 255
                if abs(Double(data[at]) / alpha - 0x67) > 6 { other += 1 }
            }
            XCTAssertEqual(other, 0, shape)
        }
    }

    func testLineSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_LINE_SHEET"] else {
            throw XCTSkip("Set WATCHU_LINE_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        func cell(_ size: CGSize = CGSize(width: 330, height: 220), gaze: CGPoint? = nil, _ edit: (inout AvatarManifest) -> Void) {
            var scheme = lineScheme()
            edit(&scheme)
            var cell = StageSheet.Cell(manifest: scheme, placement: AvatarPlacement(scale: 0.95, position: .center), size: size)
            if let gaze {
                let engine = NativeBloubEngine()
                engine.update(manifest: scheme, gaze: gaze, expression: .neutral, atTime: 0)
                engine.update(manifest: scheme, gaze: gaze, expression: .neutral, atTime: 3)
                cell.frame = engine.frame(atTime: 5)
            }
            cells.append(cell)
        }
        for shape in AvatarCatalog.shapeOptions { cell { $0.bodyShape = shape.id } }
        cell { $0.bodyColor = "#000000"; $0.backgroundColor = "#FFFFFF" }
        cell(CGSize(width: 70, height: 39)) { _ in }
        for palette in AvatarCatalog.palettes { cell { palette.apply(to: &$0) } }
        cell { $0.bodyColor = "#071A17"; $0.backgroundColor = "#2FBFA0" }
        cell { $0.glow = AvatarGlow() }
        for (x, y) in [(-1.0, 0.0), (-0.6, -0.7), (1, 0), (0, -1), (0, 1)] { cell(gaze: CGPoint(x: x, y: y)) { _ in } }
        cell(gaze: CGPoint(x: -1, y: 0)) { $0.bodyShape = "nuage" }
        let faces: [(NoseStyle, MouthStyle)] = [(.dot, .smile), (.triangle, .cat), (.oval, .line), (.snout, .round), (.none, .open)]
        for (nose, mouth) in faces { cell { $0.nose = nose; $0.mouth = mouth } }
        cell { $0.accessories = [.bowTie]; $0.mouth = .smile }
        for eyewear in [AvatarAccessory.glasses, .roundGlasses, .goldGlasses, .sunglasses, .monocle] { cell { $0.accessories = [eyewear] } }
        cell { $0.bodyShape = "nuage"; $0.accessories = [.roundGlasses, .bowTie]; $0.nose = .dot; $0.mouth = .smile }
        cell(gaze: CGPoint(x: 1, y: 0)) { $0.accessories = [.sunglasses, .bowTie]; $0.mouth = .smile }
        cell { AvatarCatalog.palettes[4].apply(to: &$0); $0.accessories = [.goldGlasses, .bowTie]; $0.mouth = .smile }
        try StageSheet.draw(cells, columns: 6, to: output)
    }
}
