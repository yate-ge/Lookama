import CoreGraphics
import Foundation

struct ExpressionDetail: Equatable {
    var intensity = 1.0
    var variant = 0
    var drowsiness = 0.0
    var symbol: ExpressionSymbol?
}

enum ExpressionSymbol: Int, CaseIterable {
    case exclamation = 1
    case question = 2
    case surprisedQuestion = 3
    case heart = 4
    case sparkle = 5
    case puff = 6
    case z = 7
    case snores = 8
    case dots = 9
    case steam = 10
    case stars = 11
}

struct EyeCover: Equatable {
    var scale = 1.0
    var lidInner = 0.0, lidOuter = 0.0
    var lidRound = 0.0
    var cheek = 0.0
    var cheekRound = 1.0
    var pupil = 1.0
    var shut = 0.0
    var raise = 0.0
    var tilt = 0.0
    var spin = 0.0
    var dizzyTurn = 0.0
    var soft = 0.0

    static let open = EyeCover()

    static let blinkLid = 0.86

    var pupilFit: PupilFit?

    struct PupilFit: Equatable {
        var lid: Double
        var cheek: Double
        var narrows: Bool
    }

    var lid: Double { (lidInner + lidOuter) / 2 }

    func mixed(with other: EyeCover, _ t: Double) -> EyeCover {
        func m(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        var mix = EyeCover(scale: m(scale, other.scale), lidInner: m(lidInner, other.lidInner), lidOuter: m(lidOuter, other.lidOuter),
                           lidRound: m(lidRound, other.lidRound), cheek: m(cheek, other.cheek),
                           cheekRound: m(cheekRound, other.cheekRound), pupil: m(pupil, other.pupil), shut: m(shut, other.shut),
                           raise: m(raise, other.raise), tilt: m(tilt, other.tilt), spin: m(spin, other.spin),
                           dizzyTurn: m(dizzyTurn, other.dizzyTurn), soft: m(soft, other.soft))
        if abs(other.spin - spin) > 90, Self.flip == .blink {
            mix.spin = t < 0.5 ? spin : other.spin
            mix = mix.closedToBand(1 - abs(2 * t - 1))
        }
        return mix
    }

    enum Flip { case blink, turn }
    static let flip = Flip.blink

    private func closedToBand(_ amount: Double) -> EyeCover {
        let c = min(1, max(0, amount))
        guard c > 0 else { return self }
        var copy = self
        let band = 0.45
        copy.lidInner = max(lidInner, lidInner + (band - lidInner) * c)
        copy.lidOuter = max(lidOuter, lidOuter + (band - lidOuter) * c)
        copy.lidRound = lidRound * (1 - c)
        copy.cheek = max(cheek, cheek + (band - cheek) * c)
        copy.cheekRound = cheekRound + (Self.flatCheek - cheekRound) * c
        return copy
    }

    func turn(side: Double) -> Double { (-side * tilt + spin) * .pi / 180 }

    func turnedPupil(_ point: CGPoint, extent: CGRect, side: Double) -> CGPoint {
        let angle = turn(side: side)
        guard abs(angle) > 0.0001 else { return point }
        let dx = point.x - extent.midX, dy = point.y - extent.midY
        return CGPoint(x: extent.midX + dx - dy * sin(angle), y: extent.midY + dy * cos(angle))
    }

    func unturned(_ point: CGPoint, extent: CGRect, side: Double) -> CGPoint {
        let angle = turn(side: side)
        guard abs(angle) > 0.0001 else { return point }
        let dx = point.x - extent.midX, dy = point.y - extent.midY
        return CGPoint(x: extent.midX + dx * cos(angle) + dy * sin(angle), y: extent.midY - dx * sin(angle) + dy * cos(angle))
    }

    static let flatCheek = 0.05

    func turning(at time: Double, by amount: Double) -> EyeCover {
        guard abs(dizzyTurn) > 0.001, amount > 0 else { return self }
        var copy = self
        copy.spin += dizzyTurn * amount * sin(time * .pi * 2 / 0.8)
        return copy
    }

    func browSeat(over extent: CGRect) -> CGRect {
        extent.offsetBy(dx: 0, dy: -extent.width / 2 * sin(abs(dizzyTurn) * .pi / 180))
    }

    func blinking(_ closed: Double) -> EyeCover {
        let c = min(1, max(0, closed.isFinite ? closed : 0))
        guard c > 0 else { return self }
        var copy = self
        copy.pupilFit = pupilFit ?? PupilFit(lid: min(1, max(lidInner, lidOuter)), cheek: min(1, cheek), narrows: narrowsPupil)
        let down = Self.blinkLid * c
        if abs(spin) > 90 {
            copy.cheek = max(cheek, cheek + (Self.blinkLid - cheek) * c, down)
            copy.cheekRound = cheekRound + (Self.flatCheek - cheekRound) * c
            return copy
        }
        copy.lidInner = max(lidInner, lidInner + (Self.blinkLid - lidInner) * c, down)
        copy.lidOuter = max(lidOuter, lidOuter + (Self.blinkLid - lidOuter) * c, down)
        copy.cheek = cheek * (1 - c)
        copy.soft = soft * (1 - c)
        return copy
    }

    var narrowsPupil: Bool { max(lidInner, lidOuter, cheek) > 0.05 || shut > 0.5 || abs(tilt) > 0.5 || abs(spin) > 0.5 }

    func fitPupil(diameter: Double, y: Double, extent: CGRect) -> (diameter: Double, y: Double)? {
        guard shut < 0.5 else { return nil }
        let top = extent.minY + min(1, max(lidInner, lidOuter)) * extent.height
        let bottom = extent.maxY - min(1, cheek) * extent.height
        guard min(diameter, 0.7 * (bottom - top)) > extent.height * 0.15 else { return nil }
        guard let fit = pupilFit else {
            let fitted = min(diameter, 0.7 * (bottom - top))
            return (fitted, min(bottom - fitted / 2, max(top + fitted / 2, y)))
        }
        guard fit.narrows else { return (diameter, y) }
        let fitTop = extent.minY + fit.lid * extent.height, fitBottom = extent.maxY - fit.cheek * extent.height
        let fitted = min(diameter, 0.7 * (fitBottom - fitTop))
        return (fitted, min(fitBottom - fitted / 2, max(fitTop + fitted / 2, y)))
    }

    func linkHold(shape: EyeShape) -> (drop: Double, sag: Double) {
        let box = CGRect(x: 0, y: 0, width: 1, height: 1)
        let share = shape.extent(in: box).height
        let shown = min(1, max(0, lid)), pushed = min(1, max(0, cheek))
        return ((shown - pushed) / 2 * share, 0.6 * shown * share)
    }

    static func of(_ expression: EyeExpression, intensity: Double = 1, shape: EyeShape = .round) -> EyeCover {
        let ends = designed[shape]?[expression] ?? fallback(expression)
        let t = min(1, max(0, intensity.isFinite ? intensity : 1))
        return ends.calm.mixed(with: ends.strongest, t)
    }

    static func fallback(_ expression: EyeExpression) -> (calm: EyeCover, strongest: EyeCover) {
        switch expression {
        case .neutral, .relaxed:
            return (.open, .open)
        case .wide:
            return (EyeCover(scale: 1.04, pupil: 0.85), EyeCover(scale: 1.1, pupil: 0.5))
        case .squint:
            return (EyeCover(cheek: 0.25, cheekRound: Self.happyCheek, soft: 1),
                    EyeCover(cheek: 0.45, cheekRound: Self.happyCheek, soft: 1))
        case .drowsy:
            return (EyeCover(lidInner: 0.28, lidOuter: 0.34), EyeCover(lidInner: 0.54, lidOuter: 0.62))
        case .sleeping:
            return (EyeCover(lidInner: 0.62, lidOuter: 0.62, lidRound: Self.sleepRound, shut: 1, soft: 1),
                    EyeCover(lidInner: 0.7, lidOuter: 0.7, lidRound: Self.sleepRound, shut: 1, soft: 1))
        case .bored:
            return (EyeCover(lidInner: 0.4, lidOuter: 0.4), EyeCover(lidInner: 0.54, lidOuter: 0.54))
        case .annoyed:
            return (EyeCover(lidInner: 0.4, lidOuter: 0.12), EyeCover(lidInner: 0.6, lidOuter: 0.08))
        case .dizzy:
            return (.open, .open)
        }
    }

    static let sleepRound = 0.2
    static let happyCheek = 0.4
    static let pupilCheek = 0.36
    static let softRadius = 0.1

    static let halfMoonTilt = 22.0

    static let designed: [EyeShape: [EyeExpression: (calm: EyeCover, strongest: EyeCover)]] = [
        .square: [.sleeping: (EyeCover(lidInner: 0.62, lidOuter: 0.62, shut: 1, soft: 1),
                              EyeCover(lidInner: 0.7, lidOuter: 0.7, shut: 1, soft: 1))],
        .halfMoon: [
            .wide: (EyeCover(pupil: 0.85, raise: 0.1), EyeCover(pupil: 0.55, raise: 0.2)),
            .squint: (EyeCover(spin: 180), EyeCover(spin: 180)),
            .drowsy: (EyeCover(lidInner: 0.3, lidOuter: 0.3, tilt: -halfMoonTilt * 0.4),
                      EyeCover(lidInner: 0.52, lidOuter: 0.52, tilt: -halfMoonTilt * 0.6)),
            .sleeping: (EyeCover(lidInner: 0.66, lidOuter: 0.66, lidRound: sleepRound, shut: 1, soft: 1),
                        EyeCover(lidInner: 0.72, lidOuter: 0.72, lidRound: sleepRound, shut: 1, soft: 1)),
            .bored: (EyeCover(lidInner: 0.16, lidOuter: 0.16), EyeCover(lidInner: 0.28, lidOuter: 0.28)),
            .annoyed: (EyeCover(lidInner: 0.06, lidOuter: 0.06, tilt: halfMoonTilt * 0.65),
                       EyeCover(lidInner: 0.1, lidOuter: 0.1, tilt: halfMoonTilt)),
            .dizzy: (EyeCover(dizzyTurn: halfMoonTilt * 0.65), EyeCover(dizzyTurn: halfMoonTilt)),
        ],
        .dot: [.sleeping: (EyeCover(lidInner: 0.5, lidOuter: 0.5, lidRound: sleepRound, shut: 1, soft: 1),
                           EyeCover(lidInner: 0.58, lidOuter: 0.58, lidRound: sleepRound, shut: 1, soft: 1))],
        .linked: [.sleeping: (EyeCover(lidInner: 0.5, lidOuter: 0.5, lidRound: sleepRound, shut: 1, soft: 1),
                              EyeCover(lidInner: 0.58, lidOuter: 0.58, lidRound: sleepRound, shut: 1, soft: 1))],
    ]

    static func dizzyRise(side: Double, time: Double, intensity: Double) -> Double {
        let reach = 0.03 + 0.03 * min(1, max(0, intensity))
        return reach * 2 * side * sin(time * .pi * 2 / 0.8)
    }

    static func rounded(_ path: CGPath, radius: Double) -> CGPath {
        guard radius > 0.0001, radius.isFinite else { return path }
        let edge = { (p: CGPath) in p.copy(strokingWithWidth: 2 * radius, lineCap: .round, lineJoin: .round, miterLimit: 1) }
        let shrunk = path.subtracting(edge(path))
        guard !shrunk.isEmpty else { return path }
        return shrunk.union(edge(shrunk))
    }

    func cut(_ eye: CGPath, extent: CGRect, side: Double) -> CGPath? {
        var path = eye
        let w = extent.width, h = extent.height
        guard w > 0.01, h > 0.01 else { return nil }
        let reach = 0.575 * max(w, h) * 2
        if max(lidInner, lidOuter) > 0.001 {
            if lidRound > 0.05 {
                let r = reach / 2 / lidRound
                let bottom = extent.minY + lid * h
                path = path.subtracting(CGPath(ellipseIn: CGRect(x: extent.midX - r, y: bottom - 2 * r, width: 2 * r, height: 2 * r),
                                               transform: nil))
            } else if side == 0, abs(lidInner - lidOuter) > 0.001 {
                let y = { (share: Double) in extent.minY + share * h }
                let far = reach * 2
                let middle = lidOuter + (lidInner - lidOuter) / 2
                let slope = (y(middle) - y(lidOuter)) / (w / 2)
                let lidPath = CGMutablePath()
                lidPath.addLines(between: [
                    CGPoint(x: extent.midX - w / 2 - far, y: y(lidOuter) - slope * far),
                    CGPoint(x: extent.midX, y: y(middle)),
                    CGPoint(x: extent.midX + w / 2 + far, y: y(lidOuter) - slope * far),
                    CGPoint(x: extent.midX + w / 2 + far, y: extent.minY - far * (1 + abs(slope))),
                    CGPoint(x: extent.midX - w / 2 - far, y: extent.minY - far * (1 + abs(slope))),
                ])
                lidPath.closeSubpath()
                path = path.subtracting(lidPath)
            } else {
                let inner = side == 0 ? lid : lidInner, outer = side == 0 ? lid : lidOuter
                let across = side == 0 ? 1 : side
                let innerX = extent.midX - across * w / 2, outerX = extent.midX + across * w / 2
                let y = { (share: Double) in extent.minY + share * h }
                let a = CGPoint(x: outerX, y: y(outer)), b = CGPoint(x: innerX, y: y(inner))
                let dx = b.x - a.x, dy = b.y - a.y
                let length = max(hypot(dx, dy), 0.001)
                let ux = dx / length, uy = dy / length
                let far = reach * 2
                let start = CGPoint(x: a.x - ux * far, y: a.y - uy * far), end = CGPoint(x: b.x + ux * far, y: b.y + uy * far)
                let top = min(start.y, end.y) - far
                let lidPath = CGMutablePath()
                lidPath.addLines(between: [start, end, CGPoint(x: end.x, y: top), CGPoint(x: start.x, y: top)])
                lidPath.closeSubpath()
                path = path.subtracting(lidPath)
            }
        }
        if cheek > 0.001 {
            let r = reach / 2 / max(0.05, cheekRound)
            let top = extent.maxY - cheek * h
            path = path.subtracting(CGPath(ellipseIn: CGRect(x: extent.midX - r, y: top, width: 2 * r, height: 2 * r), transform: nil))
        }
        if soft > 0.01, !path.isEmpty {
            let left = (1 - min(1, max(lidInner, lidOuter)) - min(1, cheek)) * h
            path = Self.rounded(path, radius: min(Self.softRadius * h * min(1, soft), 0.4 * left))
        }
        let angle = turn(side: side)
        if abs(angle) > 0.0001 {
            var turn = CGAffineTransform(translationX: -extent.midX, y: -extent.midY)
                .concatenating(CGAffineTransform(rotationAngle: angle))
                .concatenating(CGAffineTransform(translationX: extent.midX, y: extent.midY))
            path = path.copy(using: &turn) ?? path
        }
        return path.isEmpty ? nil : path
    }
}

enum EyeRoom {
    static let ceiling = 1.12
    static let gap = 0.1

