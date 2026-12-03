import Foundation
import CoreGraphics

struct GazeSpring {
    var point = CGPoint.zero
    var velocity = CGPoint.zero

    mutating func step(toward target: CGPoint, elapsed: Double) {
        let dt = min(max(elapsed, 0), 1.0 / 15.0)
        let steps = max(1, Int(ceil(dt / (1.0 / 120.0))))
        let h = dt / Double(steps)
        for _ in 0..<steps {
            velocity.x += ((target.x - point.x) * 140 - velocity.x * 20) * h
            velocity.y += ((target.y - point.y) * 140 - velocity.y * 20) * h
            point.x += velocity.x * h
            point.y += velocity.y * h
        }
    }
}

struct GazeShift {
    static let jump: CGFloat = 0.12
    static let jumpSpeed: CGFloat = 5
    static let followSpeed: CGFloat = 1
    static let catchUp: CGFloat = 0.30
    static let flightTime = (base: 0.10, perUnit: 0.10, longest: 0.28)

    private(set) var point: CGPoint
    private(set) var isJumping = false
    private var spring: GazeSpring
    private var lastTarget: CGPoint?
    private var targetSpeed: CGFloat = 0
    private var from = CGPoint.zero
    private var flown = 0.0
    private var duration = 0.0

    init(point: CGPoint = .zero) {
        self.point = point
        spring = GazeSpring(point: point)
    }

    mutating func step(toward target: CGPoint, elapsed: Double) {
        let dt = min(max(elapsed, 0), 1.0 / 15.0)
        guard target.x.isFinite, target.y.isFinite else { return }
        let stepped = lastTarget.map { hypot(target.x - $0.x, target.y - $0.y) } ?? 0
        let since = CGFloat(min(0.25, max(1.0 / 240, elapsed)))
        let isLeap = stepped > Self.jump && stepped / since > Self.jumpSpeed
        targetSpeed = isLeap ? 0 : targetSpeed + (stepped / since - targetSpeed) * 0.3
        let targetVelocity = lastTarget.map { last in
            dt > 0 ? CGPoint(x: (target.x - last.x) / dt, y: (target.y - last.y) / dt) : .zero
        } ?? .zero
        lastTarget = target
        let error = hypot(target.x - point.x, target.y - point.y)
        if (isLeap && error > Self.jump / 2) || (!isJumping && error > Self.catchUp && targetSpeed < Self.followSpeed) {
            isJumping = true
            from = point
            flown = 0
            duration = min(Self.flightTime.longest, Self.flightTime.base + Self.flightTime.perUnit * Double(error))
        }
        guard isJumping else {
            spring.step(toward: target, elapsed: dt)
            point = spring.point
            return
        }
        flown += dt
        let t = min(1, flown / duration)
        let p = CGFloat(Self.ease(t))
        point = CGPoint(x: from.x + (target.x - from.x) * p, y: from.y + (target.y - from.y) * p)
        if t >= 1 {
            isJumping = false
            spring = GazeSpring(point: target, velocity: isLeap ? .zero : targetVelocity)
        }
    }

    static func ease(_ t: Double) -> Double {
        let u = pow(min(1, max(0, t)), 0.75)
        return u * u * (3 - 2 * u)
    }
}

struct GazeShiftBlink {
    static let fast: CGFloat = 1.5
    static let reach: ClosedRange<CGFloat> = 0.35...0.95
    static let rest: Double = 1.2

    static let lull: Double = 0.08

    private var last: (point: CGPoint, time: Double)?
    private var origin: (point: CGPoint, time: Double)?
    private var slowSince: Double?
    private var lastBlink = -10.0

