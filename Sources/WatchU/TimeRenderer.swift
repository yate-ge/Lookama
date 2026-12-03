import CoreText
import Foundation

enum TimeRenderer {
    struct Text: Equatable {
        let time: String
        let date: String
    }

    private static let dateScale: CGFloat = 0.21
    private static let dateSpacing: CGFloat = 0.16
    private static let digitHeight: CGFloat = 0.7

    private static var cached: (minute: Int, language: AppLanguage?, locale: Locale, timeZone: TimeZone, text: Text)?

    static func minute(of date: Date) -> Int { Int((date.timeIntervalSince1970 / 60).rounded(.down)) }

    static func text(at date: Date, language: AppLanguage?,
                     locale: Locale = .current, timeZone: TimeZone = .current) -> Text {
        let minute = minute(of: date)
        if let cached, cached.minute == minute, cached.language == language,
           cached.locale == locale, cached.timeZone == timeZone { return cached.text }
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        let hourStyle = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "H"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = hourStyle.contains("H") || hourStyle.contains("k") ? "H:mm" : "h:mm"
        let time = formatter.string(from: date)
        formatter.locale = language?.locale ?? locale
        if language == .simplifiedChinese {
            formatter.dateFormat = "M月d日 EEE"
        } else {
            formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")
        }
        let text = Text(time: time, date: formatter.string(from: date))
        cached = (minute, language, locale, timeZone, text)
        return text
    }

    static func color(for manifest: AvatarManifest) -> CGColor {
        if manifest.avatarType == .twoEyes { return color(hex: manifest.eyeColor) }
        let isDark = (AvatarManifest.luminance(manifest.backgroundColor) ?? 0) < 0.179
        return color(hex: isDark ? "#FFFFFF" : "#0A0A0C")
    }

    static func draw(_ placement: TimeLayout.Placement, text: Text, color: CGColor, alpha: CGFloat = 1,
                     in context: CGContext) {
        guard alpha > 0, placement.fontSize > 0 else { return }
        context.saveGState()
        context.setAlpha(alpha)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        switch placement.style {
        case .rounded, .thin, .condensed: drawLine(placement, text: text, color: color, in: context)
        case .flip: drawCards(placement, text: text, color: color, in: context)
        case .stacked: drawStack(placement, text: text, color: color, in: context)
        }
        context.restoreGState()
    }

    private static func drawLine(_ placement: TimeLayout.Placement, text: Text, color: CGColor, in context: CGContext) {
        let frame = placement.frame, style = placement.style
        var size = placement.fontSize
        var time = line(text.time, font: font(size: size, style: style), color: color)
        if time.width > frame.width, time.width > 0 {
            size *= frame.width / time.width
            time = line(text.time, font: font(size: size, style: style), color: color)
        }
        let basis = max(size, placement.dateBasis ?? 0)
        let dateOffset = placement.showsDate ? basis * (dateScale * digitHeight + dateSpacing) : 0
        let baseline = frame.midY + (size * digitHeight + dateOffset) / 2
        context.textPosition = CGPoint(x: frame.midX - time.width / 2, y: baseline)
        CTLineDraw(time.line, context)
        if placement.showsDate {
            drawDate(text.date, size: basis, style: style, color: color, centre: frame.midX,
                     baseline: baseline - size * digitHeight - basis * dateSpacing, in: context)
        }
    }

