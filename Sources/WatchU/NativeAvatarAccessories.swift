import CoreGraphics
import Foundation

enum NativeAvatarAccessories {
    struct Palette {
        let hatTop: CGColor, hatWall: CGColor, hatUnder: CGColor, hatLining: CGColor, hatBand: CGColor
        let frame: CGColor, frameBack: CGColor, lens: CGColor, glint: CGColor
        let tie: CGColor, tieShade: CGColor, tieKnot: CGColor
        let hatShade: CGColor, shade: CGColor
        let gold = CGColor(srgbRed: 0.89, green: 0.725, blue: 0.39, alpha: 1)
        let silver: CGColor, silverBack: CGColor, blackBack: CGColor
        var black: CGColor
        var line: CGColor?
        let goldBack = CGColor(srgbRed: 0.62, green: 0.49, blue: 0.24, alpha: 1)

        init(body: CGColor, eye: CGColor, background: CGColor? = nil, ground: CGColor? = nil) {
            let under = RGB(ground ?? body).luminance
            func grey(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
            (silver, silverBack) = under > 0.85 ? (grey(0.6, 0.62, 0.66), grey(0.44, 0.46, 0.5)) : (grey(0.8, 0.815, 0.84), grey(0.5, 0.52, 0.56))
            (black, blackBack) = under < 0.1 ? (grey(0.26, 0.26, 0.28), grey(0.16, 0.16, 0.18)) : (grey(0.07, 0.07, 0.08), grey(0.2, 0.2, 0.22))
            let body = RGB(body), eye = RGB(eye)
            let onDark = background.map { RGB($0).luminance < 0.5 } ?? true
            let wall = onDark ? body.mixed(with: .white, 0.34) : body.mixed(with: .black, 0.42)
            hatWall = wall.color
            hatTop = wall.mixed(with: .white, 0.2).color
            hatUnder = wall.mixed(with: .black, 0.28).color
            hatLining = wall.mixed(with: .black, 0.46).color
            hatBand = eye.color
            hatShade = wall.mixed(with: .black, 0.14).color
            shade = body.mixed(with: .black, 0.8).color.copy(alpha: 0.78) ?? body.color
            var frame = body.luminance > 0.28 ? body.mixed(with: .black, 0.58) : body.mixed(with: .white, 0.5)
            if abs(frame.luminance - eye.luminance) < 0.18 {
                frame = frame.luminance < 0.5 ? body.mixed(with: .white, 0.72) : body.mixed(with: .black, 0.7)
            }
            self.frame = frame.color
            frameBack = frame.mixed(with: .black, 0.3).color
            lens = eye.color.copy(alpha: 0.16) ?? eye.color
            glint = RGB.white.color.copy(alpha: 0.5) ?? RGB.white.color
            tie = eye.color
            tieShade = eye.mixed(with: body, 0.5).color
            tieKnot = eye.mixed(with: body, 0.26).color
        }
    }

    private struct RGB {
        var r: CGFloat, g: CGFloat, b: CGFloat
        static let white = RGB(r: 1, g: 1, b: 1), black = RGB(r: 0, g: 0, b: 0)

        init(r: CGFloat, g: CGFloat, b: CGFloat) { (self.r, self.g, self.b) = (r, g, b) }

        init(_ color: CGColor) {
            let space = CGColorSpace(name: CGColorSpace.sRGB)
            let parts = space.flatMap { color.converted(to: $0, intent: .defaultIntent, options: nil) }?.components ?? []
            self.init(r: parts.count > 2 ? parts[0] : 0, g: parts.count > 2 ? parts[1] : 0, b: parts.count > 2 ? parts[2] : 0)
        }

        var luminance: CGFloat { 0.2126 * r + 0.7152 * g + 0.0722 * b }
        var color: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }

        func mixed(with other: RGB, _ amount: CGFloat) -> RGB {
            RGB(r: r + (other.r - r) * amount, g: g + (other.g - g) * amount, b: b + (other.b - b) * amount)
        }
    }

    static let eyeBehindDarkLine: CGFloat = 0.72
    private static let lineWeight: CGFloat = 10.0 / 3, fineLineWeight: CGFloat = 2
    private static let lineFrameScale: CGFloat = 2.0 / 3

    static func drawBehindBody(_ accessories: [AvatarAccessory], in context: CGContext, frame: NativeBloubFrame,
                               palette: Palette) {
        guard let mounts = frame.mounts, accessories.worn(.head) == .hat else { return }
        drawHat(in: context, on: mounts.crown, near: false, palette: palette)
    }

