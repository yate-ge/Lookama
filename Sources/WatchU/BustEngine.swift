import CoreGraphics
import Foundation

struct BustEye: Equatable {
    var center: CGPoint
    var radii: CGSize
}

struct BustKeyPose {
    let yaw: Double
    let front: [CGPoint]
    let back: [CGPoint]
    let nearEye: BustEye
    let farEye: BustEye
    let nearPupil: CGSize
    let farPupil: CGSize
    let mouthStart: CGPoint
    let mouthWidth: Double
    let bellyCenter: CGPoint
    let bellyRadii: CGSize
    let collar: CGPoint
}

struct BustShape: Equatable {
    var right: [CGPoint]
    var left: [CGPoint]
    var leftEye: BustEye
    var rightEye: BustEye
    var leftPupil: CGSize
    var rightPupil: CGSize
    var mouthStart: CGPoint
    var mouthWidth: Double
    var bellyCenter: CGPoint
    var bellyRadii: CGSize
    var collar: CGPoint
    var weights = BustShape.headWeights

    static let headWeights: [Double] = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.5, 0.5, 0.5, 0, 0, 0, 0, 0]

    func mixed(with other: BustShape, _ t: Double) -> BustShape {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: mix(a.x, b.x), y: mix(a.y, b.y)) }
        func mix(_ a: CGSize, _ b: CGSize) -> CGSize { CGSize(width: mix(a.width, b.width), height: mix(a.height, b.height)) }
        func mix(_ a: BustEye, _ b: BustEye) -> BustEye { BustEye(center: mix(a.center, b.center), radii: mix(a.radii, b.radii)) }
        return BustShape(right: zip(right, other.right).map(mix), left: zip(left, other.left).map(mix),
                         leftEye: mix(leftEye, other.leftEye), rightEye: mix(rightEye, other.rightEye),
                         leftPupil: mix(leftPupil, other.leftPupil), rightPupil: mix(rightPupil, other.rightPupil),
                         mouthStart: mix(mouthStart, other.mouthStart), mouthWidth: mix(mouthWidth, other.mouthWidth),
                         bellyCenter: mix(bellyCenter, other.bellyCenter), bellyRadii: mix(bellyRadii, other.bellyRadii),
                         collar: mix(collar, other.collar), weights: weights)
    }

    func wearing(headOf head: BustShape) -> BustShape {
        func side(_ body: [CGPoint], _ head: [CGPoint]) -> [CGPoint] {
            body.indices.map { index in
                let weight = weights[index]
                return CGPoint(x: body[index].x + (head[index].x - body[index].x) * weight,
                               y: body[index].y + (head[index].y - body[index].y) * weight)
            }
        }
        var shape = head
        shape.right = side(right, head.right)
        shape.left = side(left, head.left)
        shape.bellyCenter = bellyCenter
        shape.bellyRadii = bellyRadii
        shape.collar = CGPoint(x: (collar.x + head.collar.x) / 2, y: (collar.y + head.collar.y) / 2)
        return shape
    }

    var extent: CGRect {
        var box = CGRect.null
        for point in right + left { box = box.union(CGRect(origin: point, size: .zero)) }
        for eye in [leftEye, rightEye] {
            box = box.union(CGRect(x: eye.center.x - eye.radii.width, y: eye.center.y - eye.radii.height,
                                   width: eye.radii.width * 2, height: eye.radii.height * 2))
        }
        return box
    }
}

struct BustCharacter {
    let id: String
    let poses: [BustKeyPose]
    let artBottom: Double
    let headWidth: Double
    var browDrop = 0.0
    var browInset = 0.0
    var browScale = 1.0
    var headWeights = BustShape.headWeights
    var centre = BustCharacter.headCentre
    var stageScale = 1.0
    var ownMouth = true
    var eyeShape = EyeShape.round
    var bodyColor = "#F6B92B"
    var eyeColor = "#6DB33F"

    var nameKey: String { "appearance.figure.\(id)" }

    static let maxYaw = 60.0
    static let headCentre = 84.0
    var toStage: CGAffineTransform {
        CGAffineTransform(translationX: 0, y: -centre).concatenating(CGAffineTransform(scaleX: stageScale, y: stageScale))
    }
    var tilePlacement: AvatarPlacement {
        AvatarPlacement(scale: 1.5 * Self.naiwa.headWidth / (headWidth * stageScale), position: AvatarPosition(x: 0, y: 0.3))
    }
    static let all = [naiwa, marshmallow]
    static func named(_ id: String?) -> BustCharacter { all.first { $0.id == id } ?? naiwa }
    static let facings: [Double] = [-35, 0, 35]
    static let retiredFacings: [Double] = [-60, 60]

    static func facing(_ saved: Double?) -> Double {
        guard let saved else { return 0 }
        if facings.contains(saved) { return saved }
        if retiredFacings.contains(saved) { return saved < 0 ? facings.first! : facings.last! }
        return 0
    }

    func shape(yaw: Double) -> BustShape {
        let angle = min(Self.maxYaw, abs(yaw.isFinite ? yaw : 0))
        let upper = poses.firstIndex { $0.yaw >= angle } ?? poses.count - 1
        let lower = max(0, upper - 1)
        let from = poses[lower], to = poses[upper]
        let t = to.yaw > from.yaw ? (angle - from.yaw) / (to.yaw - from.yaw) : 0
        let facingRight = onScreen(from).mixed(with: onScreen(to), t)
        return yaw < 0 ? Self.mirrored(facingRight) : facingRight
    }

    private func onScreen(_ pose: BustKeyPose) -> BustShape {
        BustShape(right: pose.front, left: pose.back, leftEye: pose.nearEye, rightEye: pose.farEye,
                  leftPupil: pose.nearPupil, rightPupil: pose.farPupil, mouthStart: pose.mouthStart,
                  mouthWidth: pose.mouthWidth, bellyCenter: pose.bellyCenter, bellyRadii: pose.bellyRadii,
                  collar: pose.collar, weights: headWeights)
    }

