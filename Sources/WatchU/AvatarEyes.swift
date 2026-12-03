import CoreGraphics
import Foundation

enum EyeShape: String, Codable, CaseIterable, Identifiable {
    case round, oval
    case halfMoon = "half-moon"
    case square, dot, linked
    case single

    var id: Self { self }
    var nameKey: String { "appearance.eye_shape.\(rawValue)" }

    init(from decoder: Decoder) throws {
        guard let value = try? decoder.singleValueContainer().decode(String.self),
              let shape = Self(rawValue: value) ?? Self.retired[value] else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.eyes"))
        }
        self = shape
    }

    private static let retired: [String: EyeShape] = ["capsule": .round]

    static func offered(for type: AvatarType) -> [EyeShape] {
        type == .bust ? allCases.filter { $0 != .single } : allCases
    }

    var isSingle: Bool { self == .single }

    func path(in box: CGRect) -> CGPath {
        let w = box.width, h = box.height
        switch self {
        case .round, .single:
            return CGPath(ellipseIn: box, transform: nil)
        case .oval:
            return CGPath(ellipseIn: box.insetBy(dx: 0, dy: h * 0.16), transform: nil)
        case .halfMoon:
            let lid = CGRect(x: box.minX - 1, y: box.minY + h * Self.halfMoonLid, width: w + 2, height: h)
            return CGPath(ellipseIn: box, transform: nil).intersection(CGPath(rect: lid, transform: nil))
        case .square:
            let inner = box.insetBy(dx: w * 0.06, dy: h * 0.06)
            let corner = min(inner.width, inner.height) * 0.28
            return CGPath(roundedRect: inner, cornerWidth: corner, cornerHeight: corner, transform: nil)
        case .dot, .linked:
            return CGPath(ellipseIn: box.insetBy(dx: w * 0.27, dy: h * 0.27), transform: nil)
        }
    }

    static let halfMoonOpening = 0.62
    static var halfMoonLid: Double { 1 - halfMoonOpening }

    func path(in box: CGRect, raise: Double) -> CGPath {
        guard self == .halfMoon, raise > 0.0001 else { return path(in: box) }
        let lid = max(0, Self.halfMoonLid - raise) * box.height
        return CGPath(ellipseIn: box, transform: nil)
            .intersection(CGPath(rect: CGRect(x: box.minX - 1, y: box.minY + lid, width: box.width + 2, height: box.height), transform: nil))
    }

    func extent(in box: CGRect, raise: Double) -> CGRect {
        guard self == .halfMoon, raise > 0.0001 else { return extent(in: box) }
        let lid = max(0, Self.halfMoonLid - raise) * box.height
        return CGRect(x: box.minX, y: box.minY + lid, width: box.width, height: box.height - lid)
    }

    func extent(in box: CGRect) -> CGRect {
        switch self {
        case .round, .single: return box
        case .oval: return box.insetBy(dx: 0, dy: box.height * 0.16)
        case .halfMoon: return CGRect(x: box.minX, y: box.minY + box.height * Self.halfMoonLid, width: box.width, height: box.height * Self.halfMoonOpening)
        case .square: return box.insetBy(dx: box.width * 0.06, dy: box.height * 0.06)
        case .dot, .linked: return box.insetBy(dx: box.width * 0.27, dy: box.height * 0.27)
        }
    }

    var holdsPupil: Bool { self != .dot && self != .linked }
    var linksEyes: Bool { self == .linked }

    static func link(from start: CGPoint, to end: CGPoint, unit: Double, sag extra: Double = 0,
                     bend: ExpressionMotion.Link = ExpressionMotion.Link()) -> CGPath {
        let across = CGVector(dx: end.x - start.x, dy: end.y - start.y)
        let length = hypot(across.dx, across.dy)
        guard length > 0.001, unit > 0 else { return CGMutablePath() }
        let down = CGVector(dx: -across.dy / length, dy: across.dx / length)
        let start = CGPoint(x: start.x - down.dx * unit * (bend.lift + bend.tilt), y: start.y - down.dy * unit * (bend.lift + bend.tilt))
        let end = CGPoint(x: end.x - down.dx * unit * (bend.lift - bend.tilt), y: end.y - down.dy * unit * (bend.lift - bend.tilt))
        let sag = unit * max(0, linkSag + max(0, extra) + bend.sag)
        let control = CGPoint(x: (start.x + end.x) / 2 + down.dx * sag * 2, y: (start.y + end.y) / 2 + down.dy * sag * 2)
        let apex = CGPoint(x: (start.x + end.x) / 2 + down.dx * sag, y: (start.y + end.y) / 2 + down.dy * sag)
        let vee = min(1, max(0, bend.vee))
        let steps = 16
        let points = (0...steps).map { step -> CGPoint in
            let t = Double(step) / Double(steps), u = 1 - t
            let curve = CGPoint(x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
                                y: u * u * start.y + 2 * u * t * control.y + t * t * end.y)
            let k = t < 0.5 ? t * 2 : t * 2 - 1
            let from = t < 0.5 ? start : apex, to = t < 0.5 ? apex : end
            let straight = CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)
            return CGPoint(x: curve.x + (straight.x - curve.x) * vee, y: curve.y + (straight.y - curve.y) * vee)
        }
        return FaceMarks.ribbon(points, Array(repeating: unit * linkWeight / 2, count: points.count))
    }
    static let linkSag = 0.09
    static let linkWeight = 0.075
    var pupilDrop: Double { self == .halfMoon ? 0.19 : 0 }
}