    static func drawOnBody(_ accessories: [AvatarAccessory], in context: CGContext, frame: NativeBloubFrame,
                           palette: Palette) {
        guard let mounts = frame.mounts else { return }
        switch accessories.worn(.neck) {
        case .bowTie: drawBowTie(in: context, on: mounts.collar, palette: palette)
        case .necklace:
            let face = frame.eyes.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath.applying($1.transform)) }
            drawNecklace(in: context, on: mounts.collar, body: frame.bodyPath, drop: mounts.neckDrop, under: face, palette: palette)
        default: break
        }
    }

    static func draw(_ accessories: [AvatarAccessory], in context: CGContext, frame: NativeBloubFrame, palette: Palette) {
        guard let mounts = frame.mounts else { return }
        if let eyewear = accessories.worn(.eyewear) {
            drawGlasses(eyewear, in: context, mounts: mounts, chain: frame.chain, palette: palette)
        }
        switch accessories.worn(.head) {
        case .hat: drawHat(in: context, on: mounts.crown, near: true, palette: palette)
        case .antenna: for piece in antenna(on: mounts.peak ?? mounts.crown) { fill(piece.path, piece.tone.color(palette), in: context) }
        case .beanie: for piece in beanie(on: mounts.crown, body: frame.bodyPath, depth: mounts.capDepth) { fill(piece.path, piece.tone.color(palette), in: context) }
        case .douli: for piece in douli(on: mounts.brim ?? mounts.crown) { fill(piece.path, piece.tone.color(palette), in: context) }
        default: break
        }
    }

    private enum Tone {
        case wall, top, under, band, shade, bandShade
        func color(_ palette: Palette) -> CGColor {
            switch self {
            case .wall: return palette.hatWall
            case .top: return palette.hatTop
            case .under: return palette.hatUnder
            case .band: return palette.hatBand
            case .shade: return palette.hatShade
            case .bandShade: return palette.tieShade
            }
        }
    }

    private typealias Piece = (path: CGPath, tone: Tone)

    private static func point(_ mount: NativeBloubMount, _ radius: CGFloat, _ angle: CGFloat, _ lift: CGFloat) -> CGPoint {
        CGPoint(x: radius * cos(angle), y: radius * sin(angle)).applying(mount.plane)
            .applying(CGAffineTransform(translationX: mount.normal.dx * lift, y: mount.normal.dy * lift))
    }

    private static func disc(at centre: CGPoint, radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2), transform: nil)
    }

    private static func ball(at centre: CGPoint, radius: CGFloat) -> [Piece] {
        let whole = disc(at: centre, radius: radius)
        let lit = disc(at: CGPoint(x: centre.x - radius * 0.3, y: centre.y - radius * 0.3), radius: radius * 0.98)
        return [(whole, .band), (whole.subtracting(lit), .bandShade)]
    }

    private static func antenna(on mount: NativeBloubMount) -> [Piece] {
        let s = mount.scale
        func ring(_ radius: CGFloat, _ lift: CGFloat) -> [CGPoint] {
            (0..<28).map { point(mount, radius * s, .pi * 2 * CGFloat($0) / 28, lift * s) }
        }
        let foot = point(mount, 0, 0, 4 * s), tip = point(mount, 0, 0, 36 * s)
        let length = max(hypot(tip.x - foot.x, tip.y - foot.y), 0.001)
        let across = CGVector(dx: -(tip.y - foot.y) / length * s, dy: (tip.x - foot.x) / length * s)
        func side(_ end: CGPoint, _ half: CGFloat) -> CGPoint { CGPoint(x: end.x + across.dx * half, y: end.y + across.dy * half) }
        let stalk = closed([side(foot, 4), side(tip, 2.6), side(tip, -2.6), side(foot, -4)])
        return [(hull(ring(15, 0) + ring(9, 6)), .under), (closed(ring(9, 6)), .wall), (stalk, .wall)]
            + ball(at: point(mount, 0, 0, 44 * s), radius: 11 * s)
    }

    private static func beanie(on mount: NativeBloubMount, body: CGPath, depth capDepth: CGFloat) -> [Piece] {
        let s = mount.scale
        let length = hypot(mount.normal.dx, mount.normal.dy)
        let up = length > 0.2 ? CGVector(dx: mount.normal.dx / length, dy: mount.normal.dy / length) : CGVector(dx: 0, dy: -1)
        let seat = CGPoint(x: mount.plane.tx, y: mount.plane.ty)
        let middle = CGPoint(x: seat.x - up.dx * 90 * s, y: seat.y - up.dy * 90 * s)
        func grown(_ by: CGFloat) -> CGPath {
            var grow = CGAffineTransform(translationX: middle.x, y: middle.y).scaledBy(x: by, y: by)
                .translatedBy(x: -middle.x, y: -middle.y)
            return body.copy(using: &grow) ?? body
        }
        func across(_ depth: CGFloat, _ way: CGFloat) -> CGPoint {
            CGPoint(x: seat.x - up.dx * depth - up.dy * way, y: seat.y - up.dy * depth + up.dx * way)
        }
        func band(from: CGFloat, to: CGFloat) -> CGPath {
            closed([across(from, -600), across(from, 600), across(to, 600), across(to, -600)])
        }
        let depth = capDepth * s, fold = min(18 * s, depth * 0.55)
        let rise = 0.5
        let along = (seat.x - up.dx * (depth - fold)) * up.dx + (seat.y - up.dy * (depth - fold)) * up.dy
        var stretch = CGAffineTransform(a: 1 + rise * up.dx * up.dx, b: rise * up.dx * up.dy,
                                        c: rise * up.dx * up.dy, d: 1 + rise * up.dy * up.dy,
                                        tx: -rise * up.dx * along, ty: -rise * up.dy * along)
        let dome = grown(1.04).intersection(band(from: -600, to: depth - fold + 2 * s))
        let round = 4 * s
        let core = grown(1.07 - round / (100 * s)).intersection(band(from: depth - fold + round, to: depth - round))
        let cuff = core.union(core.copy(strokingWithWidth: round * 2, lineCap: .round, lineJoin: .round, miterLimit: 1))
        let ribs = CGMutablePath()
        for rib in -14...14 {
            let x = CGFloat(rib) * 11 * s + 5.5 * s
            ribs.addPath(closed([across(depth - fold + 3.5 * s, x - 1.3 * s), across(depth - fold + 3.5 * s, x + 1.3 * s),
                                 across(depth - 3.5 * s, x + 1.3 * s), across(depth - 3.5 * s, x - 1.3 * s)]))
        }
        let stretched = dome.copy(using: &stretch) ?? dome
        func top(at way: CGFloat) -> CGFloat? {
            let under = closed([across(-600, way - 4 * s), across(-600, way + 4 * s), across(600, way + 4 * s), across(600, way - 4 * s)])
            let box = stretched.intersection(under).boundingBoxOfPath
            guard !box.isNull else { return nil }
            return [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
                    CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)]
                .map { ($0.x - seat.x) * up.dx + ($0.y - seat.y) * up.dy }.max()
        }
        let ways = stride(from: -32.0, through: 32.0, by: 4).map { CGFloat($0) * s }
        let way = ways.max { (top(at: $0) ?? -1000) - abs($0) * 0.35 < (top(at: $1) ?? -1000) - abs($1) * 0.35 } ?? 0
        let reach = (top(at: way) ?? 0) + 6 * s
        return [(stretched, .wall), (cuff, .top), (ribs.intersection(core), .wall)]
            + ball(at: CGPoint(x: seat.x + up.dx * reach - up.dy * way, y: seat.y + up.dy * reach + up.dx * way), radius: 12 * s)
    }

    private static func douli(on mount: NativeBloubMount) -> [Piece] {
        let s = mount.scale
        let radius = NativeBloubAccessoryFit.wideBrimRadius * s, height = NativeBloubAccessoryFit.wideHatHeight * s
        func ring(_ up: CGFloat) -> [CGPoint] {
            (0..<48).map { point(mount, radius * (1 - up), .pi * 2 * CGFloat($0) / 48, height * up) }
        }
        let apex = point(mount, 0, 0, height)
        func cone(from up: CGFloat) -> CGPath { hull(ring(up) + [apex]) }
        let rim = ring(0)
        let whole = cone(from: 0)
        let shaded = hull(rim.filter { $0.x >= apex.x } + [apex])
        var pieces: [Piece] = [(closed(rim), .under), (whole, .wall), (shaded, .shade),
                               (whole.subtracting(cone(from: 0.07)), .top)]
        for weave in [0.36, 0.66] { pieces.append((cone(from: weave).subtracting(cone(from: weave + 0.045)), .under)) }
        pieces.append((disc(at: point(mount, 0, 0, height + 1.5 * s), radius: 5 * s), .top))
        return pieces
    }

    private static func hull(_ points: [CGPoint]) -> CGPath {
        let sorted = points.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        guard sorted.count > 2 else { return closed(sorted) }
        func turn(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [CGPoint] = [], upper: [CGPoint] = []
        for point in sorted {
            while lower.count >= 2, turn(lower[lower.count - 2], lower[lower.count - 1], point) <= 0 { lower.removeLast() }
            lower.append(point)
        }
        for point in sorted.reversed() {
            while upper.count >= 2, turn(upper[upper.count - 2], upper[upper.count - 1], point) <= 0 { upper.removeLast() }
            upper.append(point)
        }
        return closed(lower.dropLast() + upper.dropLast())
    }

    private static func alpha(_ mount: NativeBloubMount) -> CGFloat { min(1, max(0, mount.depth / 0.12)) }

    private static func closed(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    private static func fill(_ path: CGPath, _ color: CGColor, in context: CGContext, evenOdd: Bool = false) {
        context.setFillColor(color)
        context.addPath(path)
        context.fillPath(using: evenOdd ? .evenOdd : .winding)
    }

    private static func roundedRect(width: CGFloat, height: CGFloat, radius: CGFloat) -> [CGPoint] {
        CGPath(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
               cornerWidth: radius, cornerHeight: radius, transform: nil).flattened(threshold: 0.3).points
    }

    private static func ellipse(width: CGFloat, height: CGFloat) -> [CGPoint] {
        (0..<56).map { CGPoint(x: width / 2 * cos(.pi * 2 * CGFloat($0) / 56), y: height / 2 * sin(.pi * 2 * CGFloat($0) / 56)) }
    }

    private static func drawGlasses(_ style: AvatarAccessory, in context: CGContext, mounts: NativeBloubMounts, chain: [CGPoint] = [], palette: Palette) {
        let mount = mounts.face
        let visibility = alpha(mount)
        let lenses = mounts.lensCentres.count
        guard visibility > 0, lenses == 1 || lenses == 2 else { return }
        let across = CGVector(dx: mount.plane.a, dy: mount.plane.b), along = CGVector(dx: mount.plane.c, dy: mount.plane.d)
        let grow: CGFloat = lenses == 1 ? AvatarEyes.singleScale : 1
        let gap = lenses == 1 ? CGFloat.infinity
            : hypot(mounts.lensCentres[1].x - mounts.lensCentres[0].x, mounts.lensCentres[1].y - mounts.lensCentres[0].y)
                / max(0.2, hypot(across.dx, across.dy))
        let room = mounts.lensSize.width * grow, height = mounts.lensSize.height * grow
        let width = max(8, min(room, gap - 4))
        let isRound = style == .roundGlasses || style == .goldGlasses || style == .monocle
        let isDark = style == .sunglasses
        var rim: CGFloat = min(style == .goldGlasses ? 2.8 : 5.5, height * 0.14) * (palette.line == nil ? 1 : Self.lineFrameScale)
        let round = roundLens(mounts)
        let spread = isRound ? round.spread : 0
        func place(_ point: CGPoint, lens: Int, lift: CGFloat) -> CGPoint {
            let centre = mounts.lensCentres[lens]
            let x = point.x * (lens < mounts.lensScale.count ? mounts.lensScale[lens] : 1) + (lens == 0 ? -spread : spread)
            return CGPoint(x: centre.x + x * across.dx + point.y * along.dx + mount.normal.dx * lift,
                           y: centre.y + x * across.dy + point.y * along.dy + mount.normal.dy * lift)
        }
        let outer: [CGPoint], inner: [CGPoint]
        if isRound {
            rim = min(rim, round.size * 0.095)
            outer = ellipse(width: round.size, height: round.size)
            inner = ellipse(width: round.size - rim * 2, height: round.size - rim * 2)
        } else if isDark {
            let wide = min(max(width * 1.12, height * 0.8), gap - 3), tall = height * 0.8
            let top = min(wide, tall) * 0.2, bottom = min(wide, tall) * 0.46
            func glass(_ inset: CGFloat) -> [CGPoint] {
                let w = wide / 2 - inset, h = tall / 2 - inset, t = max(1, top - inset), b = max(1, bottom - inset)
                let shape = CGMutablePath()
                shape.move(to: CGPoint(x: -w + t, y: -h))
                shape.addLine(to: CGPoint(x: w - t, y: -h))
                shape.addQuadCurve(to: CGPoint(x: w, y: -h + t), control: CGPoint(x: w, y: -h))
                shape.addLine(to: CGPoint(x: w, y: h - b))
                shape.addQuadCurve(to: CGPoint(x: w - b, y: h), control: CGPoint(x: w, y: h))
                shape.addLine(to: CGPoint(x: -w + b, y: h))
                shape.addQuadCurve(to: CGPoint(x: -w, y: h - b), control: CGPoint(x: -w, y: h))
                shape.addLine(to: CGPoint(x: -w, y: -h + t))
                shape.addQuadCurve(to: CGPoint(x: -w + t, y: -h), control: CGPoint(x: -w, y: -h))
                return shape.flattened(threshold: 0.3).points
            }
            if palette.line == nil { rim = min(rim, min(wide, tall) * 0.1) }
            outer = glass(0)
            inner = glass(rim)
        } else {
            let radius = min(width * 0.36, height * 0.3)
            outer = roundedRect(width: width, height: height, radius: radius)
            inner = roundedRect(width: width - rim * 2, height: height - rim * 2, radius: max(1, radius - rim))
        }
        let span = outer.map(\.x).max() ?? width / 2, drop = outer.map(\.y).max() ?? height / 2
        let worn = style == .monocle ? [lenses - 1] : Array(0..<lenses)
        let bridgeAt = isDark ? -drop * 0.62 : -3, bridgeWeight = isDark ? 3.4 : rim * 0.5
        func wound(_ points: [CGPoint], hole: Bool = false) -> CGPath {
            let area = zip(points, points.dropFirst() + points.prefix(1)).reduce(CGFloat(0)) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }
            return closed((area < 0) == hole ? points : points.reversed())
        }
        func frame(lift: CGFloat) -> CGPath {
            let path = CGMutablePath()
            for lens in worn {
                path.addPath(wound(outer.map { place($0, lens: lens, lift: lift) }))
                path.addPath(wound(inner.map { place($0, lens: lens, lift: lift) }, hole: true))
            }
            guard worn.count == 2 else { return path }
            let from = place(CGPoint(x: span - 1.5, y: bridgeAt), lens: 0, lift: lift)
            let to = place(CGPoint(x: -span + 1.5, y: bridgeAt), lens: 1, lift: lift)
            var top: [CGPoint] = [], bottom: [CGPoint] = []
            for step in 0...10 {
                let t = CGFloat(step) / 10, arch = 4 * t * (1 - t) * (isDark ? 1.5 : 5)
                let x = from.x + (to.x - from.x) * t - along.dx * arch, y = from.y + (to.y - from.y) * t - along.dy * arch
                top.append(CGPoint(x: x - along.dx * bridgeWeight, y: y - along.dy * bridgeWeight))
                bottom.append(CGPoint(x: x + along.dx * bridgeWeight, y: y + along.dy * bridgeWeight))
            }
            path.addPath(wound(top + bottom.reversed()))
            return path
        }
        let back: CGFloat = 2, front: CGFloat = 6
        let hung = chain.isEmpty ? MonocleChain.plumb(from: monocleAnchor(mounts)) : chain
        context.saveGState()
        context.setAlpha(visibility)
        let (frameColor, backColor): (CGColor, CGColor)
        switch style {
        case .goldGlasses: (frameColor, backColor) = (palette.gold, palette.goldBack)
        case .glasses: (frameColor, backColor) = (palette.silver, palette.silverBack)
        case .roundGlasses, .sunglasses: (frameColor, backColor) = (palette.black, palette.blackBack)
        default: (frameColor, backColor) = (palette.frame, palette.frameBack)
        }
        if let line = palette.line {
            if isDark {
                for lens in worn {
                    let shape = closed(outer.map { place($0, lens: lens, lift: front) })
                    fill(shape.copy(strokingWithWidth: rim * 2, lineCap: .round, lineJoin: .round, miterLimit: 1).intersection(shape),
                         line, in: context)
                }
                if let first = worn.first, let last = worn.last {
                    let brow = [place(CGPoint(x: -span + 3, y: -drop + 2.5), lens: first, lift: front),
                                place(CGPoint(x: span - 3, y: -drop + 2.5), lens: last, lift: front)]
                    fill(FaceMarks.ribbon(brow, [3, 3]), line, in: context)
                }
            } else {
                fill(frame(lift: front), line, in: context)
            }
            if style == .monocle { drawChain(hung, line, in: context) }
            context.restoreGState()
            return
        }
        fill(frame(lift: back), backColor, in: context)
        let glintWidth = span * 0.5
        let glint = roundedRect(width: glintWidth, height: 3.2, radius: 1.6).map { point -> CGPoint in
            let angle: CGFloat = -0.42
            return CGPoint(x: point.x * cos(angle) - point.y * sin(angle) - span * 0.3,
                           y: point.x * sin(angle) + point.y * cos(angle) - drop * 0.48)
        }
        for lens in worn {
            fill(closed(inner.map { place($0, lens: lens, lift: front) }), isDark ? palette.shade : palette.lens, in: context)
            fill(closed(glint.map { place($0, lens: lens, lift: front) }), palette.glint, in: context)
        }
        fill(frame(lift: front), frameColor, in: context)
        if style == .monocle { drawChain(hung, frameColor, in: context) }
        context.restoreGState()
    }

    private static func drawHat(in context: CGContext, on mount: NativeBloubMount, near: Bool, palette: Palette) {
        let brimRadius = NativeBloubAccessoryFit.brimRadius * mount.scale
        let crownRadius = NativeBloubAccessoryFit.crownRadius * mount.scale
        let height = NativeBloubAccessoryFit.crownHeight * mount.scale * mount.rise
        let band = NativeBloubAccessoryFit.crownHeight * mount.scale
        let thickness = NativeBloubAccessoryFit.brimThickness * mount.scale
        let towards = atan2(mount.planeDepth.dy, mount.planeDepth.dx)
        let fromAbove = mount.depth >= 0
        func point(_ radius: CGFloat, _ angle: CGFloat, _ lift: CGFloat) -> CGPoint {
            CGPoint(x: radius * cos(angle), y: radius * sin(angle)).applying(mount.plane)
                .applying(CGAffineTransform(translationX: mount.normal.dx * lift, y: mount.normal.dy * lift))
        }
        func arc(_ radius: CGFloat, at lift: CGFloat, facing: Bool? = nil) -> [CGPoint] {
            let start = towards + ((facing ?? near) ? -.pi / 2 : .pi / 2)
            return (0...24).map { point(radius, start + .pi * CGFloat($0) / 24, lift) }
        }
        func circle(_ radius: CGFloat, at lift: CGFloat) -> [CGPoint] {
            (0..<48).map { point(radius, .pi * 2 * CGFloat($0) / 48, lift) }
        }
        func wall(from: CGFloat, to: CGFloat) -> CGPath {
            closed(arc(crownRadius, at: from) + arc(crownRadius, at: to).reversed())
        }
        context.saveGState()
        func drawBrim() {
            context.saveGState()
            if near {
                let ahead = atan2(mount.front.dy, mount.front.dx)
                let line = min(brimRadius * 2, max(-brimRadius * 2, mount.frontLine))
                let far = brimRadius * 3
                func across(_ along: CGFloat, _ sideways: CGFloat) -> CGPoint {
                    CGPoint(x: along * cos(ahead) - sideways * sin(ahead),
                            y: along * sin(ahead) + sideways * cos(ahead)).applying(mount.plane)
                }
                context.addLines(between: [across(line, -far), across(far, -far), across(far, far), across(line, far)])
                context.closePath()
                context.clip()
            }
            func face(at lift: CGFloat, _ color: CGColor) {
                let ring = CGMutablePath()
                ring.addPath(closed(circle(brimRadius, at: lift)))
                ring.addPath(closed(circle(crownRadius, at: lift)))
                fill(ring, color, in: context, evenOdd: true)
            }
            func edge() {
                let low = arc(brimRadius, at: 0, facing: true), high = arc(brimRadius, at: thickness, facing: true)
                fill(closed(low + high.reversed()), palette.hatUnder, in: context)
            }
            if fromAbove {
                face(at: 0, palette.hatUnder)
                edge()
                face(at: thickness, palette.hatTop)
            } else {
                face(at: thickness, palette.hatTop)
                edge()
                face(at: 0, palette.hatUnder)
            }
            context.restoreGState()
        }
        func drawWall() {
            fill(wall(from: 0, to: height), near ? palette.hatWall : palette.hatLining, in: context)
            if near { fill(wall(from: band * 0.16, to: band * 0.5), palette.hatBand, in: context) }
            let side: CGFloat = 0.62
            let facing = mount.planeDepth.dx * cos(side) + mount.planeDepth.dy * sin(side)
            if near, facing > 0.1 {
                let middle = band * 0.33
                func on(_ along: CGFloat, _ up: CGFloat) -> CGPoint { point(crownRadius + 0.8 * mount.scale, side + along, middle + up * band) }
                let wing = 0.22, tall = 0.2
                for way: CGFloat in [-1, 1] {
                    fill(closed([on(0, 0.05), on(way * wing, tall), on(way * wing, -tall), on(0, -0.05)]), palette.hatUnder, in: context)
                }
                fill(closed([on(-0.05, 0.1), on(0.05, 0.1), on(0.05, -0.1), on(-0.05, -0.1)]), palette.hatLining, in: context)
            }
        }
        if near, !fromAbove {
            drawWall()
            drawBrim()
        } else {
            drawBrim()
            drawWall()
        }
        if near, fromAbove { fill(closed(circle(crownRadius, at: height)), palette.hatTop, in: context) }
        context.restoreGState()
    }

    static func headwearSilhouette(_ accessories: [AvatarAccessory], frame: NativeBloubFrame) -> [CGPath] {
        guard let mount = frame.mounts?.crown else { return [] }
        switch accessories.worn(.head) {
        case .antenna: return antenna(on: frame.mounts?.peak ?? mount).map(\.path)
        case .beanie: return beanie(on: mount, body: frame.bodyPath, depth: frame.mounts?.capDepth ?? 36).map(\.path)
        case .douli: return douli(on: frame.mounts?.brim ?? mount).map(\.path)
        case .hat: break
        default: return []
        }
        let brimRadius = NativeBloubAccessoryFit.brimRadius * mount.scale
        let crownRadius = NativeBloubAccessoryFit.crownRadius * mount.scale
        let height = NativeBloubAccessoryFit.crownHeight * mount.scale * mount.rise
        let towards = atan2(mount.planeDepth.dy, mount.planeDepth.dx)
        func point(_ radius: CGFloat, _ angle: CGFloat, _ lift: CGFloat) -> CGPoint {
            CGPoint(x: radius * cos(angle), y: radius * sin(angle)).applying(mount.plane)
                .applying(CGAffineTransform(translationX: mount.normal.dx * lift, y: mount.normal.dy * lift))
        }
        func circle(_ radius: CGFloat, _ lift: CGFloat) -> [CGPoint] {
            (0..<32).map { point(radius, .pi * 2 * CGFloat($0) / 32, lift) }
        }
        let side = towards + .pi / 2
        return [closed(circle(brimRadius, 0)), closed(circle(crownRadius, 0)), closed(circle(crownRadius, height)),
                closed([point(crownRadius, side, 0), point(crownRadius, side, height),
                        point(crownRadius, side + .pi, height), point(crownRadius, side + .pi, 0)])]
    }

    private static func drawChain(_ points: [CGPoint], _ color: CGColor, in context: CGContext) {
        guard points.count > 1 else { return }
        var lengths: [CGFloat] = [0]
        for (a, b) in zip(points, points.dropFirst()) { lengths.append(lengths[lengths.count - 1] + hypot(b.x - a.x, b.y - a.y)) }
        let whole = lengths[lengths.count - 1]
        func at(_ distance: CGFloat) -> CGPoint {
            let i = max(1, lengths.firstIndex { $0 >= distance } ?? points.count - 1)
            let t = (distance - lengths[i - 1]) / max(0.001, lengths[i] - lengths[i - 1])
            return CGPoint(x: points[i - 1].x + (points[i].x - points[i - 1].x) * t, y: points[i - 1].y + (points[i].y - points[i - 1].y) * t)
        }
        let count = 11, pitch = whole / CGFloat(count)
        for link in 0..<count {
            let a = at(pitch * CGFloat(link)), b = at(pitch * CGFloat(link + 1))
            let angle = atan2(b.y - a.y, b.x - a.x)
            let turn = CGAffineTransform(translationX: (a.x + b.x) / 2, y: (a.y + b.y) / 2).rotated(by: angle)
            func oval(_ w: CGFloat, _ h: CGFloat) -> CGPath {
                CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)
            }
            let path = CGMutablePath()
            if link % 2 == 0 {
                path.addPath(oval(pitch + 2.4, 5), transform: turn)
                path.addPath(oval(pitch - 0.6, 2), transform: turn)
            } else {
                path.addPath(oval(pitch + 1.4, 1.7), transform: turn)
            }
            fill(path, color, in: context, evenOdd: true)
        }
        if let last = points.last {
            let ring = CGMutablePath()
            ring.addPath(disc(at: CGPoint(x: last.x, y: last.y + 4), radius: 5.2))
            ring.addPath(disc(at: CGPoint(x: last.x, y: last.y + 4), radius: 2.4))
            fill(ring, color, in: context, evenOdd: true)
        }
    }

    static func roundLens(_ mounts: NativeBloubMounts) -> (size: CGFloat, spread: CGFloat) {
        let count = mounts.lensCentres.count
        let grow: CGFloat = count == 1 ? AvatarEyes.singleScale : 1
        let room = mounts.lensSize.width * grow, height = mounts.lensSize.height * grow
        let full = min(height, max(room, height * 0.88))
        guard count == 2 else { return (full, 0) }
        let gap = hypot(mounts.lensCentres[1].x - mounts.lensCentres[0].x, mounts.lensCentres[1].y - mounts.lensCentres[0].y)
            / max(0.2, hypot(mounts.face.plane.a, mounts.face.plane.b))
        let share = mounts.lensScale.count == 2 ? max(0.2, (mounts.lensScale[0] + mounts.lensScale[1]) / 2) : 1
        let apart = gap / share
        let size = min(full, max(apart - 3, min(full, room + 4)))
        return (size, share > 0.99 ? max(0, (size + 3 - apart) / 2) : 0)
    }

    static func monocleAnchor(_ mounts: NativeBloubMounts) -> CGPoint {
        guard let centre = mounts.lensCentres.last else { return .zero }
        let mount = mounts.face, last = mounts.lensCentres.count - 1
        let round = roundLens(mounts)
        let x = round.size / 2 * 0.6 * (mounts.lensScale.indices.contains(last) ? mounts.lensScale[last] : 1) + round.spread
        let y = round.size / 2 * 0.78
        return CGPoint(x: centre.x + x * mount.plane.a + y * mount.plane.c + mount.normal.dx * 6,
                       y: centre.y + x * mount.plane.b + y * mount.plane.d + mount.normal.dy * 6)
    }

    static func monocleChainEnd(_ mounts: NativeBloubMounts) -> CGRect {
        guard !mounts.lensCentres.isEmpty else { return .null }
        let end = monocleAnchor(mounts)
        return CGRect(x: end.x, y: end.y + MonocleChain.length + 4, width: 0, height: 0).insetBy(dx: -5.2, dy: -5.2)
    }

    private static func onSurface(_ mount: NativeBloubMount, _ point: CGPoint, lift: CGFloat) -> CGPoint {
        let x = point.x * mount.scale, y = point.y * mount.scale
        let flat = CGPoint(x: mount.plane.tx + x * mount.plane.a + y * mount.plane.c + mount.normal.dx * lift,
                           y: mount.plane.ty + x * mount.plane.b + y * mount.plane.d + mount.normal.dy * lift)
        guard mount.curvature > 0 else { return flat }
        let centre = CGPoint(x: mount.plane.tx - mount.normal.dx * 100, y: mount.plane.ty - mount.normal.dy * 100)
        let outX = mount.normal.dx * 100 + x * mount.plane.a + y * mount.plane.c
        let outY = mount.normal.dy * 100 + x * mount.plane.b + y * mount.plane.d
        let outZ = mount.depth * 100 + x * mount.planeDepth.dx + y * mount.planeDepth.dy
        let reach = (100 + lift) / max(1, (outX * outX + outY * outY + outZ * outZ).squareRoot())
        let wrapped = CGPoint(x: centre.x + outX * reach, y: centre.y + outY * reach)
        return CGPoint(x: flat.x + (wrapped.x - flat.x) * mount.curvature,
                       y: flat.y + (wrapped.y - flat.y) * mount.curvature)
    }

    private static func drawNecklace(in context: CGContext, on mount: NativeBloubMount, body: CGPath, drop: CGFloat, under face: CGRect = .null,
                                     palette: Palette) {
        func place(_ point: CGPoint, lift: CGFloat) -> CGPoint { onSurface(mount, point, lift: lift) }
        let s = mount.scale
        var high = place(CGPoint(x: 0, y: -34 + drop), lift: 2), low = place(CGPoint(x: 0, y: -10 + drop), lift: 2)
        if !face.isNull {
            let rest = body.intersection(CGPath(rect: CGRect(x: -4000, y: high.y - 1.5, width: 8000, height: 3), transform: nil))
                .boundingBoxOfPath
            if !rest.isNull {
                let reach = max(abs(face.minX - rest.midX), abs(face.maxX - rest.midX)) / (rest.width / 2 + 4 * s)
                let there = high.y + max(6 * s, low.y - high.y) * (1 - min(1, reach) * min(1, reach)).squareRoot()
                let push = max(0, face.maxY + 3 * s - (there - 4.4 * s))
                high.y += push
                low.y += push
                guard push == 0 || body.contains(CGPoint(x: rest.midX, y: high.y + 5 * s)) else { return }
            }
        }
        let level = body.intersection(CGPath(rect: CGRect(x: -4000, y: high.y - 1.5, width: 8000, height: 3), transform: nil))
            .boundingBoxOfPath
        let middle = level.isNull ? high.x : level.midX
        let half = (level.isNull ? 60 * s : level.width / 2) + 4 * s
        let sag = max(6 * s, low.y - high.y)
        func string(_ turn: CGFloat) -> CGPoint {
            CGPoint(x: middle + half * sin(turn) + (low.x - middle) * cos(turn) * cos(turn), y: high.y + sag * cos(turn))
        }
        func size(_ turn: CGFloat) -> CGFloat { 4.4 * s * (0.5 + 0.5 * cos(turn)) }
        let beads = CGMutablePath()
        beads.addPath(disc(at: string(0), radius: size(0)))
        for side: CGFloat in [-1, 1] {
            var turn: CGFloat = 0, last = string(0), reach = size(0)
            while turn < .pi / 2 {
                turn += 0.01
                let here = string(side * turn), radius = size(turn)
                guard radius > 0.9 * s, hypot(here.x - last.x, here.y - last.y) >= reach + radius + 0.6 * s else { continue }
                beads.addPath(disc(at: here, radius: radius))
                (last, reach) = (here, radius)
            }
        }
        fill(level.isNull ? beads : beads.intersection(body), palette.tieShade, in: context)
        let centre = string(0)
        func stone(_ points: [CGPoint]) -> CGPath { closed(points.map { CGPoint(x: centre.x + $0.x * s, y: centre.y + $0.y * s) }) }
        let top = CGPoint(x: 0, y: 3), right = CGPoint(x: 8, y: 12), bottom = CGPoint(x: 0, y: 24), left = CGPoint(x: -8, y: 12)
        func worn(_ path: CGPath) -> CGPath { level.isNull ? path : path.intersection(body) }
        fill(worn(stone([top, right, bottom, left])), palette.tie, in: context)
        fill(worn(stone([top, right, bottom, CGPoint(x: 2.2, y: 12)])), palette.tieKnot, in: context)
    }

    private static func drawBowTie(in context: CGContext, on mount: NativeBloubMount, palette: Palette) {
        func place(_ point: CGPoint, lift: CGFloat) -> CGPoint { onSurface(mount, point, lift: lift) }
        func shape(_ points: [CGPoint], lift: (CGPoint) -> CGFloat) -> CGPath {
            closed(points.map { place($0, lift: lift($0)) })
        }
        let curve = CGMutablePath()
        curve.move(to: CGPoint(x: 0, y: -4))
        curve.addQuadCurve(to: CGPoint(x: -31, y: -14), control: CGPoint(x: -27, y: -23))
        curve.addQuadCurve(to: CGPoint(x: -31, y: 14), control: CGPoint(x: -36, y: 0))
        curve.addQuadCurve(to: CGPoint(x: 0, y: 4), control: CGPoint(x: -27, y: 23))
        let wing = curve.flattened(threshold: 0.4).points
        let knot = roundedRect(width: 15, height: 18, radius: 5.5)
        let rise: (CGPoint) -> CGFloat = { 2 + 5 * abs($0.x) / 31 }

        if let line = palette.line {
            func outlined(_ path: CGPath) -> CGPath {
                path.copy(strokingWithWidth: Self.lineWeight * 2, lineCap: .round, lineJoin: .round, miterLimit: 1).intersection(path)
            }
            let band = shape(knot, lift: { _ in 8 })
            for side: CGFloat in [-1, 1] {
                fill(outlined(shape(wing.map { CGPoint(x: $0.x * -side, y: $0.y) }, lift: rise)).subtracting(band), line, in: context)
                let crease = [CGPoint(x: side * 12, y: 0), CGPoint(x: side * 22, y: 0)].map { place($0, lift: rise($0)) }
                fill(FaceMarks.ribbon(crease, [Self.fineLineWeight / 2, Self.fineLineWeight / 2]), line, in: context)
            }
            fill(outlined(band), line, in: context)
            return
        }

        for side: CGFloat in [-1, 1] {
            let points = wing.map { CGPoint(x: $0.x * -side, y: $0.y) }
            fill(shape(points, lift: { _ in 0 }), palette.tieShade, in: context)
            fill(shape(points, lift: rise), palette.tie, in: context)
            for way: CGFloat in [-1, 1] {
                let crease = [CGPoint(x: side * 8, y: way * 1.2), CGPoint(x: side * 23, y: way * 7.5),
                              CGPoint(x: side * 23, y: way * 3.6)]
                fill(shape(crease, lift: rise), palette.tieShade, in: context)
            }
        }
        fill(shape(knot, lift: { _ in 3 }), palette.tieShade, in: context)
        fill(shape(knot, lift: { _ in 8 }), palette.tieKnot, in: context)
    }
}

