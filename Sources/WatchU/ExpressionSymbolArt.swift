import CoreGraphics
import Foundation

enum ExpressionSymbolArt {
    static let delay = 0.1
    static let fadeOut = 0.25

    static func isLasting(_ symbol: ExpressionSymbol) -> Bool {
        switch symbol {
        case .exclamation, .question, .surprisedQuestion, .heart, .sparkle: return false
        case .puff, .z, .snores, .dots, .steam, .stars: return true
        }
    }

    static func duration(_ symbol: ExpressionSymbol) -> Double {
        switch symbol {
        case .exclamation, .surprisedQuestion: return 1.2
        case .question: return 1.4
        case .heart: return 1.4
        case .sparkle: return 1.3
        default: return .infinity
        }
    }

    struct Part {
        let path: CGPath
        let origin: CGPoint
        var tone = 1.0
    }

    static let faint = 0.45

    static func parts(_ symbol: ExpressionSymbol, extra: Bool) -> [Part] {
        let all = built[symbol] ?? []
        switch symbol {
        case .heart: return extra ? all : Array(all.prefix(1))
        case .sparkle: return extra ? all : Array(all.prefix(2))
        default: return all
        }
    }

    private static let built: [ExpressionSymbol: [Part]] = {
        var all: [ExpressionSymbol: [Part]] = [:]
        for symbol in ExpressionSymbol.allCases { all[symbol] = build(symbol) }
        return all
    }()

    private static func build(_ symbol: ExpressionSymbol) -> [Part] {
        func part(_ path: CGPath, tone: Double = 1) -> Part { Part(path: path, origin: .zero, tone: tone) }
        switch symbol {
        case .exclamation:
            return [part(placed(bang, turn: 9)),
                    part(tick(x: 24, y: -22, turn: 38, length: 13, width: 6), tone: faint),
                    part(tick(x: 31, y: -6, turn: 62, length: 9, width: 5), tone: faint)]
        case .question:
            return [part(placed(query, turn: 10)), part(disc(30, -28, 3.6), tone: faint)]
        case .surprisedQuestion:
            return [part(placed(bang, x: -17, y: 2, scale: 0.86, turn: -8)),
                    part(placed(query, x: 16, y: -2, scale: 0.92, turn: 10))]
        case .heart:
            let whole = SVGPath.parse(heart)
            let shine = placed(CGPath(ellipseIn: CGRect(x: -5.2, y: -3, width: 10.4, height: 6), transform: nil),
                               x: -16.5, y: -11, turn: -42)
            return [part(placed(whole.subtracting(shine), x: -8, y: 6, turn: -10)),
                    part(placed(whole, x: 30, y: -24, scale: 0.42, turn: 14), tone: 0.7),
                    part(disc(38, 2, 3), tone: faint)]
        case .sparkle:
            let spark = SVGPath.parse(spark)
            return [part(placed(spark, x: -8, y: 4)), part(disc(-34, -26, 3.4), tone: faint),
                    part(placed(spark, x: 30, y: -26, scale: 0.36), tone: 0.75), part(disc(26, 30, 2.6), tone: faint)]
        case .puff:
            return [part(SVGPath.parse(breath)), part(disc(31, -19, 4.4), tone: 0.6), part(disc(39, -27, 2.6), tone: faint)]
        case .z:
            return [part(placed(zed(bars: 12, slash: 8), scale: 1.1, turn: -5)), part(disc(-32, 30, 3.4), tone: faint)]
        case .snores:
            return [part(placed(zed(bars: 14, slash: 10), x: -36, y: 30, scale: 0.3, turn: -12), tone: 0.5),
                    part(placed(zed(bars: 13, slash: 9), x: -14, y: 12, scale: 0.48, turn: -5), tone: 0.75),
                    part(placed(zed(bars: 12, slash: 8), x: 20, y: -14, scale: 0.78, turn: 4))]
        case .dots:
            return [part(disc(-27, 0, 8.6)), part(disc(-3, 0, 7.4), tone: 0.75), part(disc(18, 0, 6.2), tone: 0.5)]
        case .steam:
            let arm = CGMutablePath()
            arm.move(to: CGPoint(x: 7, y: -27))
            arm.addQuadCurve(to: CGPoint(x: 27, y: -7), control: CGPoint(x: 7, y: -7))
            let solid = stroked(arm, 9.5)
            return (0..<4).map { part(placed(placed(solid, turn: 90 * Double($0)), scale: 1.05, turn: angerLean)) }
        case .stars:
            let ring = CGMutablePath()
            ring.addArc(center: .zero, radius: 40, startAngle: .pi, endAngle: 0, clockwise: true,
                        transform: CGAffineTransform(translationX: 0, y: 4).scaledBy(x: 1, y: 11.0 / 40))
            return [part(stroked(ring, 4), tone: faint)] + (0..<3).map { _ in part(star(radius: 15)) }
        }
    }

