import CoreGraphics
import Foundation

enum NativeBloubGeometry {
    static let profileSamples = 128
    private static let tau = Double.pi * 2
    private static let angles = (0..<profileSamples).map { Double($0) / Double(profileSamples) * tau }
    private static let cosines = angles.map(cos)
    private static let sines = angles.map(sin)

    private static let profiles: [String: [Double]] = {
        let pebble = normalize(angles.map { 1 + 0.075 * cos(2 * $0 + 0.5) + 0.035 * cos(3 * $0 + 2.1) }, maximum: 1.02)
        let cloud = normalize(unionOfCirclesProfile([
            Disk(x: -0.44, y: 0.2, r: 0.54), Disk(x: 0.46, y: 0.2, r: 0.5),
            Disk(x: 0.02, y: 0.3, r: 0.6), Disk(x: -0.24, y: -0.3, r: 0.48),
            Disk(x: 0.3, y: -0.24, r: 0.44)
        ]), maximum: 1.02)
        let drop = normalize(profileFromPolygon(hullOfCircles(x1: 0, y1: 0.28, r1: 0.66,
                                                              x2: 0, y2: -0.96, r2: 0.05)), maximum: 1.04)
        return [
            "cercle": Array(repeating: 1, count: profileSamples),
            "galet": pebble,
            "squircle": normalize(superellipseProfile(n: 4.2), maximum: 1.15),
            "capsule": profileFromPolygon(hullOfCircles(x1: -0.42, y1: 0, r1: 0.62,
                                                        x2: 0.42, y2: 0, r2: 0.62)),
            "triangle": regularPolygonProfile(sides: 3, radius: 1.12, cornerRadius: 0.34, rotationDegrees: -90),
            "hexagone": regularPolygonProfile(sides: 6, radius: 1.04, cornerRadius: 0.26, rotationDegrees: 0),
            "nuage": cloud,
            "goutte": drop,
            "caca": pooRaw.map { $0 * pooScale },
            "robot": robotProfile
        ]
    }()

    private static let pooRaw: [Double] = {
        let tiers: [(x: Double, y: Double, halfWidth: Double, r: Double)] = [
            (0, 0.2, 1.0, 0.54),
            (0.02, -0.58, 0.62, 0.27)
        ]
        let tipBase = (x: 0.0, y: -0.76, r: 0.24), tipEnd = (x: 0.06, y: -1.14, r: 0.08)
        func tier(_ px: Double, _ py: Double, _ t: (x: Double, y: Double, halfWidth: Double, r: Double)) -> Double {
            let reach = t.halfWidth - t.r
            return hypot(max(abs(px - t.x) - reach, 0), py - t.y) - t.r
        }
        func cone(_ px: Double, _ py: Double) -> Double {
            let dx = tipEnd.x - tipBase.x, dy = tipEnd.y - tipBase.y
            let t = max(0, min(1, ((px - tipBase.x) * dx + (py - tipBase.y) * dy) / (dx * dx + dy * dy)))
            return hypot(px - tipBase.x - dx * t, py - tipBase.y - dy * t) - (tipBase.r + (tipEnd.r - tipBase.r) * t)
        }
        func blend(_ a: Double, _ b: Double, _ k: Double) -> Double {
            let h = max(0, min(1, 0.5 + 0.5 * (b - a) / k))
            return b + (a - b) * h - k * h * (1 - h)
        }
        func distance(_ px: Double, _ py: Double) -> Double {
            let heap = tiers.dropFirst().reduce(tier(px, py, tiers[0])) { blend($0, tier(px, py, $1), 0.2) }
            return blend(heap, cone(px, py), 0.24)
        }
        let traced = (0..<profileSamples).map { i -> Double in
            var outside = 1.6, inside = 1.6
            while inside > 0, distance(cosines[i] * inside, sines[i] * inside) > 0 { outside = inside; inside -= 0.02 }
            for _ in 0..<30 {
                let middle = (outside + inside) / 2
                if distance(cosines[i] * middle, sines[i] * middle) > 0 { outside = middle } else { inside = middle }
            }
            return (outside + inside) / 2
        }
        return traced
    }()
    private static let pooScale = 1.08 / (pooRaw.max() ?? 1)

