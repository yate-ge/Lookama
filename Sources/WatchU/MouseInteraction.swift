import CoreGraphics
import Foundation

struct MouseInteraction {
    private static let followHold: TimeInterval = 1.8
    private static let reentryPause: TimeInterval = 0.16
    static let tapReaction: TimeInterval = 0.65
    static let tapAnswer: TimeInterval = 0.15
    static let answerRise = 0.3
    static let answerLook = 0.5
    static let answerGap: TimeInterval = 0.1
    static let lastingStrength = 0.7
    static let symbolChance = 1.0 / 3
    static let symbolAlways = 0.9
    static let catchUpEvery = 0.35...0.6

    private var lastActivity: TimeInterval
    private var pointer: CGPoint?
    private var lastPoint: CGPoint?
    private var followUntil: TimeInterval = 0
    private var reentryUntil: TimeInterval = 0
    private var tap: (point: CGPoint, onCharacter: Bool?, start: TimeInterval, until: TimeInterval,
                      strength: Double, symbol: ExpressionSymbol?, variant: Int, fromCalm: Bool)?
    private var wildSymbol: ExpressionSymbol?
    private var answerStart: TimeInterval = 0
    private var answerUntil: TimeInterval = 0
    private var path = PointerPath()
    private var teasing: Teasing
    private var random: GazeRandom
    private var caughtUp: CGPoint?
    private var nextCatchUp: TimeInterval = 0
    private var dizzyGaze: InteractionGaze?
    private var lastPhase = Teasing.Phase.calm
    private(set) var reason = GazeReason.resting

    enum Kind { case idle, follow, behind, ignoring, reaction }
    private(set) var kind = Kind.idle

    init(random: GazeRandom = GazeRandom(), at now: TimeInterval) {
        var random = random
        teasing = Teasing(random: GazeRandom(seed: random.next()), at: now)
        self.random = random
        lastActivity = now
    }

    var phase: Teasing.Phase { teasing.phase }

    mutating func keepAwake(at now: TimeInterval) {
        lastActivity = now
    }

    mutating func endStroke() { path = PointerPath() }

    @discardableResult
    mutating func sample(_ sample: MouseGazeSampler.Sample?, dragging: Bool, keepsClickOnExit: Bool,
                         at now: TimeInterval) -> Bool {
        guard let sample else {
            if pointer != nil && !keepsClickOnExit { tap = nil }
            pointer = nil
            followUntil = 0
            reentryUntil = 0
            path = PointerPath()
            return false
        }
        if dragging { path = PointerPath() }
        guard sample.didInteract || pointer == nil else { return false }
        let entering = pointer == nil
        markActivity(at: now)
        if entering {
            reentryUntil = now + Self.reentryPause
            path = PointerPath()
        }
        pointer = sample.point
        lastPoint = sample.point
        guard !dragging && path.move(to: sample.point, at: now) else { return false }
        teasing.add(.shake, Teasing.shake, at: now)
        return true
    }

    mutating func click(at point: CGPoint, time now: TimeInterval, tracksPointer: Bool, onCharacter: Bool? = nil,
                        responses: inout Responses) {
        markActivity(at: now)
        if tracksPointer {
            pointer = point
            lastPoint = point
        }
        reentryUntil = 0
        teasing.advance(to: now)
        let wasCalm = teasing.phase == .calm
        teasing.add(.poke, Teasing.poke, at: now)
        switch teasing.phase {
        case .calm, .eager, .wild:
            let start = now + responses.delay
            let strength: Double
            let symbol: ExpressionSymbol
            var answer: Response?
            switch onCharacter {
            case true?:
                if wasCalm {
                    answer = responses.draw(.tapOnBody)
                    strength = answer?.intensity ?? 0.7
                } else {
                    strength = min(1, teasing.excitement(at: now) + Self.answerRise)
                }
                symbol = .heart
            case false?:
                answer = responses.draw(.tapBeside)
                strength = answer?.intensity ?? 0.4
                symbol = .question
            case nil:
                strength = 1
                symbol = .exclamation
            }
            var shown = brief(symbol, strength: strength)
            if let answer, answer.variant != 0 || onCharacter == false { shown = answer.symbol }
            tap = (point, onCharacter, start, start + Self.tapReaction, strength, shown, answer?.variant ?? 0, wasCalm)
        case .behind:
            tap = nil
            caughtUp = point
            nextCatchUp = now + random.uniform(Self.catchUpEvery)
            answer(at: now)
        default:
            tap = nil
            answer(at: now)
        }
    }

    mutating func pose(at now: TimeInterval) -> InteractionPose {
        teasing.advance(to: now)
        enteredPhase(at: now)
        var pose = teasingPose(at: now)
        if now >= answerStart, now < answerUntil {
            if pose.expression == .relaxed {
                pose.expression = .wide
                pose.intensity = Self.answerLook
            } else {
                pose.intensity = min(1, pose.intensity + Self.answerRise)
            }
        }
        return pose
    }

