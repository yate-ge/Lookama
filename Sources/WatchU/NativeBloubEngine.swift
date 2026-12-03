import CoreGraphics
import Foundation
import simd

struct NativeBloubEye {
    enum Paint { case eye, background, nose, nostrils, mouth, bodyShade, bodyPanel }

    let path: CGPath
    let transform: CGAffineTransform
    let alpha: Double
    var paint = Paint.eye
}

struct NativeBloubMount {
    var plane: CGAffineTransform
    let normal: CGVector
    let depth: Double
    let scale: Double
    var planeDepth = CGVector.zero
    var anchorDepth = 0.0
    var front = CGVector(dx: 0, dy: 1)
    var frontLine = 0.0
    var curvature = 0.0
    var rise = 1.0

    func moved(by offset: CGVector) -> NativeBloubMount {
        var copy = self
        copy.plane = plane.concatenating(CGAffineTransform(translationX: offset.dx, y: offset.dy))
        return copy
    }
}

struct NativeBloubMounts {
    let face: NativeBloubMount
    let crown: NativeBloubMount
    let collar: NativeBloubMount
    let bodySlope: CGVector
    let lensCentres: [CGPoint]
    let lensSize: CGSize
    var lensScale: [CGFloat] = []
    var peak: NativeBloubMount?
    var brim: NativeBloubMount?
    var capDepth = 36.0
    var neckDrop = 0.0
}

struct NativeBloubFrame {
    static func atRest(_ manifest: AvatarManifest, gaze: CGPoint = .zero) -> NativeBloubFrame {
        NativeBloubEngine.atRest(manifest, gaze: gaze).frame(atTime: NativeBloubEngine.restTime)
    }

    static func restGaze(at position: AvatarPosition, type: AvatarType = .sprite) -> CGPoint {
        if type == .twoEyes { return .zero }
        return CGPoint(x: position.x > restSideThreshold ? -restGazeReach.x : restGazeReach.x, y: -restGazeReach.y)
    }

    static let restGazeReach = CGPoint(x: 0.35, y: 0.3)
    static let restSideThreshold = 0.02

    let bodyPath: CGPath
    let eyes: [NativeBloubEye]
    let bodyAlpha: Double
    var avatarType: AvatarType = .sprite
    var mounts: NativeBloubMounts?
    var bodyMarks: [NativeBloubEye] = []
    var faceShade = 0.0
    var bust: BustFrame?
    var style = AvatarStyle.flat
    var symbol: [ExpressionSymbolPiece] = []
    var symbolElsewhere: [[ExpressionSymbolPiece]] = []
    var symbolStart: Double?
    var symbolReach: [CGRect] = []
    var symbolPick: Int?
    var eyesUncovered: CGRect = .null
    var turn = CGVector.zero
    var chain: [CGPoint] = []
}

private struct BloubHead {
    var yaw: Double
    var pitch: Double
    var roll: Double
}

private struct BloubEyeConfig {
    var width: Double
    var height: Double
    var tilt: Double = 0
    var open: Double = 1
}

private struct BloubExpression {
    var id: String
    var gaze: BloubHead
    var split: Double
    var eyes: [BloubEyeConfig]
}

private struct BloubPose {
    var radii: [Double]
    var contourTurn: Double
    var gaze: BloubHead
    var split: Double
    var eyes: [BloubEyeConfig]
}

private struct BloubLook {
    var yaw: Double = 0
    var pitch: Double = 0
    var mix: Double = 0
    var spin: Double = 0
    var wander: Double = 1
}

struct NativeBloubLiveliness {
    let dYaw: Double
    let dPitch: Double
    let dRoll: Double
    let lid: Double
    let driftX: Double
    let driftY: Double
    let breath: Double
}

final class NativeBloubEngine {
    enum RenderStyle {
        case watchU
        case upstreamReference
    }

    private static let centeredPitch = 8.0
    private static let centeredVerticalScale = cos(centeredPitch * .pi / 180)
    private static let trackingYaw = 32.0
    private static let trackingPitch = 26.0
    private static let trackingLean = 0.28
    private static let crownPitch = 70.0
    private static let collarPitch = -44.0
    private static let sphereNeckDrop = 18.0
    private static let bustPitch = 2.5
    private static let solidThickness = 0.62
    private static let solidPivot = 0.3
    private static let viewDistance = 550.0
    private static let viewTop = -124.0
    private let style: RenderStyle
    private let neutralExpression: BloubExpression
    private var blinkAt: Double = -10
    private var avatarType = AvatarType.sprite
    private var eyeSize = 1.0
    private var eyeStyle = AvatarEyes()
    private var noseStyle = NoseStyle.none
    private var mouthStyle = MouthStyle.none
    private var bodyStyle = AvatarStyle.flat
    private var mood = EyeExpression.relaxed
    private var detail = ExpressionDetail()
    private var response = ExpressionResponse()
    private var moodFrom = Look()
    private var moodTo = Look()
    private var moodAt: Double = -10
    private var moodChangedAt: Double = -10
    private var moodChange: (duration: Double, startled: Bool)?
    private var afterFlash: (look: Look, at: Double)?
    private var breath = BreathCount()
    private var leftDizzyAt = -10.0
    private var shape = "cercle"
    private var previousShape = "cercle"
    private var shapeAt: Double = -10
    private var restExpression = "neutre"
    private var previousRestExpression = "neutre"
    private var restExpressionAt: Double = -10
    private var look: BloubLook
    private var previousLook: BloubLook
    private var lookAt: Double = -10
    private var lastGaze: CGPoint?
    private var shiftBlink = GazeShiftBlink()
    private let twoEyes = TwoEyesEngine()
    private let bust = BustEngine()

    var reduceMotion: Bool {
        get { twoEyes.reduceMotion }
        set { twoEyes.reduceMotion = newValue; bust.reduceMotion = newValue }
    }

    init(style: RenderStyle = .watchU) {
        self.style = style
        var neutral = Self.expressions["neutre"]!
        let initialLook: BloubLook
        switch style {
        case .watchU:
            neutral.gaze = BloubHead(yaw: 0, pitch: Self.centeredPitch, roll: 0)
            initialLook = BloubLook(pitch: Self.centeredPitch, mix: 1, wander: 0)
        case .upstreamReference:
            initialLook = BloubLook()
        }
        neutralExpression = neutral
        look = initialLook
        previousLook = initialLook
    }