enum EyeLashes: String, Codable, CaseIterable, Identifiable {
    case flick, three

    var id: Self { self }
    var nameKey: String { "appearance.lashes.\(rawValue)" }

    init(from decoder: Decoder) throws {
        guard let value = try? decoder.singleValueContainer().decode(String.self), let lashes = Self(rawValue: value) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.eyes"))
        }
        self = lashes
    }
}

enum EyeBrows: String, Codable, CaseIterable, Identifiable {
    case thick = "flat"
    case arched, dot

    var id: Self { self }
    var nameKey: String {
        switch self {
        case .thick: "appearance.brows.thick"
        case .arched: "appearance.brows.arched"
        case .dot: "appearance.brows.dot"
        }
    }

    init(from decoder: Decoder) throws {
        guard let value = try? decoder.singleValueContainer().decode(String.self), let brows = Self(rawValue: value) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.eyes"))
        }
        self = brows
    }
}

struct AvatarEyes: Codable, Equatable {
    var shape: EyeShape?
    var pupils: Bool?
    var lashes: EyeLashes?
    var brows: EyeBrows?
    var shownLashes: EyeLashes? { ShelvedFeatures.areOffered ? lashes : nil }

    static let singleScale = 1.25

    var isSingle: Bool { shape?.isSingle == true }

    init(shape: EyeShape? = nil, pupils: Bool? = nil, lashes: EyeLashes? = nil, brows: EyeBrows? = nil) {
        self.shape = shape
        self.pupils = pupils
        self.lashes = lashes
        self.brows = brows
    }

    private enum CodingKeys: String, CodingKey { case count, shape, pupils, lashes, brows }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        shape = try container.decodeIfPresent(EyeShape.self, forKey: .shape)
        pupils = try container.decodeIfPresent(Bool.self, forKey: .pupils)
        lashes = try container.decodeIfPresent(EyeLashes.self, forKey: .lashes)
        brows = try container.decodeIfPresent(EyeBrows.self, forKey: .brows)
        if let count = try container.decodeIfPresent(Int.self, forKey: .count) {
            guard count == 1 || count == 2 else { throw AvatarPackError.invalid(AppMessage("avatar.validation.eyes")) }
            if count == 1 { shape = .single }
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(shape, forKey: .shape)
        try container.encodeIfPresent(pupils, forKey: .pupils)
        try container.encodeIfPresent(lashes, forKey: .lashes)
        try container.encodeIfPresent(brows, forKey: .brows)
    }
}