    mutating func blinks(gaze: CGPoint, at now: Double) -> Bool {
        guard let last else {
            self.last = (gaze, now)
            return false
        }
        guard now >= last.time else {
            self = GazeShiftBlink()
            self.last = (gaze, now)
            return false
        }
        guard now > last.time else { return false }
        self.last = (gaze, now)
        let speed = now - last.time < 0.2 ? hypot(gaze.x - last.point.x, gaze.y - last.point.y) / CGFloat(now - last.time) : 0
        guard speed > Self.fast else {
            let since = slowSince ?? now
            slowSince = since
            if now - since >= Self.lull { origin = nil }
            return false
        }
        slowSince = nil
        let start = origin ?? last
        origin = start
        let roll = sin(start.time * 12.9898) * 43758.5453
        let needed = Self.reach.lowerBound + (Self.reach.upperBound - Self.reach.lowerBound) * CGFloat(roll - roll.rounded(.down))
        guard hypot(gaze.x - start.point.x, gaze.y - start.point.y) >= needed, now - lastBlink > Self.rest else { return false }
        lastBlink = now
        return true
    }
}

enum GazeDrift {
    static func point(at time: Double) -> CGPoint {
        let noise = NativeBloubEngine.noise
        return CGPoint(x: noise(time, 11.3, 0.4) * 0.22 + noise(time, 3.7, 2.1) * 0.06,
                       y: noise(time, 9.1, 1.3) * 0.13 + noise(time, 4.3, 0.7) * 0.04)
    }
}

struct LookingAbout {
    static let hold = 0.45...0.95
    static let reach = 0.28...0.48
    static let height = -0.12...0.04
    static let switchSides = 0.75

    private var looks: [(start: TimeInterval, point: CGPoint)] = []

    init(lasting duration: TimeInterval, random: inout GazeRandom) {
        var start = 0.0
        var side: CGFloat = random.unit() < 0.5 ? -1 : 1
        repeat {
            looks.append((start, CGPoint(x: side * CGFloat(random.uniform(Self.reach)),
                                         y: CGFloat(random.uniform(Self.height)))))
            start += random.uniform(Self.hold)
            if random.unit() < Self.switchSides { side = -side }
        } while start < duration
    }

    func point(at elapsed: TimeInterval) -> CGPoint {
        (looks.last { $0.start <= elapsed } ?? looks[0]).point
    }
}

enum TrackingMode: String, Codable {
    case mouse, camera, off
}

enum GazeCoordinates {
    static func direction(from origin: CGPoint, to target: CGPoint, in bounds: CGRect) -> CGPoint {
        guard bounds.width > 0, bounds.height > 0 else { return .zero }
        return CGPoint(x: max(-1, min(1, (target.x - origin.x) / (bounds.width / 2))),
                       y: max(-1, min(1, (target.y - origin.y) / (bounds.height / 2))))
    }

}

struct CameraGazeTarget: Equatable {
    var point: CGPoint
    var faceSize: CGSize = .zero
    var person: Int?
}

struct EyeContactGaze {
    static let deadZone: CGFloat = 0.3
    static let reach = CGSize(width: 0.35, height: 0.2)
    static let softness: CGFloat = 1.5
    static let settleTime: TimeInterval = 20
    static let restartGap: TimeInterval = 2
    static let longestStep: TimeInterval = 0.5
    static let minimumFaceShare: CGFloat = 0.04

    private(set) var restingPoint: CGPoint?
    private var lastTime: TimeInterval?
    private var absentSince: TimeInterval?

    mutating func notePresence(_ present: Bool, at time: TimeInterval) {
        guard !present else {
            absentSince = nil
            return
        }
        let since = absentSince ?? time
        absentSince = since
        if time - since > Self.restartGap { reset() }
    }

    mutating func gaze(for target: CameraGazeTarget, at time: TimeInterval) -> CGPoint {
        let elapsed = lastTime.map { min(Self.longestStep, max(0, time - $0)) } ?? 0
        lastTime = time
        guard var rest = restingPoint else {
            restingPoint = target.point
            return .zero
        }
        let face = CGSize(width: 2 * max(Self.minimumFaceShare, target.faceSize.width),
                          height: 2 * max(Self.minimumFaceShare, target.faceSize.height))
        let move = CGPoint(x: (target.point.x - rest.x) / face.width, y: (target.point.y - rest.y) / face.height)
        let gaze = CGPoint(x: Self.turn(move.x, reach: Self.reach.width), y: Self.turn(move.y, reach: Self.reach.height))
        let blend = CGFloat(1 - exp(-elapsed / Self.settleTime))
        rest.x += (target.point.x - rest.x) * blend
        rest.y += (target.point.y - rest.y) * blend
        restingPoint = rest
        return gaze
    }