    private static func roundedBox(halfWidth: Double, halfHeight: Double, corner: Double, y: Double = 0) -> [CGPoint] {
        roundedPolygon([CGPoint(x: -(halfWidth - corner), y: y - (halfHeight - corner)), CGPoint(x: halfWidth - corner, y: y - (halfHeight - corner)),
                        CGPoint(x: halfWidth - corner, y: y + halfHeight - corner), CGPoint(x: -(halfWidth - corner), y: y + halfHeight - corner)],
                       cornerRadius: corner)
    }

    struct RobotDesign {
        struct Head { var halfWidth, halfHeight, corner, centreY: Double }
        enum Ears {
            case none
            case tabs(reach: Double, halfHeight: Double, corner: Double, centreY: Double)
            case studs(x: Double, y: Double, radius: Double)
        }
        struct Antenna { var length, width, ball, bend, taper, root: Double }

        var head: Head
        var ears: Ears
        var antenna: Antenna

        private static let boxHead = Head(halfWidth: 0.84, halfHeight: 0.68, corner: 0.1, centreY: 0.06)
        private static let tabEars = Ears.tabs(reach: 1.0, halfHeight: 0.26, corner: 0.08, centreY: 0.02)
        static let option1 = RobotDesign(head: boxHead, ears: tabEars,
                                         antenna: Antenna(length: 30, width: 7, ball: 11, bend: 0, taper: 1, root: 10))
        static let option2 = RobotDesign(head: boxHead, ears: .none,
                                         antenna: Antenna(length: 42, width: 6, ball: 13, bend: 0, taper: 1, root: 10))
        static let option3 = RobotDesign(head: boxHead, ears: tabEars,
                                         antenna: Antenna(length: 38, width: 6, ball: 11, bend: 14, taper: 0.8, root: 10))
        static let option4 = RobotDesign(head: Head(halfWidth: 0.8, halfHeight: 0.7, corner: 0.24, centreY: 0.04), ears: .none,
                                         antenna: Antenna(length: 24, width: 9, ball: 15, bend: 0, taper: 1, root: 10))
        static let option5 = RobotDesign(head: boxHead, ears: .studs(x: 0.84, y: 0.04, radius: 0.16),
                                         antenna: Antenna(length: 32, width: 7, ball: 12, bend: 0, taper: 1, root: 10))

        static let current = option3
    }

    private static let robotProfile: [Double] = {
        let design = RobotDesign.current
        let head = profileFromPolygon(roundedBox(halfWidth: design.head.halfWidth, halfHeight: design.head.halfHeight,
                                                 corner: design.head.corner, y: design.head.centreY))
        let ears: [Double]
        switch design.ears {
        case .none: return head
        case let .tabs(reach, halfHeight, corner, centreY):
            ears = profileFromPolygon(roundedBox(halfWidth: reach, halfHeight: halfHeight, corner: corner, y: centreY))
        case let .studs(x, y, radius):
            ears = unionOfCirclesProfile([Disk(x: -x, y: y, r: radius), Disk(x: x, y: y, r: radius)])
        }
        return head.indices.map { max(head[$0], ears[$0]) }
    }()

