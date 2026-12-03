import CoreGraphics
import Foundation

final class TwoEyesEngine {
    static let baseDiameter = 96.0
    static let spacingRange = 1.1...1.6
    static let defaultSpacing = 1.3
    static let pupilRange = 0.3...0.6
    static let defaultPupil = 0.42

    static func pairSize(eyeSize: Double, spacing: Double, single: Bool = false) -> CGSize {
        let diameter = baseDiameter * clamp(eyeSize, AvatarManifest.eyeSizeRange, default: 1)
        if single { return CGSize(width: diameter * AvatarEyes.singleScale, height: diameter * AvatarEyes.singleScale) }
        let distance = clamp(spacing, spacingRange, default: defaultSpacing)
        return CGSize(width: diameter * (distance + 1), height: diameter)
    }
    static let pupilReach = CGVector(dx: 0.24, dy: 0.20)
    static let headSplit = 16.0
    static let headYaw = 6.4
    static let headPitch = 5.2
    static let headLean = 0.28
    static let pupillessTurn = 2.0
    static let headTurnDuration = 0.24
    static let saccadeThreshold = 1.0 / 3
    static let rollAfter: TimeInterval = 6
    static let followGap: TimeInterval = 0.5
    static let faceUnit = 0.5
    static let faceDrop = (nose: 0.16, mouth: 0.2)
    static func faceRoom(nose: NoseStyle, mouth: MouthStyle) -> Double {
        (nose == .none ? 0 : 0.22) + (mouth == .none ? 0 : 0.26)
    }

    var reduceMotion = false

    private var diameter = baseDiameter
    private var spacing = defaultSpacing
    private var pupilSize = defaultPupil
    private var eyeStyle = AvatarEyes()
    private var noseStyle = NoseStyle.none
    private var mouthStyle = MouthStyle.none
    private var mood = EyeExpression.relaxed
    private var detail = ExpressionDetail()
    private var response = ExpressionResponse()
    private var breath = BreathCount()
    private var leftDizzyAt = -10.0
    private var targetDrowse = -1.0
    private var target = Pose()
    private var targetExpression = Expression.relaxed
    var blinkStretch: Double { Drowse.blinkStretch(drowsiness: detail.drowsiness, drowsyFace: targetExpression == .drowsy) }
    private var targetIntensity = 1.0
    private var targetShape = EyeShape.round
    private var segments: [Segment] = []
    private var departure = Pose()
    private var changedAt: Double = -10
    private var segmentsAt: Double = -10
    private var forcedBlinks: [Double] = []
    private var gazeFrom = CGPoint.zero
    private var gazeTo = CGPoint.zero
    private var gazeAt: Double = -10
    private var saccade = false
    private var movedAt: Double = -10
    private var movedFrom = CGPoint.zero
    private var followedAt: Double = -10
    private var headFrom = CGPoint.zero
    private var headTo = CGPoint.zero
    private var headAt: Double = -10