    func update(manifest: AvatarManifest, gaze: CGPoint, expression interaction: EyeExpression,
                detail requestedDetail: ExpressionDetail = ExpressionDetail(), atTime now: Double) {
        guard now.isFinite else { return }
        avatarType = manifest.avatarType
        symbols.note(requestedDetail.symbol, intensity: requestedDetail.intensity, at: now)
        eyeSize = manifest.eyeSize ?? 1
        eyeStyle = manifest.resolvedEyes
        noseStyle = manifest.noseStyle
        mouthStyle = manifest.mouthStyle
        bodyStyle = manifest.bodyStyle
        wearsMonocle = manifest.worn(.eyewear) == .monocle
        if avatarType != .twoEyes, !reduceMotion, shiftBlink.blinks(gaze: gaze, at: now) {
            blinkAt = now
            bust.blinkAt = now
        }
        if avatarType == .twoEyes {
            twoEyes.update(expression: interaction, gaze: gaze, eyeSize: eyeSize,
                           spacing: manifest.eyeSpacing, pupilSize: manifest.pupilSize, eyes: eyeStyle,
                           nose: noseStyle, mouth: mouthStyle, detail: requestedDetail, atTime: now)
            return
        }
        if avatarType == .bust {
            bust.update(facing: manifest.bustFacing, gaze: gaze, expression: interaction, eyes: eyeStyle,
                        nose: noseStyle, mouth: manifest.mouth, character: manifest.bustCharacter,
                        detail: requestedDetail, atTime: now)
            return
        }
        let nextShape = manifest.shownBodyShape
        if nextShape != shape {
            previousShape = shape
            shape = nextShape
            shapeAt = now
        }
        let nextRest = "neutre"
        if nextRest != restExpression {
            previousRestExpression = restExpression
            restExpression = nextRest
            restExpressionAt = now
        }
        let intensity = min(1, max(0, requestedDetail.intensity.isFinite ? requestedDetail.intensity : 1))
        let eyeShape = eyeStyle.shape ?? .round
        func face(_ expression: EyeExpression, _ intensity: Double) -> Look {
            Look(cover: EyeCover.of(expression, intensity: intensity, shape: eyeShape),
                 follow: ExpressionFollow.share(expression, intensity: intensity),
                 sway: expression == .dizzy ? 0.5 + 0.5 * intensity : 0,
                 body: ExpressionMotion.held(expression, intensity: intensity),
                 brows: [-1.0, 1.0].map { ExpressionMotion.brow(expression, intensity: intensity, side: $0) },
                 link: ExpressionMotion.link(expression, intensity: intensity))
        }
        if let after = afterFlash, now >= after.at {
            moodFrom = easedLook(at: after.at)
            moodTo = after.look
            moodChangedAt = after.at
            moodChange = nil
            afterFlash = nil
        }
        let entered = interaction != mood ? now : moodAt
        let shown = ExpressionMotion.flashesWide(interaction, variant: requestedDetail.variant, since: now - entered) ? .wide : interaction
        var next = face(shown, intensity)
        if let s = Drowse.blend(interaction, intensity: intensity, drowsiness: requestedDetail.drowsiness) {
            next = face(.relaxed, 1).mixed(with: face(.drowsy, Drowse.drowsyFrom), s)
        }
        if interaction != mood {
            if mood == .dizzy { leftDizzyAt = now }
            moodAt = now
            moodFrom = lookOfMood(at: now)
            moodTo = next
            moodChangedAt = now
            moodChange = Drowse.change(from: mood, to: interaction)
            afterFlash = shown != interaction ? (face(interaction, intensity), now + ExpressionMotion.flash) : nil
        } else if next != moodTo {
            if let change = moodChange, now - moodChangedAt < change.duration {
                moodTo = next
            } else {
                moodFrom = lookOfMood(at: now)
                moodTo = next
                moodChangedAt = now
                moodChange = nil
            }
        }
        if afterFlash != nil, shown != interaction { afterFlash?.look = face(interaction, intensity) }
        breath.note(drowsiness: requestedDetail.drowsiness, at: now)
        mood = interaction
        detail = requestedDetail
        response.note(interaction, intensity: intensity, at: now)
        let target = CGPoint(x: gaze.x.isFinite ? min(1, max(-1, gaze.x)) : 0,
                             y: gaze.y.isFinite ? min(1, max(-1, gaze.y)) : 0)
        let changed = lastGaze.map { previous in
            abs(target.x - previous.x) > 0.001 || abs(target.y - previous.y) > 0.001
                || (style == .watchU && target == .zero && previous != .zero)
        } ?? true
        if changed {
            lastGaze = target
            previousLook = lookAtTime(now)
            look = BloubLook(yaw: target.x * Self.trackingYaw, pitch: Self.centeredPitch - target.y * Self.trackingPitch,
                             mix: 1, spin: 0, wander: 0)
            lookAt = now
        }
    }