    static func antenna(on mount: NativeBloubMount, grown: Double) -> CGPath? {
        guard grown > 0 else { return nil }
        let antenna = RobotDesign.current.antenna
        let s = mount.scale
        func at(_ x: Double, _ lift: Double) -> CGPoint {
            CGPoint(x: x * s, y: 0).applying(mount.plane)
                .applying(CGAffineTransform(translationX: mount.normal.dx * lift * s, y: mount.normal.dy * lift * s))
        }
        let steps = antenna.bend == 0 ? 1 : 16
        let spine = (0...steps).map { i -> (point: CGPoint, width: Double) in
            let t = Double(i) / Double(steps)
            return (at(antenna.bend * grown * t * t, -antenna.root + (antenna.length + antenna.root) * grown * t),
                    antenna.width * (1 - (1 - antenna.taper) * t))
        }
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...steps {
            let (c, w) = spine[i]
            let a = spine[max(i - 1, 0)].point, b = spine[min(i + 1, steps)].point
            let dx = b.x - a.x, dy = b.y - a.y, l = hypot(dx, dy)
            let (ux, uy) = l > 0.5 ? (dx / l, dy / l) : (0.0, -1.0)
            let h = w * s / 2
            left.append(CGPoint(x: c.x - uy * h, y: c.y + ux * h))
            right.append(CGPoint(x: c.x + uy * h, y: c.y - ux * h))
        }
        let stalk = CGMutablePath()
        stalk.addLines(between: left + right.reversed())
        stalk.closeSubpath()
        let p = spine[steps - 1].point, q = spine[steps].point
        let dl = hypot(q.x - p.x, q.y - p.y)
        let (ux, uy) = dl > 0.5 / Double(steps) ? ((q.x - p.x) / dl, (q.y - p.y) / dl) : (0.0, -1.0)
        let radius = antenna.ball * s * grown
        let centre = CGPoint(x: q.x + ux * radius * 0.8, y: q.y + uy * radius * 0.8)
        return stalk.union(CGPath(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2),
                                  transform: nil))
    }

    enum BodyMark { case shade, panel }

    static func marks(for shape: String) -> [(points: [CGPoint], mark: BodyMark)] { [] }

    static func eyeReach(for shape: String) -> Double { shape == "caca" ? 0.82 : 1 }

    static func eyeSpread(for shape: String) -> Double { shape == "caca" ? 1.59 : 1 }

    static func faceShade(for shape: String) -> Double { 0 }
    static let panelShade = 0.4
    static let markShade = 0.2

    static func markPath(_ points: [CGPoint], cx: Double = 0, cy: Double = 0, sy: Double = 1,
                         scale: Double = 100, projection: CGAffineTransform = .identity) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map { point in
            let turned = point.applying(projection)
            return CGPoint(x: (turned.x + cx) * scale, y: (turned.y * sy + cy) * scale)
        })
        path.closeSubpath()
        return path
    }

    static func radii(for id: String) -> [Double] { profiles[id] ?? profiles["cercle"]! }

    static func radiusAtAngle(_ radii: [Double], _ angle: Double) -> Double {
        guard !radii.isEmpty else { return 1 }
        let fraction = ((angle / tau).truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
        let position = fraction * Double(radii.count)
        let index = Int(floor(position))
        return lerp(radii[index % radii.count], radii[(index + 1) % radii.count], position - Double(index))
    }

    static func bodyPath(radii: [Double], cx: Double = 0, cy: Double = 0,
                         sx: Double = 1, sy: Double = 1, rotation: Double = 0,
                         scale: Double = 100, projection: CGAffineTransform = .identity) -> CGPath {
        let cr = cos(rotation), sr = sin(rotation)
        var points = [CGPoint]()
        points.reserveCapacity(profileSamples)
        for i in 0..<profileSamples {
            let r = i < radii.count ? radii[i] : 1
            let x = r * cosines[i], y = r * sines[i]
            let point = CGPoint(x: x * cr - y * sr, y: x * sr + y * cr).applying(projection)
            points.append(CGPoint(x: (point.x * sx + cx) * scale,
                                  y: (point.y * sy + cy) * scale))
        }
        return closedPath(points)
    }

    private static func closedPath(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        let n = points.count
        guard n >= 3 else { return path }
        path.move(to: quantized(points[0]))
        let tension = 1.0 / 6
        for i in 0..<n {
            let p0 = points[(i - 1 + n) % n], p1 = points[i]
            let p2 = points[(i + 1) % n], p3 = points[(i + 2) % n]
            let first = CGPoint(x: p1.x + (p2.x - p0.x) * tension,
                                y: p1.y + (p2.y - p0.y) * tension)
            let second = CGPoint(x: p2.x - (p3.x - p1.x) * tension,
                                 y: p2.y - (p3.y - p1.y) * tension)
            path.addCurve(to: quantized(p2), control1: quantized(first), control2: quantized(second))
        }
        path.closeSubpath()
        return path
    }

    private static func r2(_ value: Double) -> Double { floor(value * 100 + 0.5) / 100 }
    private static func quantized(_ point: CGPoint) -> CGPoint { CGPoint(x: r2(point.x), y: r2(point.y)) }
    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    private static func normalize(_ radii: [Double], maximum: Double = 1) -> [Double] {
        guard let peak = radii.max(), peak > 0 else { return radii }
        return radii.map { $0 * (maximum / peak) }
    }

    private struct Disk { let x: Double; let y: Double; let r: Double }

    private static func superellipseProfile(n: Double, sx: Double = 1, sy: Double = 1) -> [Double] {
        (0..<profileSamples).map { i in
            pow(pow(abs(cosines[i] / sx), n) + pow(abs(sines[i] / sy), n), -1 / n)
        }
    }

    private static func unionOfCirclesProfile(_ disks: [Disk]) -> [Double] {
        (0..<profileSamples).map { i in
            var best = 0.0
            for disk in disks {
                let b = cosines[i] * disk.x + sines[i] * disk.y
                let discriminant = b * b - (disk.x * disk.x + disk.y * disk.y - disk.r * disk.r)
                if discriminant >= 0 { best = max(best, b + sqrt(discriminant)) }
            }
            return best
        }
    }

    private static func hullOfCircles(x1: Double, y1: Double, r1: Double,
                                      x2: Double, y2: Double, r2: Double, steps: Int = 96) -> [CGPoint] {
        let dx = x2 - x1, dy = y2 - y1
        let distance = hypot(dx, dy) == 0 ? 1e-6 : hypot(dx, dy)
        let base = atan2(dy, dx)
        let spread = acos(max(-1, min(1, (r1 - r2) / distance)))
        let half = steps / 2
        var points = [CGPoint]()
        for i in 0...half {
            let angle = base + spread + ((tau - 2 * spread) * Double(i)) / Double(half)
            points.append(CGPoint(x: x1 + cos(angle) * r1, y: y1 + sin(angle) * r1))
        }
        for i in 0...half {
            let angle = base - spread + ((2 * spread) * Double(i)) / Double(half)
            points.append(CGPoint(x: x2 + cos(angle) * r2, y: y2 + sin(angle) * r2))
        }
        return points
    }

    private static func profileFromPolygon(_ polygon: [CGPoint], cx: Double = 0, cy: Double = 0) -> [Double] {
        (0..<profileSamples).map { k in
            let dx = cosines[k], dy = sines[k]
            var best = 0.0
            for i in polygon.indices {
                let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                let ex = b.x - a.x, ey = b.y - a.y
                let denominator = dx * ey - dy * ex
                if abs(denominator) < 1e-9 { continue }
                let px = a.x - cx, py = a.y - cy
                let t = (px * ey - py * ex) / denominator
                let u = (px * dy - py * dx) / denominator
                if t > best && u >= 0 && u <= 1 { best = t }
            }
            return best
        }
    }

    private static func roundedPolygon(_ vertices: [CGPoint], cornerRadius: Double, arcSteps: Int = 10) -> [CGPoint] {
        func normal(_ a: CGPoint, _ b: CGPoint) -> Double {
            let dx = b.x - a.x, dy = b.y - a.y
            let length = hypot(dx, dy) == 0 ? 1 : hypot(dx, dy)
            return atan2(-dx / length, dy / length)
        }
        var points = [CGPoint]()
        let count = vertices.count
        for i in vertices.indices {
            let previous = vertices[(i - 1 + count) % count], current = vertices[i]
            let next = vertices[(i + 1) % count]
            let start = normal(previous, current), end = normal(current, next)
            var delta = end - start
            while delta > .pi { delta -= tau }
            while delta < -.pi { delta += tau }
            for k in 0...arcSteps {
                let angle = start + delta * Double(k) / Double(arcSteps)
                points.append(CGPoint(x: current.x + cos(angle) * cornerRadius,
                                      y: current.y + sin(angle) * cornerRadius))
            }
        }
        return points
    }

    private static func regularPolygonProfile(sides: Int, radius: Double, cornerRadius: Double,
                                               rotationDegrees: Double = 0) -> [Double] {
        let rotation = rotationDegrees * .pi / 180
        let vertices = (0..<sides).map { i -> CGPoint in
            let angle = rotation + Double(i) / Double(sides) * tau
            return CGPoint(x: cos(angle) * (radius - cornerRadius), y: sin(angle) * (radius - cornerRadius))
        }
        return profileFromPolygon(roundedPolygon(vertices, cornerRadius: cornerRadius))
    }
}