    mutating func reset() {
        restingPoint = nil
        lastTime = nil
        absentSince = nil
    }

    private static func turn(_ move: CGFloat, reach: CGFloat) -> CGFloat {
        let beyond = max(0, abs(move) - deadZone)
        return (move < 0 ? -1 : 1) * reach * tanh(beyond / softness)
    }
}

struct CameraRotationSettle {
    static let hold: TimeInterval = 0.6

    enum Step: Equatable { case steady, holding, settled }

    private var until: TimeInterval?

    mutating func rotationChanged(at time: TimeInterval) {
        until = time + Self.hold
    }

    mutating func step(at time: TimeInterval) -> Step {
        guard let until else { return .steady }
        if time < until { return .holding }
        self.until = nil
        return .settled
    }
}

struct GazeRandom {
    private var state: UInt64

    init(seed: UInt64 = UInt64.random(in: .min ... .max)) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }

    mutating func uniform(_ range: ClosedRange<Double>) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * unit()
    }

    mutating func normal(mean: Double, deviation: Double, in range: ClosedRange<Double>) -> Double {
        let u = max(unit(), .leastNonzeroMagnitude)
        let z = (-2 * log(u)).squareRoot() * cos(2 * .pi * unit())
        return min(range.upperBound, max(range.lowerBound, mean + deviation * z))
    }
}

struct Habituation {
    var first: TimeInterval
    var longest: TimeInterval
    var forgetAfter: TimeInterval

    private var gap: TimeInterval = 0
    private var lastResponse: TimeInterval?
    private var lastSeen: TimeInterval?

    init(first: TimeInterval, longest: TimeInterval, forgetAfter: TimeInterval) {
        self.first = first
        self.longest = longest
        self.forgetAfter = forgetAfter
    }

    func wouldRespond(at now: TimeInterval) -> Bool {
        if let lastSeen, now - lastSeen > forgetAfter { return true }
        guard let lastResponse else { return true }
        return now - lastResponse >= gap
    }

    mutating func responds(at now: TimeInterval) -> Bool {
        if let lastSeen, now - lastSeen > forgetAfter {
            gap = 0
            lastResponse = nil
        }
        lastSeen = now
        if let lastResponse, now - lastResponse < gap { return false }
        gap = lastResponse == nil ? first : min(longest, gap * 2)
        lastResponse = now
        return true
    }
}

struct CameraFaceGlide {
    static let longestGlide: TimeInterval = 0.6

    private var from: CameraGazeTarget?
    private var to: CameraGazeTarget?
    private var start: TimeInterval = 0
    private var duration: TimeInterval = 0
    private var lastAsked: TimeInterval?

    static let lookedAway: TimeInterval = 0.3

    mutating func target(_ newest: CameraGazeTarget, at time: TimeInterval) -> CameraGazeTarget {
        let gap = lastAsked.map { time - $0 } ?? 0
        lastAsked = time
        guard let to else { return snap(to: newest, at: time) }
        if gap > Self.lookedAway || gap < 0 || newest.person != to.person {
            return snap(to: newest, at: time)
        }
        if newest != to {
            let interval = time - start
            if interval > EyeContactGaze.restartGap || interval < 0 { return snap(to: newest, at: time) }
            from = shown(at: time)
            self.to = newest
            start = time
            duration = min(interval, Self.longestGlide)
        }
        return shown(at: time)
    }

    mutating func reset() {
        from = nil
        to = nil
        lastAsked = nil
    }

