import CoreGraphics
import Foundation

enum ExpressionMotion {
    struct Body: Equatable {
        var lift = 0.0, tilt = 0.0, turn = 0.0, swell = 0.0

        static let still = Body()

        static func + (a: Body, b: Body) -> Body {
            Body(lift: a.lift + b.lift, tilt: a.tilt + b.tilt, turn: a.turn + b.turn, swell: a.swell + b.swell)
        }

        func mixed(with other: Body, _ t: Double) -> Body {
            func m(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            return Body(lift: m(lift, other.lift), tilt: m(tilt, other.tilt), turn: m(turn, other.turn), swell: m(swell, other.swell))
        }
    }

    static func held(_ expression: EyeExpression, intensity: Double) -> Body {
        let t = Drowse.clamp(intensity)
        switch expression {
        case .drowsy: return Body(lift: 0.01 + 0.015 * t)
        case .sleeping: return Body(lift: 0.02 + 0.02 * t)
        case .bored: return Body(turn: 6 + 6 * t)
        case .neutral, .relaxed, .wide, .squint, .annoyed, .dizzy: return .still
        }
    }

    static func entering(_ expression: EyeExpression, variant: Int, intensity: Double, since t: Double) -> Body {
        let i = Drowse.clamp(intensity)
        switch (expression, variant) {
        case (.wide, 1):
            return .still
        case (.wide, 2):
            return Body(tilt: -10 * envelope(t, up: 0.15, hold: 0.35, down: 0.3))
        case (.wide, _):
            return Body(lift: -(0.03 + 0.03 * i) * bump(t, 0.3))
        case (.squint, 1):
            return Body(tilt: t < 0.6 ? 6 * sin(t / 0.6 * .pi * 2) * (1 - t / 0.6) : 0)
        case (.squint, 2):
            return hop(t - flash, i)
        case (.squint, _):
            return hop(t, i)
        case (.annoyed, _):
            return Body(swell: 0.04 * bump(t, 0.3))
        default:
            return .still
        }
    }

    private static func hop(_ t: Double, _ i: Double) -> Body {
        let again = i > 0.75 ? 0.03 * bump(t - 0.38, 0.3) : 0
        return Body(lift: -(0.04 + 0.04 * i) * bump(t, 0.35) - again)
    }

    static let flash = 0.15

    static func flashesWide(_ expression: EyeExpression, variant: Int, since t: Double) -> Bool {
        expression == .squint && variant == 2 && t >= 0 && t < flash
    }

    static func lidsClosed(_ expression: EyeExpression, variant: Int, since t: Double) -> Double {
        switch (expression, variant) {
        case (.relaxed, 2), (.neutral, 2):
            return max(Blink.closed(since: t - 0.1), Blink.closed(since: t - 0.5))
        case (.drowsy, 1):
            return t >= 0 && t < 1.2 ? 1 - ExpressionResponse.smooth(t / 1.2) : 0
        default:
            return 0
        }
    }

    static func shakingOff(since t: Double) -> (turn: Double, closed: Double)? {
        guard t >= 0, t < shakeOff else { return nil }
        let closed = t < 0.08 ? t / 0.08 : (t > shakeOff - 0.12 ? (shakeOff - t) / 0.12 : 1)
        return (sin(t / shakeOff * .pi * 3) * (1 - t / shakeOff), closed)
    }

    static let shakeOff = 0.4

    struct Brow: Equatable {
        var lift = 0.0, tilt = 0.0

        func mixed(with other: Brow, _ t: Double) -> Brow {
            Brow(lift: lift + (other.lift - lift) * t, tilt: tilt + (other.tilt - tilt) * t)
        }
    }

    static func brow(_ expression: EyeExpression, intensity: Double, side: Double) -> Brow {
        let t = Drowse.clamp(intensity)
        func ends(_ calm: Brow, _ strongest: Brow) -> Brow { calm.mixed(with: strongest, t) }
        switch expression {
        case .neutral, .relaxed: return Brow()
        case .wide: return ends(Brow(lift: 0.1), Brow(lift: 0.18))
        case .squint: return ends(Brow(lift: 0.06), Brow(lift: 0.1))
        case .drowsy: return ends(Brow(lift: -0.1, tilt: -5), Brow(lift: -0.2, tilt: -9))
        case .sleeping: return Brow(lift: -0.28, tilt: -8)
        case .bored: return ends(Brow(lift: -0.1), Brow(lift: -0.18))
        case .annoyed: return ends(Brow(lift: -0.04, tilt: 12), Brow(lift: -0.06, tilt: 20))
        case .dizzy: return Brow(lift: 0.06 + 0.06 * side, tilt: 0)
        }
    }

