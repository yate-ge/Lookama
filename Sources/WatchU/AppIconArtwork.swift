import SwiftUI
#if os(macOS)
import AppKit
#endif

enum AppIconArtwork {
    private static let canvas: CGFloat = 1024
    private static let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    private static let cornerRadius: CGFloat = 185.4

    private static let bodyCenter = CGPoint(x: 616, y: 656)
    private static let bodyRadius: CGFloat = 380
    private static let lightRadius: CGFloat = 880
    private static let eyes: [(center: CGPoint, radii: CGSize, turn: CGFloat)] = [
        (CGPoint(x: -0.441, y: -0.241), CGSize(width: 0.173, height: 0.189), 24),
        (CGPoint(x: 0.073, y: -0.275), CGSize(width: 0.198, height: 0.193), 0),
    ]

    private static let markCenter = CGPoint(x: 188, y: 272)
    private static let markScale: CGFloat = 4.8
    private static let tickFlight: CGFloat = 6
    private static let tickAlpha: CGFloat = 0.6
    private static let tickTurns: [CGFloat] = [38, 62]

    private static let markColor: UInt32 = 0xF9DD30

    static func appIcon(side: Int = 1024) -> CGImage? {
        guard side > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        drawAppIcon(in: context, side: CGFloat(side))
        return context.makeImage()
    }

    static func iOSAppIcon(side: Int = 1024) -> CGImage? {
        guard side > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        drawAppIcon(in: context, side: CGFloat(side), fullBleed: true)
        return context.makeImage()
    }

    static func drawAppIcon(in context: CGContext, side: CGFloat, fullBleed: Bool = false) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return }
        context.saveGState()
        context.translateBy(x: 0, y: side)
        if fullBleed {
            context.scaleBy(x: side / tile.width, y: -side / tile.height)
            context.translateBy(x: -tile.minX, y: -tile.minY)
        } else {
            context.scaleBy(x: side / canvas, y: -side / canvas)
        }
        let shape = fullBleed ? CGPath(rect: tile, transform: nil)
            : CGPath(roundedRect: tile, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        context.saveGState()
        if !fullBleed {
            context.setShadow(offset: CGSize(width: 0, height: -10 * side / canvas), blur: 22 * side / canvas,
                              color: CGColor(gray: 0, alpha: 0.32))
        }
        context.setFillColor(color(0x110E04))
        context.addPath(shape)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(shape)
        context.clip()
        context.translateBy(x: tile.minX, y: tile.minY)
        drawCharacter(in: context, space: space)
        context.restoreGState()

        guard !fullBleed else { context.restoreGState(); return }
        context.addPath(CGPath(roundedRect: tile.insetBy(dx: 1, dy: 1), cornerWidth: cornerRadius - 1,
                               cornerHeight: cornerRadius - 1, transform: nil))
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.12))
        context.setLineWidth(2)
        context.strokePath()
        context.restoreGState()
    }

    private static func drawCharacter(in context: CGContext, space: CGColorSpace) {
        func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient? {
            CGGradient(colorsSpace: space, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))
        }
        if let light = gradient([(0, color(0x453E0D)), (0.43, color(0x453E0D)), (0.58, color(0x39310B)), (1, color(0x110E04))]) {
            context.drawRadialGradient(light, startCenter: bodyCenter, startRadius: 0, endCenter: bodyCenter,
                                       endRadius: lightRadius, options: .drawsAfterEndLocation)
        }

        let body = CGRect(x: bodyCenter.x - bodyRadius, y: bodyCenter.y - bodyRadius, width: bodyRadius * 2, height: bodyRadius * 2)
        context.saveGState()
        context.addEllipse(in: body)
        context.clip()
        if let fill = gradient([(0, color(0xFAE75A)), (0.5, color(0xF9DF33)), (1, color(0xF3D52A))]) {
            context.drawLinearGradient(fill, start: CGPoint(x: body.midX, y: body.minY), end: CGPoint(x: body.midX, y: body.maxY),
                                       options: [])
        }
        if let rim = gradient([(0, color(0xF8F0AE, alpha: 0)), (0.8, color(0xF8F0AE, alpha: 0)), (1, color(0xF8F0AE))]) {
            let center = CGPoint(x: bodyCenter.x, y: bodyCenter.y + 0.24 * bodyRadius)
            context.drawRadialGradient(rim, startCenter: center, startRadius: 0, endCenter: center,
                                       endRadius: 1.24 * bodyRadius, options: [])
        }
        context.restoreGState()

        context.setFillColor(color(0x000000))
        for eye in eyes {
            context.addPath(ellipse(center: CGPoint(x: bodyCenter.x + eye.center.x * bodyRadius,
                                                    y: bodyCenter.y + eye.center.y * bodyRadius),
                                    radii: CGSize(width: eye.radii.width * bodyRadius, height: eye.radii.height * bodyRadius),
                                    turn: eye.turn))
        }
        context.fillPath()

        for (index, part) in ExpressionSymbolArt.parts(.exclamation, extra: true).enumerated() {
            var place = CGAffineTransform(translationX: markCenter.x, y: markCenter.y).scaledBy(x: markScale, y: markScale)
            var alpha: CGFloat = 1
            if index > 0, tickTurns.indices.contains(index - 1) {
                let angle = tickTurns[index - 1] * .pi / 180
                place = place.translatedBy(x: tickFlight * sin(angle), y: -tickFlight * cos(angle))
                alpha = tickAlpha
            }
            guard let path = part.path.copy(using: &place) else { continue }
            context.setFillColor(color(markColor, alpha: alpha))
            context.addPath(path)
            context.fillPath()
        }
    }

#if os(macOS)
    static func menuBarImage(accessibilityDescription: String? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            drawMenuBarGlyph(in: context, rect: rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }
#endif

    static func drawMenuBarGlyph(in context: CGContext, rect: CGRect) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: rect.width / 18, y: -rect.height / 18)
        let corner = CGRect(x: 0.55, y: 0.25, width: 15.5, height: 15.5)
        context.addPath(CGPath(roundedRect: corner, cornerWidth: 4.2, cornerHeight: 4.2, transform: nil))
        context.clip()
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillEllipse(in: CGRect(x: 10.2 - 8.2, y: 10.5 - 8.2, width: 16.4, height: 16.4))
        context.setBlendMode(.clear)
        for eye in [CGPoint(x: 6.2, y: 7.6), CGPoint(x: 10.2, y: 7.3)] {
            context.addPath(ellipse(center: eye, radii: CGSize(width: 1.55, height: 1.55)))
        }
        context.fillPath()
        context.restoreGState()
    }

    private static func ellipse(center: CGPoint, radii: CGSize, turn: CGFloat = 0) -> CGPath {
        var place = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: turn * .pi / 180)
        return CGPath(ellipseIn: CGRect(x: -radii.width, y: -radii.height, width: 2 * radii.width, height: 2 * radii.height),
                      transform: &place)
    }

    private static func color(_ value: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: alpha)
    }
}

struct AppIconTile: View {
    var body: some View {
        Canvas { context, size in
            context.withCGContext { context in
                context.translateBy(x: 0, y: size.height)
                context.scaleBy(x: 1, y: -1)
                AppIconArtwork.drawAppIcon(in: context, side: size.width, fullBleed: true)
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.primary.opacity(0.14)) }
        .accessibilityHidden(true)
    }
}