    private static let angerLean = 12.0

    private static let heart = "M0 -12 C-5 -25 -27 -25 -27 -7 C-27 9 -9 19 0 31 C9 19 27 9 27 -7 C27 -25 5 -25 0 -12Z"
    private static let spark = "M0 -38 C2.5 -11 7 -5 30 0 C7 5 2.5 11 0 38 C-2.5 11 -7 5 -30 0 C-7 -5 -2.5 -11 0 -38Z"
    private static let breath = "M-36 22 C-25 19 -20 13 -18 6 C-28 0 -24 -16 -10 -14 C-4 -27 18 -25 20 -10 C33 -8 33 9 19 10 C13 18 -1 18 -7 12 C-13 20 -24 25 -36 22Z"

    private static let bang: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -10.5, y: -26))
        path.addArc(center: CGPoint(x: 0, y: -26), radius: 10.5, startAngle: .pi, endAngle: 0, clockwise: false)
        path.addLine(to: CGPoint(x: 4.6, y: 8))
        path.addArc(center: CGPoint(x: 0, y: 8), radius: 4.6, startAngle: 0, endAngle: .pi, clockwise: false)
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: -8.6, y: 18.8, width: 17.2, height: 16.4))
        return path
    }()

    private static let query: CGPath = {
        let hook = CGMutablePath()
        hook.move(to: CGPoint(x: -16, y: -18))
        hook.addArc(center: CGPoint(x: 0.06, y: -20.12), radius: 16.2, startAngle: 172.9 * .pi / 180,
                    endAngle: 420.3 * .pi / 180, clockwise: false)
        hook.addQuadCurve(to: CGPoint(x: 0, y: 9), control: CGPoint(x: 0, y: -1))
        return stroked(hook, 13).union(CGPath(ellipseIn: CGRect(x: -8.2, y: 20.2, width: 16.4, height: 15.6), transform: nil))
    }()

    private static func zed(bars: Double, slash: Double) -> CGPath {
        let top = CGMutablePath()
        top.move(to: CGPoint(x: -17, y: -21)); top.addLine(to: CGPoint(x: 17, y: -21))
        top.move(to: CGPoint(x: -17, y: 21)); top.addLine(to: CGPoint(x: 17, y: 21))
        let down = CGMutablePath()
        down.move(to: CGPoint(x: 17, y: -21)); down.addLine(to: CGPoint(x: -17, y: 21))
        return stroked(top, bars).union(stroked(down, slash))
    }

    private static func star(radius: Double) -> CGPath {
        let path = CGMutablePath()
        for k in 0..<10 {
            let r = k % 2 == 0 ? radius : radius * 0.5, a = Double(k) * .pi / 5
            let point = CGPoint(x: r * sin(a), y: -r * cos(a))
            if k == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path.union(stroked(path, radius * 0.42))
    }

    private static func tick(x: Double, y: Double, turn: Double, length: Double, width: Double) -> CGPath {
        let bar = CGPath(roundedRect: CGRect(x: -width / 2, y: -length, width: width, height: length),
                         cornerWidth: width / 2, cornerHeight: width / 2, transform: nil)
        return placed(bar, x: x, y: y, turn: turn)
    }

    private static func disc(_ x: Double, _ y: Double, _ r: Double) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil)
    }

    private static func stroked(_ path: CGPath, _ width: Double) -> CGPath {
        path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4)
    }

    private static func placed(_ path: CGPath, x: Double = 0, y: Double = 0, scale: Double = 1, turn: Double = 0) -> CGPath {
        var t = CGAffineTransform(translationX: x, y: y).rotated(by: turn * .pi / 180).scaledBy(x: scale, y: scale)
        return path.copy(using: &t) ?? path
    }

    struct PartPose: Equatable {
        var dx = 0.0, dy = 0.0, scale = 1.0, angle = 0.0, alpha = 1.0
    }

    static func still(_ symbol: ExpressionSymbol, parts: Int) -> [PartPose] {
        switch symbol {
        case .puff, .z: return Array(repeating: PartPose(dy: -10), count: parts)
        case .stars: return [PartPose()] + (0..<max(0, parts - 1)).map { orbit(0.25, $0) }
        default: return Array(repeating: PartPose(), count: parts)
        }
    }

    static func poses(_ symbol: ExpressionSymbol, parts count: Int, at t: Double, reduceMotion: Bool) -> [PartPose] {
        let hidden = PartPose(alpha: 0)
        if t < 0 || t >= duration(symbol) { return Array(repeating: hidden, count: count) }
        if reduceMotion { return still(symbol, parts: count) }
        var poses: [PartPose]
        switch symbol {
        case .exclamation:
            poses = [pop(t, fadeFrom: 1.0, fadeFor: 0.2)] + [38.0, 62.0].map { turn in
                let v = t - 0.1
                guard v >= 0 else { return hidden }
                let out = 9 * smooth(v / 0.3), a = turn * .pi / 180
                return PartPose(dx: out * sin(a), dy: -out * cos(a), scale: 0.4 + 0.6 * smooth(v / 0.12),
                                alpha: smooth(v / 0.06) * fade(v, from: 0.35, for: 0.3))
            }
        case .surprisedQuestion:
            var hook = pop(t, fadeFrom: 1.0, fadeFor: 0.2)
            hook.angle = rock(t, from: 0.45, to: 0.95)
            poses = [pop(t, fadeFrom: 1.0, fadeFor: 0.2), hook]
        case .question:
            let v = t - 0.3
            poses = [PartPose(scale: smooth(t / 0.25), angle: rock(t, from: 0.4, to: 1.1), alpha: fade(t, from: 1.1, for: 0.3)),
                     PartPose(dy: -4 * smooth(v / 0.3), scale: smooth(v / 0.15), alpha: smooth(v / 0.1) * fade(t, from: 1.1, for: 0.3))]
        case .heart:
            let beat = 1 + 0.16 * bump(t - 0.15, 0.22) + 0.1 * bump(t - 0.42, 0.22)
            let rise = max(0, t - 0.7)
            let big = PartPose(dx: 4 * sin(rise * .pi * 2 / 0.8), dy: -30 * rise, scale: (0.5 + 0.5 * smooth(t / 0.15)) * beat,
                               alpha: smooth(t / 0.08) * fade(t, from: 1.05, for: 0.3))
            let u = t - 0.35, w = t - 0.5
            poses = [big,
                     u < 0 ? hidden : PartPose(dx: 5 * sin(u * .pi * 2 / 0.8), dy: -26 * u, scale: 0.6 + 0.4 * smooth(u / 0.2),
                                               alpha: smooth(u / 0.1) * fade(u, from: 0.6, for: 0.3)),
                     w < 0 ? hidden : PartPose(dy: -18 * w, alpha: smooth(w / 0.1) * fade(w, from: 0.4, for: 0.3))]
        case .sparkle:
            let u = t - 0.25
            func blink(_ phase: Double) -> PartPose {
                PartPose(alpha: (0.5 + 0.5 * sin(t * .pi * 2 / 0.4 + phase)) * smooth((t - 0.15) / 0.1) * fade(t, from: 0.9, for: 0.25))
            }
            poses = [PartPose(scale: smooth(t / 0.2) * (1 + 0.08 * sin(t * .pi * 2 / 0.5)), angle: -45 * (1 - smooth(t / 0.3)),
                              alpha: smooth(t / 0.08) * fade(t, from: 0.95, for: 0.3)),
                     blink(0),
                     u < 0 ? hidden : PartPose(scale: smooth(u / 0.15) * (1 + 0.25 * sin(u * .pi * 2 / 0.45)),
                                               angle: 45 * (1 - smooth(u / 0.25)), alpha: smooth(u / 0.08) * fade(u, from: 0.6, for: 0.3)),
                     blink(.pi)]
        case .puff, .z:
            let u = t.truncatingRemainder(dividingBy: 5)
            guard u < 3 else { return Array(repeating: hidden, count: count) }
            let rise = -25 * smooth(u / 3), grow = 0.4 + 0.6 * smooth(u / 1.3)
            poses = [PartPose(dy: rise, scale: grow, angle: symbol == .z ? 4 * sin(u * .pi * 2 / 2.4) : 0,
                              alpha: smooth(u / 0.4) * fade(u, from: 2.2, for: 0.8))]
            poses += (1..<max(1, count)).map { i in
                PartPose(dy: rise * (1 + 0.15 * Double(i)), scale: grow,
                         alpha: smooth((u - 0.3 * Double(i)) / 0.4) * fade(u, from: 2.0 - 0.3 * Double(i), for: 0.6))
            }
        case .snores:
            poses = (0..<count).map { i in
                let u = (t + 1.6 * Double(2 - i) / 3).truncatingRemainder(dividingBy: 1.6) / 1.6
                return PartPose(dx: 3 * u + 5 * u * u, dy: -18 * u, scale: 0.7 + 0.5 * u, angle: 12 * (u - 0.5),
                                alpha: smooth(u / 0.15) * fade(u, from: 0.75, for: 0.25))
            }
        case .dots:
            let u = t.truncatingRemainder(dividingBy: 3)
            poses = (0..<count).map { i in
                let on = 0.3 * Double(i), off = 1.7 + 0.3 * Double(i)
                return PartPose(dy: -7 * bump(u - 0.95 - 0.14 * Double(i), 0.3),
                                alpha: smooth((u - on) / 0.12) * (1 - smooth((u - off) / 0.12)))
            }
        case .steam:
            let u = t.truncatingRemainder(dividingBy: 2)
            let beat = bump(u, 0.24) + 0.7 * bump(u - 0.3, 0.24)
            poses = (0..<count).map { i in
                let a = (-45 + 90 * Double(i) + angerLean) * .pi / 180
                return PartPose(dx: 4 * beat * cos(a), dy: 4 * beat * sin(a), scale: smooth(t / 0.15) * (1 + 0.12 * beat),
                                alpha: smooth(t / 0.08))
            }
        case .stars:
            poses = [PartPose(alpha: smooth(t / 0.3))] + (0..<max(0, count - 1)).map { i in
                var pose = orbit(t, i)
                pose.alpha *= smooth(t / 0.2)
                return pose
            }
        }
        return Array((poses + Array(repeating: hidden, count: max(0, count - poses.count))).prefix(count))
    }

    private static func orbit(_ t: Double, _ i: Int) -> PartPose {
        let a = t * .pi * 2 / 1.8 + Double(i) * .pi * 2 / 3
        let front = (sin(a) + 1) / 2
        return PartPose(dx: 32 * cos(a), dy: 2 + 10 * sin(a), scale: 0.62 + 0.38 * front, angle: t * 40 + Double(i) * 30,
                        alpha: 0.6 + 0.4 * front)
    }

    private static func bump(_ t: Double, _ length: Double) -> Double {
        t >= 0 && t < length ? sin(t / length * .pi) : 0
    }

    private static func pop(_ t: Double, fadeFrom: Double, fadeFor: Double) -> PartPose {
        let scale = t < 0.18 ? 1.15 * smooth(t / 0.18) : 1.15 - 0.15 * smooth((t - 0.18) / 0.08)
        return PartPose(dy: 12 * (1 - smooth(t / 0.26)), scale: scale, alpha: smooth(t / 0.05) * fade(t, from: fadeFrom, for: fadeFor))
    }

    private static func rock(_ t: Double, from start: Double, to end: Double) -> Double {
        guard t > start, t < end else { return 0 }
        return 8 * sin((t - start) / (end - start) * .pi * 2)
    }

    private static func fade(_ t: Double, from start: Double, for length: Double) -> Double {
        1 - smooth((t - start) / length)
    }

    private static func smooth(_ u: Double) -> Double {
        let x = min(1, max(0, u.isFinite ? u : 0))
        return x * x * (3 - 2 * x)
    }

    enum Seat {
        case beside(head: CGRect, left: Bool)
        case overHead(head: CGRect)
        case above(eyes: CGRect, eye: Double)
        case besideEyes(eyes: CGRect, eye: Double, left: Bool)

        var anchor: CGPoint {
            switch self {
            case .beside(let head, _), .overHead(let head): return CGPoint(x: head.midX, y: head.minY)
            case .above(let eyes, _), .besideEyes(let eyes, _, _): return CGPoint(x: eyes.midX, y: eyes.minY)
            }
        }
    }

    static let headShare = 0.17
    static let eyeShare = 0.56

    static func mark(_ symbol: ExpressionSymbol, intensity: Double, at t: Double, reduceMotion: Bool,
                     seat: Seat, fading: Double = 1) -> [ExpressionSymbolPiece] {
        let strength = min(1, max(0, intensity.isFinite ? intensity : 1))
        let pieces = parts(symbol, extra: strength >= 0.5)
        let poses = self.poses(symbol, parts: pieces.count, at: t, reduceMotion: reduceMotion)
        var box = CGRect.null
        for piece in pieces {
            box = box.union(piece.path.boundingBoxOfPath.offsetBy(dx: piece.origin.x, dy: piece.origin.y))
        }
        guard !box.isNull, box.height > 0 else { return [] }
        let grow = 0.9 + 0.2 * strength
        let k: Double, place: CGPoint
        switch seat {
        case .beside(let head, let left):
            k = head.width * headShare / 71 * grow
            place = CGPoint(x: left ? head.minX - box.maxX * k : head.maxX - box.minX * k,
                            y: head.minY + head.width * headShare * grow - box.maxY * k)
        case .overHead(let head):
            k = head.width * headShare / 71 * grow
            place = CGPoint(x: head.midX - box.midX * k, y: head.minY - head.width * headShare * 0.1 - box.maxY * k)
        case .above(let eyes, let eye):
            k = min(eye * eyeShare / 71 * grow, eyes.width / box.width)
            place = CGPoint(x: eyes.midX - box.midX * k, y: eyes.minY - eye * 0.06 - box.maxY * k)
        case .besideEyes(let eyes, let eye, let left):
            k = eye * eyeShare / 71 * grow
            let inset = eye * 0.06
            place = CGPoint(x: left ? eyes.minX + inset - box.maxX * k : eyes.maxX - inset - box.minX * k,
                            y: eyes.minY + eye * 0.1 - box.maxY * k)
        }
        return zip(pieces, poses).compactMap { piece, pose in
            let alpha = pose.alpha * fading * piece.tone
            guard alpha > 0.01, pose.scale > 0.01 else { return nil }
            let own = piece.path.boundingBoxOfPath
            let centre = CGPoint(x: own.midX, y: own.midY)
            let transform = CGAffineTransform(translationX: -centre.x, y: -centre.y)
                .concatenating(CGAffineTransform(rotationAngle: pose.angle * .pi / 180))
                .concatenating(CGAffineTransform(scaleX: pose.scale, y: pose.scale))
                .concatenating(CGAffineTransform(translationX: centre.x + piece.origin.x + pose.dx,
                                                 y: centre.y + piece.origin.y + pose.dy))
                .concatenating(CGAffineTransform(scaleX: k, y: k))
                .concatenating(CGAffineTransform(translationX: place.x, y: place.y))
            var t = transform
            guard let path = piece.path.copy(using: &t) else { return nil }
            return ExpressionSymbolPiece(path: path, alpha: alpha)
        }
    }

    static func room(seat: Seat) -> CGRect {
        var room = CGRect.null
        for symbol in ExpressionSymbol.allCases {
            for piece in mark(symbol, intensity: 1, at: 0.5, reduceMotion: true, seat: seat) {
                room = room.union(piece.path.boundingBoxOfPath)
            }
        }
        if !room.isNull { room = room.insetBy(dx: -room.width * 0.06, dy: -room.height * 0.06) }
        return room
    }
}

