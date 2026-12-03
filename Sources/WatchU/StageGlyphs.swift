import SwiftUI

struct StartScreenSaverGlyph: View {
    var size: CGFloat = 18

    var body: some View {
        let scale = size / 18
        ZStack {
            GlyphBody().fill(style: FillStyle(eoFill: true))
            RoundedRectangle(cornerRadius: 2.95 * scale, style: .continuous)
                .stroke(lineWidth: 1.3 * scale)
                .frame(width: 14.7 * scale, height: 12.7 * scale)
                .position(x: 9 * scale, y: 9 * scale)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private struct GlyphBody: Shape {
        func path(in rect: CGRect) -> Path {
            let s = rect.width / 18
            let screen = Path(roundedRect: CGRect(x: 1, y: 2, width: 16, height: 14), cornerRadius: 3.6, style: .continuous)
            var body = Path(ellipseIn: CGRect(x: 5, y: 5.4, width: 12.4, height: 12.4)).intersection(screen)
            for x in [6.95, 10.15] {
                body = body.subtracting(Path(roundedRect: CGRect(x: x, y: 7.7, width: 1.5, height: 3.2), cornerRadius: 0.75))
            }
            return body.applying(CGAffineTransform(scaleX: s, y: s).translatedBy(x: rect.minX / s, y: rect.minY / s))
        }
    }
}

struct AdjustLookGlyph: View {
    var size: CGFloat = 18

    var body: some View {
        Palette()
            .fill()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private struct Palette: Shape {
        func path(in rect: CGRect) -> Path {
            let s = rect.width / 18
            var palette = Path(ellipseIn: CGRect(x: 1.2, y: 1.8, width: 15.6, height: 14.4))
            palette = palette.subtracting(Path(ellipseIn: CGRect(x: 11.6, y: 10.6, width: 6.4, height: 6.4)))
            for (x, y) in [(3.6, 6.4), (6.6, 3.4), (10.4, 3.6), (4.6, 10.6)] {
                palette = palette.subtracting(Path(ellipseIn: CGRect(x: x, y: y, width: 2.6, height: 2.6)))
            }
            return palette.applying(CGAffineTransform(scaleX: s, y: s).translatedBy(x: rect.minX / s, y: rect.minY / s))
        }
    }
}