    private static func mirrored(_ shape: BustShape) -> BustShape {
        func flip(_ point: CGPoint) -> CGPoint { CGPoint(x: -point.x, y: point.y) }
        func flip(_ eye: BustEye) -> BustEye { BustEye(center: flip(eye.center), radii: eye.radii) }
        return BustShape(right: shape.left.map(flip), left: shape.right.map(flip),
                         leftEye: flip(shape.rightEye), rightEye: flip(shape.leftEye),
                         leftPupil: shape.rightPupil, rightPupil: shape.leftPupil,
                         mouthStart: CGPoint(x: -(shape.mouthStart.x + shape.mouthWidth), y: shape.mouthStart.y),
                         mouthWidth: shape.mouthWidth, bellyCenter: flip(shape.bellyCenter),
                         bellyRadii: shape.bellyRadii, collar: flip(shape.collar),
                         weights: shape.weights)
    }

    func extent(facing: Double) -> CGRect {
        let body = shape(yaw: facing)
        var box = CGRect.null
        for turn in [-BustEngine.headTurn, 0, BustEngine.headTurn] {
            let yaw = max(-Self.maxYaw, min(Self.maxYaw, facing + turn))
            box = box.union(body.wearing(headOf: shape(yaw: yaw)).extent)
        }
        box = box.insetBy(dx: -BustEngine.breathReach, dy: -BustEngine.hopHeight)
        return CGRect(x: box.minX, y: box.minY, width: box.width, height: artBottom - box.minY)
    }

    private static func points(_ values: [Double]) -> [CGPoint] {
        stride(from: 0, to: values.count, by: 2).map { CGPoint(x: values[$0], y: values[$0 + 1]) }
    }

    static let naiwa = BustCharacter(id: "naiwa", poses: [
        BustKeyPose(yaw: 0,
                    front: points([0, 0, 36, 0, 62.7, 15.4, 77.8, 38.5, 82.5, 45.6, 86, 53.4, 88.4, 61.7, 90.8, 70, 92, 78.9, 92, 88,
                                   92, 101, 93.5, 115, 98, 128, 103, 142.5, 124, 162, 150, 188, 198, 236, 214, 310, 210, 410]),
                    back: points([0, 0, -36, 0, -62.7, 15.4, -77.8, 38.5, -82.5, 45.6, -86, 53.4, -88.4, 61.7, -90.8, 70, -92, 78.9, -92, 88,
                                  -92, 101, -93.5, 115, -98, 128, -103, 142.5, -124, 162, -150, 188, -198, 236, -214, 310, -210, 410]),
                    nearEye: BustEye(center: CGPoint(x: -50, y: 68), radii: CGSize(width: 26, height: 26)),
                    farEye: BustEye(center: CGPoint(x: 50, y: 68), radii: CGSize(width: 26, height: 26)),
                    nearPupil: CGSize(width: 11, height: 11), farPupil: CGSize(width: 11, height: 11),
                    mouthStart: CGPoint(x: -23, y: 110), mouthWidth: 46,
                    bellyCenter: CGPoint(x: 0, y: 452), bellyRadii: CGSize(width: 176, height: 200),
                    collar: CGPoint(x: 0, y: 196)),
        BustKeyPose(yaw: 35,
                    front: points([4, 0, 50, 0, 86, 24, 98, 60, 102.5, 73.5, 104, 86, 104, 98, 104, 108, 102, 116, 99, 124,
                                   96, 132, 92, 140, 92, 150, 92, 174, 112, 204, 136, 240, 166, 285, 216, 340, 212, 430]),
                    back: points([4, 0, -31, 0, -58.5, 15.4, -75.5, 39, -80.7, 46.4, -85, 54.5, -88, 63.2, -91, 72, -92.8, 81.3, -93.4, 91,
                                  -94.6, 104, -97.3, 116.2, -101.2, 128.6, -108.5, 151, -119.5, 173, -131, 199, -158, 261, -166, 334, -166, 430]),
                    nearEye: BustEye(center: CGPoint(x: -6, y: 68), radii: CGSize(width: 26, height: 26)),
                    farEye: BustEye(center: CGPoint(x: 72, y: 68), radii: CGSize(width: 18, height: 24)),
                    nearPupil: CGSize(width: 11, height: 11), farPupil: CGSize(width: 8, height: 10.5),
                    mouthStart: CGPoint(x: 22, y: 110), mouthWidth: 40,
                    bellyCenter: CGPoint(x: 76, y: 458), bellyRadii: CGSize(width: 136, height: 200),
                    collar: CGPoint(x: 44, y: 188)),
        BustKeyPose(yaw: 60,
                    front: points([4, 0, 48, 0, 78, 18, 91, 44, 95.5, 54, 99.5, 68, 100, 83, 100.4, 93, 99.5, 103, 96.5, 113,
                                   93.2, 124, 82, 141, 79, 166, 77, 183, 81, 226, 96, 262, 112, 298, 196, 350, 196, 430]),
                    back: points([4, 0, -29.5, 0, -57.6, 15.4, -75.1, 39.5, -80.4, 46.8, -84.8, 55, -88, 63.9, -91.2, 72.7, -93.2, 82.1, -94, 92,
                                  -95.4, 105.3, -98.5, 118.1, -102.5, 130.9, -109.9, 154.8, -120.2, 178.7, -128, 206, -146, 270, -150, 340, -150, 430]),
                    nearEye: BustEye(center: CGPoint(x: 26, y: 68), radii: CGSize(width: 26, height: 26)),
                    farEye: BustEye(center: CGPoint(x: 85, y: 68), radii: CGSize(width: 10, height: 22)),
                    nearPupil: CGSize(width: 11, height: 11), farPupil: CGSize(width: 4.8, height: 9.5),
                    mouthStart: CGPoint(x: 47, y: 110), mouthWidth: 36,
                    bellyCenter: CGPoint(x: 124, y: 466), bellyRadii: CGSize(width: 96, height: 198),
                    collar: CGPoint(x: 56, y: 188))
    ], artBottom: 420, headWidth: 184, browDrop: 2.5, browInset: 0.42, browScale: 0.82)