struct ExpressionSymbolPiece {
    let path: CGPath
    let alpha: Double
}

struct ExpressionSymbolTrack: Equatable {
    private(set) var symbol: ExpressionSymbol?
    private(set) var since = -Double.infinity
    private(set) var endedAt: Double?
    private(set) var intensity = 1.0

    mutating func note(_ next: ExpressionSymbol?, intensity: Double, at now: Double) {
        guard let next else {
            if symbol != nil, endedAt == nil { endedAt = now }
            return
        }
        if next != symbol || endedAt != nil && (ExpressionSymbolArt.isLasting(next) || now - since > ExpressionSymbolArt.duration(next)) {
            symbol = next
            since = now
        }
        endedAt = nil
        self.intensity = intensity
    }

    func reach(reduceMotion: Bool, seat: ExpressionSymbolArt.Seat) -> CGRect {
        guard let symbol else { return .null }
        let length = min(ExpressionSymbolArt.duration(symbol), 5)
        var box = CGRect.null
        var t = 0.0
        while t <= length {
            for piece in ExpressionSymbolArt.mark(symbol, intensity: 1, at: t, reduceMotion: reduceMotion, seat: seat) {
                box = box.union(piece.path.boundingBoxOfPath)
            }
            t += 0.05
        }
        return box
    }

