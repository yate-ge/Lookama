import CoreGraphics
import Foundation

enum NoseStyle: String, Codable, CaseIterable, Identifiable {
    case none, dot, triangle, oval, snout

    var id: Self { self }
    var nameKey: String { self == .none ? "appearance.none" : "appearance.nose.\(rawValue)" }
    static let choices: [NoseStyle] = [.dot, .triangle, .oval, .snout]

    init(from decoder: Decoder) throws {
        guard let value = try? decoder.singleValueContainer().decode(String.self), let nose = Self(rawValue: value) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.face"))
        }
        self = nose
    }
}

enum MouthStyle: String, Codable, CaseIterable, Identifiable {
    case none, smile, line, round, cat, open

    var id: Self { self }
    var nameKey: String { self == .none ? "appearance.none" : "appearance.mouth.\(rawValue)" }
    static let choices: [MouthStyle] = [.smile, .line, .round, .cat, .open]

    init(from decoder: Decoder) throws {
        guard let value = try? decoder.singleValueContainer().decode(String.self), let mouth = Self(rawValue: value) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.face"))
        }
        self = mouth
    }

    func shown(for expression: EyeExpression) -> MouthStyle {
        guard self != .none else { return .none }
        switch expression {
        case .squint: return .open
        case .wide: return .round
        case .drowsy, .sleeping: return .line
        case .neutral, .relaxed, .bored, .annoyed, .dizzy: return self
        }
    }
}

enum FaceMarks {
    static func ribbon(_ points: [CGPoint], _ halfWidths: [Double]) -> CGPath {
        let path = CGMutablePath()
        guard points.count > 1, points.count == halfWidths.count else { return path }
        var left: [CGPoint] = [], right: [CGPoint] = []
        var headings: [Double] = []
        for index in points.indices {
            let before = points[max(0, index - 1)], after = points[min(points.count - 1, index + 1)]
            let heading = atan2(after.y - before.y, after.x - before.x)
            headings.append(heading)
            let across = CGVector(dx: -sin(heading) * halfWidths[index], dy: cos(heading) * halfWidths[index])
            left.append(CGPoint(x: points[index].x + across.dx, y: points[index].y + across.dy))
            right.append(CGPoint(x: points[index].x - across.dx, y: points[index].y - across.dy))
        }
        func cap(_ index: Int, forward: Bool) -> [CGPoint] {
            let radius = halfWidths[index]
            guard radius > 0.05 else { return [] }
            let start = headings[index] + (forward ? .pi / 2 : -.pi / 2)
            return (1..<8).map { step in
                let angle = start - .pi * Double(step) / 8
                return CGPoint(x: points[index].x + cos(angle) * radius, y: points[index].y + sin(angle) * radius)
            }
        }
        path.addLines(between: left + cap(points.count - 1, forward: true) + right.reversed() + cap(0, forward: false))
        path.closeSubpath()
        return path
    }

    static func nose(_ style: NoseStyle, at centre: CGPoint, unit: Double) -> (nose: CGPath, nostrils: CGPath?)? {
        func ellipse(_ dx: Double, _ rx: Double, _ ry: Double, dy: Double = 0) -> CGPath {
            CGPath(ellipseIn: CGRect(x: centre.x + dx - rx, y: centre.y + dy - ry, width: rx * 2, height: ry * 2), transform: nil)
        }
        switch style {
        case .none:
            return nil
        case .dot:
            return (ellipse(0, unit * 0.15, unit * 0.15), nil)
        case .oval:
            return (ellipse(0, unit * 0.28, unit * 0.17), nil)
        case .triangle:
            let wide = unit * 0.17, top = centre.y - unit * 0.09, tip = centre.y + unit * 0.14
            let triangle = CGMutablePath()
            triangle.move(to: CGPoint(x: centre.x - wide, y: top))
            triangle.addQuadCurve(to: CGPoint(x: centre.x + wide, y: top), control: CGPoint(x: centre.x, y: top - unit * 0.035))
            triangle.addQuadCurve(to: CGPoint(x: centre.x, y: tip), control: CGPoint(x: centre.x + wide * 0.62, y: centre.y + unit * 0.06))
            triangle.addQuadCurve(to: CGPoint(x: centre.x - wide, y: top), control: CGPoint(x: centre.x - wide * 0.62, y: centre.y + unit * 0.06))
            triangle.closeSubpath()
            let edge = triangle.copy(strokingWithWidth: unit * 0.1, lineCap: .round, lineJoin: .round, miterLimit: 1)
            return (triangle.union(edge), nil)
        case .snout:
            let holes = CGMutablePath()
            for side in [-1.0, 1.0] { holes.addPath(ellipse(side * unit * 0.15, unit * 0.065, unit * 0.11, dy: -unit * 0.01)) }
            return (ellipse(0, unit * 0.4, unit * 0.27), holes)
        }
    }