    static let marshmallow: BustCharacter = {
        func side(_ x: Double, lean: Double) -> [CGPoint] {
            let head: [Double] = [0, 0, 46.4, 0, 84, 27.8, 84, 62,
                                  84, 82, 70.8, 100.9, 48.7, 112.5]
            let body: [Double] = [76.9, 120.5, 96.7, 140.2, 110.2, 166.1,
                                  131.3, 207.4, 137.9, 254.9, 143.2, 300.1,
                                  149.1, 350.7, 151.5, 399.3, 150.3, 450,
                                  148.9, 507.2, 146.8, 562.5, 141.6, 620.1]
            return points(head).map { CGPoint(x: $0.x * x + lean, y: $0.y) } + points(body).map { CGPoint(x: $0.x * x, y: $0.y) }
        }
        func eyes(_ yaw: Double, lean: Double) -> (near: BustEye, far: BustEye) {
            let ball = 76.0, apart = asin(30 / ball), turn = yaw * .pi / 180
            func at(_ angle: Double) -> BustEye {
                BustEye(center: CGPoint(x: lean + ball * sin(angle), y: 64), radii: CGSize(width: 18 * cos(angle), height: 18))
            }
            return (at(turn - apart), at(turn + apart))
        }
        func pose(_ yaw: Double, lean: Double, mouth: Double, mouthWidth: Double) -> BustKeyPose {
            let (near, far) = eyes(yaw, lean: lean)
            return BustKeyPose(yaw: yaw, front: side(1, lean: lean), back: side(-1, lean: lean), nearEye: near, farEye: far,
                        nearPupil: CGSize(width: 8 * near.radii.width / 18, height: 8),
                        farPupil: CGSize(width: 8 * far.radii.width / 18, height: 8),
                        mouthStart: CGPoint(x: mouth - mouthWidth / 2, y: 94), mouthWidth: mouthWidth,
                        bellyCenter: CGPoint(x: 0, y: 400), bellyRadii: .zero,
                        collar: CGPoint(x: lean, y: 124))
        }
        return BustCharacter(id: "marshmallow", poses: [
            pose(0, lean: 0, mouth: 0, mouthWidth: 40),
            pose(35, lean: 5, mouth: 46, mouthWidth: 34),
            pose(60, lean: 8, mouth: 58, mouthWidth: 22)
        ], artBottom: 600, headWidth: 168,
           headWeights: Array(repeating: 1, count: 7) + Array(repeating: 0, count: 12),
           centre: 62, stageScale: 184.0 / 168.0, ownMouth: false, eyeShape: .linked,
           bodyColor: "#F5F2EC", eyeColor: "#2B2A33")
    }()
}

struct BustFrame {
    let body: CGPath
    let belly: CGPath
    let eyes: [CGPath]
    let pupils: [CGPath]
    var marks: [CGPath] = []
    var nose: CGPath?
    var nostrils: CGPath?
    let mouth: CGPath
    let crown: CGPoint
    let face: CGPoint
    let collar: CGPoint
    let eyeCentres: [CGPoint]
    var eyeRadii: [CGSize] = []
    let headYaw: Double
    var character = BustCharacter.naiwa.id
    var facing = 0.0
}

final class BustEngine {
    static let headTurn = 18.0
    static let gazeAngle = 75.0
    static let pupilAngle = 40.0
    static let headSettle = 0.14
    static let pupilSettle = 0.03
    static let moodDuration = 0.25
    static let featureLift = 5.0
    static let hopHeight = 8.0
    static let liftReach = 100.0
    static let breathReach = 4.0
    static let floor = 1400.0

    var reduceMotion = false
    var blinkAt = -10.0

    private var character = BustCharacter.naiwa
    private var facing = 0.0
    private var gaze = CGPoint.zero
    private var headFrom = 0.0
    private var headTo = 0.0
    private var headAt = -10.0
    private var lookFrom = CGPoint.zero
    private var lookTo = CGPoint.zero
    private var lookAt = -10.0
    private var mood = Mood.relaxed
    private var moodTo = EyeExpression.relaxed
    private var moodIntensity = 1.0
    private var detail = ExpressionDetail()
    var blinkStretch: Double { Drowse.blinkStretch(drowsiness: detail.drowsiness, drowsyFace: moodTo == .drowsy) }
    private var response = ExpressionResponse()
    private var moodFrom = Mood.relaxed
    private var moodAt = -10.0
    private var moodChangedAt = -10.0
    private var moodChange: (duration: Double, startled: Bool)?
    private var afterFlash: (mood: Mood, at: Double)?
    private var breath = BreathCount()
    private var leftDizzyAt = -10.0
    private var primed = false
    private var eyeStyle = AvatarEyes()
    private var noseStyle = NoseStyle.none
    private var mouthStyle: MouthStyle?