    struct Eye {
        var points: [CGPoint]
        var centre: CGPoint
    }

    static func eye(_ shape: EyeShape, in box: CGRect, transform: CGAffineTransform = .identity) -> Eye {
        var t = transform
        let whole = shape.path(in: box)
        let path = whole.copy(using: &t) ?? whole
        return Eye(points: points(of: path), centre: CGPoint(x: box.midX, y: box.midY).applying(transform))
    }

    static func scale(wanted: Double, eyes: [Eye], outline: CGPath?) -> Double {
        let want = min(ceiling, wanted.isFinite ? wanted : 1)
        guard want > 1.0005, !eyes.isEmpty else { return want }
        let widths = eyes.map { eye in (eye.points.map(\.x).max() ?? 0) - (eye.points.map(\.x).min() ?? 0) }
        let margin = gap * (widths.max() ?? 0)
        guard margin > 0 else { return 1 }
        func fits(_ s: Double) -> Bool {
            func grown(_ eye: Eye, by push: Double) -> [CGPoint] {
                eye.points.map { p in
                    let dx = (p.x - eye.centre.x) * s, dy = (p.y - eye.centre.y) * s
                    let r = max(hypot(dx, dy), 0.0001)
                    let k = (r + push) / r
                    return CGPoint(x: eye.centre.x + dx * k, y: eye.centre.y + dy * k)
                }
            }
            if let outline {
                for eye in eyes where !grown(eye, by: margin / 2).allSatisfy({ outline.contains($0) }) { return false }
            }
            guard eyes.count == 2 else { return true }
            let a = grown(eyes[0], by: margin / 2), b = grown(eyes[1], by: margin / 2)
            let pathA = CGMutablePath(), pathB = CGMutablePath()
            pathA.addLines(between: a); pathA.closeSubpath()
            pathB.addLines(between: b); pathB.closeSubpath()
            return !a.contains(where: { pathB.contains($0) }) && !b.contains(where: { pathA.contains($0) })
        }
        guard fits(1) else { return 1 }
        if fits(want) { return want }
        var low = 1.0, high = want
        for _ in 0..<10 {
            let mid = (low + high) / 2
            if fits(mid) { low = mid } else { high = mid }
        }
        return low
    }