    func update(expression: EyeExpression, gaze requested: CGPoint, eyeSize: Double,
                spacing requestedSpacing: Double? = nil, pupilSize requestedPupil: Double? = nil,
                eyes: AvatarEyes = AvatarEyes(), nose: NoseStyle = .none, mouth: MouthStyle = .none,
                detail requestedDetail: ExpressionDetail = ExpressionDetail(), atTime now: Double) {
        guard now.isFinite else { return }
        eyeStyle = eyes
        noseStyle = nose
        mouthStyle = mouth
        mood = expression
        detail = requestedDetail
        response.note(expression, intensity: requestedDetail.intensity, at: now)
        diameter = Self.baseDiameter * Self.clamp(eyeSize, AvatarManifest.eyeSizeRange, default: 1)
            * (eyes.isSingle ? AvatarEyes.singleScale : 1)
        spacing = Self.clamp(requestedSpacing ?? Self.defaultSpacing, Self.spacingRange, default: Self.defaultSpacing)
        pupilSize = Self.clamp(requestedPupil ?? Self.defaultPupil, Self.pupilRange, default: Self.defaultPupil)

        let next = Expression(expression)
        let shape = eyes.shape ?? .round
        let intensity = min(1, max(0, requestedDetail.intensity.isFinite ? requestedDetail.intensity : 1))
        breath.note(drowsiness: requestedDetail.drowsiness, at: now)
        let drowse = Drowse.blend(expression, intensity: intensity, drowsiness: requestedDetail.drowsiness)
        func goal(_ face: Expression) -> Pose {
            guard let s = drowse else { return face.pose(intensity: intensity, shape: shape) }
            return Expression.relaxed.pose(shape: shape).mixed(with: Expression.drowsy.pose(intensity: Drowse.drowsyFrom, shape: shape), s)
        }
        if next != targetExpression {
            if targetExpression == .dizzy { leftDizzyAt = now }
            departure = pose(atTime: now)
            let goal = goal(next)
            targetDrowse = drowse ?? -1
            segments = Self.segments(from: targetExpression, to: next, goal: goal, departure: departure, reduceMotion: reduceMotion)
            if next == .squint, requestedDetail.variant == 2 {
                let flash = Expression.wide.pose(intensity: 1, shape: shape)
                segments = [Segment(duration: 0.07, pose: flash, ease: .easeOut),
                            Segment(duration: ExpressionMotion.flash - 0.07, pose: flash, ease: .linear)]
                    + Self.segments(from: .wide, to: next, goal: goal, departure: flash, reduceMotion: reduceMotion)
            }
            targetExpression = next
            targetIntensity = intensity
            targetShape = shape
            target = goal
            changedAt = now
            segmentsAt = now
        } else if abs(intensity - targetIntensity) > 0.01 || shape != targetShape || abs((drowse ?? -1) - targetDrowse) > 0.01 {
            departure = pose(atTime: now)
            target = goal(next)
            targetIntensity = intensity
            targetShape = shape
            targetDrowse = drowse ?? -1
            segments = [Segment(duration: 0.2, pose: target, ease: .easeOut)]
            segmentsAt = now
        }

        var point = CGPoint(x: requested.x.isFinite ? min(1, max(-1, requested.x)) : 0,
                            y: requested.y.isFinite ? min(1, max(-1, requested.y)) : 0)
        if point != headTo {
            headFrom = headAtTime(now)
            headTo = point
            headAt = now
        }
        let length = hypot(point.x, point.y)
        if length > 1 { point = CGPoint(x: point.x / length, y: point.y / length) }
        if point != gazeTo {
            let current = gazeAtTime(now)
            let jump = hypot(point.x - current.x, point.y - current.y)
            if hypot(point.x - movedFrom.x, point.y - movedFrom.y) > 0.05 {
                if now - movedAt < Self.followGap { followedAt = now }
                movedAt = now
                movedFrom = point
            }
            saccade = jump > Self.saccadeThreshold
            if saccade, jump > 1, Self.chance(now) < 0.3 { forcedBlinks.append(now + 0.12) }
            gazeFrom = current
            gazeTo = point
            gazeAt = now
        }
        forcedBlinks.removeAll { now - $0 > 2 }
    }