    func mark(at now: Double, reduceMotion: Bool, seat: ExpressionSymbolArt.Seat) -> [ExpressionSymbolPiece] {
        guard let symbol else { return [] }
        var fading = 1.0
        if let endedAt, ExpressionSymbolArt.isLasting(symbol) {
            fading = 1 - min(1, max(0, (now - endedAt) / ExpressionSymbolArt.fadeOut))
            guard fading > 0 else { return [] }
        }
        return ExpressionSymbolArt.mark(symbol, intensity: intensity, at: now - since - ExpressionSymbolArt.delay,
                                        reduceMotion: reduceMotion, seat: seat, fading: fading)
    }
}

enum SVGPath {
    static func parse(_ text: String) -> CGPath {
        let path = CGMutablePath()
        let scanner = Scanner(string: text)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n\t")
        var command: Character = "M"
        var current = CGPoint.zero
        func number() -> Double? { scanner.scanDouble() }
        while !scanner.isAtEnd {
            let before = scanner.currentIndex
            if let letter = scanner.scanCharacter(), letter.isLetter {
                command = letter
            } else {
                scanner.currentIndex = before
            }
            switch command {
            case "M":
                guard let x = number(), let y = number() else { return path }
                current = CGPoint(x: x, y: y); path.move(to: current)
                command = "L"
            case "L":
                guard let x = number(), let y = number() else { return path }
                current = CGPoint(x: x, y: y); path.addLine(to: current)
            case "H":
                guard let x = number() else { return path }
                current = CGPoint(x: x, y: current.y); path.addLine(to: current)
            case "V":
                guard let y = number() else { return path }
                current = CGPoint(x: current.x, y: y); path.addLine(to: current)
            case "C":
                guard let x1 = number(), let y1 = number(), let x2 = number(), let y2 = number(),
                      let x = number(), let y = number() else { return path }
                current = CGPoint(x: x, y: y)
                path.addCurve(to: current, control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case "Z", "z":
                path.closeSubpath()
                if scanner.isAtEnd { return path }
            default:
                return path
            }
        }
        return path
    }
}