    static func points(of path: CGPath) -> [CGPoint] {
        var out: [CGPoint] = []
        var current = CGPoint.zero, start = CGPoint.zero
        func line(to p: CGPoint) {
            for i in 1...4 {
                let t = Double(i) / 4
                out.append(CGPoint(x: current.x + (p.x - current.x) * t, y: current.y + (p.y - current.y) * t))
            }
        }
        path.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint:
                current = e.points[0]; start = current; out.append(current)
            case .addLineToPoint:
                line(to: e.points[0]); current = e.points[0]
            case .addQuadCurveToPoint:
                let c = e.points[0], p = e.points[1]
                for i in 1...8 {
                    let t = Double(i) / 8, u = 1 - t
                    out.append(CGPoint(x: u * u * current.x + 2 * u * t * c.x + t * t * p.x,
                                       y: u * u * current.y + 2 * u * t * c.y + t * t * p.y))
                }
                current = p
            case .addCurveToPoint:
                let c1 = e.points[0], c2 = e.points[1], p = e.points[2]
                for i in 1...8 {
                    let t = Double(i) / 8, u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    out.append(CGPoint(x: a * current.x + b * c1.x + c * c2.x + d * p.x,
                                       y: a * current.y + b * c1.y + c * c2.y + d * p.y))
                }
                current = p
            case .closeSubpath:
                line(to: start); current = start
            @unknown default:
                break
            }
        }
        return out
    }
}