    private static func drawCards(_ placement: TimeLayout.Placement, text: Text, color: CGColor, in context: CGContext) {
        let frame = placement.frame, size = placement.fontSize
        let card = CGSize(width: size * 1.32, height: size * 1.3), gap = size * 0.14
        let basis = placement.dateBasis ?? size
        let dateRoom = placement.showsDate ? basis * (dateScale * digitHeight + dateSpacing * 1.4) : 0
        let top = frame.midY - (card.height + dateRoom) / 2
        let parts = text.time.split(separator: ":").map(String.init)
        for (index, part) in parts.prefix(2).enumerated() {
            let box = CGRect(x: frame.midX + (index == 0 ? -gap / 2 - card.width : gap / 2), y: top,
                             width: card.width, height: card.height)
            context.setFillColor(color.copy(alpha: color.alpha * 0.14) ?? color)
            context.addPath(CGPath(roundedRect: box, cornerWidth: size * 0.2, cornerHeight: size * 0.2, transform: nil))
            context.fillPath()
            let digits = line(part, font: font(size: size * 0.92, style: .rounded), color: color)
            context.textPosition = CGPoint(x: box.midX - digits.width / 2, y: box.midY + size * 0.92 * digitHeight / 2)
            CTLineDraw(digits.line, context)
            context.saveGState()
            context.setBlendMode(.destinationOut)
            context.setFillColor(CGColor(gray: 0, alpha: 0.75))
            context.fill(CGRect(x: box.minX, y: box.midY - max(0.5, size * 0.018), width: box.width, height: max(1, size * 0.036)))
            context.restoreGState()
        }
        if placement.showsDate {
            drawDate(text.date, size: basis, style: .rounded, color: color, centre: frame.midX,
                     baseline: top + card.height + dateRoom, in: context)
        }
    }

    private static func drawStack(_ placement: TimeLayout.Placement, text: Text, color: CGColor, in context: CGContext) {
        let frame = placement.frame, size = placement.fontSize
        let parts = text.time.split(separator: ":").map(String.init)
        let step = size * (digitHeight + 0.2)
        let basis = placement.dateBasis ?? size
        let dateRoom = placement.showsDate ? basis * (dateScale * digitHeight + dateSpacing * 1.4) : 0
        let first = frame.midY - (size * digitHeight + step + dateRoom) / 2 + dateRoom + size * digitHeight
        for (index, part) in parts.prefix(2).enumerated() {
            let tone = index == 0 ? color : (color.copy(alpha: color.alpha * 0.72) ?? color)
            let digits = line(part, font: font(size: size, style: .rounded), color: tone)
            context.textPosition = CGPoint(x: frame.midX - digits.width / 2, y: first + CGFloat(index) * step)
            CTLineDraw(digits.line, context)
        }
        if placement.showsDate {
            drawDate(text.date, size: basis, style: .rounded, color: color, centre: frame.midX,
                     baseline: first - size * digitHeight - basis * dateSpacing, in: context)
        }
    }

    private static func drawDate(_ string: String, size: CGFloat, style: TimeStyle, color: CGColor, centre: CGFloat,
                                 baseline: CGFloat, in context: CGContext) {
        let date = line(string, font: font(size: size * dateScale, style: style, isDate: true),
                        color: color.copy(alpha: color.alpha * 0.6) ?? color)
        context.textPosition = CGPoint(x: centre - date.width / 2, y: baseline)
        CTLineDraw(date.line, context)
    }

    static func dateWidth(_ string: String, size: CGFloat, style: TimeStyle = .rounded) -> CGFloat {
        line(string, font: font(size: size * dateScale, style: style, isDate: true), color: CGColor(gray: 1, alpha: 1)).width
    }

    private static func line(_ string: String, font: PlatformFont, color: CGColor) -> (line: CTLine, width: CGFloat) {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        return (line, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
    }

    private static func font(size: CGFloat, style: TimeStyle, isDate: Bool = false) -> PlatformFont {
        switch style {
        case .thin:
            return PlatformFont.systemFont(ofSize: size, weight: isDate ? .regular : .thin)
        case .condensed:
            return PlatformFont.systemFont(ofSize: size, weight: isDate ? .medium : .bold, width: isDate ? .standard : .compressed)
        case .rounded, .flip, .stacked:
            let base = PlatformFont.systemFont(ofSize: size, weight: isDate ? .medium : .bold)
            return base.fontDescriptor.withDesign(.rounded).flatMap { PlatformFont(descriptor: $0, size: size) } ?? base
        }
    }

    private static func color(hex: String) -> CGColor {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                       blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}