    static func frame(of bust: BustFrame) -> NativeBloubFrame {
        let character = BustCharacter.named(bust.character)
        var toStage = character.toStage
        let bustOnly = CGPath(rect: CGRect(x: -2000, y: -2000, width: 4000, height: 2000 + character.artBottom), transform: nil)
        let outline = bust.body.intersection(bustOnly)
        let headScale = character.headWidth * character.stageScale / 200
        let turn = HeadBasis(gaze: BloubHead(yaw: bust.headYaw, pitch: Self.bustPitch, roll: 0))
        func standing(at point: CGPoint, forward: Double, scale: Double) -> NativeBloubMount {
            let anchor = turn.anchor(pitch: Self.crownPitch)
            let at = CGPoint(x: point.x + turn.forward.x * forward, y: point.y).applying(toStage)
            let planeDepth = CGVector(dx: turn.right.z, dy: anchor.down.z)
            let lean = hypot(planeDepth.dx, planeDepth.dy)
            let tall = max(-anchor.normal.y, 0.2)
            return NativeBloubMount(
                plane: CGAffineTransform(a: turn.right.x, b: turn.right.y, c: anchor.down.x, d: anchor.down.y, tx: at.x, ty: at.y),
                normal: CGVector(dx: anchor.normal.x / tall, dy: anchor.normal.y / tall), depth: anchor.normal.z, scale: scale,
                planeDepth: planeDepth,
                front: lean > 1e-6 ? CGVector(dx: planeDepth.dx / lean, dy: planeDepth.dy / lean) : CGVector(dx: 0, dy: 1))
        }
        func lying(at point: CGPoint, scale: Double) -> NativeBloubMount {
            let at = point.applying(toStage)
            return NativeBloubMount(plane: CGAffineTransform(a: turn.right.x, b: 0, c: 0, d: 1, tx: at.x, ty: at.y),
                                    normal: CGVector(dx: turn.forward.x, dy: 0), depth: turn.forward.z, scale: scale,
                                    planeDepth: CGVector(dx: turn.right.z, dy: 0))
        }
        let crown = standing(at: CGPoint(x: bust.crown.x, y: bust.crown.y + 20), forward: 12, scale: headScale * 1.2)
        let faceAt = bust.face.applying(toStage)
        let face = NativeBloubMount(plane: CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: faceAt.x, ty: faceAt.y), normal: .zero,
                                    depth: 1, scale: 1, planeDepth: CGVector(dx: 0, dy: 0.95))
        let collar = lying(at: bust.collar, scale: headScale * 1.25)
        let widest = max(bust.eyeRadii.map(\.width).max() ?? 24, 1)
        let lensWidths = zip(bust.eyeCentres, bust.eyeRadii).map { centre, radii -> CGFloat in
            let wanted = radii.width + 8
            var room = wanted
            for side in [-1.0, 1.0] where !bust.body.contains(CGPoint(x: centre.x + side * wanted, y: centre.y)) {
                var inside = radii.width, outside = wanted
                for _ in 0..<6 {
                    let middle = (inside + outside) / 2
                    if bust.body.contains(CGPoint(x: centre.x + side * middle, y: centre.y)) { inside = middle } else { outside = middle }
                }
                room = min(room, max(inside - 1, radii.width + 2))
            }
            return room * 2
        }
        let mounts = NativeBloubMounts(
            face: face, crown: crown, collar: collar, bodySlope: .zero,
            lensCentres: bust.eyeCentres.map { $0.applying(toStage) },
            lensSize: CGSize(width: (widest * 2 + 16) * character.stageScale,
                             height: ((bust.eyeRadii.map(\.height).max() ?? 24) * 2 + 16) * character.stageScale),
            lensScale: lensWidths.map { $0 / (widest * 2 + 16) },
            peak: standing(at: CGPoint(x: bust.crown.x, y: bust.crown.y + 3), forward: 6, scale: headScale * 1.15),
            capDepth: {
                let brow = zip(bust.eyeCentres, bust.eyeRadii).map { $0.y - $1.height }.min() ?? bust.face.y
                return max(4, min(36, (brow - (bust.crown.y + 20)) * character.stageScale / (headScale * 1.2) - 6))
            }())
        return NativeBloubFrame(bodyPath: outline.copy(using: &toStage) ?? outline, eyes: [], bodyAlpha: 1,
                                avatarType: .bust, mounts: mounts, bust: bust)
    }

    private static let faceUnit = 30.0
    private static let lineMouthWeight = 4.0
    private static let lineNoseWeight = 2.2
    private static let faceDrop = (nose: 25.0, mouth: 38.0, single: 6.0)

    private static let restingEye = (width: 0.186, height: 0.412)

    static let restTime = 0.6

    static func atRest(_ manifest: AvatarManifest, gaze: CGPoint = .zero) -> NativeBloubEngine {
        let engine = NativeBloubEngine()
        engine.update(manifest: manifest, gaze: gaze, expression: .neutral, atTime: 0)
        return engine
    }

    func blinkFrameRate(atTime time: Double) -> Float? {
        let stretch: Double, schedule: [Double]
        switch avatarType {
        case .twoEyes: (stretch, schedule) = (twoEyes.blinkStretch, TwoEyesEngine.blinkTimes)
        case .bust: (stretch, schedule) = (bust.blinkStretch, Self.blinkTimes)
        case .sprite:
            (stretch, schedule) = (Drowse.blinkStretch(drowsiness: detail.drowsiness, drowsyFace: mood == .drowsy), Self.blinkTimes)
        }
        return Blink.isNear(time, in: schedule, stretch: stretch) ? Blink.frameRate(stretch: stretch) : nil
    }

    func frame(atTime requestedTime: Double) -> NativeBloubFrame {
        var frame = pose(atTime: requestedTime)
        frame.style = bodyStyle
        let now = requestedTime.isFinite ? requestedTime : 0
        if wearsMonocle, let mounts = frame.mounts, !mounts.lensCentres.isEmpty {
            frame.chain = chain.hang(from: NativeAvatarAccessories.monocleAnchor(mounts), at: now, still: reduceMotion)
        } else {
            chain = MonocleChain()
        }
        if let seat = Self.symbolSeat(frame, left: symbolOnLeft) {
            frame.symbol = symbols.mark(at: now, reduceMotion: reduceMotion, seat: seat)
            var seats = [seat]
            if !frame.symbol.isEmpty {
                switch seat {
                case .beside(let head, let left): seats += [.beside(head: head, left: !left), .overHead(head: head)]
                case .above(let eyes, let eye):
                    seats += [.besideEyes(eyes: eyes, eye: eye, left: false), .besideEyes(eyes: eyes, eye: eye, left: true)]
                case .overHead, .besideEyes: break
                }
                frame.symbolElsewhere = seats.dropFirst().map {
                    symbols.mark(at: now, reduceMotion: reduceMotion, seat: $0)
                }
            }
            if !frame.symbol.isEmpty {
                frame.symbolStart = symbols.since
                if symbolReach?.since != symbols.since || symbolReach?.reach.count != seats.count {
                    symbolReach = (symbols.since, seats.map { symbols.reach(reduceMotion: reduceMotion, seat: $0) },
                                   seats.map(\.anchor))
                }
                if let measured = symbolReach {
                    frame.symbolReach = zip(seats, zip(measured.reach, measured.anchors)).map { seat, pair in
                        pair.0.isNull ? pair.0 : pair.0.offsetBy(dx: seat.anchor.x - pair.1.x, dy: seat.anchor.y - pair.1.y)
                    }
                }
            }
        }
        return frame
    }

    private var symbolReach: (since: Double, reach: [CGRect], anchors: [CGPoint])?

    private var chain = MonocleChain()
    private var wearsMonocle = false

    var chainFrameRate: Float? { wearsMonocle && !reduceMotion && chain.isSwinging ? FramePacing.livelyRate : nil }

    private var symbols = ExpressionSymbolTrack()
    var symbolOnLeft = false

    static func symbolSeat(_ frame: NativeBloubFrame, left: Bool = false) -> ExpressionSymbolArt.Seat? {
        if let bust = frame.bust {
            guard let centre = bust.eyeCentres.first, let radii = bust.eyeRadii.first else { return nil }
            let neck = centre.y + radii.height * 3
            let outline = bust.body.boundingBoxOfPath
            let above = CGPath(rect: CGRect(x: outline.minX - 1, y: outline.minY - 1, width: outline.width + 2,
                                            height: max(0, neck - outline.minY + 1)), transform: nil)
            let head = bust.body.intersection(above).boundingBoxOfPath
            return head.isNull || head.isEmpty ? nil : .beside(head: head, left: left)
        }
        if frame.avatarType == .twoEyes {
            let boxes = frame.eyes.filter { $0.paint == .eye }.map { $0.path.boundingBoxOfPath.applying($0.transform) }
            let eyes = frame.eyesUncovered.isNull ? boxes.reduce(CGRect.null) { $0.union($1) } : frame.eyesUncovered
            let eye = boxes.map(\.width).max() ?? 0
            return eyes.isNull || eyes.isEmpty || eye <= 0 ? nil : .above(eyes: eyes, eye: min(eye, eyes.height * 3))
        }
        let body = frame.bodyPath.boundingBoxOfPath
        return body.isNull || body.isEmpty ? nil : .beside(head: body, left: left)
    }

    private func pose(atTime requestedTime: Double, liftCap: Double? = nil) -> NativeBloubFrame {
        let now = requestedTime.isFinite ? requestedTime : 0
        if avatarType == .twoEyes { return twoEyes.frame(atTime: now) }
        if avatarType == .bust { return Self.frame(of: bust.frame(atTime: now)) }
        let pose = restingPose(now)
        let offset = eyeOffset(now)
        let feeling = lookOfMood(at: now)
        let motion = reduceMotion ? 0.0 : 1.0
        var look = lookAtTime(now)
        look.yaw *= feeling.follow
        look.pitch = Self.centeredPitch + (look.pitch - Self.centeredPitch) * feeling.follow
        let stretch = Drowse.blinkStretch(drowsiness: detail.drowsiness, drowsyFace: mood == .drowsy)
        let life = Self.liveliness(atTime: now, wander: look.wander, blinkStretch: stretch, breath: breath)
        let lean = style == .watchU ? look.yaw * look.mix * Self.trackingLean : 0
        let sinceMood = now - moodAt
        let boost = mood == .dizzy ? response.swayBoost(now) : 1
        var sway = feeling.sway * boost * 8 * sin(sinceMood * .pi * 2 / 0.8) * motion
        if mood == .annoyed { sway += 5 * response.shakeOffset(now) * motion }
        let shakeOff = ExpressionMotion.shakingOff(since: now - leftDizzyAt)
        if let shake = shakeOff { sway += 8 * shake.turn * motion }
        var moved = feeling.body
        moved = moved + ExpressionMotion.entering(mood, variant: detail.variant, intensity: Self.clamp(detail.intensity), since: sinceMood)
            .mixed(with: .still, 1 - motion)
        if mood == .dizzy { moved.tilt += ExpressionMotion.dizzyTilt(time: sinceMood, intensity: Self.clamp(detail.intensity)) * min(1, feeling.sway / 0.5) * motion }
        let head = BloubHead(yaw: Self.lerp(pose.gaze.yaw, look.yaw, look.mix) + life.dYaw - look.spin + sway + moved.turn,
                             pitch: Self.lerp(pose.gaze.pitch, look.pitch, look.mix) + life.dPitch,
                             roll: pose.gaze.roll + life.dRoll + lean + sway * 0.4 + moved.tilt)
        let basis = HeadBasis(gaze: head)
        let lid = min(life.lid, Self.blinkLid(since: (now - blinkAt) / stretch))
        var closed = 1 - Self.clamp(lid)
        if mood == .bored { closed = max(closed, response.slowBlinkClosed(now)) }
        closed = max(closed, ExpressionMotion.lidsClosed(mood, variant: detail.variant, since: sinceMood) * motion, shakeOff?.closed ?? 0)
        let cover = feeling.cover.blinking(closed)
        let turn = style == .watchU ? pose.contourTurn : 0
        var halfWidth = 0.0, halfHeight = 0.0
        for index in pose.radii.indices {
            let angle = Double(index) / Double(pose.radii.count) * .pi * 2
            halfWidth = max(halfWidth, abs(cos(angle)) * pose.radii[index] * 100)
            halfHeight = max(halfHeight, abs(sin(angle)) * pose.radii[index] * 100)
        }
        let thick = Self.lerp(100, Self.solidThickness * min(halfWidth, halfHeight), turn)
        let pivot = SIMD3<Double>(0, halfHeight * Self.solidPivot, 0)
        let solid = HeadBasis(gaze: BloubHead(yaw: head.yaw, pitch: head.pitch - Self.centeredPitch, roll: head.roll))
        func turned(_ v: SIMD3<Double>) -> SIMD3<Double> { solid.right * v.x + solid.down * v.y + solid.forward * v.z }
        func bulge(_ x: Double, _ y: Double) -> Double {
            let reach = NativeBloubGeometry.radiusAtAngle(pose.radii, atan2(y, x)) * 100
            let out = reach > 0 ? hypot(x, y) / reach : 1
            return thick * max(0, 1 - out * out).squareRoot()
        }
        let middleNow = turned(-pivot) + pivot
        var rise = moved.lift * Self.liftReach
        let middleDepth = middleNow.z
        func see(_ place: SIMD3<Double>) -> (at: CGPoint, scale: Double) {
            let now = turned(place - pivot) + pivot
            let scale = (1 - place.z / Self.viewDistance) / (1 - (now.z - middleDepth) / Self.viewDistance)
            return (CGPoint(x: middleNow.x + (now.x - middleNow.x) * scale, y: middleNow.y + (now.y - middleNow.y) * scale + rise), scale)
        }
        func lying(_ x: Double, _ y: Double, upright: Bool = false) -> (right: CGVector, down: CGVector, normal: SIMD3<Double>, right3: SIMD3<Double>, down3: SIMD3<Double>) {
            let slopeX = max(-2, min(2, (bulge(x + 1, y) - bulge(x - 1, y)) / 2))
            let slopeY = max(-2, min(2, (bulge(x, y + 1) - bulge(x, y - 1)) / 2))
            let out = simd_normalize(SIMD3(-slopeX, -slopeY, 1)), along = simd_normalize(SIMD3(1, 0, slopeX))
            let right = turned(along), normal = turned(out)
            let down = turned(upright ? simd_normalize(SIMD3(0, 1, slopeY)) : simd_cross(out, along))
            return (CGVector(dx: right.x, dy: right.y), CGVector(dx: down.x, dy: down.y), normal, right, down)
        }
        let yawNow = head.yaw * .pi / 180, pitchNow = (head.pitch - Self.centeredPitch) * .pi / 180
        let wide = (cos(yawNow) * cos(yawNow) + (thick / max(halfWidth, 1)) * (thick / max(halfWidth, 1)) * sin(yawNow) * sin(yawNow)).squareRoot()
        let tall = (cos(pitchNow) * cos(pitchNow) + (thick / max(halfHeight, 1)) * (thick / max(halfHeight, 1)) * sin(pitchNow) * sin(pitchNow)).squareRoot()
        func projecting(_ centre: (at: CGPoint, scale: Double)) -> CGAffineTransform {
            CGAffineTransform(scaleX: wide * centre.scale * (1 + moved.swell), y: tall * centre.scale * (1 + moved.swell))
                .concatenating(CGAffineTransform(rotationAngle: head.roll * .pi / 180))
                .concatenating(CGAffineTransform(translationX: centre.at.x / 100, y: centre.at.y / 100))
        }
        if let cap = liftCap { rise = max(rise, min(0, cap)) }
        let centre = see(SIMD3(0, 0, 0))
        let projection = projecting(centre)
        let toContour = projection.inverted()
        let eyeReach = NativeBloubGeometry.eyeReach(for: shape), eyeSpread = NativeBloubGeometry.eyeSpread(for: shape)
        let body = NativeBloubGeometry.bodyPath(radii: pose.radii, cx: life.driftX, cy: life.driftY,
                                                sy: life.breath, projection: projection)
        let eyePoses = HeadBasis(gaze: BloubHead(yaw: 0, pitch: Self.centeredPitch, roll: 0)).eyePoses(split: pose.split)
        let restingSingle = HeadBasis(gaze: BloubHead(yaw: 0, pitch: Self.centeredPitch, roll: 0)).eyePoses(split: 0)[0]
        let drift = CGVector(dx: life.driftX * 100, dy: life.driftY * 100)
        func onFront(_ point: CGPoint) -> SIMD3<Double> { SIMD3(point.x, point.y, bulge(point.x, point.y)) }
        var eyes: [NativeBloubEye] = []
        eyes.reserveCapacity(2)
        var eyeCenters: [CGPoint] = []
        let single = eyeStyle.isSingle
        let eyeShape = eyeStyle.shape ?? .round
        let pupilLook = mood == .dizzy ? ExpressionMotion.dizzyPupils(time: sinceMood, intensity: Self.clamp(detail.intensity)) : lastGaze ?? .zero
        var linkEnds: [(at: CGPoint, unit: Double, alpha: Double)] = []
        func restingBox(side: Double) -> Double { Self.restingEye.height * 100 * 0.8 * (side == 0 ? AvatarEyes.singleScale : 1) }
        func seat(_ resting: ProjectedEye, _ config: BloubEyeConfig, side: Double) -> (place: CGPoint, transform: CGAffineTransform, depth: Double) {
            let fit = NativeBloubGeometry.radiusAtAngle(pose.radii, atan2(resting.y, resting.x)) * eyeReach
            let rise = mood == .dizzy ? EyeCover.dizzyRise(side: side, time: sinceMood, intensity: detail.intensity) * restingBox(side: side) * min(1, feeling.sway / 0.5) * motion : 0
            let rest = CGPoint(x: resting.x * fit * eyeSpread + offset.x * 100, y: resting.y * fit + offset.y * 100 + rise)
            let seen = see(onFront(rest)), lies = lying(rest.x, rest.y, upright: true)
            let place = CGPoint(x: seen.at.x + drift.dx, y: seen.at.y + drift.dy)
            let eye = ProjectedEye(x: 0, y: 0, a: lies.right.dx * seen.scale, b: lies.right.dy * seen.scale,
                                   c: lies.down.dx * seen.scale, d: lies.down.dy * seen.scale, depth: lies.normal.z)
            let phi = (side == 0 ? 0 : config.tilt) * .pi / 180
            let cp = cos(phi), sp = sin(phi)
            let ax = eye.a * cp + eye.c * sp
            let ay = eye.b * cp + eye.d * sp
            let cx = -eye.a * sp + eye.c * cp
            let cy = -eye.b * sp + eye.d * cp
            let transform = CGAffineTransform(a: Self.r2(ax), b: Self.r2(ay), c: Self.r2(cx), d: Self.r2(cy),
                                              tx: Self.r2(place.x), ty: Self.r2(place.y))
            return (place, transform, eye.depth)
        }
        let seats = [seat(eyePoses[0], pose.eyes[0], side: -1), seat(eyePoses[1], pose.eyes[1], side: 1)]
            + (single ? [seat(restingSingle, pose.eyes[0], side: 0)] : [])
        var grown = cover.scale
        if grown > 1 {
            let shown = (single ? [(seats[2], 0.0)] : [(seats[0], -1.0), (seats[1], 1.0)]).filter { $0.0.depth > 0.02 }
            grown = EyeRoom.scale(wanted: grown, eyes: shown.map { seat, side in
                let s = restingBox(side: side)
                return EyeRoom.eye(eyeShape, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s), transform: seat.transform)
            }, outline: body)
        }
        func addEye(_ seated: (place: CGPoint, transform: CGAffineTransform, depth: Double), _ config: BloubEyeConfig, side: Double) {
            if side != 0 {
                eyeCenters.append(seated.place)
                guard !single else { return }
            }
            guard seated.depth > 0.02 else { return }
            let place = seated.place, transform = seated.transform
            let grow = side == 0 ? AvatarEyes.singleScale : 1
            let boxSide = restingBox(side: side) * grown
            let alpha = Self.clamp(seated.depth / 0.12)
            let height = config.height * 100 * grow
            let box = CGRect(x: -boxSide / 2, y: -boxSide / 2, width: boxSide, height: boxSide)
            let cover = cover.turning(at: sinceMood, by: mood == .dizzy ? min(1, feeling.sway / 0.5) * motion : 0)
            let covered = eyeShape.extent(in: box, raise: cover.raise)
            let whole = eyeShape.path(in: box, raise: cover.raise)
            if side != 0, eyeShape.linksEyes {
                let drop = cover.linkHold(shape: eyeShape).drop * boxSide
                linkEnds.append((CGPoint(x: place.x + transform.c * drop, y: place.y + transform.d * drop),
                                 boxSide * hypot(transform.c, transform.d), alpha))
            }
            guard let path = cover.cut(whole, extent: covered, side: side) else { return }
            eyes.append(NativeBloubEye(path: path, transform: transform, alpha: alpha))
            if eyeStyle.pupils == true, eyeShape.holdsPupil {
                var radius = min(box.width, box.height) * 0.2 * cover.pupil
                var centre = CGPoint(x: covered.midX + pupilLook.x * (covered.width / 2 - radius) * 0.7,
                                     y: covered.midY + pupilLook.y * (covered.height / 2 - radius) * 0.5)
                var shows = true
                if cover.narrowsPupil {
                    if let fitted = cover.fitPupil(diameter: radius * 2, y: centre.y, extent: covered) {
                        radius = fitted.diameter / 2
                        centre.y = fitted.y
                    } else { shows = false }
                }
                if shows {
                    centre = cover.turnedPupil(centre, extent: covered, side: side)
                    let pupil = CGPath(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2),
                                       transform: nil).intersection(path)
                    eyes.append(NativeBloubEye(path: pupil, transform: transform, alpha: alpha, paint: .background))
                }
            }
            if let lashes = eyeStyle.shownLashes, cover.lid < 0.2, cover.cheek < 0.1 {
                eyes.append(NativeBloubEye(path: EyeMarks.lashes(lashes, eye: covered, side: side, unit: height),
                                           transform: transform, alpha: alpha))
            }
            if let brows = eyeStyle.brows {
                let browPose = side < 0 ? feeling.brows[0] : side > 0 ? feeling.brows[1] : feeling.brows[0].mixed(with: feeling.brows[1], 0.5)
                eyes.append(NativeBloubEye(path: EyeMarks.brow(brows, eye: cover.browSeat(over: covered), side: side, unit: height, pose: browPose),
                                           transform: transform, alpha: alpha))
            }
        }
        for index in 0..<2 { addEye(seats[index], pose.eyes[index], side: index == 0 ? -1 : 1) }
        if single { addEye(seats[2], pose.eyes[0], side: 0) }
        if linkEnds.count == 2 {
            let unit = (linkEnds[0].unit + linkEnds[1].unit) / 2
            eyes.append(NativeBloubEye(path: EyeShape.link(from: linkEnds[0].at, to: linkEnds[1].at, unit: unit,
                                                           sag: cover.linkHold(shape: eyeShape).sag, bend: feeling.link),
                                       transform: .identity, alpha: min(linkEnds[0].alpha, linkEnds[1].alpha)))
        }
        let fit = accessoryFit(now)
        func worn(at rest: CGPoint, scale: Double, curvature: Double = 0) -> NativeBloubMount {
            let seen = see(onFront(rest)), lies = lying(rest.x, rest.y)
            return NativeBloubMount(
                plane: CGAffineTransform(a: lies.right.dx, b: lies.right.dy, c: lies.down.dx, d: lies.down.dy,
                                         tx: seen.at.x + drift.dx, ty: seen.at.y + drift.dy),
                normal: CGVector(dx: lies.normal.x, dy: lies.normal.y), depth: lies.normal.z, scale: scale * seen.scale,
                planeDepth: CGVector(dx: lies.right3.z, dy: lies.down3.z), anchorDepth: lies.normal.z * 100, curvature: curvature)
        }
        func standing(at rest: SIMD3<Double>, pitch: Double, scale: Double, rise: Double = 1) -> NativeBloubMount {
            let anchor = basis.anchor(pitch: pitch)
            let planeDepth = CGVector(dx: basis.right.z, dy: anchor.down.z)
            let lean = hypot(planeDepth.dx, planeDepth.dy)
            let seen = see(rest)
            var mount = NativeBloubMount(
                plane: CGAffineTransform(a: basis.right.x, b: basis.right.y, c: anchor.down.x, d: anchor.down.y,
                                         tx: seen.at.x + drift.dx, ty: seen.at.y + drift.dy),
                normal: CGVector(dx: anchor.normal.x, dy: anchor.normal.y), depth: anchor.normal.z, scale: scale * seen.scale,
                planeDepth: planeDepth, anchorDepth: anchor.normal.z * 90,
                front: lean > 1e-6 ? CGVector(dx: planeDepth.dx / lean, dy: planeDepth.dy / lean) : CGVector(dx: 0, dy: 1),
                frontLine: lean > 1e-6 ? -anchor.normal.z * 90 / lean : (anchor.normal.z > 0 ? -1e4 : 1e4))
            mount.rise = rise
            return mount
        }
        let halfSpan = sin(pose.split * .pi / 180) * 100
        let middle = CGPoint(x: (eyeCenters[0].x + eyeCenters[1].x) / 2, y: (eyeCenters[0].y + eyeCenters[1].y) / 2)
        let restingFace: CGPoint = {
            let both = eyePoses.map { eye -> CGPoint in
                let fit = NativeBloubGeometry.radiusAtAngle(pose.radii, atan2(eye.y, eye.x)) * eyeReach
                return CGPoint(x: eye.x * fit * eyeSpread + offset.x * 100, y: eye.y * fit + offset.y * 100)
            }
            return CGPoint(x: (both[0].x + both[1].x) / 2, y: (both[0].y + both[1].y) / 2)
        }()
        let faceScale = see(onFront(restingFace)).scale
        var face = worn(at: restingFace, scale: Self.lerp(1, fit.glassesScale, turn))
        face.plane.tx = middle.x
        face.plane.ty = middle.y
        let frame = glassesAtTime(now)
        let spread = frame.halfSpan / halfSpan
        let lensCentres = single ? [middle] : [-1.0, 1.0].map { side in
            CGPoint(x: middle.x + (eyeCenters[1].x - eyeCenters[0].x) / 2 * spread * side,
                    y: middle.y + (eyeCenters[1].y - eyeCenters[0].y) / 2 * spread * side)
        }
        let glassesScale = Self.lerp(1, fit.glassesScale, turn)
        let lensSize = CGSize(width: frame.eye.width + 18 * glassesScale, height: frame.eye.height + 14 * glassesScale)
        let brow = eyes.filter { $0.paint == .eye }.flatMap { eye -> [CGPoint] in
            let box = eye.path.boundingBoxOfPath.applying(eye.transform)
            return [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.midX, y: box.minY)]
        }
        func room(under mount: NativeBloubMount, reach: Double) -> Double {
            let up = hypot(mount.normal.dx, mount.normal.dy)
            guard up > 0.2, !brow.isEmpty else { return .infinity }
            let down = CGVector(dx: -mount.normal.dx / up, dy: -mount.normal.dy / up)
            func below(_ point: CGPoint) -> Double { (point.x - mount.plane.tx) * down.dx + (point.y - mount.plane.ty) * down.dy }
            func aside(_ point: CGPoint) -> Double { abs((point.x - mount.plane.tx) * down.dy - (point.y - mount.plane.ty) * down.dx) }
            let rim = (0..<24).map { step -> CGPoint in
                let angle = Double(step) / 24 * .pi * 2
                return CGPoint(x: cos(angle) * reach * mount.scale, y: sin(angle) * reach * mount.scale).applying(mount.plane)
            }
            let widest = rim.map(aside).max() ?? reach
            guard let nearest = brow.filter({ aside($0) < widest }).map(below).min() else { return .infinity }
            return nearest - (rim.map(below).max() ?? 0)
        }
        func tipped(reach: Double, _ make: (Double) -> NativeBloubMount) -> NativeBloubMount {
            let first = make(Self.crownPitch)
            var best = first, most = room(under: first, reach: reach)
            for more in stride(from: 3.0, through: 36, by: 3) where most < 3 {
                for way in [1.0, -1.0] where most < 3 {
                    let next = make(Self.crownPitch + more * way)
                    guard next.normal.dx * first.normal.dx + next.normal.dy * first.normal.dy > 0.09 else { continue }
                    let clear = room(under: next, reach: reach)
                    if clear > most { (best, most) = (next, clear) }
                }
            }
            let up = hypot(best.normal.dx, best.normal.dy)
            if most < 3, most.isFinite, up > 0.2 {
                let rides = min(3 - most, 18)
                best.plane.tx += best.normal.dx / up * rides
                best.plane.ty += best.normal.dy / up * rides
            }
            return best
        }
        let seatDepth = Self.lerp(30, 8, turn)
        let crownSeated = tipped(reach: NativeBloubAccessoryFit.brimRadius) { pitch in
            standing(at: SIMD3(fit.hatSeat.x, fit.hatSeat.y, seatDepth), pitch: pitch, scale: Self.lerp(1, fit.hatScale, turn),
                     rise: Self.lerp(1, fit.hatRise, turn))
        }
        var crown = crownSeated
        let hatTop = crown.plane.ty + crown.normal.dy * NativeBloubAccessoryFit.crownHeight * crown.scale * crown.rise
            - NativeBloubAccessoryFit.crownRadius * crown.scale * abs(crown.plane.d)
        if hatTop < Self.viewTop { crown.plane.ty += Self.viewTop - hatTop }
        let peak = standing(at: SIMD3(fit.peakSeat.x, fit.peakSeat.y, seatDepth), pitch: Self.crownPitch, scale: fit.peakScale)
        let brim = tipped(reach: NativeBloubAccessoryFit.wideBrimRadius) { pitch in
            standing(at: SIMD3(fit.brimSeat.x, fit.brimSeat.y, seatDepth), pitch: pitch, scale: fit.brimScale)
        }
        let onBall = CGPoint(x: 0, y: -sin((Self.collarPitch + Self.centeredPitch) * .pi / 180) * 100)
        let seat = fit.tieSeat(under: 0)
        var collar = worn(at: CGPoint(x: Self.lerp(onBall.x, seat.x, turn), y: Self.lerp(onBall.y, seat.y, turn)),
                          scale: Self.lerp(1, fit.tieScale, turn), curvature: 1 - turn)
        func onBody(_ point: CGPoint) -> Bool {
            let local = CGPoint(x: (point.x - drift.dx) / 100, y: (point.y - drift.dy) / 100).applying(toContour)
            return hypot(local.x, local.y) <= NativeBloubGeometry.radiusAtAngle(pose.radii, atan2(local.y, local.x))
        }
        let tie = NativeBloubAccessoryFit.tieHalfSize
        let middleOnScreen = CGPoint(x: centre.at.x + drift.dx, y: centre.at.y + drift.dy)
        for _ in 0..<12 where turn > 0 {
            let corners = [CGPoint(x: -tie.width, y: -tie.height), CGPoint(x: tie.width, y: -tie.height),
                           CGPoint(x: -tie.width, y: tie.height), CGPoint(x: tie.width, y: tie.height)]
                .map { CGPoint(x: $0.x * collar.scale, y: $0.y * collar.scale).applying(collar.plane) }
            guard corners.contains(where: { !onBody($0) }) else { break }
            collar.plane.tx += (middleOnScreen.x - collar.plane.tx) * 0.06
            collar.plane.ty += (middleOnScreen.y - collar.plane.ty) * 0.06
        }
        let bodySlope = CGVector(
            dx: (toContour.a * basis.right.z + toContour.b * basis.down.z / Self.centeredVerticalScale) * turn,
            dy: (toContour.c * basis.right.z + toContour.d * basis.down.z / Self.centeredVerticalScale) * turn)
        let mounts = NativeBloubMounts(
            face: face, crown: crown, collar: collar, bodySlope: bodySlope,
            lensCentres: lensCentres, lensSize: lensSize,
            peak: peak, brim: brim,
            capDepth: {
                let usual = Self.lerp(36, fit.capDepth, turn)
                let up = hypot(crown.normal.dx, crown.normal.dy)
                guard up > 0.2, !brow.isEmpty else { return usual }
                let room = brow.map { -(($0.x - crown.plane.tx) * crown.normal.dx + ($0.y - crown.plane.ty) * crown.normal.dy) / up }.min() ?? usual
                return min(usual, max(4, room / max(crown.scale, 0.1) - 8))
            }(),
            neckDrop: Self.lerp(Self.sphereNeckDrop, fit.neckDrop, turn))
        let lower = single ? Self.faceDrop.single : 0
        let isLine = bodyStyle == .line
        let onFace = CGAffineTransform(scaleX: faceScale, y: faceScale).concatenating(face.plane)
        if let nose = FaceMarks.nose(noseStyle, at: CGPoint(x: 0, y: Self.faceDrop.nose + lower), unit: Self.faceUnit) {
            let drawn = isLine && noseStyle != .dot
                ? nose.nose.copy(strokingWithWidth: Self.lineNoseWeight, lineCap: .round, lineJoin: .round, miterLimit: 1) : nose.nose
            eyes.append(NativeBloubEye(path: drawn, transform: onFace, alpha: 1, paint: .nose))
            if let nostrils = nose.nostrils {
                eyes.append(NativeBloubEye(path: nostrils, transform: onFace, alpha: 1, paint: .nostrils))
            }
        }
        let snoutRoom = noseStyle == .snout ? Self.faceUnit * 0.14 : 0
        let shownMouth = mouthStyle.shown(for: mood)
        let mouthWeight = isLine ? Self.lineMouthWeight : Self.faceUnit * 0.15
        if let mouth = FaceMarks.mouth(shownMouth, at: CGPoint(x: 0, y: Self.faceDrop.mouth + lower + snoutRoom),
                                       width: Self.faceUnit * 1.1, weight: mouthWeight) {
            let drawn = isLine && (shownMouth == .round || shownMouth == .open)
                ? mouth.copy(strokingWithWidth: mouthWeight * 0.8, lineCap: .round, lineJoin: .round, miterLimit: 1) : mouth
            eyes.append(NativeBloubEye(path: drawn, transform: onFace, alpha: 1, paint: .mouth))
        }
        let arrived = previousShape == shape ? 1 : Self.clamp((now - shapeAt) / 0.45)
        let bodyMarks = NativeBloubGeometry.marks(for: shape).map { mark in
            NativeBloubEye(path: NativeBloubGeometry.markPath(mark.points, cx: life.driftX, cy: life.driftY, sy: life.breath,
                                                              projection: projection),
                           transform: .identity, alpha: arrived, paint: mark.mark == .panel ? .bodyPanel : .bodyShade)
        }
        let antennaGrown = shape == "robot" ? arrived : previousShape == "robot" ? pow(Self.clamp(1 - arrived * 3), 2) : 0
        let outline = NativeBloubGeometry.antenna(on: mounts.peak ?? mounts.crown, grown: antennaGrown).map { body.union($0) } ?? body
        let top = outline.boundingBoxOfPath.minY, room = -NativeAvatarLayout.silhouetteRadius
        if rise < 0, liftCap == nil, top < room {
            return self.pose(atTime: requestedTime, liftCap: rise + room - top)
        }
        var posed = NativeBloubFrame(bodyPath: outline, eyes: eyes, bodyAlpha: 1, mounts: mounts, bodyMarks: bodyMarks,
                                faceShade: NativeBloubGeometry.faceShade(for: shape) * arrived)
        posed.turn = CGVector(dx: sin(yawNow), dy: -sin(pitchNow))
        return posed
    }

    private struct Look: Equatable {
        var cover = EyeCover.open
        var follow = 1.0
        var sway = 0.0
        var body = ExpressionMotion.Body()
        var brows = [ExpressionMotion.Brow(), ExpressionMotion.Brow()]
        var link = ExpressionMotion.Link()

        func mixed(with other: Look, _ t: Double) -> Look {
            Look(cover: cover.mixed(with: other.cover, t), follow: follow + (other.follow - follow) * t,
                 sway: sway + (other.sway - sway) * t, body: body.mixed(with: other.body, t),
                 brows: zip(brows, other.brows).map { $0.mixed(with: $1, t) }, link: link.mixed(with: other.link, t))
        }    }

    private static let moodDuration = 0.3
    static let liftReach = 50.0

    private func lookOfMood(at now: Double) -> Look {
        guard let after = afterFlash, now >= after.at else { return easedLook(at: now) }
        if reduceMotion { return after.look }
        return easedLook(at: after.at).mixed(with: after.look, Self.easeOutQuint(Self.clamp((now - after.at) / Self.moodDuration)))
    }

    private func easedLook(at now: Double) -> Look {
        if reduceMotion { return moodTo }
        if let change = moodChange {
            return moodFrom.mixed(with: moodTo, Drowse.ease((now - moodChangedAt) / change.duration, startled: change.startled))
        }
        return moodFrom.mixed(with: moodTo, Self.easeOutQuint(Self.clamp((now - moodChangedAt) / Self.moodDuration)))
    }

    private func shapeAtTime(_ now: Double) -> (radii: [Double], contourTurn: Double) {
        let to = NativeBloubGeometry.radii(for: shape)
        let targetTurn = shape == "cercle" ? 0.0 : 1.0
        let progress = (now - shapeAt) / 0.45
        if progress >= 1 || previousShape == shape { return (to, targetTurn) }
        let from = NativeBloubGeometry.radii(for: previousShape)
        let t = Self.easeOutQuint(Self.clamp(progress))
        let sourceTurn = previousShape == "cercle" ? 0.0 : 1.0
        return (zip(from, to).map { Self.lerp($0, $1, t) }, Self.lerp(sourceTurn, targetTurn, t))
    }

    private static func glasses(for expression: String) -> (eye: CGSize, halfSpan: Double) {
        let rest = expressions[expression] ?? expressions["neutre"]!
        let boxes = rest.eyes.map { eye -> CGSize in
            let c = abs(cos(eye.tilt * .pi / 180)), s = abs(sin(eye.tilt * .pi / 180))
            return CGSize(width: (eye.width * c + eye.height * s) * 100, height: (eye.width * s + eye.height * c) * 100)
        }
        return (CGSize(width: boxes.map(\.width).max() ?? 0, height: boxes.map(\.height).max() ?? 0),
                sin(rest.split * .pi / 180) * 100)
    }

    private func glassesAtTime(_ now: Double) -> (eye: CGSize, halfSpan: Double) {
        let to = Self.glasses(for: restExpression)
        let progress = (now - restExpressionAt) / 0.45
        if progress >= 1 || previousRestExpression == restExpression { return to }
        let from = Self.glasses(for: previousRestExpression)
        let t = Self.easeOutQuint(Self.clamp(progress))
        return (CGSize(width: Self.lerp(from.eye.width, to.eye.width, t), height: Self.lerp(from.eye.height, to.eye.height, t)),
                Self.lerp(from.halfSpan, to.halfSpan, t))
    }

    private func accessoryFit(_ now: Double) -> NativeBloubAccessoryFit {
        let t = Self.easeOutQuint(Self.clamp((now - shapeAt) / 0.45))
        return .blend(.fit(for: previousShape), .fit(for: shape), t)
    }

    static let lookSettle = 0.05

    static func settled(_ elapsed: Double, in time: Double) -> Double {
        guard elapsed.isFinite, elapsed < time * 6 else { return 1 }
        return (1 - exp(-max(0, elapsed) / time)) / (1 - exp(-6))
    }

    private func lookAtTime(_ now: Double) -> BloubLook {
        let t = Self.settled(now - lookAt, in: Self.lookSettle)
        if t >= 1 { return look }
        return BloubLook(yaw: Self.lerp(previousLook.yaw, look.yaw, t), pitch: Self.lerp(previousLook.pitch, look.pitch, t),
                         mix: Self.lerp(previousLook.mix, look.mix, t), spin: Self.lerp(previousLook.spin, look.spin, t),
                         wander: Self.lerp(previousLook.wander, look.wander, t))
    }

    private func restingPose(_ now: Double) -> BloubPose {
        let contour = shapeAtTime(now)
        var gaze = neutralExpression.gaze
        if style == .watchU {
            gaze.roll *= sqrt(Self.trackingDistanceSquared(lookAtTime(now)))
        }
        return BloubPose(radii: contour.radii, contourTurn: contour.contourTurn,
                         gaze: gaze, split: neutralExpression.split, eyes: neutralExpression.eyes)
    }

    private func eyeOffset(_ now: Double) -> CGPoint {
        let from = NativeBloubEyeFit.offset(shape: previousShape)
        let to = NativeBloubEyeFit.offset(shape: shape)
        let t = Self.easeOutQuint(Self.clamp((now - shapeAt) / 0.45))
        return CGPoint(x: Self.lerp(from.x, to.x, t), y: Self.lerp(from.y, to.y, t))
    }

    private static func blendHead(_ a: BloubHead, _ b: BloubHead, _ t: Double) -> BloubHead {
        BloubHead(yaw: lerp(a.yaw, b.yaw, t), pitch: lerp(a.pitch, b.pitch, t), roll: lerp(a.roll, b.roll, t))
    }
    private static func blendEyes(_ a: [BloubEyeConfig], _ b: [BloubEyeConfig], _ t: Double) -> [BloubEyeConfig] {
        zip(a,b).map { a,b in
            BloubEyeConfig(width: lerp(a.width,b.width,t), height: lerp(a.height,b.height,t),
                           tilt: lerp(a.tilt,b.tilt,t), open: lerp(a.open,b.open,t))
        }
    }
    private static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }

    private static func trackingDistanceSquared(_ look: BloubLook) -> Double {
        let horizontal = look.yaw / trackingYaw
        let vertical = (look.pitch - centeredPitch) / trackingPitch
        return clamp(horizontal * horizontal + vertical * vertical)
    }
    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b-a)*t }
    private static func easeOutQuint(_ t: Double) -> Double { 1 - pow(1-t,5) }
    private static func r2(_ value: Double) -> Double { floor(value*100+0.5)/100 }

    private struct ProjectedEye {
        let x: Double, y: Double, a: Double, b: Double, c: Double, d: Double, depth: Double
    }
    private struct HeadBasis {
        private(set) var forward = SIMD3<Double>(0, 0, 1)
        private(set) var right = SIMD3<Double>(1, 0, 0)
        private(set) var down = SIMD3<Double>(0, 1, 0)

        init(gaze: BloubHead) {
            (forward, right) = Self.spin(forward, right, gaze.yaw * .pi / 180)
            (down, forward) = Self.spin(down, forward, gaze.pitch * .pi / 180)
            (right, down) = Self.spin(right, down, gaze.roll * .pi / 180)
        }

        func eyePoses(split: Double) -> [ProjectedEye] {
            [-1.0, 1.0].map { side in
                let (eyeForward, eyeRight) = Self.spin(forward, right, split * side * .pi / 180)
                return ProjectedEye(x: eyeForward.x * 100, y: eyeForward.y * 100,
                                    a: eyeRight.x, b: eyeRight.y, c: down.x, d: down.y, depth: eyeForward.z)
            }
        }

        func anchor(pitch: Double) -> (normal: SIMD3<Double>, down: SIMD3<Double>) {
            let (tangent, normal) = Self.spin(down, forward, pitch * .pi / 180)
            return (normal, tangent)
        }

        private static func spin(_ u: SIMD3<Double>, _ v: SIMD3<Double>, _ angle: Double) -> (SIMD3<Double>, SIMD3<Double>) {
            let c = cos(angle), s = sin(angle)
            return (u * c + v * s, v * c - u * s)
        }
    }

    static func noise(_ t: Double, _ period: Double, _ seed: Double) -> Double {
        let p=t/period * .pi*2
        return 0.55*sin(p+seed)+0.3*sin(2*p+seed*1.7+1.1)+0.15*sin(3*p+seed*2.3+2.4)
    }
    static let blinkTimes: [Double] = {
        var seed: UInt32 = 0x5eed
        func random() -> Double {
            seed = seed &+ 0x6d2b79f5
            var t = (seed ^ (seed >> 15)) &* (1 | seed)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Double(t ^ (t >> 14)) / 4_294_967_296
        }
        var times: [Double]=[], time=1.4
        while time<900 {
            times.append(time)
            time += 1.9+random()*2.7
            if random()<0.18 { times.append(time); time += 0.24 }
        }
        return times
    }()

    static let blinkDuration = Blink.duration

    static func blinkLid(since: Double) -> Double { 1 - Blink.closed(since: since) }

    static func liveliness(atTime time: Double, wander: Double = 1, blinkStretch: Double = 1,
                           breath: BreathCount? = nil) -> NativeBloubLiveliness {
        let t=(time.truncatingRemainder(dividingBy:900)+900).truncatingRemainder(dividingBy:900)
        let stretch = max(1, blinkStretch.isFinite ? blinkStretch : 1)
        var lid=1.0
        for start in blinkTimes {
            if t<start { break }
            if t-start < blinkDuration * stretch { lid=min(lid, blinkLid(since:(t-start) / stretch)) }
        }
        return NativeBloubLiveliness(
            dYaw:(noise(time,11.3,0.4)*5.5+noise(time,3.7,2.1)*1.6)*wander,
            dPitch:(noise(time,9.1,1.3)*4.2+noise(time,4.3,0.7)*1.3)*wander,
            dRoll:noise(time,13.7,3.2)*2.2*wander, lid:lid,
            driftX:noise(time,7.9,1.9)*0.006, driftY:noise(time,5.3,0.3)*0.007,
            breath:1+(breath?.value(at: time) ?? sin(time/3.4 * .pi*2))*0.005)
    }

    private static let expressions: [String:BloubExpression] = {
        func pair(_ w:Double,_ h:Double,_ tilt:Double=0,_ open:Double=1)->[BloubEyeConfig] {
            [BloubEyeConfig(width:w,height:h,tilt:tilt,open:open),BloubEyeConfig(width:w,height:h,tilt:-tilt,open:open)]
        }
        func item(_ id:String,_ yaw:Double,_ pitch:Double,_ roll:Double,_ split:Double,_ eyes:[BloubEyeConfig])->BloubExpression {
            BloubExpression(id:id,gaze:BloubHead(yaw:yaw,pitch:pitch,roll:roll),split:split,eyes:eyes)
        }
        let all: [BloubExpression] = [
            item("neutre",28.49,28.62,-13,15.46,pair(0.186,0.412))
        ]
        return Dictionary(uniqueKeysWithValues:all.map { ($0.id,$0) })
    }()
}