    func update(facing requested: Double, gaze requestedGaze: CGPoint, expression: EyeExpression,
                eyes: AvatarEyes = AvatarEyes(), nose: NoseStyle = .none, mouth: MouthStyle? = nil, character requestedCharacter: BustCharacter = .naiwa,
                detail requestedDetail: ExpressionDetail = ExpressionDetail(), atTime now: Double) {
        guard now.isFinite else { return }
        character = requestedCharacter
        eyeStyle = eyes
        noseStyle = nose
        mouthStyle = mouth
        let nextFacing = max(-BustCharacter.maxYaw, min(BustCharacter.maxYaw, requested.isFinite ? requested : 0))
        let nextGaze = CGPoint(x: requestedGaze.x.isFinite ? max(-1, min(1, requestedGaze.x)) : 0,
                               y: requestedGaze.y.isFinite ? max(-1, min(1, requestedGaze.y)) : 0)
        let intensity = min(1, max(0, requestedDetail.intensity.isFinite ? requestedDetail.intensity : 1))
        let shape = eyes.shape ?? requestedCharacter.eyeShape
        if let after = afterFlash, now >= after.at {
            moodFrom = easedMood(after.at)
            mood = after.mood
            moodChangedAt = after.at
            moodChange = nil
            afterFlash = nil
        }
        let entered = expression != moodTo || !primed ? now : moodAt
        let shown = ExpressionMotion.flashesWide(expression, variant: requestedDetail.variant, since: now - entered) ? .wide : expression
        var next = Mood(shown, intensity: intensity, shape: shape)
        if let s = Drowse.blend(expression, intensity: intensity, drowsiness: requestedDetail.drowsiness) {
            next = Mood(.relaxed, shape: shape).mixed(with: Mood(.drowsy, intensity: Drowse.drowsyFrom, shape: shape), s)
        }
        if expression != moodTo || !primed {
            if primed, moodTo == .dizzy { leftDizzyAt = now }
            moodFrom = primed ? moodAtTime(now) : next
            moodAt = primed ? now : -10
            moodChangedAt = primed ? now : -10
            moodChange = primed ? Drowse.change(from: moodTo, to: expression) : nil
            moodTo = expression
            moodIntensity = intensity
            mood = next
            afterFlash = shown != expression ? (Mood(expression, intensity: intensity, shape: shape), now + ExpressionMotion.flash) : nil
        } else if next != mood {
            if let change = moodChange, now - moodChangedAt < change.duration {
                mood = next
            } else {
                moodFrom = moodAtTime(now)
                moodChangedAt = now
                moodChange = nil
                mood = next
            }
            moodIntensity = intensity
        }
        if afterFlash != nil, shown != expression { afterFlash?.mood = Mood(expression, intensity: intensity, shape: shape) }
        breath.note(drowsiness: requestedDetail.drowsiness, at: now)
        detail = requestedDetail
        response.note(expression, intensity: intensity, at: now)
        let headTarget = Self.headYaw(facing: nextFacing, gazeX: nextGaze.x)
        let lookTarget = nextGaze
        if !primed {
            headFrom = headTarget; headTo = headTarget
            lookFrom = lookTarget; lookTo = lookTarget
        } else {
            if abs(headTarget - headTo) > 0.01 {
                headFrom = headYawAtTime(now); headTo = headTarget; headAt = now
            }
            if abs(lookTarget.x - lookTo.x) > 0.001 || abs(lookTarget.y - lookTo.y) > 0.001 {
                lookFrom = lookAtTime(now); lookTo = lookTarget; lookAt = now
            }
        }
        facing = nextFacing
        gaze = nextGaze
        primed = true
    }

    static func headYaw(facing: Double, gazeX: Double) -> Double {
        max(-BustCharacter.maxYaw, min(BustCharacter.maxYaw, facing + gazeX * headTurn))
    }

    static let pupillessSlide = CGVector(dx: 0.3, dy: 0.2)

    static func pupilLook(gaze: CGPoint, headYaw: Double) -> CGPoint {
        CGPoint(x: max(-1, min(1, (gaze.x * gazeAngle - headYaw) / pupilAngle)), y: gaze.y)
    }