enum ExpressionFollow {
    static func share(_ expression: EyeExpression, intensity: Double = 1) -> Double {
        let t = min(1, max(0, intensity.isFinite ? intensity : 1))
        switch expression {
        case .neutral, .relaxed, .wide, .squint, .bored, .annoyed: return 1
        case .drowsy: return 0.6 - 0.3 * t
        case .sleeping, .dizzy: return 0
        }
    }
}

enum GazeAmplitude {
    static let eyesScale: CGFloat = 1.75

    static func scale(for type: AvatarType) -> CGFloat {
        type == .twoEyes ? eyesScale : 1
    }
}

struct ExpressionResponse {
    static let rise = 0.15
    struct Shape {
        var attack: Double, hold: Double, release: Double
        var length: Double { attack + hold + release }
    }
    static let slowBlink = Shape(attack: 0.45, hold: 0.1, release: 0.45)
    static let shake = Shape(attack: 0.05, hold: 0.1, release: 0.2)
    static let sway = Shape(attack: 0.15, hold: 0.15, release: 0.3)

    private var expression = EyeExpression.relaxed
    private var intensity = 1.0
    private(set) var rises: [Double] = []

    mutating func note(_ next: EyeExpression, intensity nextIntensity: Double, at now: Double) {
        let value = nextIntensity.isFinite ? nextIntensity : 1
        if next != expression { rises = [] }
        else if value - intensity >= Self.rise, rises.last.map({ now > $0 }) ?? true {
            rises.append(now)
            if rises.count > 12 { rises.removeFirst(rises.count - 12) }
        }
        expression = next
        intensity = value
    }

