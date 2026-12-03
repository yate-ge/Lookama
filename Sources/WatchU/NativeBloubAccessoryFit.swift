import CoreGraphics
import Foundation

struct NativeBloubAccessoryFit {
    static let crownRadius = 46.0
    static let crownHeight = 26.0
    static let brimRadius = 66.0
    static let brimThickness = 4.0
    static let tieHalfSize = CGSize(width: 33, height: 14)

    var hatSeat: CGPoint
    var hatTilt: Double
    var hatScale: Double
    var hatRise: Double
    var peakSeat: CGPoint
    var peakScale: Double
    var brimSeat: CGPoint
    var brimScale: Double
    var capDepth: Double
    var neckDrop: Double
    var tieDrop: [Double]
    var tieReach: Double
    var tieScale: Double

    static let tieSpan = 70.0

    func tieSeat(under x: Double) -> CGPoint {
        let x = min(tieReach, max(-tieReach, x))
        let place = (x + Self.tieSpan) / (Self.tieSpan * 2) * Double(tieDrop.count - 1)
        let index = min(tieDrop.count - 2, max(0, Int(place)))
        let t = place - Double(index)
        return CGPoint(x: x, y: tieDrop[index] + (tieDrop[index + 1] - tieDrop[index]) * t)
    }
    var glassesScale: Double

    static func fit(for shape: String) -> NativeBloubAccessoryFit { fits[shape] ?? fits["cercle"]! }