    func frame(atTime requested: Double) -> BustFrame {
        let now = requested.isFinite ? requested : 0
        let motion = reduceMotion ? 0.0 : 1.0
        let mood = moodAtTime(now)
        let stretch = Drowse.blinkStretch(drowsiness: detail.drowsiness, drowsyFace: moodTo == .drowsy)
        let life = NativeBloubEngine.liveliness(atTime: now, wander: 0, blinkStretch: stretch, breath: breath)
        let breath = (life.breath - 1) / 0.005 * motion * mood.breath

        var yaw = facing + (headYawAtTime(now) - facing) * mood.follow
        yaw = max(-BustCharacter.maxYaw, min(BustCharacter.maxYaw, yaw))
        let steady = yaw
        yaw += mood.body.turn
        let boost = moodTo == .dizzy ? response.swayBoost(now) : 1
        yaw += mood.sway * boost * 6 * sin((now - moodAt) * .pi * 4) * motion
        if moodTo == .annoyed { yaw += 4 * response.shakeOffset(now) * motion }
        let shakeOff = ExpressionMotion.shakingOff(since: now - leftDizzyAt)
        if let shake = shakeOff { yaw += 6 * shake.turn * motion }
        yaw = max(-BustCharacter.maxYaw, min(BustCharacter.maxYaw, yaw))
        var shape = character.shape(yaw: facing).wearing(headOf: character.shape(yaw: yaw))
        if abs(yaw - steady) > 0.001 {
            let still = character.shape(yaw: facing).wearing(headOf: character.shape(yaw: steady))
            shape.leftEye.radii = still.leftEye.radii
            shape.rightEye.radii = still.rightEye.radii
            shape.leftPupil = still.leftPupil
            shape.rightPupil = still.rightPupil
        }

        let sinceMood = now - moodAt
        let intensity = max(0, min(1, detail.intensity.isFinite ? detail.intensity : 1))
        var moved = mood.body + ExpressionMotion.entering(moodTo, variant: detail.variant, intensity: intensity, since: sinceMood)
            .mixed(with: .still, 1 - motion)
        moved.tilt += ExpressionMotion.dizzyTilt(time: sinceMood, intensity: intensity) * mood.spin * motion
        let headShift = mood.drop + moved.lift * Self.liftReach - breath * 1.5
        let axis = (shape.right.last!.x + shape.left.last!.x) / 2
        let neck = CGPoint(x: axis, y: shape.collar.y)
        let lean = moved.tilt * .pi / 180
        func leaned(_ point: CGPoint, _ weight: Double) -> CGPoint {
            guard abs(lean) > 1e-6 else { return point }
            let a = lean * weight, dx = point.x - neck.x, dy = point.y - neck.y
            return CGPoint(x: neck.x + dx * cos(a) - dy * sin(a), y: neck.y + dx * sin(a) + dy * cos(a))
        }
        func settle(_ points: [CGPoint]) -> [CGPoint] {
            points.indices.map { index in
                let weight = shape.weights[index]
                let point = points[index]
                return leaned(CGPoint(x: point.x + (point.x - axis) * (1 - weight) * breath * 0.012,
                                      y: point.y + headShift * weight), weight)
            }
        }
        shape.right = settle(shape.right)
        shape.left = settle(shape.left)
        let featureShift = headShift + gaze.y * Self.featureLift * mood.follow
        shape.leftEye.center = leaned(CGPoint(x: shape.leftEye.center.x, y: shape.leftEye.center.y + featureShift), 1)
        shape.rightEye.center = leaned(CGPoint(x: shape.rightEye.center.x, y: shape.rightEye.center.y + featureShift), 1)
        shape.mouthStart = leaned(CGPoint(x: shape.mouthStart.x, y: shape.mouthStart.y + featureShift), 1)
        shape.collar.y += headShift / 2
        if mood.spin > 0.001 {
            let reach = motion * mood.spin
            shape.leftEye.center.y += ExpressionMotion.dizzyRise(side: -1, time: sinceMood, intensity: intensity) * shape.leftEye.radii.height * 2 * reach
            shape.rightEye.center.y += ExpressionMotion.dizzyRise(side: 1, time: sinceMood, intensity: intensity) * shape.rightEye.radii.height * 2 * reach
        }

        let body = Self.outline(shape)
        var bellyPath = CGPath(ellipseIn: CGRect(x: shape.bellyCenter.x - shape.bellyRadii.width,
                                                 y: shape.bellyCenter.y - shape.bellyRadii.height,
                                                 width: shape.bellyRadii.width * 2, height: shape.bellyRadii.height * 2),
                               transform: nil)
        bellyPath = bellyPath.intersection(body)

        let look = Self.pupilLook(gaze: lookAtTime(now), headYaw: headYawAtTime(now))
        let lid = min(life.lid, NativeBloubEngine.blinkLid(since: (now - blinkAt) / stretch))
        var closed = 1 - max(0, min(1, lid))
        if moodTo == .bored { closed = max(closed, response.slowBlinkClosed(now)) }
        closed = max(closed, ExpressionMotion.lidsClosed(moodTo, variant: detail.variant, since: sinceMood) * motion, shakeOff?.closed ?? 0)
        let cover = mood.cover.blinking(closed)
        var eyes: [CGPath] = []
        var pupils: [CGPath] = []
        var marks: [CGPath] = []
        let eyeShape = eyeStyle.shape ?? character.eyeShape
        var pairs = [(shape.leftEye, shape.leftPupil, -1.0), (shape.rightEye, shape.rightPupil, 1.0)]
        if eyeStyle.isSingle {
            let grow = AvatarEyes.singleScale / 2
            pairs = [(BustEye(center: CGPoint(x: (shape.leftEye.center.x + shape.rightEye.center.x) / 2,
                                              y: (shape.leftEye.center.y + shape.rightEye.center.y) / 2),
                              radii: CGSize(width: (shape.leftEye.radii.width + shape.rightEye.radii.width) * grow,
                                            height: (shape.leftEye.radii.height + shape.rightEye.radii.height) * grow)),
                      CGSize(width: (shape.leftPupil.width + shape.rightPupil.width) * grow,
                             height: (shape.leftPupil.height + shape.rightPupil.height) * grow), 0)]
        }
        let showsPupils = eyeStyle.pupils != false && eyeShape.holdsPupil
        var linkEnds: [(at: CGPoint, unit: Double)] = []
        func placed(_ rest: BustEye) -> BustEye {
            let slide = showsPupils ? CGPoint.zero : CGPoint(x: look.x * rest.radii.width * Self.pupillessSlide.dx,
                                                             y: look.y * rest.radii.height * Self.pupillessSlide.dy)
            return BustEye(center: CGPoint(x: rest.center.x + slide.x, y: rest.center.y + slide.y), radii: rest.radii)
        }
        var grown = cover.scale
        if grown > 1 {
            grown = EyeRoom.scale(wanted: grown, eyes: pairs.map { pair in
                let eye = placed(pair.0)
                return EyeRoom.eye(eyeShape, in: CGRect(x: eye.center.x - eye.radii.width, y: eye.center.y - eye.radii.height,
                                                         width: eye.radii.width * 2, height: eye.radii.height * 2))
            }, outline: body)
        }
        for (index, pair) in pairs.enumerated() {
            let (rest, pupil, side) = pair
            let eye = placed(rest)
            let rx = eye.radii.width * grown
            let ry = eye.radii.height * grown
            if side != 0, eyeShape.linksEyes {
                let drop = cover.linkHold(shape: eyeShape).drop * ry * 2
                linkEnds.append((CGPoint(x: eye.center.x, y: eye.center.y + drop), ry * 2))
            }
            let box = CGRect(x: eye.center.x - rx, y: eye.center.y - ry, width: rx * 2, height: ry * 2)
            let cover = cover.turning(at: sinceMood, by: mood.spin > 0.001 ? motion * mood.spin : 0)
            let covered = eyeShape.extent(in: box, raise: cover.raise)
            if let brows = eyeStyle.brows {
                var browPose = side < 0 ? mood.brows[0] : side > 0 ? mood.brows[1] : mood.brows[0].mixed(with: mood.brows[1], 0.5)
                if character.browScale < 1 { browPose.lift = min(browPose.lift, Self.mostBrowLift) }
                let seat = cover.browSeat(over: covered).insetBy(dx: covered.width * (1 - character.browScale) / 3, dy: 0)
                    .offsetBy(dx: -side * rx * character.browInset, dy: character.browDrop)
                let brow = EyeMarks.brow(brows, eye: seat, side: side, unit: ry * 2 * character.browScale, pose: browPose)
                marks.append(Self.kept(Self.browInside(brow, toward: (shape.leftEye.center.x + shape.rightEye.center.x) / 2, body: body), inside: body))
            }
            if let lashes = eyeStyle.shownLashes, cover.lid < 0.1, cover.cheek < 0.1 {
                marks.append(Self.kept(EyeMarks.lashes(lashes, eye: covered, side: side, unit: ry * 2), inside: body))
            }
            guard let cut = cover.cut(eyeShape.path(in: box, raise: cover.raise), extent: covered, side: side) else { continue }
            let path = Self.kept(cut, inside: body)
            eyes.append(path)
            guard mood.sleep < 0.5, (cover.pupilFit?.cheek ?? cover.cheek) < EyeCover.pupilCheek, cover.lid < 0.75,
                  showsPupils else { continue }
            var at = look
            if mood.spin > 0.001 {
                let roll = ExpressionMotion.dizzyPupils(time: sinceMood * motion, intensity: intensity)
                at = CGPoint(x: look.x + (roll.x - look.x) * mood.spin, y: look.y + (roll.y - look.y) * mood.spin)
            }
            var pw = pupil.width * grown * cover.pupil, ph = pupil.height * grown * cover.pupil
            var centre = CGPoint(x: eye.center.x + at.x * max(0, rx - pw) * 0.9,
                                 y: eye.center.y + at.y * max(0, ry - ph) * 0.7 - ry * 0.08 + ry * 2 * eyeShape.pupilDrop)
            if cover.narrowsPupil {
                guard let fitted = cover.fitPupil(diameter: ph * 2, y: centre.y, extent: covered) else { continue }
                pw *= fitted.diameter / (ph * 2)
                ph = fitted.diameter / 2
                centre.y = fitted.y
            }
            centre = cover.turnedPupil(centre, extent: covered, side: side)
            let dot = CGPath(ellipseIn: CGRect(x: centre.x - pw, y: centre.y - ph, width: pw * 2, height: ph * 2), transform: nil)
            pupils.append(dot.intersection(path))
        }

        if linkEnds.count == 2 {
            eyes.append(Self.kept(EyeShape.link(from: linkEnds[0].at, to: linkEnds[1].at,
                                                unit: (linkEnds[0].unit + linkEnds[1].unit) / 2,
                                                sag: cover.linkHold(shape: eyeShape).sag, bend: mood.link), inside: body))
        }

        let mouthCentre = CGPoint(x: shape.mouthStart.x + shape.mouthWidth / 2, y: shape.mouthStart.y + 3)
        let face = CGPoint(x: (shape.leftEye.center.x + shape.rightEye.center.x) / 2,
                           y: (shape.leftEye.center.y + shape.rightEye.center.y) / 2)
        let frontEyes = character.poses.first.map { $0.nearEye.radii.width + $0.farEye.radii.width } ?? 48
        let turned = (shape.leftEye.radii.width + shape.rightEye.radii.width) / max(frontEyes, 1)
        var mouth: CGPath
        if let chosen = mouthStyle {
            let shown = mood.sleep > 0.5 ? chosen.shown(for: .sleeping) : chosen.shown(for: moodTo)
            let drawn = FaceMarks.mouth(shown, at: mouthCentre, width: Self.chosenMouthWidth * turned, weight: 6) ?? CGMutablePath()
            mouth = Self.kept(Self.moved(drawn, toward: face.x, inside: body), inside: body)
        } else if !character.ownMouth {
            mouth = CGMutablePath()
        } else {
            mouth = Self.mouth(mood.mouth, start: shape.mouthStart, width: shape.mouthWidth).intersection(body)
        }
        var nose = FaceMarks.nose(noseStyle, at: CGPoint(x: face.x + (mouthCentre.x - face.x) * 0.7,
                                                         y: face.y + (mouthCentre.y - face.y) * 0.56), unit: 44 * turned)
        if let drawn = nose {
            nose = (Self.kept(drawn.nose, inside: body), drawn.nostrils.map { Self.kept($0, inside: body) })
        }
        return BustFrame(body: body, belly: bellyPath, eyes: eyes, pupils: pupils, marks: marks,
                         nose: nose?.nose, nostrils: nose?.nostrils, mouth: mouth,
                         crown: shape.right[0], face: face,
                         collar: shape.collar, eyeCentres: pairs.map(\.0.center),
                         eyeRadii: pairs.map { CGSize(width: $0.0.radii.width * grown, height: $0.0.radii.height * grown) },
                         headYaw: yaw, character: character.id, facing: facing)
    }