    private mutating func teasingPose(at now: TimeInterval) -> InteractionPose {
        let point = pointer ?? lastPoint
        switch teasing.phase {
        case .dizzy:
            reason = .dizzy
            kind = .reaction
            return InteractionPose(expression: .dizzy, gaze: dizzyGaze ?? .relative(.zero),
                                   intensity: Self.lastingStrength, symbol: .stars)
        case .angry:
            reason = .annoyed
            kind = .reaction
            return InteractionPose(expression: .annoyed, gaze: .relative(teasing.aside), intensity: Self.lastingStrength,
                                   symbol: .steam)
        case .ignoring:
            reason = .ignoring
            kind = .ignoring
            return InteractionPose(expression: .annoyed, gaze: .relative(teasing.aside),
                                   intensity: Self.lastingStrength * teasing.annoyance, symbol: .steam)
        case .peeking:
            reason = .peeking
            kind = .ignoring
            return InteractionPose(gaze: point.map { .pointer($0) } ?? .relative(.zero))
        default:
            break
        }
        if let tap, tap.fromCalm, now < tap.start {
            reason = .reaction
            kind = .reaction
            return InteractionPose(gaze: .pointer(tap.point))
        }
        if let tap, now >= tap.start, now < tap.until {
            reason = .reaction
            kind = .reaction
            let peak = now - tap.start < Self.tapAnswer
            return InteractionPose(expression: tap.onCharacter == true ? .squint : .wide, gaze: .pointer(tap.point),
                                   intensity: peak ? tap.strength : max(0.1, tap.strength - Self.answerRise),
                                   variant: tap.variant, symbol: tap.symbol)
        }
        if teasing.phase == .behind, let pointer {
            if caughtUp == nil || now >= nextCatchUp {
                caughtUp = pointer
                nextCatchUp = now + random.uniform(Self.catchUpEvery)
            }
            reason = .cannotKeepUp
            kind = .behind
            return InteractionPose(gaze: .pointer(caughtUp ?? pointer), symbol: .question)
        }
        caughtUp = nil
        if let pointer, now < followUntil, now >= reentryUntil {
            kind = .follow
            switch teasing.phase {
            case .bored:
                reason = .bored
                return InteractionPose(expression: .bored, gaze: .pointer(pointer), intensity: Self.lastingStrength,
                                       symbol: .dots)
            case .eager, .wild:
                reason = teasing.phase == .eager ? .eager : .wild
                return InteractionPose(expression: .squint, gaze: .pointer(pointer), intensity: teasing.excitement(at: now),
                                       symbol: teasing.phase == .wild ? wildSymbol : .none)
            default:
                reason = .pointer
                return InteractionPose(gaze: .pointer(pointer))
            }
        }
        reason = .resting
        kind = .idle
        var idle = InteractionIdle.pose(elapsed: now - lastActivity)
        if teasing.phase == .bored, idle.expression == .relaxed {
            reason = .bored
            idle.expression = .bored
            idle.intensity = Self.lastingStrength
            idle.symbol = .dots
        }
        return idle
    }

    private mutating func enteredPhase(at now: TimeInterval) {
        guard teasing.phase != lastPhase else { return }
        lastPhase = teasing.phase
        switch teasing.phase {
        case .dizzy:
            tap = nil
            dizzyGaze = (caughtUp ?? pointer ?? lastPoint).map { .pointer($0) }
        case .angry, .behind, .bored:
            tap = nil
        case .wild:
            wildSymbol = brief(.sparkle, strength: 0.8)
        default:
            break
        }
    }

    private mutating func answer(at now: TimeInterval) {
        guard now >= answerUntil else { return }
        answerStart = max(now, answerUntil + Self.answerGap)
        answerUntil = answerStart + Self.tapAnswer
    }

    private mutating func brief(_ symbol: ExpressionSymbol, strength: Double) -> ExpressionSymbol? {
        strength >= Self.symbolAlways || random.unit() < Self.symbolChance ? symbol : .none
    }

    private mutating func markActivity(at now: TimeInterval) {
        lastActivity = now
        followUntil = now + Self.followHold
    }
}

struct PointerPath {
    private var origin: CGPoint?
    private var peak = CGPoint.zero
    private var peakTime: TimeInterval = 0

    mutating func move(to point: CGPoint, at now: TimeInterval) -> Bool {
        let minimumRun: CGFloat = 22
        guard let start = origin, now - peakTime <= 0.55 else {
            reset(origin: point, peak: point, at: now)
            return false
        }
        let dx = peak.x - start.x
        let dy = peak.y - start.y
        let length = hypot(dx, dy)
        guard length >= minimumRun else {
            peak = point
            peakTime = now
            return false
        }
        let x = point.x - start.x
        let y = point.y - start.y
        let forward = (x * dx + y * dy) / length
        let sideways = abs(x * dy - y * dx) / length
        if sideways > max(minimumRun, length * 0.5) {
            reset(origin: peak, peak: point, at: now)
        } else if forward > length {
            peak = point
            peakTime = now
        } else if length - forward >= minimumRun {
            reset(origin: peak, peak: point, at: now)
            return true
        }
        return false
    }

    private mutating func reset(origin: CGPoint, peak: CGPoint, at now: TimeInterval) {
        self.origin = origin
        self.peak = peak
        peakTime = now
    }
}