    func frame(atTime requested: Double) -> NativeBloubFrame {
        let now = requested.isFinite ? requested : 0
        var pose = pose(atTime: now)
        let motion = reduceMotion ? 0.0 : 1.0
        var closed = blinkClosed(atTime: now, pose: pose) * pose.blink
        if targetExpression == .bored { closed = max(closed, response.slowBlinkClosed(now)) }
        pose.cover = pose.cover.blinking(closed)
        if targetExpression == .annoyed { pose.dx += 0.06 * response.shakeOffset(now) * motion }
        let since = now - changedAt
        let intensity = min(1, max(0, detail.intensity.isFinite ? detail.intensity : 1))
        let entering = ExpressionMotion.entering(targetExpression.shared, variant: detail.variant, intensity: intensity, since: since)
        pose.dy += entering.lift * Self.liftReach * motion
        pose.tilt += entering.tilt * Self.tiltShare * motion
        pose.cover.scale *= 1 + entering.swell * motion
        if targetExpression == .dizzy { pose.tilt += ExpressionMotion.dizzyTilt(time: since, intensity: intensity) * motion }
        let shakeOff = ExpressionMotion.shakingOff(since: now - leftDizzyAt)
        if let shake = shakeOff { pose.dx += 0.1 * shake.turn * motion }
        pose.cover = pose.cover.blinking(max(ExpressionMotion.lidsClosed(targetExpression.shared, variant: detail.variant, since: since) * motion,
                                             shakeOff?.closed ?? 0))
        let drowsy = Drowse.clamp(detail.drowsiness)
        pose.dy += (0.04 * pose.z + 0.012 * drowsy * (1 - pose.z)) * breath.wave(at: now) * motion
        let looks = pupilTargets(atTime: now, pose: &pose)

        let D = diameter
        let facing = headAtTime(now)
        let showsPupils = eyeStyle.pupils != false && (eyeStyle.shape ?? .round).holdsPupil
        let reach = showsPupils ? 1 : Self.pupillessTurn
        let turn = pose.head * Self.headRoom(diameter: D, spacing: spacing, reach: reach) * reach
        let sides: [Double] = eyeStyle.isSingle ? [0] : [-1, 1]
        let placements = Self.placements(head: CGPoint(x: facing.x * turn, y: facing.y * turn), spacing: spacing, sides: sides)
        let shape = eyeStyle.shape ?? .round
        var eyes: [NativeBloubEye] = []
        var linkEnds: [CGPoint] = []
        let lean = pose.tilt * .pi / 180
        let dizzy = targetExpression == .dizzy ? motion : 0
        let centres = zip(placements, sides).map { placement, side -> CGPoint in
            let x = placement.center.x, y = placement.center.y
                + ExpressionMotion.dizzyRise(side: side, time: now - changedAt, intensity: detail.intensity) * dizzy
            return CGPoint(x: (x * cos(lean) - y * sin(lean) + pose.dx) * D, y: (x * sin(lean) + y * cos(lean) + pose.dy) * D)
        }
        func onHead(_ index: Int) -> CGAffineTransform {
            CGAffineTransform(translationX: -centres[index].x, y: -centres[index].y)
                .concatenating(placements[index].shape)
                .concatenating(CGAffineTransform(translationX: centres[index].x, y: centres[index].y))
        }
        if pose.cover.scale > 1 {
            pose.cover.scale = EyeRoom.scale(wanted: pose.cover.scale, eyes: sides.indices.map { index in
                EyeRoom.eye(shape, in: CGRect(x: centres[index].x - D / 2, y: centres[index].y - D / 2, width: D, height: D),
                            transform: onHead(index))
            }, outline: nil)
        }
        var dizzyPose = pose
        dizzyPose.cover = pose.cover.turning(at: now - changedAt, by: dizzy)
        for (index, side) in sides.enumerated() {
            let center = centres[index]
            var onHead = onHead(index)
            if let body = Self.eye(pose: dizzyPose, side: side, center: center, diameter: D,
                                   pupil: looks[index], pupilSize: showsPupils ? pupilSize : 0, shape: shape) {
                eyes.append(NativeBloubEye(path: body.copy(using: &onHead) ?? body, transform: .identity, alpha: 1))
                if shape.linksEyes {
                    let drop = pose.cover.linkHold(shape: shape).drop * D * pose.cover.scale
                    linkEnds.append(CGPoint(x: center.x, y: center.y + drop).applying(onHead))
                }
            }
            let size = D * pose.cover.scale
            if size > 1 {
                let covered = shape.extent(in: CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size))
                var marks: [CGPath] = []
                if let lashes = eyeStyle.shownLashes, pose.cover.lid < 0.2, pose.cover.cheek < 0.1 {
                    marks.append(EyeMarks.lashes(lashes, eye: covered, side: side, unit: size))
                }
                if let brows = eyeStyle.brows {
                    let browPose = side < 0 ? pose.brows[0] : side > 0 ? pose.brows[1] : pose.brows[0].mixed(with: pose.brows[1], 0.5)
                    marks.append(EyeMarks.brow(brows, eye: pose.cover.browSeat(over: covered), side: side, unit: size, pose: browPose))
                }
                for mark in marks {
                    eyes.append(NativeBloubEye(path: mark.copy(using: &onHead) ?? mark, transform: .identity, alpha: 1))
                }
            }
        }
        if linkEnds.count == 2 {
            eyes.append(NativeBloubEye(path: EyeShape.link(from: linkEnds[0], to: linkEnds[1], unit: D * pose.cover.scale,
                                                           sag: pose.cover.linkHold(shape: shape).sag, bend: pose.link),
                                       transform: .identity, alpha: 1))
        }
        let base = diameter / (eyeStyle.isSingle ? AvatarEyes.singleScale : 1)
        let middle = CGPoint(x: (placements.map(\.center.x).reduce(0, +) / Double(placements.count) + pose.dx) * D,
                             y: (placements.map(\.center.y).reduce(0, +) / Double(placements.count) + pose.dy) * D)
        let below = D / 2 + base * Self.faceDrop.nose
        let turned = CGPoint(x: facing.x * turn, y: facing.y * turn)
        func onFace(_ drop: Double) -> CGAffineTransform {
            let seat = Self.onHead(head: turned, spacing: spacing, below: drop / D)
            return seat.plane.concatenating(CGAffineTransform(translationX: (seat.at.x + pose.dx) * D, y: (seat.at.y + pose.dy) * D))
        }
        if let nose = FaceMarks.nose(noseStyle, at: .zero, unit: base * Self.faceUnit) {
            eyes.append(NativeBloubEye(path: nose.nose, transform: onFace(below), alpha: 1, paint: .nose))
            if let nostrils = nose.nostrils {
                eyes.append(NativeBloubEye(path: nostrils, transform: onFace(below), alpha: 1, paint: .nostrils))
            }
        }
        let room = noseStyle == .none ? 0 : base * (Self.faceDrop.mouth + (noseStyle == .snout ? 0.07 : 0))
        if let mouth = FaceMarks.mouth(mouthStyle.shown(for: mood), at: .zero,
                                       width: base * Self.faceUnit * 1.1, weight: base * Self.faceUnit * 0.15) {
            eyes.append(NativeBloubEye(path: mouth, transform: onFace(below + room), alpha: 1, paint: .mouth))
        }
        let seat = Self.onHead(head: turned, spacing: spacing, below: 0)
        let worn = NativeBloubMount(plane: seat.plane.concatenating(CGAffineTransform(translationX: middle.x, y: middle.y)),
                                    normal: seat.normal, depth: seat.depth, scale: 1)
        let across = max(hypot(seat.plane.a, seat.plane.b), 0.001)
        let lens = D * 1.2
        let mounts = NativeBloubMounts(
            face: worn, crown: worn, collar: worn, bodySlope: .zero,
            lensCentres: placements.map { CGPoint(x: ($0.center.x + pose.dx) * D, y: ($0.center.y + pose.dy) * D) },
            lensSize: CGSize(width: lens, height: lens),
            lensScale: placements.map { hypot($0.shape.a, $0.shape.b) / across })
        var frame = NativeBloubFrame(bodyPath: CGMutablePath(), eyes: eyes, bodyAlpha: 1, avatarType: .twoEyes, mounts: mounts)
        let grown = D * pose.cover.scale
        frame.eyesUncovered = sides.indices.reduce(CGRect.null) { box, index in
            let whole = shape.extent(in: CGRect(x: centres[index].x - grown / 2, y: centres[index].y - grown / 2, width: grown, height: grown))
            return box.union(whole.applying(onHead(index)))
        }
        return frame
    }

    enum Expression: Equatable {
        case relaxed, wide, squint, dizzy, drowsy, sleeping, bored, annoyed

        init(_ expression: EyeExpression) {
            switch expression {
            case .neutral, .relaxed: self = .relaxed
            case .wide: self = .wide
            case .squint: self = .squint
            case .dizzy: self = .dizzy
            case .drowsy: self = .drowsy
            case .sleeping: self = .sleeping
            case .bored: self = .bored
            case .annoyed: self = .annoyed
            }
        }

        var shared: EyeExpression {
            switch self {
            case .relaxed: return .relaxed
            case .wide: return .wide
            case .squint: return .squint
            case .dizzy: return .dizzy
            case .drowsy: return .drowsy
            case .sleeping: return .sleeping
            case .bored: return .bored
            case .annoyed: return .annoyed
            }
        }

        func pose(intensity: Double = 1, shape: EyeShape = .round) -> Pose {
            var p = Pose()
            p.cover = EyeCover.of(shared, intensity: intensity, shape: shape)
            p.follow = ExpressionFollow.share(shared, intensity: intensity)
            let held = ExpressionMotion.held(shared, intensity: intensity)
            p.dy = held.lift * TwoEyesEngine.liftReach
            p.tilt = held.tilt * TwoEyesEngine.tiltShare
            p.dx = held.turn * 0.004
            p.brows = [-1.0, 1.0].map { ExpressionMotion.brow(shared, intensity: intensity, side: $0) }
            p.link = ExpressionMotion.link(shared, intensity: intensity)
            switch self {
            case .relaxed, .bored, .annoyed: break
            case .wide: break
            case .squint: p.pv = 1 - ExpressionResponse.smooth((intensity - 0.4) / 0.3); p.blink = 0
            case .dizzy: p.blink = 0; p.head = 0
            case .drowsy: p.py = 0.2; p.head = 0.3; p.slow = 1
            case .sleeping: p.pv = 0; p.z = 1; p.blink = 0; p.head = 0
            }
            return p
        }
    }

    struct Pose: Equatable {
        var cover = EyeCover.open
        var px = 0.0, py = 0.0, ps = 1.0, pv = 1.0
        var dx = 0.0, dy = 0.0
        var z = 0.0
        var sigh = 0.0, sx = 0.0, sy = 0.0
        var follow = 1.0
        var head = 1.0
        var blink = 1.0
        var slow = 0.0
        var tilt = 0.0
        var brows = [ExpressionMotion.Brow(), ExpressionMotion.Brow()]
        var link = ExpressionMotion.Link()

        func mixed(with other: Pose, _ t: Double) -> Pose {
            func m(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            return Pose(cover: cover.mixed(with: other.cover, t),
                        px: m(px, other.px), py: m(py, other.py), ps: m(ps, other.ps), pv: m(pv, other.pv),
                        dx: m(dx, other.dx), dy: m(dy, other.dy),
                        z: m(z, other.z), sigh: m(sigh, other.sigh), sx: m(sx, other.sx), sy: m(sy, other.sy),
                        follow: m(follow, other.follow), head: m(head, other.head), blink: m(blink, other.blink), slow: m(slow, other.slow),
                        tilt: m(tilt, other.tilt), brows: zip(brows, other.brows).map { $0.mixed(with: $1, t) },
                        link: link.mixed(with: other.link, t))
        }

        func with(_ edit: (inout Pose) -> Void) -> Pose {
            var copy = self
            edit(&copy)
            return copy
        }
    }

    enum Ease {
        case linear, easeIn, easeOut, inOut, outBack

        func callAsFunction(_ value: Double) -> Double {
            let u = min(1, max(0, value))
            switch self {
            case .linear: return u
            case .easeIn: return u * u * u
            case .easeOut: return 1 - pow(1 - u, 3)
            case .inOut: return u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
            case .outBack:
                let c1 = 1.70158, c3 = c1 + 1
                return 1 + c3 * pow(u - 1, 3) + c1 * pow(u - 1, 2)
            }
        }
    }

    struct Segment {
        let duration: Double
        let pose: Pose
        let ease: Ease
    }

    static func segments(from: Expression, to: Expression, goal: Pose, departure: Pose, reduceMotion: Bool) -> [Segment] {
        if let change = Drowse.change(from: from.shared, to: to.shared) {
            return [Segment(duration: change.duration, pose: goal, ease: change.startled ? .easeOut : .inOut)]
        }
        switch to {
        case .drowsy where departure.cover.lid > 0.2:
            return [Segment(duration: 0.4, pose: goal, ease: .inOut)]
        case .wide:
            return [Segment(duration: 0.09, pose: goal.with { $0.cover.scale *= reduceMotion ? 1 : 1.02; $0.ps = 0.7 }, ease: .easeOut),
                    Segment(duration: 0.11, pose: goal, ease: .inOut)]
        case .squint:
            return [Segment(duration: 0.08, pose: goal.with { $0.cover.cheek *= 0.4 }, ease: .easeOut),
                    Segment(duration: 0.08, pose: goal.with { $0.cover.cheek = min(0.7, $0.cover.cheek * 1.1) },
                            ease: .easeOut),
                    Segment(duration: 0.08, pose: goal, ease: .inOut)]
        case .drowsy where from != .sleeping:
            let partly = goal.with { $0.cover = EyeCover.open.mixed(with: goal.cover, 0.6); $0.py = 0.08 }
            return [
                Segment(duration: 0.6, pose: partly, ease: .inOut),
                Segment(duration: 0.4, pose: partly.with { $0.cover = EyeCover.open.mixed(with: goal.cover, 0.55); $0.dy = reduceMotion ? 0 : -0.1 },
                        ease: .inOut),
                Segment(duration: 0.5, pose: goal.with { $0.dy = reduceMotion ? 0 : 0.05; $0.sigh = 1 }, ease: .easeOut),
                Segment(duration: 0.9, pose: goal.with { $0.sx = reduceMotion ? 0 : 0.6; $0.sy = reduceMotion ? 0 : -0.4 }, ease: .easeOut),
                Segment(duration: 0.3, pose: goal, ease: .inOut)
            ]
        case .sleeping:
            return [Segment(duration: 0.4, pose: departure.with { $0.cover = $0.cover.blinking(0.85); $0.blink = 0 }, ease: .easeIn),
                    Segment(duration: 0.2, pose: goal.with { $0.z = 0 }, ease: .inOut),
                    Segment(duration: 0.6, pose: goal, ease: .inOut)]
        case .dizzy:
            return [Segment(duration: 0.1, pose: goal, ease: .easeOut)]
        default:
            return [Segment(duration: from == .sleeping ? 0.3 : (from == .squint ? 0.2 : 0.24), pose: goal, ease: .inOut)]
        }
    }

    func pose(atTime now: Double) -> Pose {
        var elapsed = now - segmentsAt
        var start = departure
        for segment in segments {
            if elapsed < segment.duration {
                return start.mixed(with: segment.pose, segment.ease(elapsed / segment.duration))
            }
            elapsed -= segment.duration
            start = segment.pose
        }
        return target
    }

    struct EyePlacement {
        let center: CGPoint
        let shape: CGAffineTransform
    }

    static func placements(head: CGPoint, spacing: Double, sides: [Double] = [-1, 1]) -> [EyePlacement] {
        typealias Vector = SIMD3<Double>
        func spin(_ u: Vector, _ v: Vector, _ angle: Double) -> (Vector, Vector) {
            let c = cos(angle), s = sin(angle)
            return (u * c + v * s, v * c - u * s)
        }
        let split = headSplit * .pi / 180
        let radius = spacing / 2 / sin(split)
        let yaw = head.x * headYaw * .pi / 180
        var forward = Vector(0, 0, 1), right = Vector(1, 0, 0), down = Vector(0, 1, 0)
        (forward, right) = spin(forward, right, yaw)
        (down, forward) = spin(down, forward, -head.y * headPitch * .pi / 180)
        (right, down) = spin(right, down, yaw * headLean)
        return sides.map { side in
            let (eyeForward, eyeRight) = spin(forward, right, split * side)
            return EyePlacement(center: CGPoint(x: eyeForward.x * radius, y: eyeForward.y * radius),
                                shape: CGAffineTransform(a: eyeRight.x / cos(split), b: eyeRight.y / cos(split),
                                                         c: down.x, d: down.y, tx: 0, ty: 0))
        }
    }

    static func onHead(head: CGPoint, spacing: Double, below: Double) -> (at: CGPoint, plane: CGAffineTransform, normal: CGVector, depth: Double) {
        typealias Vector = SIMD3<Double>
        func spin(_ u: Vector, _ v: Vector, _ angle: Double) -> (Vector, Vector) {
            let c = cos(angle), s = sin(angle)
            return (u * c + v * s, v * c - u * s)
        }
        let split = headSplit * .pi / 180
        let radius = spacing / 2 / sin(split)
        let yaw = head.x * headYaw * .pi / 180
        var forward = Vector(0, 0, 1), right = Vector(1, 0, 0), down = Vector(0, 1, 0)
        (forward, right) = spin(forward, right, yaw)
        (down, forward) = spin(down, forward, -head.y * headPitch * .pi / 180)
        (right, down) = spin(right, down, yaw * headLean)
        let out = radius * cos(split)
        let place = forward * out + down * below
        return (CGPoint(x: place.x, y: place.y),
                CGAffineTransform(a: right.x, b: right.y, c: down.x, d: down.y, tx: 0, ty: 0),
                CGVector(dx: forward.x, dy: forward.y), forward.z)
    }

    static func headRoom(diameter D: Double, spacing: Double, reach: Double = 1) -> Double {
        let widest = 1.28
        let far = placements(head: CGPoint(x: reach, y: reach), spacing: spacing)
        let needed = CGVector(dx: far[1].center.x - spacing / 2, dy: far.map { abs($0.center.y) }.max() ?? 0)
        let room = CGVector(dx: Double(NativeAvatarLayout.twoEyesViewBoxWidth) / 2 / D - spacing / 2 - widest / 2,
                            dy: Double(NativeAvatarLayout.viewBoxSide) / 2 / D - widest / 2)
        return min(1, max(0, room.dx / needed.dx), max(0, room.dy / needed.dy))
    }

    private func headAtTime(_ now: Double) -> CGPoint {
        let t = (now - headAt) / Self.headTurnDuration
        if reduceMotion || t >= 1 { return headTo }
        let p = 1 - pow(1 - max(0, t), 5)
        return CGPoint(x: headFrom.x + (headTo.x - headFrom.x) * p, y: headFrom.y + (headTo.y - headFrom.y) * p)
    }

    private func gazeAtTime(_ now: Double) -> CGPoint {
        let t = now - gazeAt
        let p: Double
        if saccade {
            if reduceMotion { p = 1 }
            else if t < 0.07 { p = Ease.easeOut(t / 0.07) * 1.08 }
            else if t < 0.12 { p = 1.08 - 0.08 * Ease.inOut((t - 0.07) / 0.05) }
            else { p = 1 }
        } else {
            p = Ease.easeOut(t / 0.12)
        }
        return CGPoint(x: gazeFrom.x + (gazeTo.x - gazeFrom.x) * p, y: gazeFrom.y + (gazeTo.y - gazeFrom.y) * p)
    }

    private static func onRim(_ degrees: Double) -> CGPoint {
        CGPoint(x: cos(degrees * .pi / 180), y: sin(degrees * .pi / 180))
    }

    private func pupilTargets(atTime now: Double, pose: inout Pose) -> [CGPoint] {
        var look = gazeAtTime(now)
        let since = now - changedAt
        if targetExpression == .dizzy {
            let roll = ExpressionMotion.dizzyPupils(time: reduceMotion ? 0.2 : since, intensity: detail.intensity)
            if !reduceMotion { pose.dx += 0.08 * response.swayBoost(now) * sin(since * .pi * 2 / 0.8) }
            let fade = reduceMotion ? 1 : min(1, since / 0.15)
            let point = CGPoint(x: roll.x * fade, y: roll.y * fade)
            return [point, point]
        }
        let quietSince = max(movedAt, changedAt)
        let armed = changedAt >= movedAt || followedAt == movedAt
        let phase = now - quietSince - Self.rollAfter
        if !reduceMotion, armed, targetExpression == .relaxed, phase >= 0, phase < 1.2 {
            let start = hypot(movedFrom.x, movedFrom.y) > 0.05
                ? atan2(movedFrom.y, movedFrom.x) * 180 / .pi : 360 * Self.chance(quietSince)
            let turn = Self.chance(quietSince + 1) < 0.5 ? 360.0 : -360.0
            let rim = Self.onRim(start + turn * min(1, phase))
            let mix = phase < 1 ? min(1, phase / 0.15) : 1 - Ease.easeOut((phase - 1) / 0.2)
            look = CGPoint(x: look.x + (rim.x - look.x) * mix, y: look.y + (rim.y - look.y) * mix)
        }
        let follow = pose.follow
        return [look, look].map { CGPoint(x: $0.x * follow, y: $0.y * follow) }
    }

    static let blinkTimes: [Double] = {
        var seed: UInt64 = 0x6e1_7a5
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        var times: [Double] = [], time = 2.2
        while time < 900 {
            times.append(time)
            if random() < 0.2 { time += 0.32; times.append(time) }
            time += 3 + random() * 3
        }
        return times
    }()

    private func blinkClosed(atTime now: Double, pose: Pose) -> Double {
        guard pose.blink > 0.001 else { return 0 }
        let scale = Drowse.blinkStretch(drowsiness: detail.drowsiness, drowsyFace: targetExpression == .drowsy)
        let length = Blink.duration * scale
        let t = (now.truncatingRemainder(dividingBy: 900) + 900).truncatingRemainder(dividingBy: 900)
        var closed = 0.0
        for start in Self.blinkTimes {
            if t < start { break }
            if t - start < length { closed = max(closed, Blink.closed(since: (t - start) / scale)) }
        }
        for start in forcedBlinks where now >= start && now - start < length {
            closed = max(closed, Blink.closed(since: (now - start) / scale))
        }
        return closed
    }

    static let liftReach = 1.0
    static let tiltShare = 0.5

    static func eye(pose: Pose, side: Double, center: CGPoint, diameter D: Double,
                    pupil look: CGPoint, pupilSize: Double, shape: EyeShape = .round) -> CGPath? {
        let size = D * pose.cover.scale
        guard size > 0.5 else { return nil }
        let box = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
        let cover = pose.cover
        let body: CGPath = shape.path(in: box, raise: cover.raise)
        let extent = shape.extent(in: box, raise: cover.raise)
        var pupil = pupilSize * size * pose.ps * cover.pupil * min(1, max(0, pose.pv))
        var offset = CGPoint(x: (look.x * pupilReach.dx + pose.px) * size,
                             y: (look.y * pupilReach.dy + pose.py + shape.pupilDrop) * size)
        if cover.narrowsPupil {
            if let fitted = cover.fitPupil(diameter: pupil, y: center.y + offset.y, extent: extent) {
                pupil = fitted.diameter
                offset.y = fitted.y - center.y
            } else { pupil = 0 }
        }
        guard let cut = cover.cut(body, extent: extent, side: side) else { return nil }
        guard pupil > 0.5 else { return cut }
        let placed = cover.turnedPupil(CGPoint(x: center.x + offset.x, y: center.y + offset.y), extent: extent, side: side)
        let left = cut.subtracting(CGPath(ellipseIn: CGRect(x: placed.x - pupil / 2, y: placed.y - pupil / 2, width: pupil, height: pupil),
                                          transform: nil))
        return left.isEmpty ? nil : left
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>, default fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }

    private static func chance(_ time: Double) -> Double {
        let x = sin(time * 12.9898) * 43758.5453
        return x - floor(x)
    }
}