    static func atRest(facing: Double, gaze: CGPoint = .zero, character: BustCharacter = .naiwa) -> BustFrame {
        let engine = BustEngine()
        engine.update(facing: facing, gaze: gaze, expression: .relaxed, character: character, atTime: 0)
        return engine.frame(atTime: NativeBloubEngine.restTime)
    }

    static func outline(_ shape: BustShape) -> CGPath {
        let path = CGMutablePath()
        let right = shape.right, left = shape.left
        path.move(to: right[0])
        for index in stride(from: 1, to: right.count, by: 3) {
            path.addCurve(to: right[index + 2], control1: right[index], control2: right[index + 1])
        }
        path.addLine(to: CGPoint(x: right[right.count - 1].x, y: floor))
        path.addLine(to: CGPoint(x: left[left.count - 1].x, y: floor))
        path.addLine(to: left[left.count - 1])
        for index in stride(from: left.count - 1, to: 0, by: -3) {
            path.addCurve(to: left[index - 3], control1: left[index - 1], control2: left[index - 2])
        }
        path.closeSubpath()
        return path
    }

    private static let chosenMouthWidth = 41.6

    private static func corners(of path: CGPath) -> [CGPoint] {
        let box = path.boundingBoxOfPath.insetBy(dx: 0.5, dy: 0.5)
        return [box.minX, box.midX, box.maxX].flatMap { x in [box.minY, box.midY, box.maxY].map { CGPoint(x: x, y: $0) } }
    }