    static func mouth(_ style: MouthStyle, at centre: CGPoint, width: Double, weight: Double) -> CGPath? {
        func stroked(_ path: CGPath) -> CGPath {
            path.copy(strokingWithWidth: weight, lineCap: .round, lineJoin: .round, miterLimit: 1)
        }
        let half = width / 2
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: centre.x + x * half, y: centre.y + y * half) }
        switch style {
        case .none:
            return nil
        case .line:
            return CGPath(roundedRect: CGRect(x: centre.x - half * 0.7, y: centre.y - weight / 2, width: half * 1.4, height: weight),
                          cornerWidth: weight / 2, cornerHeight: weight / 2, transform: nil)
        case .smile:
            let curve = CGMutablePath()
            curve.move(to: at(-1, -0.2))
            curve.addCurve(to: at(1, -0.2), control1: at(-0.6, 0.62), control2: at(0.6, 0.62))
            return stroked(curve)
        case .cat:
            let curve = CGMutablePath()
            curve.move(to: at(-1, -0.12))
            curve.addCurve(to: at(0, -0.1), control1: at(-0.9, 0.56), control2: at(-0.1, 0.56))
            curve.addCurve(to: at(1, -0.12), control1: at(0.1, 0.56), control2: at(0.9, 0.56))
            return stroked(curve)
        case .round:
            return CGPath(ellipseIn: CGRect(x: centre.x - half * 0.36, y: centre.y - half * 0.36, width: half * 0.72, height: half * 0.92),
                          transform: nil)
        case .open:
            let top = -0.3, corner = 0.2
            let bowl = CGMutablePath()
            bowl.move(to: at(-1 + corner, top))
            bowl.addLine(to: at(1 - corner, top))
            bowl.addQuadCurve(to: at(1, top + corner), control: at(1, top))
            bowl.addCurve(to: at(0, top + 0.98), control1: at(1, top + 0.62), control2: at(0.58, top + 0.98))
            bowl.addCurve(to: at(-1, top + corner), control1: at(-0.58, top + 0.98), control2: at(-1, top + 0.62))
            bowl.addQuadCurve(to: at(-1 + corner, top), control: at(-1, top))
            bowl.closeSubpath()
            return bowl
        }
    }
}

enum AvatarTone {
    static func parts(_ color: CGColor) -> [CGFloat] {
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        let values = space.flatMap { color.converted(to: $0, intent: .defaultIntent, options: nil) }?.components ?? []
        return values.count > 2 ? [values[0], values[1], values[2]] : [0, 0, 0]
    }

    static func luminance(_ color: CGColor) -> CGFloat {
        let tone = parts(color)
        return 0.2126 * tone[0] + 0.7152 * tone[1] + 0.0722 * tone[2]
    }

    static func mixed(_ color: CGColor, with other: CGColor, _ amount: CGFloat) -> CGColor {
        let a = parts(color), b = parts(other)
        return CGColor(srgbRed: a[0] + (b[0] - a[0]) * amount, green: a[1] + (b[1] - a[1]) * amount,
                       blue: a[2] + (b[2] - a[2]) * amount, alpha: 1)
    }

    private static let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
    private static let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

    static func mouth(onBody body: CGColor) -> CGColor {
        luminance(body) > 0.4 ? mixed(body, with: black, 0.72) : mixed(body, with: white, 0.72)
    }

    static func nose(onBody body: CGColor) -> CGColor {
        luminance(body) > 0.2 ? mixed(body, with: black, 0.4) : mixed(body, with: white, 0.4)
    }

    static func nostrils(onBody body: CGColor) -> CGColor { mixed(nose(onBody: body), with: black, 0.45) }
    static func patch(onBody body: CGColor) -> CGColor { mixed(body, with: white, 0.5) }
}
