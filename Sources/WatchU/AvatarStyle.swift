import CoreGraphics
import Foundation

enum AvatarStyle: String, Codable, CaseIterable, Identifiable {
    case flat, jelly, glass, crystal, softGlow, line

    var id: Self { self }
    var nameKey: String { "appearance.style.\(rawValue)" }

    static func offered(for type: AvatarType) -> [AvatarStyle] {
        allCases.filter { ($0 != .line || type != .twoEyes) && !$0.isShelved }
    }

    var isShelved: Bool { (self == .glass || self == .crystal) && !ShelvedFeatures.areOffered }

    static let lineWidth: CGFloat = 1.0 / 30
    var isOneColour: Bool { self == .line }

    init(from decoder: Decoder) throws {
        let value = try? decoder.singleValueContainer().decode(String.self)
        self = value.flatMap(Self.init(rawValue:)) ?? .flat
    }

    private static func white(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha) }
    private static func black(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha) }

    private static func gradient(_ stops: [(at: CGFloat, color: CGColor)]) -> CGGradient? {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.color) as CFArray,
                   locations: stops.map(\.at))
    }

    static let glassTint: CGFloat = 0.22
    static let lightBackground: CGFloat = 0.6

    func shadeColor(onBody body: CGColor, shade: Double) -> CGColor {
        self == .flat ? AvatarTone.mixed(body, with: Self.black(1), shade) : Self.black(shade)
    }

    func patchColor(onBody body: CGColor) -> CGColor {
        switch self {
        case .flat: return AvatarTone.patch(onBody: body)
        case .glass: return Self.white(0.14)
        case .jelly, .crystal, .softGlow, .line: return Self.white(0.4)
        }
    }

    private static let textureSide = 256
    private static var textures: [String: CGImage] = [:]
    private static let texturesLock = NSLock()

    private static func texture(_ key: String, _ paint: (CGContext) -> Void) -> CGImage? {
        texturesLock.lock()
        defer { texturesLock.unlock() }
        if let made = textures[key] { return made }
        let side = textureSide
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: CGFloat(side), y: -CGFloat(side))
        paint(context)
        guard let image = context.makeImage() else { return nil }
        if textures.count > 48 { textures.removeAll() }
        textures[key] = image
        return image
    }

    private static func linear(_ stops: [(at: CGFloat, color: CGColor)], from start: CGPoint, to end: CGPoint, in context: CGContext) {
        guard let gradient = gradient(stops) else { return }
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func soft(_ color: CGColor, at centre: CGPoint, radii: CGSize, in context: CGContext) {
        guard let gradient = gradient([(0, color), (1, color.copy(alpha: 0) ?? color)]), radii.width > 0 else { return }
        context.saveGState()
        context.translateBy(x: centre.x, y: centre.y)
        context.scaleBy(x: 1, y: radii.height / radii.width)
        context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radii.width, options: [])
        context.restoreGState()
    }

    static let jellyTop: CGFloat = 0.4
    static let jellyDeep: CGFloat = 0.38
    private static let edgeSide: CGFloat = 256

    private static func small(of wanted: CGRect, side: CGFloat,
                              _ paint: (CGContext, CGFloat) -> Void) -> (image: CGImage, area: CGRect)? {
        guard wanted.width > 0, wanted.height > 0, side.isFinite else { return nil }
        let scale = max(side, 8) / max(wanted.width, wanted.height)
        let width = Int((wanted.width * scale).rounded(.up)), height = Int((wanted.height * scale).rounded(.up))
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -wanted.minX, y: -wanted.minY)
        paint(context, scale)
        guard let image = context.makeImage() else { return nil }
        return (image, CGRect(x: wanted.minX, y: wanted.minY, width: CGFloat(width) / scale, height: CGFloat(height) / scale))
    }

    private static func put(_ image: CGImage, over area: CGRect, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: area.minX, y: area.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: area.width, height: area.height))
        context.restoreGState()
    }

    static let glowCore = CGPoint(x: 0.44, y: 0.42)
    static let glowSlide = CGVector(dx: 0.08, dy: 0.06)
    private static let glowLights: [(pale: CGFloat, alpha: CGFloat, blur: CGFloat, shift: CGVector)] = [
        (0.45, 0.75, 0.2, .zero), (0.7, 0.6, 0.045, .zero), (0.5, 0.55, 0.12, CGVector(dx: -0.035, dy: -0.045)),
    ]
    static let grainStrength: CGFloat = 0.06

    static let grain: CGImage? = {
        let side = 256
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> UInt64 {
            seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
            return seed
        }
        var data = [UInt8](repeating: 0, count: side * side * 4)
        for index in 0..<side * side {
            let speck = (CGFloat(next() % 4096) + CGFloat(next() % 4096)) / 4095 - 1
            let alpha = UInt8((abs(speck) * grainStrength * 255).rounded())
            let tone = speck > 0 ? alpha : 0
            data[index * 4] = tone; data[index * 4 + 1] = tone; data[index * 4 + 2] = tone; data[index * 4 + 3] = alpha
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()

    func fill(_ body: CGPath, in context: CGContext, color: CGColor, background: CGColor?, isDrawnCharacter: Bool = false,
              turn: CGVector = .zero, lineFloor: CGFloat = 0, lineWidth: CGFloat? = nil) {
        guard self != .flat else {
            context.addPath(body)
            context.setFillColor(color)
            context.fillPath()
            return
        }
        let sameOnEveryBody = self == .jelly || self == .softGlow
        var box = body.boundingBoxOfPath
        if isDrawnCharacter && sameOnEveryBody {
            let seen = box.intersection(context.boundingBoxOfClipPath)
            if !seen.isNull, seen.width > 1, seen.height > 1 { box = seen }
        }
        guard box.width > 0, box.height > 0 else { return }
        let unit = min(box.width, box.height) * (isDrawnCharacter && !sameOnEveryBody ? 0.5 : 1)
        let isLight = self == .glass && background.map { AvatarTone.luminance($0) > Self.lightBackground } ?? false
        let tone = AvatarTone.parts(color).map { String(Int(($0 * 255).rounded())) }.joined(separator: ".")
        let key = "\(rawValue)/\(tone)/\(isLight)/"
        let white = Self.white(1), black = Self.black(1)
        let edge: (CGFloat) -> CGColor = { isLight ? AvatarTone.mixed(color, with: black, 0.55).copy(alpha: $0) ?? color : Self.white($0) }
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: box.minX + box.width * x, y: box.minY + box.height * y) }
        func unitPoint(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func lay(_ name: String, _ paint: (CGContext) -> Void) {
            guard let image = Self.texture(key + name, paint) else { return }
            context.saveGState()
            context.translateBy(x: box.minX, y: box.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: box.width, height: box.height))
            context.restoreGState()
        }
        func ring(_ width: CGFloat, _ color: CGColor) {
            context.addPath(body.copy(strokingWithWidth: width * 2, lineCap: .round, lineJoin: .round, miterLimit: 1))
            context.setFillColor(color)
            context.fillPath()
        }
        func crescent(of outline: CGPath, away: CGVector, _ color: CGColor) {
            var slide = CGAffineTransform(translationX: away.dx * unit, y: away.dy * unit)
            guard let moved = outline.copy(using: &slide) else { return }
            context.addPath(outline.subtracting(moved))
            context.setFillColor(color)
            context.fillPath()
        }
        func polygon(_ points: [CGPoint], _ color: CGColor) {
            context.addLines(between: points)
            context.closePath()
            context.setFillColor(color)
            context.fillPath()
        }

        context.saveGState()
        context.interpolationQuality = .none
        if self == .glass {
            context.addPath(body)
            context.setFillColor(AvatarTone.mixed(color, with: white, 0.25).copy(alpha: Self.glassTint) ?? color)
            context.fillPath()
        }
        context.addPath(body)
        context.clip()
        switch self {
        case .flat:
            break
        case .line:
            ring(lineWidth ?? max(box.width * Self.lineWidth, lineFloor), color)
        case .jelly:
            let ground = Self.texture(key + "body") {
                Self.linear([(0, AvatarTone.mixed(color, with: white, Self.jellyTop)), (0.5, color),
                             (1, AvatarTone.mixed(color, with: black, Self.jellyDeep))],
                            from: unitPoint(0.5, 0), to: unitPoint(0.5, 1), in: $0)
                let through = AvatarTone.mixed(color, with: white, Self.jellyTop)
                guard let light = Self.gradient([(0, AvatarTone.mixed(color, with: white, 0.8).copy(alpha: 0.7) ?? white),
                                                 (0.5, through.copy(alpha: 0.3) ?? white), (1, through.copy(alpha: 0) ?? white)]) else { return }
                $0.drawRadialGradient(light, startCenter: unitPoint(0.5, 0.98), startRadius: 0, endCenter: unitPoint(0.5, 0.98),
                                      endRadius: 0.55, options: [])
            }
            let device = context.convertToDeviceSpace(box)
            let deep = AvatarTone.mixed(color, with: black, Self.jellyDeep)
            if let filled = Self.small(of: box, side: min(Self.edgeSide, max(device.width, device.height)), { small, scale in
                if let ground { Self.put(ground, over: box, in: small) }
                let away = box.width * 4
                let around = CGMutablePath()
                around.addRect(box.insetBy(dx: -box.width, dy: -box.height).offsetBy(dx: away, dy: 0))
                var aside = CGAffineTransform(translationX: away, y: 0)
                if let moved = body.copy(using: &aside) { around.addPath(moved) }
                for (rise, blur, tone) in [(0.05, 0.1, deep.copy(alpha: 0.6) ?? deep), (-0.03, 0.06, Self.white(0.5))] {
                    small.setShadow(offset: CGSize(width: -away * scale, height: rise * unit * scale), blur: blur * unit * scale, color: tone)
                    small.addPath(around)
                    small.setFillColor(black)
                    small.fillPath(using: .evenOdd)
                }
            }) {
                Self.put(filled.image, over: filled.area, in: context)
            }
        case .softGlow:
            let device = context.convertToDeviceSpace(box)
            let pixels = max(device.width, device.height)
            let core = at(Self.glowCore.x - turn.dx * Self.glowSlide.dx, Self.glowCore.y - turn.dy * Self.glowSlide.dy)
            if let filled = Self.small(of: box, side: min(Self.edgeSide, pixels), { small, scale in
                if let ground = Self.gradient([(0, AvatarTone.mixed(color, with: black, 0.12)), (0.5, color),
                                               (1, AvatarTone.mixed(color, with: white, 0.18))]) {
                    small.drawRadialGradient(ground, startCenter: core, startRadius: 0, endCenter: core, endRadius: unit * 0.72,
                                             options: [.drawsAfterEndLocation])
                }
                let away = box.width * 4
                let around = CGMutablePath()
                around.addRect(box.insetBy(dx: -box.width, dy: -box.height).offsetBy(dx: away, dy: 0))
                var aside = CGAffineTransform(translationX: away, y: 0)
                if let moved = body.copy(using: &aside) { around.addPath(moved) }
                for light in Self.glowLights {
                    let tone = AvatarTone.mixed(color, with: white, light.pale).copy(alpha: light.alpha) ?? white
                    small.setShadow(offset: CGSize(width: (light.shift.dx * unit - away) * scale, height: -light.shift.dy * unit * scale),
                                    blur: light.blur * unit * scale, color: tone)
                    small.addPath(around)
                    small.setFillColor(black)
                    small.fillPath(using: .evenOdd)
                }
            }) {
                Self.put(filled.image, over: filled.area, in: context)
            }
            if let grain = Self.grain {
                let toDevice = context.userSpaceToDeviceSpaceTransform
                let corner = box.origin.applying(toDevice)
                context.saveGState()
                context.concatenate(toDevice.inverted())
                context.draw(grain, in: CGRect(x: corner.x.rounded(), y: corner.y.rounded(), width: CGFloat(grain.width),
                                               height: CGFloat(grain.height)), byTiling: true)
                context.restoreGState()
            }
        case .glass:
            context.setFillColor(edge(0.07))
            context.fillEllipse(in: CGRect(x: box.minX - box.width * 0.2, y: box.minY - box.height * 0.5,
                                           width: box.width * 1.4, height: box.height))
            ring(unit * 0.012, edge(0.35))
            crescent(of: body, away: CGVector(dx: 0.035, dy: 0.035), edge(0.9))
            crescent(of: body, away: CGVector(dx: -0.018, dy: -0.018), edge(0.4))
            let centre = at(0.5, 0.5)
            var inward = CGAffineTransform(translationX: centre.x, y: centre.y).scaledBy(x: 0.8, y: 0.8)
                .translatedBy(x: -centre.x, y: -centre.y)
            if !isDrawnCharacter, let inner = body.copy(using: &inward) {
                crescent(of: inner, away: CGVector(dx: 0.02, dy: 0.02), edge(0.45))
                crescent(of: inner, away: CGVector(dx: -0.012, dy: -0.012), edge(0.18))
            }
        case .crystal:
            lay("ground") {
                guard let glow = Self.gradient([(0, AvatarTone.mixed(color, with: white, 0.38)), (0.6, color),
                                                (1, AvatarTone.mixed(color, with: black, 0.25))]) else { return }
                $0.drawRadialGradient(glow, startCenter: unitPoint(0.42, 0.4), startRadius: 0, endCenter: unitPoint(0.42, 0.4),
                                      endRadius: 0.66, options: [.drawsAfterEndLocation])
            }
            let peak = at(0.42, 0.44)
            let corners = [at(-0.1, 0.15), at(0.35, -0.1), at(1.1, 0.2), at(1.1, 0.85), at(0.4, 1.1), at(-0.1, 0.7)]
            let tones = [Self.white(0.17), Self.white(0.05), Self.black(0.1), Self.black(0.2), Self.black(0.07), Self.white(0.08)]
            for (index, tone) in tones.enumerated() {
                polygon([peak, corners[index], corners[(index + 1) % corners.count]], tone)
            }
            polygon(corners.map { CGPoint(x: peak.x + ($0.x - peak.x) * 0.36, y: peak.y + ($0.y - peak.y) * 0.36) }, Self.white(0.12))
            ring(unit * 0.012, Self.white(0.22))
            crescent(of: body, away: CGVector(dx: 0.03, dy: 0.03), Self.white(0.6))
            crescent(of: body, away: CGVector(dx: -0.015, dy: -0.015), Self.white(0.25))
            polygon([at(0.17, 0.35), at(0.34, 0.15), at(0.39, 0.19), at(0.22, 0.39)], Self.white(0.5))
            let spark = at(0.72, 0.25), reach = unit * 0.075, waist = reach * 0.2
            polygon([CGPoint(x: spark.x, y: spark.y - reach), CGPoint(x: spark.x + waist, y: spark.y - waist),
                     CGPoint(x: spark.x + reach, y: spark.y), CGPoint(x: spark.x + waist, y: spark.y + waist),
                     CGPoint(x: spark.x, y: spark.y + reach), CGPoint(x: spark.x - waist, y: spark.y + waist),
                     CGPoint(x: spark.x - reach, y: spark.y), CGPoint(x: spark.x - waist, y: spark.y - waist)], Self.white(0.9))
        }
        context.restoreGState()
    }
}