    private static let mostBrowLift = 0.02
    private static let browMargin = 2.5

    private static func kept(_ path: CGPath, inside body: CGPath) -> CGPath {
        guard !path.isEmpty else { return path }
        return corners(of: path).allSatisfy { body.contains($0) } ? path : path.intersection(body)
    }

    private static func moved(_ path: CGPath, toward x: Double, inside body: CGPath) -> CGPath {
        let box = path.boundingBoxOfPath
        guard !path.isEmpty, box.midX != x else { return path }
        let points = corners(of: path)
        func fits(_ shift: Double) -> Bool { points.allSatisfy { body.contains(CGPoint(x: $0.x + shift, y: $0.y)) } }
        guard !fits(0) else { return path }
        let most = min(abs(x - box.midX), box.width) * (x < box.midX ? -1 : 1)
        var low = 0.0, high = 1.0
        guard fits(most) else {
            var move = CGAffineTransform(translationX: most, y: 0)
            return path.copy(using: &move) ?? path
        }
        for _ in 0..<8 {
            let middle = (low + high) / 2
            if fits(most * middle) { high = middle } else { low = middle }
        }
        var move = CGAffineTransform(translationX: most * high, y: 0)
        return path.copy(using: &move) ?? path
    }

    private static func browInside(_ brow: CGPath, toward x: Double, body: CGPath) -> CGPath {
        let box = brow.boundingBoxOfPath
        guard !brow.isEmpty, box.midX != x else { return brow }
        var points: [CGPoint] = []
        brow.applyWithBlock { element in
            if element.pointee.type == .closeSubpath { return }
            let point = element.pointee.points[element.pointee.type == .addCurveToPoint ? 2 : 0]
            let dx = point.x - box.midX, dy = point.y - box.midY, r = max(hypot(dx, dy), 0.001)
            points.append(CGPoint(x: point.x + dx / r * browMargin, y: point.y + dy / r * browMargin))
        }
        func fits(_ shift: Double) -> Bool { points.allSatisfy { body.contains(CGPoint(x: $0.x + shift, y: $0.y)) } }
        guard !fits(0) else { return brow }
        let most = min(abs(x - box.midX), box.width / 3) * (x < box.midX ? -1 : 1)
        var low = 0.0, high = 1.0
        if fits(most) {
            for _ in 0..<7 {
                let middle = (low + high) / 2
                if fits(most * middle) { high = middle } else { low = middle }
            }
        }
        var move = CGAffineTransform(translationX: most * high, y: 0)
        return brow.copy(using: &move) ?? brow
    }

    struct MouthPose: Equatable {
        var sag = 1.2 / 46, weight = 5.0, length = 1.0, shift = 0.0, wave = 0.0
        var round = 0.0, roundSize = 1.0

        func mixed(with other: MouthPose, _ t: Double) -> MouthPose {
            func m(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            return MouthPose(sag: m(sag, other.sag), weight: m(weight, other.weight), length: m(length, other.length),
                             shift: m(shift, other.shift), wave: m(wave, other.wave), round: m(round, other.round),
                             roundSize: m(roundSize, other.roundSize))
        }

        static let line = MouthPose()

        static func of(_ expression: EyeExpression, intensity: Double) -> MouthPose {
            let t = max(0, min(1, intensity.isFinite ? intensity : 1))
            func ends(_ calm: MouthPose, _ strongest: MouthPose) -> MouthPose { calm.mixed(with: strongest, t) }
            switch expression {
            case .neutral, .relaxed, .drowsy: return .line
            case .wide: return ends(MouthPose(round: 1, roundSize: 0.75), MouthPose(round: 1, roundSize: 1))
            case .squint: return ends(MouthPose(sag: 0.2, weight: 6), MouthPose(sag: 0.22, weight: 13))
            case .sleeping: return MouthPose(sag: 0.12, weight: 4.5, length: 0.5)
            case .bored: return ends(MouthPose(sag: 0, length: 0.55), MouthPose(sag: 0, length: 0.5, shift: 0.22))
            case .annoyed: return ends(MouthPose(sag: -0.1, weight: 5.5), MouthPose(sag: -0.18, weight: 5.5))
            case .dizzy: return ends(MouthPose(sag: 0, weight: 4.5, length: 0.9, wave: 2), MouthPose(sag: 0, weight: 4.5, length: 0.9, wave: 3.5))
            }
        }
    }

    private static func mouth(_ pose: MouthPose, start: CGPoint, width: Double) -> CGPath {
        if pose.round > 0.5 {
            let radius = min(8, width / 4) * pose.roundSize
            return CGPath(ellipseIn: CGRect(x: start.x + width / 2 - radius, y: start.y + 3 - radius * 1.2,
                                            width: radius * 2, height: radius * 2.4), transform: nil)
        }
        let span = width * pose.length
        let left = start.x + (width - span) / 2 + pose.shift * width
        if pose.wave > 0.05 {
            let points = (0...16).map { step -> CGPoint in
                let t = Double(step) / 16
                return CGPoint(x: left + span * t, y: start.y + 3 + sin(t * .pi * 4) * pose.wave)
            }
            return FaceMarks.ribbon(points, Array(repeating: pose.weight / 2, count: points.count))
        }
        let sag = pose.sag * width, weight = pose.weight
        let from = CGPoint(x: left, y: start.y + 3 - sag / 2)
        let to = CGPoint(x: left + span, y: from.y)
        let middle = (from.x + to.x) / 2
        let path = CGMutablePath()
        path.move(to: from)
        path.addQuadCurve(to: to, control: CGPoint(x: middle, y: from.y + (sag - weight / 2) * 2))
        path.addQuadCurve(to: from, control: CGPoint(x: middle, y: from.y + (sag + weight / 2) * 2))
        path.closeSubpath()
        return path
    }