    func level(_ now: Double, _ shape: Shape) -> Double {
        answer(now, shape).level
    }

    func began(_ now: Double, _ shape: Shape) -> Double? {
        let answer = answer(now, shape)
        return answer.level > 0 ? answer.began : nil
    }

    private func answer(_ now: Double, _ shape: Shape) -> (level: Double, began: Double) {
        var from = 0.0, at = -Double.infinity, began = -Double.infinity
        for rise in rises where rise <= now {
            let reached = Self.envelope(rise - at, from: from, shape)
            if reached <= 0 { began = rise }
            from = reached
            at = rise
        }
        return (Self.envelope(now - at, from: from, shape), began)
    }

    private static func envelope(_ t: Double, from: Double, _ shape: Shape) -> Double {
        guard t.isFinite, t >= 0 else { return 0 }
        let up = (1 - from) * shape.attack
        if t < up { return from + (1 - from) * smooth(t / max(up, 1e-6)) }
        if t < up + shape.hold { return 1 }
        return 1 - smooth((t - up - shape.hold) / shape.release)
    }

    func slowBlinkClosed(_ now: Double) -> Double { level(now, Self.slowBlink) }

    func shakeOffset(_ now: Double) -> Double {
        guard let began = began(now, Self.shake) else { return 0 }
        return sin((now - began) / 0.35 * .pi * 4) * level(now, Self.shake)
    }

