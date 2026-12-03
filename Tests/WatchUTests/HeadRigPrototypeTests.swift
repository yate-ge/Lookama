import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
import simd
@testable import WatchU

enum HeadRig {
    typealias V = SIMD3<Double>

    struct Rig {
        var body: CGPath
        var ground: CGPath
        var centre: CGPoint
        var unit: Double
        var right = V(1, 0, 0), down = V(0, 1, 0), forward = V(0, 0, 1)
        var radii: [Double] = []
        var mean = 100.0
        var faceReach = 1.0
        var faceScale = 1.0

        init(body: CGPath, ground: CGPath? = nil, centre: CGPoint, yaw: Double, pitch: Double, roll: Double,
             cap: Double? = nil, faceReach: Double = 1) {
            self.body = body
            self.ground = ground ?? body
            self.centre = centre
            self.faceReach = faceReach
            func spin(_ u: V, _ v: V, _ degrees: Double) -> (V, V) {
                let c = cos(degrees * .pi / 180), s = sin(degrees * .pi / 180)
                return (u * c + v * s, v * c - u * s)
            }
            (forward, right) = spin(forward, right, yaw)
            (down, forward) = spin(down, forward, pitch)
            (right, down) = spin(right, down, roll)
            let box = body.boundingBoxOfPath
            let far = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.minX, y: box.maxY),
                       CGPoint(x: box.maxX, y: box.maxY)].map { hypot($0.x - centre.x, $0.y - centre.y) }.max() ?? 200
            let limit = min(cap ?? far, far)
            radii = (0..<360).map { step in
                let angle = Double(step) * .pi / 180
                var reach = limit
                while reach > 4, !body.contains(CGPoint(x: centre.x + cos(angle) * reach, y: centre.y + sin(angle) * reach)) { reach -= 2 }
                while reach < limit, body.contains(CGPoint(x: centre.x + cos(angle) * (reach + 0.5), y: centre.y + sin(angle) * (reach + 0.5))) { reach += 0.5 }
                return reach
            }
            mean = radii.reduce(0, +) / 360
            unit = mean / 100
        }

        func radius(_ angle: Double) -> Double {
            let place = (angle * 180 / .pi).truncatingRemainder(dividingBy: 360)
            let at = place < 0 ? place + 360 : place
            let index = Int(at) % 360, t = at - floor(at)
            return radii[index] * (1 - t) + radii[(index + 1) % 360] * t
        }

        func turned(_ local: V) -> V { right * local.x + down * local.y + forward * local.z }

        static func direction(_ azimuth: Double, _ elevation: Double) -> V {
            let a = azimuth * .pi / 180, e = elevation * .pi / 180
            return V(sin(a) * cos(e), -sin(e), cos(a) * cos(e))
        }

        func point(_ azimuth: Double, _ elevation: Double, lift: Double = 0, face: Bool = false) -> (at: CGPoint, depth: Double) {
            let d = simd_normalize(turned(Self.direction(azimuth, elevation)))
            let flat = hypot(d.x, d.y)
            var reach = flat > 1e-6 ? mean + (radius(atan2(d.y, d.x)) - mean) * flat * flat : mean
            if face { reach *= faceReach * faceScale }
            reach += lift * unit
            return (CGPoint(x: centre.x + d.x * reach, y: centre.y + d.y * reach), d.z)
        }

        func patch(_ azimuth: Double, _ elevation: Double, lift: Double = 0, face: Bool = false) -> (transform: CGAffineTransform, depth: Double) {
            let here = point(azimuth, elevation, lift: lift, face: face)
            let a = azimuth * .pi / 180, e = elevation * .pi / 180
            let east = turned(V(cos(a), 0, -sin(a))) * unit, south = turned(V(sin(a) * sin(e), cos(e), cos(a) * sin(e))) * unit
            return (CGAffineTransform(a: east.x, b: east.y, c: south.x, d: south.y, tx: here.at.x, ty: here.at.y), here.depth)
        }

        func latitude(_ elevation: (Double) -> Double, lift: Double = 0, step: Double = 2) -> [(at: CGPoint, depth: Double, azimuth: Double)] {
            stride(from: -180.0, through: 180.0, by: step).compactMap { azimuth in
                let spot = point(azimuth, elevation(azimuth), lift: lift)
                return spot.depth > 0 ? (spot.at, spot.depth, azimuth) : nil
            }
        }

        func above(_ line: [(at: CGPoint, depth: Double, azimuth: Double)]) -> CGPath? {
            guard line.count > 2 else { return nil }
            let up = seatAxis(elevation: 90)
            let length = max(hypot(up.x, up.y), 0.2)
            let rise = CGVector(dx: up.x / length * 600, dy: up.y / length * 600)
            let first = line.first!.at, last = line.last!.at
            let out = CGVector(dx: (last.x - first.x), dy: (last.y - first.y))
            let span = max(hypot(out.dx, out.dy), 1)
            let wide = CGVector(dx: out.dx / span * 400, dy: out.dy / span * 400)
            let path = CGMutablePath()
            path.addLines(between: line.map(\.at) + [CGPoint(x: last.x + wide.dx, y: last.y + wide.dy),
                                                     CGPoint(x: last.x + wide.dx + rise.dx, y: last.y + wide.dy + rise.dy),
                                                     CGPoint(x: first.x - wide.dx + rise.dx, y: first.y - wide.dy + rise.dy),
                                                     CGPoint(x: first.x - wide.dx, y: first.y - wide.dy)])
            path.closeSubpath()
            return path
        }

        func seatAxis(elevation: Double) -> V { simd_normalize(turned(Self.direction(0, elevation))) }

        struct Seat {
            var origin: CGPoint
            var axis: V, across: V, front: V
            var unit: Double
            var limited = false

            func at(_ radius: Double, _ angle: Double, up: Double) -> (at: CGPoint, depth: Double) {
                let p = (across * (radius * cos(angle)) + front * (radius * sin(angle)) + axis * up) * unit
                return (CGPoint(x: origin.x + p.x, y: origin.y + p.y), p.z)
            }
            func ring(_ radius: Double, up: Double) -> [CGPoint] { (0..<48).map { at(radius, Double($0) / 48 * .pi * 2, up: up).at } }
        }

        func seat(elevation: Double = 72, opening: Double, fill: Double, clear: [CGPath] = [], reach: Double? = nil) -> Seat {
            let axis = seatAxis(elevation: elevation)
            let across = simd_normalize(right - axis * simd_dot(right, axis))
            let front = simd_cross(across, axis) * -1
            let flatUp = hypot(axis.x, axis.y)
            var seat = Seat(origin: point(0, elevation).at, axis: axis, across: across, front: front, unit: unit)
            guard flatUp > 0.3 else { return seat }
            let wanted = atan2(axis.y, axis.x)
            func height(_ angle: Double) -> Double {
                radius(angle) * (cos(angle) * axis.x + sin(angle) * axis.y) / flatUp - abs(angle - wanted) * 180 / .pi * 0.9 * unit
            }
            let places = stride(from: -40.0, through: 40.0, by: 1).map { wanted + $0 * .pi / 180 }
            let highest = places.map(height).max() ?? 0
            let weights = places.map { exp((height($0) - highest) / (3 * unit)) }
            let best = zip(places, weights).reduce(0) { $0 + $1.0 * $1.1 } / weights.reduce(0, +)
            let top = CGPoint(x: centre.x + cos(best) * radius(best), y: centre.y + sin(best) * radius(best))
            let down = CGVector(dx: -axis.x / flatUp, dy: -axis.y / flatUp)
            let side = CGVector(dx: -down.dy, dy: down.dx)
            func filled(_ sink: Double) -> Double {
                let at = CGPoint(x: top.x + down.dx * sink, y: top.y + down.dy * sink)
                return [-1.0, 1.0].map { way -> Double in
                    var reach = 0.0
                    while reach < 200, body.contains(CGPoint(x: at.x + side.dx * way * reach, y: at.y + side.dy * way * reach)) { reach += 1 }
                    return reach
                }.min() ?? 0
            }
            var sink = 3 * unit
            while sink < 70 * unit, filled(sink) < opening * unit * fill { sink += 1 }
            let wide = (reach ?? opening) * unit
            var room = Double.infinity
            for path in clear where !path.isEmpty {
                let box = path.boundingBoxOfPath
                for corner in [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)] {
                    let off = (corner.x - top.x) * side.dx + (corner.y - top.y) * side.dy
                    guard abs(off) < wide else { continue }
                    room = min(room, (corner.x - top.x) * down.dx + (corner.y - top.y) * down.dy)
                }
            }
            room -= max(0, front.x * down.dx + front.y * down.dy) * wide
            if sink > room - 3 * unit {
                sink = max(2 * unit, room - 3 * unit)
                seat.limited = true
            }
            seat.origin = CGPoint(x: top.x + down.dx * sink, y: top.y + down.dy * sink)
            return seat
        }

        func grown(_ by: Double) -> CGPath {
            var grow = CGAffineTransform(translationX: centre.x, y: centre.y).scaledBy(x: by, y: by).translatedBy(x: -centre.x, y: -centre.y)
            return body.copy(using: &grow) ?? body
        }
    }

    enum Layer: Int { case behind, onBody, face, overFace, above }
    enum Band { case head, face, eyewear, neck }
    enum Tone { case eye, hole, mouth, nose, nostrils, frame, lens, dark, gold, wall, top, under, band, wallShade, tie, tieShade, tieKnot, blush }

    struct Piece {
        var path: CGPath
        var tone: Tone
        var layer: Layer
        var band: Band
        var clipped = false
        var feature = false
    }

    struct Wearing {
        var rig: Rig
        var face: [Piece] = []
        var browLine = 20.0, chinLine = -32.0
        var eyes: [(azimuth: Double, half: CGSize)] = []
    }

    struct Component {
        var name: String
        var band: Band
        var build: (Wearing) -> [Piece]
    }

    static func polygon(_ points: [CGPoint]) -> CGPath { let p = CGMutablePath(); p.addLines(between: points); p.closeSubpath(); return p }
    static func hull(_ points: [CGPoint]) -> CGPath {
        let sorted = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        func turn(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [CGPoint] = [], upper: [CGPoint] = []
        for p in sorted { while lower.count > 1, turn(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }; lower.append(p) }
        for p in sorted.reversed() { while upper.count > 1, turn(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }; upper.append(p) }
        return polygon(lower.dropLast() + upper.dropLast())
    }
    static func disc(_ centre: CGPoint, _ radius: Double) -> CGPath {
        CGPath(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2), transform: nil)
    }
    static func on(_ patch: CGAffineTransform, _ path: CGPath) -> CGPath { var t = patch; return path.copy(using: &t) ?? path }

    struct EyeLook {
        var width = 0.186, height = 0.412, tilt = 0.0, open = 1.0
        static let neutral = EyeLook()
        static let happy = EyeLook(width: 0.27, height: 0.17, tilt: 14)
        static let wide = EyeLook(width: 0.356, height: 0.875)
        static let angry = EyeLook(width: 0.34, height: 0.15, tilt: 30)
        static let drowsy = EyeLook(width: 0.2, height: 0.42, open: 0.42)
        static let asleep = EyeLook(width: 0.2, height: 0.42, open: 0)
    }

    struct Face {
        var eyes = AvatarEyes()
        var nose = NoseStyle.none
        var mouth = MouthStyle.smile
        var look = EyeLook.neutral
        var split = 15.46
        var size = 1.0
        var pupil = CGPoint.zero

        func build(on rig: Rig) -> Wearing {
            var wearing = Wearing(rig: rig)
            var pieces: [Piece] = []
            let shape = eyes.shape ?? .round
            let single = eyes.isSingle
            let grow = (single ? AvatarEyes.singleScale : 1) * size
            let height = look.height * 100 * grow
            let wide = look.width / 0.186, tall = look.height / 0.412
            let lean = min(1.4, max(0.7, wide / tall)).squareRoot()
            let side = 0.412 * 100 * 0.8 * (wide * tall).squareRoot() * grow
            let box = CGRect(x: -side * lean / 2, y: -side / lean / 2, width: side * lean, height: side / lean)
            let path = shape.path(in: box)
            let covered = shape.extent(in: box)
            for way in single ? [0.0] : [-1.0, 1.0] {
                let azimuth = way * split
                wearing.eyes.append((azimuth, CGSize(width: covered.width / 2, height: covered.height / 2)))
                let patch = rig.patch(azimuth, 0, face: true)
                guard patch.depth > 0.02 else { continue }
                let lid = 0.06 + 0.94 * look.open
                let tilt = way * look.tilt * .pi / 180
                let own = CGAffineTransform(rotationAngle: tilt).concatenating(CGAffineTransform(scaleX: 1, y: lid)).concatenating(patch.transform)
                let upright = CGAffineTransform(rotationAngle: tilt).concatenating(patch.transform)
                pieces.append(Piece(path: on(own, path), tone: .eye, layer: .face, band: .face, clipped: true, feature: true))
                if eyes.pupils == true, shape.holdsPupil {
                    let radius = min(box.width, box.height) * 0.2
                    let centre = CGPoint(x: covered.midX + pupil.x * (covered.width / 2 - radius) * 0.7,
                                         y: covered.midY + pupil.y * (covered.height / 2 - radius) * 0.5)
                    pieces.append(Piece(path: on(own, disc(centre, radius).intersection(path)), tone: .hole, layer: .face, band: .face, clipped: true))
                }
                if let lashes = eyes.lashes, look.open > 0.5 {
                    pieces.append(Piece(path: on(own, EyeMarks.lashes(lashes, eye: covered, side: way, unit: height)), tone: .eye, layer: .face, band: .face, clipped: true))
                }
                if let brows = eyes.brows {
                    pieces.append(Piece(path: on(upright, EyeMarks.brow(brows, eye: covered, side: way, unit: height)), tone: .eye, layer: .face, band: .face, clipped: true))
                }
            }
            let lower = single ? 4.0 : 0
            let unit = 30.0 * size
            if let nose = FaceMarks.nose(nose, at: .zero, unit: unit) {
                let patch = rig.patch(0, -14.5 - lower, face: true)
                if patch.depth > 0.02 {
                    pieces.append(Piece(path: on(patch.transform, nose.nose), tone: .nose, layer: .face, band: .face, clipped: true))
                    if let holes = nose.nostrils { pieces.append(Piece(path: on(patch.transform, holes), tone: .nostrils, layer: .face, band: .face, clipped: true)) }
                }
            }
            if let mouth = FaceMarks.mouth(mouth, at: .zero, width: unit * 1.1, weight: unit * 0.15) {
                let patch = rig.patch(0, -22.5 - lower - (self.nose == .snout ? 2.5 : 0), face: true)
                if patch.depth > 0.02 {
                    pieces.append(Piece(path: on(patch.transform, mouth), tone: .mouth, layer: .face, band: .face, clipped: true, feature: true))
                }
            }
            wearing.face = pieces
            wearing.browLine = asin(min(0.9, (covered.height / 2 + (eyes.brows == nil ? 3 : 14) * size) / 100)) * 180 / .pi
            wearing.chinLine = -34 - lower
            return wearing
        }
    }

    static func glasses(_ name: String, rim: Double, round: Bool, tone: Tone = .frame, fill: Tone? = .lens, only: Double? = nil, chain: Bool = false) -> Component {
        Component(name: name, band: .eyewear) { wearing in
            let rig = wearing.rig
            var pieces: [Piece] = []
            var centres: [CGPoint] = []
            let eyes = only == nil ? wearing.eyes : wearing.eyes.filter { $0.azimuth == wearing.eyes.map(\.azimuth).max() }
            let widest = wearing.eyes.map(\.half.width).max() ?? 10, tallest = wearing.eyes.map(\.half.height).max() ?? 20
            for eye in eyes {
                let patch = rig.patch(eye.azimuth, 0, lift: 2, face: true)
                guard patch.depth > 0.02 else { continue }
                let half = round ? CGSize(width: max(widest + 6, min(tallest * 0.9, 17)), height: tallest + 5) : CGSize(width: widest + 9, height: tallest + 7)
                let box = CGRect(x: -half.width, y: -half.height, width: half.width * 2, height: half.height * 2)
                func lens(_ inset: Double) -> CGPath {
                    let inner = box.insetBy(dx: inset, dy: inset)
                    return round ? CGPath(ellipseIn: inner, transform: nil)
                        : CGPath(roundedRect: inner, cornerWidth: min(9, inner.width / 2), cornerHeight: min(9, inner.height / 2), transform: nil)
                }
                if let fill { pieces.append(Piece(path: on(patch.transform, lens(0)), tone: fill, layer: .overFace, band: .eyewear)) }
                if rim > 0 { pieces.append(Piece(path: on(patch.transform, lens(0).subtracting(lens(rim))), tone: tone, layer: .overFace, band: .eyewear)) }
                centres.append(CGPoint(x: patch.transform.tx, y: patch.transform.ty))
                if chain {
                    let from = CGPoint(x: box.maxX * 0.8, y: box.maxY * 0.75).applying(patch.transform)
                    let string = CGMutablePath()
                    string.move(to: from)
                    string.addCurve(to: CGPoint(x: from.x + 7 * rig.unit, y: from.y + 46 * rig.unit),
                                    control1: CGPoint(x: from.x + 12 * rig.unit, y: from.y + 12 * rig.unit),
                                    control2: CGPoint(x: from.x + 10 * rig.unit, y: from.y + 34 * rig.unit))
                    pieces.append(Piece(path: string.copy(strokingWithWidth: 2.6 * rig.unit, lineCap: .round, lineJoin: .round, miterLimit: 1), tone: tone, layer: .overFace, band: .eyewear))
                    pieces.append(Piece(path: disc(CGPoint(x: from.x + 7 * rig.unit, y: from.y + 48 * rig.unit), 3.2 * rig.unit), tone: tone, layer: .overFace, band: .eyewear))
                }
            }
            if centres.count == 2 {
                let bridge = CGMutablePath()
                bridge.move(to: centres[0]); bridge.addLine(to: centres[1])
                let whole = bridge.copy(strokingWithWidth: max(rim, 2.4) * rig.unit, lineCap: .butt, lineJoin: .round, miterLimit: 1)
                let lenses = pieces.filter { $0.tone == (fill ?? tone) }.reduce(CGMutablePath() as CGPath) { $0.union($1.path) }
                pieces.append(Piece(path: fill == nil ? whole : whole.subtracting(lenses), tone: tone, layer: .overFace, band: .eyewear))
            }
            return pieces
        }
    }

    static func ball(_ centre: CGPoint, _ radius: Double, layer: Layer) -> [Piece] {
        let whole = disc(centre, radius)
        let lit = disc(CGPoint(x: centre.x - radius * 0.3, y: centre.y - radius * 0.3), radius * 0.98)
        return [Piece(path: whole, tone: .band, layer: layer, band: .head), Piece(path: whole.subtracting(lit), tone: .tieShade, layer: layer, band: .head)]
    }

    static let hat = Component(name: "礼帽", band: .head) { wearing in
        let rig = wearing.rig
        let clear = wearing.face.filter(\.feature).map(\.path)
        let seat = rig.seat(opening: 46, fill: 0.85, clear: clear, reach: 66)
        let sunk = hypot(seat.origin.x - rig.point(0, 72).at.x, seat.origin.y - rig.point(0, 72).at.y) / rig.unit
        let height = max(28, min(70, sunk * 0.6 + 26))
        let brim = polygon(seat.ring(66, up: 0))
        let half = polygon([seat.at(400, .pi, up: 0).at, seat.at(400, 0, up: 0).at,
                            CGPoint(x: seat.at(400, 0, up: 0).at.x + seat.front.x * 400, y: seat.at(400, 0, up: 0).at.y + seat.front.y * 400),
                            CGPoint(x: seat.at(400, .pi, up: 0).at.x + seat.front.x * 400, y: seat.at(400, .pi, up: 0).at.y + seat.front.y * 400)])
        var pieces = [Piece(path: brim, tone: .under, layer: .behind, band: .head),
                      Piece(path: brim.intersection(half).union(brim.subtracting(rig.body)), tone: .under, layer: .above, band: .head),
                      Piece(path: hull(seat.ring(46, up: 0) + seat.ring(46, up: height)), tone: .wall, layer: .above, band: .head),
                      Piece(path: hull(seat.ring(46.5, up: 4) + seat.ring(46.5, up: 11)), tone: .band, layer: .above, band: .head)]
        if seat.axis.z > 0 { pieces.append(Piece(path: polygon(seat.ring(46, up: height)), tone: .top, layer: .above, band: .head)) }
        return pieces
    }

    static let antenna = Component(name: "天线", band: .head) { wearing in
        let seat = wearing.rig.seat(elevation: 80, opening: 12, fill: 0.5, clear: wearing.face.filter(\.feature).map(\.path))
        let foot = seat.at(0, 0, up: 3).at, tip = seat.at(0, 0, up: 36).at
        let length = max(hypot(tip.x - foot.x, tip.y - foot.y), 0.001), s = seat.unit
        let side = CGVector(dx: -(tip.y - foot.y) / length * s, dy: (tip.x - foot.x) / length * s)
        func off(_ p: CGPoint, _ half: Double) -> CGPoint { CGPoint(x: p.x + side.dx * half, y: p.y + side.dy * half) }
        return [Piece(path: hull(seat.ring(15, up: 0) + seat.ring(9, up: 6)), tone: .under, layer: .above, band: .head),
                Piece(path: polygon([off(foot, 4), off(tip, 2.6), off(tip, -2.6), off(foot, -4)]), tone: .wall, layer: .above, band: .head)]
            + ball(seat.at(0, 0, up: 44).at, 11 * s, layer: .above)
    }

    static let douli = Component(name: "斗笠", band: .head) { wearing in
        let rig = wearing.rig
        let clear = wearing.face.filter(\.feature).map(\.path)
        let probe = rig.seat(opening: 30, fill: 0.9)
        let top = rig.seat(opening: 30, fill: 0)
        let level = hypot(probe.origin.x - top.origin.x, probe.origin.y - top.origin.y) / rig.unit
        let radius = min(92, max(38, 96 - level * 1.5))
        let seat = rig.seat(opening: radius * 0.62, fill: 0.9, clear: clear, reach: radius)
        let tall = 48 * radius / 82
        let apex = seat.at(0, 0, up: tall).at
        let rim = seat.ring(radius, up: 0)
        let shaded = (0...24).map { seat.at(radius, -.pi / 2 + Double($0) / 24 * .pi, up: 0).at } + [apex]
        func weave(_ share: Double) -> CGPath {
            hull(seat.ring(radius * (1 - share), up: tall * share) + [apex]).subtracting(hull(seat.ring(radius * (1 - share - 0.045), up: tall * (share + 0.045)) + [apex]))
        }
        return [Piece(path: polygon(rim), tone: .under, layer: .behind, band: .head),
                Piece(path: hull(rim + [apex]), tone: .wall, layer: .above, band: .head),
                Piece(path: hull(rim + [apex]).intersection(hull(shaded)), tone: .wallShade, layer: .above, band: .head),
                Piece(path: hull(rim + [apex]).subtracting(hull(seat.ring(radius - 5, up: 3) + [apex])), tone: .top, layer: .above, band: .head),
                Piece(path: weave(0.36), tone: .wallShade, layer: .above, band: .head),
                Piece(path: weave(0.66), tone: .wallShade, layer: .above, band: .head),
                Piece(path: disc(apex, 4.5 * seat.unit), tone: .under, layer: .above, band: .head)]
    }

    static let beanie = Component(name: "冷帽", band: .head) { wearing in
        let rig = wearing.rig
        let low = wearing.browLine + 5, high = low + 15
        let line = rig.latitude { _ in (low + high) / 2 }
        guard let dome = rig.above(line) else { return [] }
        let middle = CGMutablePath()
        middle.addLines(between: [line.first!.at.away(from: rig.centre, by: 30 * rig.unit)] + line.map(\.at) + [line.last!.at.away(from: rig.centre, by: 30 * rig.unit)])
        let cuff = middle.copy(strokingWithWidth: (high - low) * 1.75 * rig.unit, lineCap: .butt, lineJoin: .round, miterLimit: 1)
            .intersection(rig.grown(1.07))
        let cap = rig.grown(1.04).intersection(dome)
        let seat = rig.seat(elevation: 82, opening: 12, fill: 0.3)
        return [Piece(path: cap, tone: .wall, layer: .above, band: .head), Piece(path: cuff, tone: .top, layer: .above, band: .head)]
            + ball(seat.at(0, 0, up: 12).at, 12 * rig.unit, layer: .above)
    }

    static let bowTie = Component(name: "蝴蝶结", band: .neck) { wearing in
        let patch = wearing.rig.patch(0, wearing.chinLine - 12, lift: 3)
        guard patch.depth > 0.05 else { return [] }
        func wing(_ way: Double) -> CGPath {
            polygon([CGPoint(x: 0, y: -4), CGPoint(x: 30 * way, y: -14), CGPoint(x: 33 * way, y: 0), CGPoint(x: 30 * way, y: 14), CGPoint(x: 0, y: 4)])
        }
        return [Piece(path: on(patch.transform, wing(-1)), tone: .tie, layer: .onBody, band: .neck),
                Piece(path: on(patch.transform, wing(1)), tone: .tie, layer: .onBody, band: .neck),
                Piece(path: on(patch.transform, CGPath(roundedRect: CGRect(x: -6, y: -7.5, width: 12, height: 15), cornerWidth: 4, cornerHeight: 4, transform: nil)),
                      tone: .tieKnot, layer: .onBody, band: .neck)]
    }

    static func strand(_ wearing: Wearing, sag: Double, size: Double) -> (beads: CGPath, lowest: CGPoint?) {
        let rig = wearing.rig
        let line = rig.latitude({ wearing.chinLine - 4 - sag * cos($0 * .pi / 180) }, lift: -2, step: 1)
        let beads = CGMutablePath()
        var last: CGPoint?
        for spot in line where spot.depth > 0.03 {
            let radius = size * rig.unit * min(1, 0.45 + spot.depth)
            if let before = last, hypot(spot.at.x - before.x, spot.at.y - before.y) < radius * 1.9 { continue }
            beads.addPath(disc(spot.at, radius))
            last = spot.at
        }
        let front = rig.point(0, wearing.chinLine - 4 - sag, lift: -2)
        return (beads, front.depth > 0.05 ? front.at : nil)
    }

    static let necklace = Component(name: "项链", band: .neck) { wearing in
        let rig = wearing.rig
        let string = strand(wearing, sag: 9, size: 4.2)
        var pieces = [Piece(path: string.beads, tone: .tieShade, layer: .onBody, band: .neck, clipped: true)]
        if let low = string.lowest {
            let s = rig.unit
            func stone(_ points: [CGPoint]) -> CGPath { polygon(points.map { CGPoint(x: low.x + $0.x * s, y: low.y + $0.y * s) }) }
            pieces.append(Piece(path: stone([CGPoint(x: 0, y: 2), CGPoint(x: 8, y: 11), CGPoint(x: 0, y: 23), CGPoint(x: -8, y: 11)]), tone: .tie, layer: .onBody, band: .neck, clipped: true))
            pieces.append(Piece(path: stone([CGPoint(x: 0, y: 2), CGPoint(x: 8, y: 11), CGPoint(x: 0, y: 23), CGPoint(x: 2.2, y: 11)]), tone: .tieKnot, layer: .onBody, band: .neck, clipped: true))
        }
        return pieces
    }

    static let blush = Component(name: "腮红（新）", band: .face) { wearing in
        [-1.0, 1.0].compactMap { way in
            let patch = wearing.rig.patch(way * 31, -13, face: true)
            guard patch.depth > 0.05 else { return nil }
            return Piece(path: on(patch.transform, CGPath(ellipseIn: CGRect(x: -11, y: -6.5, width: 22, height: 13), transform: nil)),
                         tone: .blush, layer: .face, band: .face, clipped: true)
        }
    }

    static let headphones = Component(name: "耳机（新）", band: .head) { wearing in
        let rig = wearing.rig
        let over = stride(from: -90.0, through: 90.0, by: 3).map { rig.point($0 < 0 ? -90 : 90, 90 - abs($0), lift: 7) }
        let band = CGMutablePath()
        band.addLines(between: over.map(\.at))
        var pieces = [Piece(path: band.copy(strokingWithWidth: 7 * rig.unit, lineCap: .round, lineJoin: .round, miterLimit: 1), tone: .wall,
                            layer: rig.seatAxis(elevation: 90).z > 0 ? .above : .behind, band: .head)]
        for way in [-1.0, 1.0] {
            let cup = rig.patch(way * 82, 2, lift: 6)
            let ear = on(cup.transform, CGPath(roundedRect: CGRect(x: -13, y: -19, width: 26, height: 38), cornerWidth: 11, cornerHeight: 11, transform: nil))
            let edge = rig.point(way * 90, 2, lift: 6).at
            let side = hull([CGPoint(x: edge.x, y: edge.y - 19 * rig.unit), CGPoint(x: edge.x, y: edge.y + 19 * rig.unit)]
                + ear.boundingBoxOfPath.corners)
            pieces.append(Piece(path: cup.depth > 0 ? side : ear, tone: .under, layer: cup.depth > -0.2 ? .above : .behind, band: .head))
            if cup.depth > 0 { pieces.append(Piece(path: ear, tone: .band, layer: .above, band: .head)) }
        }
        return pieces
    }

    static let scarf = Component(name: "围巾（新）", band: .neck) { wearing in
        let rig = wearing.rig
        let line = rig.latitude({ _ in wearing.chinLine - 9 }, lift: 0, step: 2)
        guard line.count > 2 else { return [] }
        let round = CGMutablePath()
        round.addLines(between: line.map(\.at))
        var pieces = [Piece(path: round.copy(strokingWithWidth: 17 * rig.unit, lineCap: .butt, lineJoin: .round, miterLimit: 1), tone: .tieShade, layer: .onBody, band: .neck, clipped: true)]
        let knot = rig.point(34, wearing.chinLine - 9)
        if knot.depth > 0.1 {
            let s = rig.unit
            pieces.append(Piece(path: polygon([CGPoint(x: knot.at.x - 8 * s, y: knot.at.y), CGPoint(x: knot.at.x + 8 * s, y: knot.at.y),
                                               CGPoint(x: knot.at.x + 10 * s, y: knot.at.y + 34 * s), CGPoint(x: knot.at.x - 7 * s, y: knot.at.y + 30 * s)]),
                                tone: .tieKnot, layer: .onBody, band: .neck, clipped: true))
        }
        return pieces
    }

    static let eyewear: [Component] = [
        glasses("方框", rim: 4, round: false), glasses("圆框", rim: 4, round: true), glasses("金丝", rim: 2.6, round: true, tone: .gold),
        glasses("墨镜", rim: 0, round: false, tone: .dark, fill: .dark), glasses("单片眼镜", rim: 3.4, round: true, only: 1, chain: true)
    ]
    static let headwear: [Component] = [hat, antenna, beanie, douli]
    static let neckwear: [Component] = [bowTie, necklace]
    static let new: [Component] = [blush, headphones, scarf]

    struct Character {
        var name: String
        var rig: Rig
        var marks: [(path: CGPath, shade: Double)] = []
        var belly: CGPath?
        var bodiless = false
        var bodyColor = CGColor.avatar(hex: AvatarManifest.default.bodyColor)
        var eyeColor = CGColor.avatar(hex: AvatarManifest.default.eyeColor)
        var background = CGColor(gray: 0, alpha: 1)

        static func blob(_ shape: String, gaze: CGPoint) -> Character {
            var manifest = AvatarManifest.default
            manifest.glow = nil
            manifest.bodyShape = shape
            let frame = NativeBloubFrame.atRest(manifest, gaze: gaze)
            let yaw = gaze.x * 32, pitch = 8 - gaze.y * 26
            let roll = -13 * min(1, gaze.x * gaze.x + gaze.y * gaze.y).squareRoot() + yaw * 0.28
            let panel = frame.bodyMarks.first { $0.paint == .bodyPanel }?.path
            let rig = Rig(body: frame.bodyPath, ground: panel, centre: .zero, yaw: yaw, pitch: pitch, roll: roll,
                          faceReach: NativeBloubGeometry.eyeReach(for: shape))
            return Character(name: shape, rig: rig,
                             marks: frame.bodyMarks.map { ($0.path, $0.paint == .bodyPanel ? NativeBloubGeometry.panelShade : NativeBloubGeometry.markShade) })
        }

        static func bust(facing: Double, gaze: CGPoint) -> Character {
            let bust = BustEngine.atRest(facing: facing, gaze: gaze)
            let level = 84.0
            var left = 0.0, right = 0.0
            while left > -200, bust.body.contains(CGPoint(x: left - 1, y: level)) { left -= 1 }
            while right < 200, bust.body.contains(CGPoint(x: right + 1, y: level)) { right += 1 }
            let centre = CGPoint(x: (left + right) / 2, y: level), half = (right - left) / 2
            let rough = Rig(body: bust.body, centre: centre, yaw: 0, pitch: 0, roll: 0, cap: half * 1.12)
            let yaw = asin(max(-0.95, min(0.95, (bust.face.x - centre.x) / rough.mean))) * 180 / .pi
            let pitch = asin(max(-0.9, min(0.9, (centre.y - bust.face.y) / rough.mean))) * 180 / .pi
            let rig = Rig(body: bust.body, centre: centre, yaw: yaw, pitch: pitch, roll: yaw * 0.1, cap: half * 1.12)
            return Character(name: "半身 \(Int(facing))°", rig: rig, belly: bust.belly)
        }

        static func twoEyes(gaze: CGPoint) -> Character {
            let circle = CGPath(ellipseIn: CGRect(x: -100, y: -100, width: 200, height: 200), transform: nil)
            let yaw = gaze.x * TwoEyesEngine.headYaw
            let rig = Rig(body: circle, centre: .zero, yaw: yaw, pitch: -gaze.y * TwoEyesEngine.headPitch, roll: yaw * TwoEyesEngine.headLean)
            return Character(name: "双眼", rig: rig, bodiless: true)
        }

        func pieces(face: Face, wearing components: [Component]) -> (pieces: [Piece], wearing: Wearing) {
            var rig = rig
            var wearing = face.build(on: rig)
            if !bodiless {
                while rig.faceScale > 0.45, wearing.face.contains(where: { piece in
                    piece.feature && piece.path.boundingBoxOfPath.corners.contains { !rig.ground.contains($0) }
                        && !piece.path.subtracting(rig.ground).isEmpty && HeadRig.area(piece.path.subtracting(rig.ground)) > 1.5
                }) {
                    rig.faceScale -= 0.04
                    wearing = face.build(on: rig)
                }
            }
            func dress() -> [Piece] {
                var all = wearing.face
                for component in components.sorted(by: { order($0.band) < order($1.band) }) {
                    let made = component.build(wearing)
                    if component.band == .face { wearing.face += made }
                    all += made
                }
                return all
            }
            var all = dress()
            func hidden(_ all: [Piece]) -> Bool {
                let features = all.filter(\.feature)
                let over = all.filter { ($0.band == .head || $0.band == .neck) && $0.layer != .behind }
                return features.contains { feature in
                    over.contains { $0.path.boundingBoxOfPath.intersects(feature.path.boundingBoxOfPath)
                        && HeadRig.area($0.path.intersection(feature.path)) > HeadRig.area(feature.path) * 0.02 }
                }
            }
            func heldUp() -> Bool {
                components.contains { $0.band == .head }
                    && rig.seat(opening: 46, fill: 0.85, clear: wearing.face.filter(\.feature).map(\.path), reach: 66).limited
            }
            while !bodiless, rig.faceScale > 0.62, heldUp() {
                rig.faceScale -= 0.05
                wearing = face.build(on: rig)
                all = dress()
            }
            while !bodiless, rig.faceScale > 0.45, hidden(all) {
                rig.faceScale -= 0.05
                wearing = face.build(on: rig)
                all = dress()
            }
            return (all, wearing)
        }

        private func order(_ band: Band) -> Int { [.face: 0, .eyewear: 1, .neck: 2, .head: 3][band] ?? 4 }

        func draw(_ pieces: [Piece], in context: CGContext) {
            let palette = NativeAvatarAccessories.Palette(body: bodyColor, eye: eyeColor, background: background)
            func color(_ tone: Tone) -> CGColor {
                switch tone {
                case .eye: return eyeColor
                case .hole: return bodiless ? background : bodyColor
                case .mouth: return bodiless ? eyeColor : AvatarTone.mouth(onBody: bodyColor)
                case .nose: return bodiless ? AvatarTone.mixed(eyeColor, with: background, 0.3) : AvatarTone.nose(onBody: bodyColor)
                case .nostrils: return AvatarTone.nostrils(onBody: bodyColor)
                case .frame: return bodiless ? AvatarTone.mixed(eyeColor, with: background, 0.55) : palette.frame
                case .lens: return palette.lens
                case .dark: return palette.shade
                case .gold: return palette.gold
                case .wall: return palette.hatWall
                case .top: return palette.hatTop
                case .under: return palette.hatUnder
                case .band: return palette.hatBand
                case .wallShade: return palette.hatShade
                case .tie: return palette.tie
                case .tieShade: return palette.tieShade
                case .tieKnot: return palette.tieKnot
                case .blush: return AvatarTone.mixed(bodyColor, with: eyeColor, 0.32)
                }
            }
            func fill(_ path: CGPath, _ color: CGColor) { context.addPath(path); context.setFillColor(color); context.fillPath() }
            func layer(_ which: Layer) {
                for piece in pieces where piece.layer == which {
                    context.saveGState()
                    if piece.clipped, !bodiless { context.addPath(rig.body); context.clip() }
                    fill(piece.path, color(piece.tone))
                    context.restoreGState()
                }
            }
            layer(.behind)
            if !bodiless {
                fill(rig.body, bodyColor)
                context.saveGState()
                context.addPath(rig.body); context.clip()
                if let belly { fill(belly, AvatarTone.patch(onBody: bodyColor)) }
                for mark in marks { fill(mark.path, AvatarTone.mixed(bodyColor, with: CGColor(gray: 0, alpha: 1), mark.shade)) }
                context.restoreGState()
            }
            layer(.onBody); layer(.face); layer(.overFace); layer(.above)
        }
    }

    static func area(_ path: CGPath) -> Double {
        guard !path.isEmpty else { return 0 }
        let box = path.boundingBoxOfPath
        guard box.width > 0, box.height > 0, box.width < 2000 else { return 0 }
        var count = 0
        let step = max(1.0, max(box.width, box.height) / 60)
        var y = box.minY + step / 2
        while y < box.maxY {
            var x = box.minX + step / 2
            while x < box.maxX { if path.contains(CGPoint(x: x, y: y)) { count += 1 }; x += step }
            y += step
        }
        return Double(count) * step * step
    }
}