private extension CGPath {
    var points: [CGPoint] {
        var result: [CGPoint] = []
        applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint: result.append(element.pointee.points[0])
            default: break
            }
        }
        return result
    }
}

struct MonocleChain {
    static let length: CGFloat = 62
    static let joints = 8
    private static let gravity: CGFloat = 3000
    private static let drag: CGFloat = 3, carried: CGFloat = 0.65
    private static let step = 1.0 / 120

    private var points: [CGPoint] = []
    private var before: [CGPoint] = []
    private var time = 0.0

    var isSwinging: Bool {
        guard let top = points.first, let end = points.last, let last = before.last else { return false }
        return abs(end.x - top.x) > 1.2 || hypot(end.x - last.x, end.y - last.y) > 0.08
    }

    static func plumb(from anchor: CGPoint) -> [CGPoint] {
        (0...joints).map { CGPoint(x: anchor.x, y: anchor.y + length * CGFloat($0) / CGFloat(joints)) }
    }

    mutating func hang(from anchor: CGPoint, at now: Double, still: Bool) -> [CGPoint] {
        let passed = now - time
        if still || points.isEmpty || passed < 0 || passed > 0.5 {
            points = Self.plumb(from: anchor); before = points; time = now
            return points
        }
        let steps = Int(passed / Self.step)
        guard steps > 0 else { var shown = points; shown[0] = anchor; return shown }
        time += Double(steps) * Self.step
        let from = points[0], dt = CGFloat(Self.step), keep = exp(-Self.drag * dt), each = Self.length / CGFloat(Self.joints)
        for index in 1...steps {
            let t = CGFloat(index) / CGFloat(steps)
            let dx = (anchor.x - from.x) / CGFloat(steps) * Self.carried, dy = (anchor.y - from.y) / CGFloat(steps) * Self.carried
            for joint in 1...Self.joints {
                points[joint].x += dx; points[joint].y += dy; before[joint].x += dx; before[joint].y += dy
            }
            for joint in 1...Self.joints {
                let now = points[joint]
                points[joint] = CGPoint(x: now.x + (now.x - before[joint].x) * keep,
                                        y: now.y + (now.y - before[joint].y) * keep + Self.gravity * dt * dt)
                before[joint] = now
            }
            points[0] = CGPoint(x: from.x + (anchor.x - from.x) * t, y: from.y + (anchor.y - from.y) * t)
            before[0] = points[0]
            for _ in 0..<14 {
                for joint in 1...Self.joints {
                    let dx = points[joint].x - points[joint - 1].x, dy = points[joint].y - points[joint - 1].y
                    let long = max(0.001, hypot(dx, dy)), off = (long - each) / long
                    let share: CGFloat = joint == 1 ? 1 : joint == Self.joints ? 0.2 : 0.5
                    points[joint].x -= dx * off * share; points[joint].y -= dy * off * share
                    if joint > 1 { points[joint - 1].x += dx * off * (1 - share); points[joint - 1].y += dy * off * (1 - share) }
                }
            }
        }
        return points
    }
}