enum EyeMarks {
    static func lashes(_ style: EyeLashes, eye: CGRect, side: Double, unit: Double) -> CGPath {
        let size = min(unit, 80)
        let length = size * 0.34, root = size * 0.062
        let marks = CGMutablePath()
        func rim(_ x: Double) -> CGPoint {
            let t = max(-1, min(1, (x - eye.midX) / max(eye.width / 2, 0.001)))
            return CGPoint(x: x, y: eye.midY - eye.height / 2 * (1 - t * t).squareRoot() + root * 1.2)
        }
        func lash(at x: Double, angle: Double, curl: Double, length: Double) {
            var point = rim(x)
            var points = [point], widths = [root]
            let steps = 8
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                let heading = angle + curl * (t - 0.5 / Double(steps))
                point = CGPoint(x: point.x + sin(heading) * length / Double(steps), y: point.y - cos(heading) * length / Double(steps))
                points.append(point)
                widths.append(root * pow(1 - t, 0.75))
            }
            marks.addPath(FaceMarks.ribbon(points, widths))
        }
        let sides: [Double] = side == 0 ? [-1, 1] : [side]
        switch style {
        case .flick:
            for out in sides {
                lash(at: eye.midX + out * eye.width * 0.41, angle: out * 1.1, curl: out * -0.75, length: length * 1.3)
                lash(at: eye.midX + out * eye.width * 0.24, angle: out * 0.7, curl: out * -0.4, length: length * 0.9)
            }
        case .three:
            if side == 0 {
                for step in [-1.0, 0, 1] { lash(at: eye.midX + step * eye.width * 0.3, angle: step * 0.5, curl: step * -0.25, length: length) }
            } else {
                lash(at: eye.midX + side * eye.width * 0.04, angle: side * 0.12, curl: side * -0.15, length: length * 0.92)
                lash(at: eye.midX + side * eye.width * 0.27, angle: side * 0.55, curl: side * -0.25, length: length * 1.08)
                lash(at: eye.midX + side * eye.width * 0.46, angle: side * 1.0, curl: side * -0.35, length: length * 0.95)
            }
        }
        return marks
    }

    static func brow(_ style: EyeBrows, eye: CGRect, side: Double, unit: Double,
                     pose: ExpressionMotion.Brow) -> CGPath {
        let still = brow(style, eye: eye, side: side, unit: unit)
        guard pose != ExpressionMotion.Brow() else { return still }
        let middle = CGPoint(x: still.boundingBoxOfPath.midX, y: still.boundingBoxOfPath.midY)
        let angle = side == 0 ? 0 : -side * pose.tilt * .pi / 180
        var move = CGAffineTransform(translationX: middle.x, y: middle.y - pose.lift * eye.height)
            .rotated(by: angle).translatedBy(x: -middle.x, y: -middle.y)
        return still.copy(using: &move) ?? still
    }

    static func brow(_ style: EyeBrows, eye: CGRect, side: Double, unit: Double) -> CGPath {
        let size = min(unit, 80)
        let half = max(eye.width * 0.5, unit * 0.36)
        let gap = size * 0.13
        let way = side == 0 ? 1.0 : side
        func shape(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ thickness: (Double) -> Double) -> CGPath {
            let steps = 48
            let length = (b.x - a.x) * half
            let innerEnd = thickness(0) * size / length, outerEnd = thickness(1) * size / length
            var top: [CGPoint] = [], bottom: [CGPoint] = []
            for step in 0...steps {
                let t = (1 - cos(.pi * Double(step) / Double(steps))) / 2, u = 1 - t
                var weight = thickness(t) * size
                if t < innerEnd { weight *= max(0, 1 - pow(1 - t / innerEnd, 2)).squareRoot() }
                if u < outerEnd { weight *= max(0, 1 - pow(1 - u / outerEnd, 2)).squareRoot() }
                let x = eye.midX + way * half * (u * u * a.x + 2 * u * t * c.x + t * t * b.x)
                let y = eye.minY - gap - size * (u * u * a.y + 2 * u * t * c.y + t * t * b.y)
                let along = CGVector(dx: (u * (c.x - a.x) + t * (b.x - c.x)) * half, dy: (u * (c.y - a.y) + t * (b.y - c.y)) * size)
                let run = max(hypot(along.dx, along.dy), 0.001)
                let across = CGVector(dx: -way * along.dy / run * weight, dy: along.dx / run * weight)
                top.append(CGPoint(x: x + across.dx, y: y - across.dy))
                bottom.append(CGPoint(x: x - across.dx, y: y + across.dy))
            }
            let path = CGMutablePath()
            path.addLines(between: top + bottom.reversed())
            path.closeSubpath()
            return path
        }
        switch style {
        case .thick:
            let w = 0.145
            if side == 0 {
                return shape(CGPoint(x: -1.05, y: w - 0.02), CGPoint(x: 0, y: w + 0.13), CGPoint(x: 1.05, y: w - 0.02)) { _ in w }
            }
            return shape(CGPoint(x: -1, y: w), CGPoint(x: 0.2, y: w + 0.17), CGPoint(x: 1.08, y: w - 0.07)) { w * (1 - 0.22 * pow($0, 1.5)) }
        case .arched:
            if side == 0 {
                return shape(CGPoint(x: -1.1, y: 0.06), CGPoint(x: 0, y: 0.5), CGPoint(x: 1.1, y: 0.06)) { 0.045 + 0.05 * sin(.pi * $0) }
            }
            return shape(CGPoint(x: -1, y: 0.06), CGPoint(x: 0.15, y: 0.47), CGPoint(x: 1.12, y: -0.02)) {
                0.09 + 0.018 * sin(.pi * min(1, $0 * 1.6)) * (1 - $0) - 0.052 * pow($0, 1.8)
            }
        case .dot:
            let dot = min(size, eye.height * 1.25)
            let w = dot * 0.25, h = dot * 0.15
            var place = CGAffineTransform(translationX: eye.midX - side * half * 0.14, y: eye.minY - gap * 1.15 - h).rotated(by: side * 0.1)
            return CGPath(ellipseIn: CGRect(x: -w, y: -h, width: w * 2, height: h * 2), transform: &place)
        }
    }
}