private extension CGPoint {
    func away(from centre: CGPoint, by distance: Double) -> CGPoint {
        let length = max(hypot(x - centre.x, y - centre.y), 0.001)
        return CGPoint(x: x + (x - centre.x) / length * distance, y: y + (y - centre.y) / length * distance)
    }
}

private extension CGRect {
    var corners: [CGPoint] { [CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: minY), CGPoint(x: maxX, y: maxY), CGPoint(x: minX, y: maxY)] }
}

final class HeadRigPrototypeTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    typealias Character = HeadRig.Character
    private let gazes: [CGPoint] = [CGPoint(x: -0.9, y: 0), .zero, CGPoint(x: 0.9, y: 0), CGPoint(x: 0, y: -0.9), CGPoint(x: 0, y: 0.9), CGPoint(x: -0.7, y: 0.7)]
    private let facings: [Double] = [-60, -35, 0, 35, 60]
    private var shapes: [String] { AvatarCatalog.shapeOptions.map(\.id) }

    private func folder() throws -> String {
        guard let folder = ProcessInfo.processInfo.environment["WATCHU_RIG_DIR"] else { throw XCTSkip("Set WATCHU_RIG_DIR to a folder to run the prototype.") }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        return folder
    }

    private struct Cell {
        var character: Character
        var face = HeadRig.Face()
        var wearing: [HeadRig.Component] = []
        var scale = 0.78
        var lower = 20.0
    }

    private func sheet(_ rows: [[Cell]], cell: CGSize = CGSize(width: 210, height: 210), to output: String) throws {
        let gap: CGFloat = 5
        let columns = rows.map(\.count).max() ?? 0
        let size = CGSize(width: CGFloat(columns) * (cell.width + gap) + gap, height: CGFloat(rows.count) * (cell.height + gap) + gap)
        let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.27, green: 0.27, blue: 0.27, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        for (row, cells) in rows.enumerated() {
            for (column, item) in cells.enumerated() {
                let box = CGRect(x: gap + CGFloat(column) * (cell.width + gap), y: gap + CGFloat(row) * (cell.height + gap), width: cell.width, height: cell.height)
                context.saveGState()
                context.clip(to: box)
                context.setFillColor(item.character.background)
                context.fill(box)
                context.translateBy(x: box.midX - item.character.rig.centre.x * item.scale, y: box.midY + item.lower - item.character.rig.centre.y * item.scale)
                context.scaleBy(x: item.scale, y: item.scale)
                item.character.draw(item.character.pieces(face: item.face, wearing: item.wearing).pieces, in: context)
                context.restoreGState()
            }
        }
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    private func bustCell(_ facing: Double, _ gaze: CGPoint, face: HeadRig.Face = HeadRig.Face(), wearing: [HeadRig.Component]) -> Cell {
        var face = face
        face.split = 17; face.size = 1.15
        return Cell(character: .bust(facing: facing, gaze: gaze), face: face, wearing: wearing, scale: 0.62, lower: -34)
    }

    private func eyesCell(_ gaze: CGPoint, face: HeadRig.Face = HeadRig.Face(), wearing: [HeadRig.Component]) -> Cell {
        var face = face
        if face.eyes.shape == nil { face.eyes = AvatarEyes(shape: .round, pupils: true) }
        face.split = 24; face.size = 1.9; face.pupil = gaze
        return Cell(character: .twoEyes(gaze: gaze), face: face, wearing: wearing.filter { $0.band != .head && $0.band != .neck }, scale: 0.78, lower: 0)
    }

    func testTurning() throws {
        let folder = try folder()
        let outfits: [(String, [HeadRig.Component])] = [
            ("1-hat-round-necklace", [HeadRig.hat, HeadRig.eyewear[1], HeadRig.necklace]),
            ("2-beanie-sunglasses-bowtie", [HeadRig.beanie, HeadRig.eyewear[3], HeadRig.bowTie]),
            ("3-douli-monocle-necklace", [HeadRig.douli, HeadRig.eyewear[4], HeadRig.necklace]),
            ("4-antenna-gold-bowtie", [HeadRig.antenna, HeadRig.eyewear[2], HeadRig.bowTie])
        ]
        for (name, outfit) in outfits {
            var rows = shapes.map { shape in gazes.map { Cell(character: .blob(shape, gaze: $0), wearing: outfit) } }
            rows += facings.map { facing in gazes.map { bustCell(facing, $0, wearing: outfit) } }
            rows.append(gazes.map { eyesCell($0, wearing: outfit) })
            try sheet(rows, to: "\(folder)/turning-\(name).png")
        }
    }

    func testCatalogue() throws {
        let folder = try folder()
        let gaze = CGPoint(x: -0.5, y: -0.35)
        let all = HeadRig.headwear + HeadRig.eyewear + HeadRig.neckwear + HeadRig.new
        var rows = shapes.map { shape in all.map { Cell(character: .blob(shape, gaze: gaze), wearing: [$0]) } }
        rows += facings.map { facing in all.map { bustCell(facing, gaze, wearing: [$0]) } }
        rows.append(all.map { eyesCell(gaze, wearing: [$0]) })
        try sheet(rows, cell: CGSize(width: 190, height: 190), to: "\(folder)/catalogue.png")
    }

    func testFaces() throws {
        let folder = try folder()
        let gaze = CGPoint(x: 0.5, y: -0.4)
        var faces: [HeadRig.Face] = EyeShape.allCases.map { HeadRig.Face(eyes: AvatarEyes(shape: $0, pupils: true), pupil: gaze) }
        faces += [HeadRig.Face(eyes: AvatarEyes(lashes: .flick)), HeadRig.Face(eyes: AvatarEyes(lashes: .three)),
                  HeadRig.Face(eyes: AvatarEyes(brows: .thick)), HeadRig.Face(eyes: AvatarEyes(brows: .arched)), HeadRig.Face(eyes: AvatarEyes(brows: .dot)),
                  HeadRig.Face(eyes: AvatarEyes(shape: .single, pupils: true), pupil: gaze)]
        faces += NoseStyle.choices.map { HeadRig.Face(nose: $0) }
        faces += MouthStyle.choices.map { HeadRig.Face(mouth: $0) }
        var rows = shapes.map { shape in faces.map { Cell(character: .blob(shape, gaze: gaze), face: $0, scale: 0.56, lower: 12) } }
        rows += facings.map { facing in faces.map { bustCell(facing, gaze, face: $0, wearing: []) } }
        rows.append(faces.map { eyesCell(gaze, face: $0, wearing: []) })
        try sheet(rows, cell: CGSize(width: 150, height: 150), to: "\(folder)/faces.png")

        let looks: [(HeadRig.EyeLook, MouthStyle)] = [(.neutral, .smile), (.happy, .open), (.wide, .round), (.angry, .line), (.drowsy, .line), (.asleep, .line)]
        let ways: [CGPoint] = [CGPoint(x: -0.8, y: -0.6), CGPoint(x: 0.8, y: 0.6)]
        var expressionRows = shapes.map { shape in
            looks.flatMap { look in ways.map { Cell(character: .blob(shape, gaze: $0), face: HeadRig.Face(eyes: AvatarEyes(brows: .thick), mouth: look.1, look: look.0), wearing: [HeadRig.hat, HeadRig.necklace], scale: 0.6, lower: 18) } }
        }
        expressionRows += facings.map { facing in
            looks.flatMap { look in ways.map { way -> Cell in
                var cell = bustCell(facing, way, face: HeadRig.Face(eyes: AvatarEyes(brows: .thick), mouth: look.1, look: look.0), wearing: [HeadRig.hat, HeadRig.necklace])
                cell.scale = 0.5; cell.lower = -8
                return cell
            } }
        }
        try sheet(expressionRows, cell: CGSize(width: 170, height: 170), to: "\(folder)/expressions.png")
    }

    func testBustAsItIs() throws {
        let folder = try folder()
        var cells: [StageSheet.Cell] = []
        for facing in facings {
            for gaze in gazes.prefix(3) {
                var manifest = AvatarManifest.starter(.bust)
                manifest.facing = facing
                manifest.wear(.hat, in: .head); manifest.wear(.roundGlasses, in: .eyewear); manifest.wear(.necklace, in: .neck)
                let frame = NativeBloubEngine.frame(of: BustEngine.atRest(facing: facing, gaze: gaze))
                cells.append(.init(manifest: manifest, placement: AvatarPlacement(scale: 0.8, position: AvatarPosition(x: 0, y: 0.1)),
                                   size: CGSize(width: 210, height: 210), frame: frame))
            }
        }
        try StageSheet.draw(cells, columns: 3, to: "\(folder)/bust-as-it-is.png")
    }

    func testInvariants() throws {
        let folder = try folder()
        var lines: [String] = []
        var covered = 0, strayed = 0, limited = 0, cases = 0
        let sweep: [CGPoint] = stride(from: 0.0, to: 360, by: 30).map { CGPoint(x: cos($0 * .pi / 180) * 0.9, y: sin($0 * .pi / 180) * 0.9) } + [.zero]
        let outfits: [[HeadRig.Component]] = [[HeadRig.hat, HeadRig.eyewear[1], HeadRig.necklace], [HeadRig.beanie, HeadRig.eyewear[3], HeadRig.bowTie],
                                              [HeadRig.douli, HeadRig.eyewear[4], HeadRig.scarf], [HeadRig.antenna, HeadRig.headphones, HeadRig.blush]]
        func check(_ name: String, _ make: (CGPoint) -> Cell) {
            for (index, outfit) in outfits.enumerated() {
                for gaze in sweep {
                    var cell = make(gaze)
                    cell.wearing = cell.character.bodiless ? [] : outfit
                    let built = cell.character.pieces(face: cell.face, wearing: cell.wearing)
                    cases += 1
                    let features = built.pieces.filter(\.feature)
                    let whole = features.reduce(0) { $0 + HeadRig.area($1.path) }
                    let over = built.pieces.filter { ($0.band == .head || $0.band == .neck) && $0.layer != .behind }
                    var hidden = 0.0
                    let cover = over.reduce(CGMutablePath() as CGPath) { $0.union($1.path) }
                    for feature in features { hidden += HeadRig.area(cover.intersection(feature.path)) }
                    if hidden > whole * 0.02 { covered += 1; lines.append("covered \(name) outfit \(index + 1) gaze \(gaze): \(Int(hidden)) of \(Int(whole))") }
                    if !cell.character.bodiless {
                        var rig = cell.character.rig
                        rig.faceScale = 1
                        let out = features.reduce(0) { $0 + HeadRig.area($1.path.subtracting(cell.character.rig.ground)) }
                        if out > whole * 0.03 { strayed += 1; lines.append("strayed \(name) outfit \(index + 1) gaze \(gaze): \(Int(out)) of \(Int(whole))") }
                    }
                    _ = limited
                }
            }
        }
        for shape in shapes { check(shape) { Cell(character: .blob(shape, gaze: $0)) } }
        for facing in facings { check("bust \(Int(facing))") { self.bustCell(facing, $0, wearing: []) } }
        check("two eyes") { self.eyesCell($0, wearing: []) }

        var jumps = 0, steps = 0, worst = 0.0
        func centres(_ cell: Cell, _ outfit: [HeadRig.Component]) -> [CGPoint] {
            cell.character.pieces(face: cell.face, wearing: outfit).pieces.filter { $0.band != .face && !$0.path.isEmpty }.map {
                let box = $0.path.boundingBoxOfPath
                return CGPoint(x: (box.midX - cell.character.rig.centre.x) / cell.character.rig.unit, y: (box.midY - cell.character.rig.centre.y) / cell.character.rig.unit)
            }
        }
        for shape in shapes {
            for outfit in outfits.prefix(2) {
                var before: [CGPoint]?
                for degrees in stride(from: 0.0, through: 360, by: 6) {
                    let gaze = CGPoint(x: cos(degrees * .pi / 180) * 0.9, y: sin(degrees * .pi / 180) * 0.9)
                    let now = centres(Cell(character: .blob(shape, gaze: gaze)), outfit)
                    if let before, before.count == now.count {
                        steps += 1
                        let moved = zip(before, now).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
                        worst = max(worst, moved)
                        if moved > 14 { jumps += 1; lines.append("jump \(shape) at \(Int(degrees))°: \(Int(moved))") }
                    }
                    before = now
                }
            }
        }
        for shape in shapes {
            for gaze in sweep {
                let character = Character.blob(shape, gaze: gaze)
                let wearing = HeadRig.Face().build(on: character.rig)
                if character.rig.seat(opening: 46, fill: 0.85, clear: wearing.face.filter(\.feature).map(\.path), reach: 66).limited {
                    limited += 1
                    lines.append("hat held up by the face: \(shape) gaze \(gaze)")
                }
            }
        }
        let summary = """
        cases \(cases)
        covered (an eye or the mouth under something worn): \(covered)
        strayed (an eye or the mouth off its ground): \(strayed)
        continuity steps \(steps), jumps over 14 units: \(jumps), largest step \(String(format: "%.1f", worst))
        hat held up by the face: \(limited) of \(shapes.count * sweep.count)
        """
        try (summary + "\n\n" + lines.joined(separator: "\n")).write(toFile: "\(folder)/invariants.txt", atomically: true, encoding: .utf8)
        print(summary)
        XCTAssertEqual(covered, 0, "something worn lies over the face")
        XCTAssertEqual(strayed, 0, "the face left its ground")
        XCTAssertEqual(jumps, 0, "something jumped")
    }
}