    static func blend(_ a: NativeBloubAccessoryFit, _ b: NativeBloubAccessoryFit, _ t: Double) -> NativeBloubAccessoryFit {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: mix(a.x, b.x), y: mix(a.y, b.y)) }
        return NativeBloubAccessoryFit(
            hatSeat: mix(a.hatSeat, b.hatSeat), hatTilt: mix(a.hatTilt, b.hatTilt), hatScale: mix(a.hatScale, b.hatScale), hatRise: mix(a.hatRise, b.hatRise),
            peakSeat: mix(a.peakSeat, b.peakSeat), peakScale: mix(a.peakScale, b.peakScale),
            brimSeat: mix(a.brimSeat, b.brimSeat), brimScale: mix(a.brimScale, b.brimScale),
            capDepth: mix(a.capDepth, b.capDepth), neckDrop: mix(a.neckDrop, b.neckDrop),
            tieDrop: zip(a.tieDrop, b.tieDrop).map { mix($0, $1) }, tieReach: mix(a.tieReach, b.tieReach),
            tieScale: mix(a.tieScale, b.tieScale),
            glassesScale: mix(a.glassesScale, b.glassesScale))
    }

    private struct Wear {
        var hatX = 0.0
        var hat = 1.0
        var sink = 0.25
        var tie = 1.0
        var glasses = 1.0
        var peakX: Double?
        var peak = 1.0
        var overhang = 1.3
        var cap = 36.0
        var neck = 0.0
        var worn = 0.6
    }

    static let wideBrimRadius = 82.0
    static let wideHatHeight = 48.0

    private static let wear: [String: Wear] = [
        "galet": Wear(hat: 0.9, neck: 10),
        "squircle": Wear(hat: 0.9, sink: 0.6),
        "hexagone": Wear(hat: 0.9, sink: 0.45),
        "capsule": Wear(hat: 0.75, tie: 0.72, glasses: 0.9, cap: 30),
        "triangle": Wear(hat: 0.72, sink: 1.0, worn: 0.9),
        "goutte": Wear(hat: 0.52, glasses: 0.9, neck: 8),
        "caca": Wear(hat: 0.5, sink: 1.0, tie: 0.7, glasses: 0.85),
        "robot": Wear(hat: 0.9, sink: 0.5, tie: 0.72, glasses: 0.9, cap: 24),
        "nuage": Wear(hatX: -22, hat: 0.7, tie: 0.9)
    ]

    private static let fits: [String: NativeBloubAccessoryFit] = Dictionary(
        uniqueKeysWithValues: AvatarCatalog.shapeOptions.map { ($0.id, resolve($0.id)) })

    private static func resolve(_ shape: String) -> NativeBloubAccessoryFit {
        let wear = wear[shape] ?? Wear()
        let radii = NativeBloubGeometry.radii(for: shape)
        let outline = radii.enumerated().map { index, radius in
            let angle = Double(index) / Double(radii.count) * .pi * 2
            return CGPoint(x: radius * cos(angle) * 100, y: radius * sin(angle) * 100)
        }
        func crossings(at value: Double, vertical: Bool) -> [Double] {
            outline.indices.compactMap { index in
                let p = outline[index], q = outline[(index + 1) % outline.count]
                let (p0, q0) = vertical ? (p.x, q.x) : (p.y, q.y)
                guard p0 != q0, (p0 - value) * (q0 - value) <= 0 else { return nil }
                let t = (value - p0) / (q0 - p0)
                return vertical ? p.y + (q.y - p.y) * t : p.x + (q.x - p.x) * t
            }
        }
        func top(at x: Double) -> Double? { crossings(at: x, vertical: true).min() }

        let radius = crownRadius * wear.hat
        let span = stride(from: -1.0, through: 1.0, by: 0.125).compactMap { top(at: wear.hatX + $0 * radius) }
        let peak = span.min() ?? -100
        let left = top(at: wear.hatX - radius) ?? peak, right = top(at: wear.hatX + radius) ?? peak
        let tilt = min(0.3, max(-0.3, atan2(right - left, radius * 2)))
        let height = crownHeight * wear.hat
        var hatY = max(min((left + right) / 2, peak + height * max(0.6, wear.sink)), peak + height * wear.sink)
        var hatTilt = tilt, rise = 1.0
        func filled(at y: Double) -> Double {
            let across = crossings(at: y, vertical: false)
            let left = across.filter { $0 < wear.hatX }.max() ?? wear.hatX, right = across.filter { $0 > wear.hatX }.min() ?? wear.hatX
            return min(wear.hatX - left, right - wear.hatX)
        }
        if filled(at: hatY) < radius * wear.worn {
            while rise < 3, filled(at: peak + height * rise * 0.94) < radius * 0.8 { rise += 0.1 }
            hatY = peak + height * rise * 0.94
            hatTilt = 0
        }

        let halfWidth = tieHalfSize.width * wear.tie, halfHeight = tieHalfSize.height * wear.tie
        func bottom(at x: Double) -> Double? { crossings(at: x, vertical: true).max() }
        let places = stride(from: -tieSpan, through: tieSpan, by: 5).map { $0 }
        let drops: [Double?] = places.map { x in
            let under = stride(from: -1.0, through: 1.0, by: 0.25).map { bottom(at: x + $0 * halfWidth) }
            guard !under.contains(where: { $0 == nil }) else { return nil }
            return under.compactMap { $0 }.min()! - halfHeight - 8
        }
        let middle = places.count / 2
        var reach = 0.0
        for step in 1...middle {
            guard drops[middle + step] != nil, drops[middle - step] != nil else { break }
            reach = Double(step) * 5
        }
        let peakX = wear.peakX ?? stride(from: -60.0, through: 60.0, by: 2).min { a, b in
            (top(at: a) ?? 0) + abs(a) * 0.15 < (top(at: b) ?? 0) + abs(b) * 0.15
        } ?? 0
        let peakY = top(at: peakX) ?? -100

        func width(at y: Double) -> (middle: Double, half: Double) {
            guard y > peakY else { return (peakX, 0) }
            let across = crossings(at: y, vertical: false)
            let left = across.filter { $0 < peakX }.max() ?? peakX - 10, right = across.filter { $0 > peakX }.min() ?? peakX + 10
            return ((left + right) / 2, (right - left) / 2)
        }
        var brim = wideBrimRadius, level = peakY + 14
        for _ in 0..<4 {
            let tall = wideHatHeight * brim / wideBrimRadius
            var depth = tall * 0.2
            while depth < tall * 0.9 {
                let lower = depth + 1
                let clear = stride(from: 0.0, to: tall, by: 2).allSatisfy { up in
                    width(at: peakY + lower - up).half <= brim * (1 - up / tall) + 1
                }
                guard clear else { break }
                depth = lower
            }
            level = peakY + depth
            brim = min(96, max(42, width(at: level).half * wear.overhang + 8))
        }
        let under = width(at: level)

        let centre = drops[middle] ?? 60
        let tieDrop = places.indices.map { index -> Double in
            let clamped = min(middle + Int(reach / 5), max(middle - Int(reach / 5), index))
            return drops[clamped] ?? centre
        }
        return NativeBloubAccessoryFit(hatSeat: CGPoint(x: wear.hatX, y: hatY), hatTilt: hatTilt, hatScale: wear.hat, hatRise: rise,
                                       peakSeat: CGPoint(x: peakX, y: peakY + 1.5), peakScale: wear.peak,
                                       brimSeat: CGPoint(x: under.middle, y: level), brimScale: brim / wideBrimRadius,
                                       capDepth: wear.cap, neckDrop: wear.neck,
                                       tieDrop: tieDrop, tieReach: reach, tieScale: wear.tie, glassesScale: wear.glasses)
    }
}