    func swayBoost(_ now: Double) -> Double { 1 + 0.6 * level(now, Self.sway) }

    static func smooth(_ u: Double) -> Double {
        let x = min(1, max(0, u))
        return x * x * (3 - 2 * x)
    }
}

enum Drowse {
    static let drowsyFrom = 0.25

    static func blend(_ expression: EyeExpression, intensity: Double, drowsiness: Double) -> Double? {
        switch expression {
        case .neutral, .relaxed:
            let s = ExpressionResponse.smooth(clamp(drowsiness) / drowsyFrom)
            return s > 0 ? s : nil
        case .drowsy where intensity < drowsyFrom:
            return ExpressionResponse.smooth(clamp(intensity) / drowsyFrom)
        default:
            return nil
        }
    }

    static func blinkStretch(drowsiness: Double, drowsyFace: Bool) -> Double {
        1 + 3.5 * max(clamp(drowsiness), drowsyFace ? 0.5 : 0)
    }

    static func breathPeriod(_ drowsiness: Double) -> Double { 3.4 + 2 * clamp(drowsiness) }
    static func breathDepth(_ drowsiness: Double) -> Double { 1 + 1.5 * clamp(drowsiness) }

    static func change(from: EyeExpression, to: EyeExpression) -> (duration: Double, startled: Bool)? {
        if to == .sleeping, from == .drowsy || from == .relaxed || from == .neutral { return (0.5, false) }
        if from == .sleeping, to == .drowsy { return (0.18, true) }
        return nil
    }

    static func ease(_ u: Double, startled: Bool) -> Double {
        let x = clamp(u)
        return startled ? 1 - pow(1 - x, 3) : ExpressionResponse.smooth(x)
    }

    static func clamp(_ value: Double) -> Double { value.isFinite ? min(1, max(0, value)) : 0 }
}

struct BreathCount: Equatable {
    private var count = 0.0
    private var at = 0.0
    private var period = Drowse.breathPeriod(0)
    private(set) var depth = 1.0

    mutating func note(drowsiness: Double, at now: Double) {
        guard now.isFinite else { return }
        let next = Drowse.breathPeriod(drowsiness)
        guard abs(next - period) > 1e-4 else { return }
        count = breaths(at: now)
        at = now
        period = next
        depth = Drowse.breathDepth(drowsiness)
    }

    func breaths(at now: Double) -> Double { count + (now - at) / period }

    func wave(at now: Double) -> Double { sin(breaths(at: now) * .pi * 2) }

    func value(at now: Double) -> Double { wave(at: now) * depth }
}

enum Blink {
    static let closing = 0.10
    static let shut = 0.02
    static let opening = 0.17
    static let duration = closing + shut + opening

    static func closed(since t: Double) -> Double {
        guard t >= 0, t < duration else { return 0 }
        if t < closing { return ExpressionResponse.smooth(t / closing) }
        if t < closing + shut { return 1 }
        return 1 - ExpressionResponse.smooth((t - closing - shut) / opening)
    }

    static let leadIn = 0.1

    static func frameRate(stretch: Double) -> Float {
        FramePacing.livelyRate / Float(max(1, stretch.isFinite ? stretch : 1))
    }

    static func isNear(_ time: Double, in schedule: [Double], stretch: Double, period: Double = 900) -> Bool {
        guard time.isFinite else { return false }
        let t = (time.truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period)
        let length = duration * max(1, stretch.isFinite ? stretch : 1)
        var low = 0, high = schedule.count
        while low < high {
            let mid = (low + high) / 2
            if schedule[mid] + length <= t { low = mid + 1 } else { high = mid }
        }
        return low < schedule.count && schedule[low] <= t + leadIn
    }
}