    struct Mood: Equatable {
        var cover = EyeCover.open
        var sleep = 0.0
        var drop = 0.0
        var follow = 1.0
        var breath = 1.0
        var sway = 0.0
        var spin = 0.0
        var mouth = MouthPose.line
        var body = ExpressionMotion.Body()
        var brows = [ExpressionMotion.Brow(), ExpressionMotion.Brow()]
        var link = ExpressionMotion.Link()

        static let relaxed = Mood()

        init() {}

        init(_ expression: EyeExpression, intensity: Double = 1, shape: EyeShape = .round) {
            cover = EyeCover.of(expression, intensity: intensity, shape: shape)
            follow = ExpressionFollow.share(expression, intensity: intensity)
            mouth = MouthPose.of(expression, intensity: intensity)
            body = ExpressionMotion.Body(tilt: ExpressionMotion.held(expression, intensity: intensity).tilt,
                                         turn: ExpressionMotion.held(expression, intensity: intensity).turn)
            brows = [-1.0, 1.0].map { ExpressionMotion.brow(expression, intensity: intensity, side: $0) }
            link = ExpressionMotion.link(expression, intensity: intensity)
            switch expression {
            case .neutral, .relaxed, .bored, .annoyed, .squint: break
            case .wide: drop = -3
            case .dizzy: spin = 1; sway = 0.6 + 0.4 * intensity
            case .drowsy: drop = 4
            case .sleeping: sleep = 1; drop = 8; breath = 2
            }
        }

        func mixed(with other: Mood, _ t: Double) -> Mood {
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            var mood = Mood()
            mood.cover = cover.mixed(with: other.cover, t)
            mood.sleep = mix(sleep, other.sleep)
            mood.drop = mix(drop, other.drop); mood.follow = mix(follow, other.follow)
            mood.breath = mix(breath, other.breath); mood.sway = mix(sway, other.sway); mood.spin = mix(spin, other.spin)
            mood.mouth = mouth.mixed(with: other.mouth, t)
            mood.body = body.mixed(with: other.body, t)
            mood.brows = zip(brows, other.brows).map { $0.mixed(with: $1, t) }
            mood.link = link.mixed(with: other.link, t)
            return mood
        }
    }

    private func moodAtTime(_ now: Double) -> Mood {
        guard let after = afterFlash, now >= after.at else { return easedMood(now) }
        if reduceMotion { return after.mood }
        return easedMood(after.at).mixed(with: after.mood, Self.easeOut((now - after.at) / Self.moodDuration))
    }

    private func easedMood(_ now: Double) -> Mood {
        if reduceMotion { return mood }
        if let change = moodChange {
            return moodFrom.mixed(with: mood, Drowse.ease((now - moodChangedAt) / change.duration, startled: change.startled))
        }
        return moodFrom.mixed(with: mood, Self.easeOut((now - moodChangedAt) / Self.moodDuration))
    }

    private func headYawAtTime(_ now: Double) -> Double {
        if reduceMotion { return headTo }
        return headFrom + (headTo - headFrom) * Self.settled(now - headAt, in: Self.headSettle)
    }

    private func lookAtTime(_ now: Double) -> CGPoint {
        if reduceMotion { return lookTo }
        let t = Self.settled(now - lookAt, in: Self.pupilSettle)
        return CGPoint(x: lookFrom.x + (lookTo.x - lookFrom.x) * t, y: lookFrom.y + (lookTo.y - lookFrom.y) * t)
    }

    private static func settled(_ elapsed: Double, in time: Double) -> Double {
        NativeBloubEngine.settled(elapsed, in: time)
    }

    private static func easeOut(_ value: Double) -> Double {
        let t = max(0, min(1, value.isFinite ? value : 1))
        return 1 - pow(1 - t, 3)
    }
}

extension BustFrame {
    func draw(in context: CGContext, body bodyColor: CGColor, eye eyeColor: CGColor, background: CGColor,
              style: AvatarStyle = .flat, stage: CGColor? = nil, lineFloor: CGFloat = 0) {
        let line = max(BustCharacter.named(character).headWidth * AvatarStyle.lineWidth, lineFloor)
        style.fill(body, in: context, color: bodyColor, background: stage, isDrawnCharacter: true, lineFloor: lineFloor,
                   lineWidth: line)
        let ink = style.isOneColour ? bodyColor : nil
        if ink == nil {
            context.addPath(belly); context.setFillColor(style.patchColor(onBody: bodyColor)); context.fillPath()
        }
        if let nose {
            context.addPath(nose); context.setFillColor(ink ?? AvatarTone.nose(onBody: bodyColor)); context.fillPath()
        }
        if let nostrils, ink == nil {
            context.addPath(nostrils); context.setFillColor(AvatarTone.nostrils(onBody: bodyColor)); context.fillPath()
        }
        context.addPath(mouth); context.setFillColor(ink ?? AvatarTone.mouth(onBody: bodyColor)); context.fillPath()
        context.setFillColor(ink ?? eyeColor)
        for eye in eyes + marks { context.addPath(eye); context.fillPath() }
        for pupil in pupils { context.addPath(pupil) }
        context.setFillColor(background); context.fillPath()
    }
}