    private mutating func snap(to newest: CameraGazeTarget, at time: TimeInterval) -> CameraGazeTarget {
        from = newest
        to = newest
        start = time
        duration = 0
        return newest
    }

    private func shown(at time: TimeInterval) -> CameraGazeTarget {
        guard let from, let to else { return to ?? CameraGazeTarget(point: .zero) }
        guard duration > 0 else { return to }
        let t = CGFloat(min(1, max(0, (time - start) / duration)))
        return CameraGazeTarget(
            point: CGPoint(x: from.point.x + (to.point.x - from.point.x) * t,
                           y: from.point.y + (to.point.y - from.point.y) * t),
            faceSize: CGSize(width: from.faceSize.width + (to.faceSize.width - from.faceSize.width) * t,
                             height: from.faceSize.height + (to.faceSize.height - from.faceSize.height) * t),
            person: to.person)
    }
}

struct MouseGazeSampler {
    struct Sample: Equatable, Codable {
        let point: CGPoint
        let didInteract: Bool
    }

    private var lastPointer: CGPoint?

    mutating func sample(in bounds: CGRect, windowIsKey: Bool,
                         applicationIsActive: Bool, pointer: () -> CGPoint) -> Sample? {
        guard windowIsKey && applicationIsActive else {
            reset()
            return nil
        }

        return sample(in: bounds, pointer: pointer())
    }

    mutating func sample(in bounds: CGRect, pointer point: CGPoint) -> Sample? {
        guard bounds.contains(point) else {
            reset()
            return nil
        }
        let moved = lastPointer.map { hypot(point.x - $0.x, point.y - $0.y) > 1.5 } ?? true
        if moved { lastPointer = point }
        return Sample(point: point, didInteract: moved)
    }

    mutating func reset() {
        lastPointer = nil
    }
}

struct ScreenSaverExitTrigger {
    private let origin: CGPoint
    private var deadline: TimeInterval?

    init(origin: CGPoint) { self.origin = origin }

    mutating func shouldExit(at time: TimeInterval, pointer: CGPoint) -> Bool {
        if let deadline { return time >= deadline }

        if hypot(pointer.x - origin.x, pointer.y - origin.y) >= 3 {
            deadline = time + 0.65
        }
        return false
    }
}

struct FramePacing: Equatable {
    static let livelyRate: Float = 60
    static let calmRate: Float = 24
    static let settlingRate: Float = 24
    static let drowsyRate: Float = 20
    static let asleepRate: Float = 15
    static let deepSleepRate: Float = 10
    static let holdDuration: TimeInterval = 1.5
    static let fastGazeSpeed: CGFloat = 0.5

    private(set) var livelyUntil: TimeInterval = 0

    mutating func noteActivity(at time: TimeInterval) {
        livelyUntil = max(livelyUntil, time + Self.holdDuration)
    }

    func rate(at time: TimeInterval, drowsiness: Double) -> Float {
        if time < livelyUntil { return Self.livelyRate }
        switch drowsiness {
        case ..<0.0001: return Self.calmRate
        case ..<0.25: return Self.settlingRate
        case ..<0.8: return Self.drowsyRate
        case ..<0.9: return Self.asleepRate
        default: return Self.deepSleepRate
        }
    }
}

struct StageTouch {
    static let longestTap: TimeInterval = 0.5
    static let farthestTap: CGFloat = 10

    private var start: TimeInterval?
    private var last: CGPoint?
    private(set) var path: CGFloat = 0

    mutating func move(to point: CGPoint, at time: TimeInterval) {
        guard start != nil, let last else {
            start = time
            self.last = point
            path = 0
            return
        }
        path += hypot(point.x - last.x, point.y - last.y)
        self.last = point
    }

    mutating func end(at point: CGPoint, at time: TimeInterval) -> Bool {
        move(to: point, at: time)
        defer { self = StageTouch() }
        guard let start else { return false }
        return time - start <= Self.longestTap && path < Self.farthestTap
    }
}