    struct Link: Equatable {
        var sag = 0.0, vee = 0.0, lift = 0.0, tilt = 0.0

        func mixed(with other: Link, _ t: Double) -> Link {
            func m(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            return Link(sag: m(sag, other.sag), vee: m(vee, other.vee), lift: m(lift, other.lift), tilt: m(tilt, other.tilt))
        }
    }

    static func link(_ expression: EyeExpression, intensity: Double) -> Link {
        let t = Drowse.clamp(intensity)
        func ends(_ calm: Link, _ strongest: Link) -> Link { calm.mixed(with: strongest, t) }
        switch expression {
        case .neutral, .relaxed, .drowsy, .sleeping, .dizzy: return Link()
        case .wide: return ends(Link(sag: -0.09, lift: 0.03), Link(sag: -0.09, lift: 0.08))
        case .squint: return ends(Link(sag: 0.08), Link(sag: 0.16))
        case .bored: return ends(Link(sag: -0.06, tilt: 0.03), Link(sag: -0.09, tilt: 0.06))
        case .annoyed: return ends(Link(sag: 0.03, vee: 1), Link(sag: 0.07, vee: 1))
        }
    }

    static func dizzyRise(side: Double, time: Double, intensity: Double) -> Double {
        EyeCover.dizzyRise(side: side, time: time, intensity: intensity)
    }

    static func dizzyPupils(time: Double, intensity: Double) -> CGPoint {
        let reach = 0.35 + 0.25 * Drowse.clamp(intensity)
        let swing = sin(time * .pi * 2 / 0.8)
        return CGPoint(x: reach * swing, y: 0.25)
    }

    static func dizzyTilt(time: Double, intensity: Double) -> Double {
        (3 + 4 * Drowse.clamp(intensity)) * sin(time * .pi * 2 / 0.8)
    }

    static func bump(_ t: Double, _ length: Double) -> Double {
        t >= 0 && t < length ? sin(t / length * .pi) : 0
    }

    static func envelope(_ t: Double, up: Double, hold: Double, down: Double) -> Double {
        guard t >= 0 else { return 0 }
        if t < up { return ExpressionResponse.smooth(t / up) }
        if t < up + hold { return 1 }
        return 1 - ExpressionResponse.smooth((t - up - hold) / down)
    }
}

struct ExpressionPreview: Equatable {
    let expression: EyeExpression
    let startedAt: Double
    let scheme: String

    static let symbolDelay = 0.1
    static let lasting = 3.0
    static let settle = 0.8

    var holds: Double {
        switch expression {
        case .neutral, .relaxed: return 0.6
        case .wide: return 1.2
        case .squint: return 1.5
        case .dizzy: return 1.4
        case .drowsy, .sleeping, .bored, .annoyed: return Self.lasting
        }
    }

    var length: Double { holds + Self.settle }

    func isOver(at now: Double) -> Bool { now - startedAt >= length }

    func pose(at now: Double) -> (expression: EyeExpression, detail: ExpressionDetail)? {
        let t = now - startedAt
        guard t >= 0, t < length else { return nil }
        guard t < holds else { return (.relaxed, ExpressionDetail()) }
        var detail = Self.detail(for: expression)
        if t >= Self.symbolDelay { detail.symbol = Self.symbol(for: expression) }
        return (expression, detail)
    }

    static func detail(for expression: EyeExpression) -> ExpressionDetail {
        switch expression {
        case .drowsy: return ExpressionDetail(intensity: 0.6, drowsiness: 0.6)
        case .sleeping: return ExpressionDetail(intensity: 1, drowsiness: 0.85)
        default: return ExpressionDetail()
        }
    }

    static func symbol(for expression: EyeExpression) -> ExpressionSymbol? {
        switch expression {
        case .neutral, .relaxed: return nil
        case .wide: return .exclamation
        case .squint: return .heart
        case .drowsy: return .puff
        case .sleeping: return .snores
        case .bored: return .dots
        case .annoyed: return .steam
        case .dizzy: return .stars
        }
    }
}
