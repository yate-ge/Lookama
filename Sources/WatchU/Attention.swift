import CoreGraphics
import Foundation

enum AttentionTarget: Equatable {
    case person
    case bystander(Int)
    case hand(Int)
    case pointer
    case desk
    case ownBusiness
}

struct AttentionCandidate {
    var target: AttentionTarget
    var interest: Double
    var pose: InteractionPose
    var why: GazeReason
    var state: BehaviorState
    var interrupts = false
    var glanceOnly = false
    var glance: TimeInterval = AttentionParameters.glance
}

enum AttentionParameters {
    static let ownBusiness = 0.30
    static let inertia = 0.08
    static let glanceBar = 0.40
    static let sustainBar = 0.75
    static let shortestStay: TimeInterval = 0.4
    static let glanceEvery: TimeInterval = 5
    static let glance: TimeInterval = 0.8
}

struct AttentionSelector {
    private(set) var focus: AttentionTarget = .ownBusiness
    private(set) var focusSince: TimeInterval
    private(set) var glancing: (target: AttentionTarget, until: TimeInterval)?
    private var nextGlance: TimeInterval = -.infinity
    var glanceScale = 1.0

    init(at now: TimeInterval) {
        focusSince = now
    }

    struct Choice {
        var candidate: AttentionCandidate
        var leftFocus: AttentionTarget?
        var startedGlance = false
    }

    mutating func choose(_ candidates: [AttentionCandidate], at now: TimeInterval) -> Choice {
        precondition(candidates.contains { $0.target == .ownBusiness }, "minding its own business is always possible")
        if let glance = glancing {
            if now < glance.until, let looked = candidates.first(where: { $0.target == glance.target }) {
                if let cut = strongest(in: candidates, excluding: glance.target),
                   cut.interrupts, cut.interest >= AttentionParameters.sustainBar, cut.target != focus {
                    glancing = nil
                    return switchFocus(to: cut, at: now)
                }
                return Choice(candidate: looked)
            }
            glancing = nil
        }
        guard let current = candidates.first(where: { $0.target == focus }) else {
            let next = strongest(in: candidates.filter { !$0.glanceOnly }, excluding: nil)!
            return switchFocus(to: next, at: now)
        }
        guard let challenger = strongest(in: candidates, excluding: focus),
              challenger.interest > current.interest + AttentionParameters.inertia,
              challenger.interrupts || now - focusSince >= AttentionParameters.shortestStay
        else { return Choice(candidate: current) }
        let takesOver = !challenger.glanceOnly
            && (challenger.interest >= AttentionParameters.sustainBar || focus == .ownBusiness
                || challenger.target == .ownBusiness)
        if takesOver { return switchFocus(to: challenger, at: now) }
        guard challenger.interest >= AttentionParameters.glanceBar, now >= nextGlance else {
            return Choice(candidate: current)
        }
        glancing = (challenger.target, now + challenger.glance * glanceScale)
        nextGlance = now + AttentionParameters.glanceEvery
        return Choice(candidate: challenger, startedGlance: true)
    }

    private mutating func switchFocus(to candidate: AttentionCandidate, at now: TimeInterval) -> Choice {
        let left = focus
        focus = candidate.target
        focusSince = now
        return Choice(candidate: candidate, leftFocus: left == candidate.target ? nil : left)
    }

    private func strongest(in candidates: [AttentionCandidate], excluding target: AttentionTarget?) -> AttentionCandidate? {
        candidates.reduce(nil) { best, candidate in
            guard candidate.target != target else { return best }
            guard let best else { return candidate }
            return candidate.interest > best.interest ? candidate : best
        }
    }
}

enum BehaviorState: String, Codable {
    case entrance, waking, settling, drowsy, nodding, asleep, deepSleep
    case idle, eyeContact, lookingAway, company, checkIn, welcome, glance, seeingOff, hidden
    case following, tapReaction, startled, lookingAbout
    case eager, wild, behind, dizzy, bored, angry, ignoring, peeking
}

struct Teasing {
    enum Phase: Int {
        case calm, eager, wild, behind, dizzy, bored, angry, ignoring, peeking
    }

    enum Way { case poke, shake }

    static let poke = 1.0
    static let shake = 1.3
    static let wave = 0.8
    static let fade: TimeInterval = 1
    static let tiringFrom = 0.8
    static let tiringRate = 1.0 / 5
    static let rest: TimeInterval = 12
    static let eager = (enter: 0.8, leave: 0.5)
    static let wild = (enter: 2.0, leave: 1.6)
    static let behind = (enter: 3.8, leave: 2.8)
    static let dizzyAt = 2.4
    static let dizzyFor = 1.5...2.1
    static let bored = (enter: 1.5, leave: 1.0)
    static let angryAt = 2.6
    static let angryFor = 0.9...1.4
    static let calmBelow = 1.0
    static let peekAt = 1.3
    static let peekFor = 0.25...0.45
    static let peekEvery = 2.0...4.0
    static let spread = 0.12
    static let shortestStay: TimeInterval = 0.5
    static let boredStay: TimeInterval = 0.8
    static let eagerStay: TimeInterval = 0.6
    static let wildStay: TimeInterval = 1.0
    static let behindStay: TimeInterval = 0.6
    static let substep: TimeInterval = 0.01

    private(set) var phase = Phase.calm
    private var poked = 0.0
    private var shaken = 0.0
    private(set) var tiredOfPoking = 0.0
    private(set) var tiredOfShaking = 0.0
    private var time: TimeInterval
    private var phaseSince: TimeInterval
    private var phaseUntil: TimeInterval = 0
    private var jitter = 1.0
    private var nextPeek: TimeInterval = -.infinity
    private(set) var aside = CGPoint(x: 0.28, y: 0.15)
    private var random: GazeRandom

    init(random: GazeRandom, at now: TimeInterval) {
        self.random = random
        time = now
        phaseSince = now
    }

    func stimulus(at now: TimeInterval) -> Double {
        (poked + shaken) * exp(-max(0, now - time) / Self.fade)
    }

    var annoyance: Double {
        min(1, max(0, (tiredOfPoking - Self.calmBelow) / (Self.angryAt - Self.calmBelow)))
    }

    func excitement(at now: TimeInterval) -> Double {
        let stimulus = stimulus(at: now)
        switch phase {
        case .eager: return 0.3 + 0.2 * min(1, max(0, (stimulus - Self.eager.enter) / (Self.wild.enter - Self.eager.enter)))
        case .wild: return 0.7 + 0.1 * min(1, max(0, (stimulus - Self.wild.enter) / (Self.behind.enter - Self.wild.enter)))
        default: return 0
        }
    }

    mutating func add(_ way: Way, _ amount: Double, at now: TimeInterval) {
        advance(to: now)
        switch way {
        case .poke: poked += amount
        case .shake: shaken += amount
        }
        settle()
    }

    mutating func advance(to now: TimeInterval) {
        guard now > time else { return }
        if isQuiet {
            let decay = exp(-(now - time) / Self.fade)
            poked *= decay
            shaken *= decay
            let rest = exp(-(now - time) / Self.rest)
            tiredOfPoking *= rest
            tiredOfShaking *= rest
            time = now
            return
        }
        while time < now {
            let dt = min(Self.substep, now - time)
            let decay = exp(-dt / Self.fade)
            poked *= decay
            shaken *= decay
            let total = poked + shaken
            let growth = max(0, total - Self.tiringFrom) * Self.tiringRate * dt
            let rest = exp(-dt / Self.rest)
            tiredOfPoking = tiredOfPoking * rest + (total > 0 ? growth * poked / total : 0)
            tiredOfShaking = tiredOfShaking * rest + (total > 0 ? growth * shaken / total : 0)
            time += dt
            settle()
            if isQuiet { return advance(to: now) }
        }
    }

    private var isQuiet: Bool {
        phase == .calm && poked + shaken < Self.eager.enter * (1 - Self.spread)
            && tiredOfPoking < Self.bored.enter * (1 - Self.spread)
            && tiredOfShaking < Self.dizzyAt * (1 - Self.spread)
    }

    private mutating func settle() {
        let stimulus = poked + shaken
        let stayed = time - phaseSince
        let k = jitter
        switch phase {
        case .dizzy:
            guard time >= phaseUntil else { return }
            tiredOfShaking = 0
            shaken = 0
            enter(.calm)
        case .angry:
            if time >= phaseUntil { enter(.ignoring) }
        case .ignoring:
            if tiredOfPoking < Self.calmBelow * k {
                enter(.calm)
            } else if tiredOfPoking <= Self.peekAt * k, time >= nextPeek {
                enter(.peeking)
                phaseUntil = time + random.uniform(Self.peekFor)
            }
        case .peeking:
            guard time >= phaseUntil else { return }
            nextPeek = time + random.uniform(Self.peekEvery)
            enter(tiredOfPoking < Self.calmBelow ? .calm : .ignoring)
        case .bored:
            if tiredOfPoking >= Self.angryAt * k {
                enter(.angry)
                phaseUntil = time + random.uniform(Self.angryFor)
                let side: CGFloat = random.unit() < 0.5 ? -1 : 1
                aside = CGPoint(x: side * CGFloat(random.uniform(0.22...0.36)), y: CGFloat(random.uniform(0.12...0.2)))
                nextPeek = -.infinity
            } else if tiredOfPoking < Self.bored.leave * k, stayed >= Self.boredStay {
                enter(.calm)
            }
        case .calm, .eager, .wild, .behind:
            let mayClimb = phase == .eager ? stayed >= Self.eagerStay : phase == .wild ? stayed >= Self.wildStay : true
            guard mayClimb else {
                if stayed >= Self.shortestStay {
                    if phase == .eager, stimulus < Self.eager.leave * k { enter(.calm) }
                    if phase == .wild, stimulus < Self.wild.leave * k { enter(.eager) }
                }
                return
            }
            if phase == .wild, stimulus >= Self.behind.enter * k, shaken > poked {
                enter(.behind)
                return
            }
            if phase == .behind, stayed < Self.behindStay {
                if stimulus < Self.behind.leave * k, stayed >= Self.shortestStay { enter(.wild) }
                return
            }
            if tiredOfShaking >= Self.dizzyAt * k {
                enter(.dizzy)
                phaseUntil = time + random.uniform(Self.dizzyFor)
                return
            }
            if tiredOfPoking >= Self.bored.enter * k {
                enter(.bored)
                return
            }
            let canLeave = stayed >= Self.shortestStay
            switch phase {
            case .calm:
                if stimulus >= Self.eager.enter * k { enter(.eager) }
            case .eager:
                if stimulus >= Self.wild.enter * k { enter(.wild) }
                else if stimulus < Self.eager.leave * k, canLeave { enter(.calm) }
            case .wild:
                if stimulus >= Self.behind.enter * k, shaken > poked { enter(.behind) }
                else if stimulus < Self.wild.leave * k, canLeave { enter(.eager) }
            default:
                if stimulus < Self.behind.leave * k, canLeave { enter(.wild) }
            }
        }
    }

    private mutating func enter(_ next: Phase) {
        phase = next
        phaseSince = time
        jitter = random.uniform((1 - Self.spread)...(1 + Self.spread))
    }
}

struct DeskReaction {
    static let startle = (interest: 0.9, length: 0.7...1.1, gaze: CGPoint(x: 0, y: -0.15))
    static let busy = (interest: 0.8, length: 2.5...3.5)
    static let active = (interest: 0.74, length: 2.0...3.0)

    private(set) var stir: DeskStir
    private let start: TimeInterval
    private let until: TimeInterval
    private let looks: LookingAbout
    private let symbol: ExpressionSymbol?

    init?(_ stir: DeskStir, at now: TimeInterval, random: inout GazeRandom) {
        let length: ClosedRange<TimeInterval>
        switch stir {
        case .bump: length = Self.startle.length
        case .busy: length = Self.busy.length
        case .active: length = Self.active.length
        case .pickedUp, .putDown: return nil
        }
        self.stir = stir
        start = now
        until = now + random.uniform(length)
        looks = LookingAbout(lasting: until - now, random: &random)
        switch stir {
        case .bump: symbol = .exclamation
        case .busy: symbol = random.unit() < MouseInteraction.symbolChance ? .exclamation : .none
        default: symbol = .none
        }
    }

    func isOver(at now: TimeInterval) -> Bool { now >= until }

    func candidate(at now: TimeInterval) -> AttentionCandidate {
        var candidate: AttentionCandidate
        switch stir {
        case .bump:
            candidate = AttentionCandidate(target: .desk, interest: Self.startle.interest,
                                           pose: InteractionPose(expression: .wide, gaze: .relative(Self.startle.gaze),
                                                                 intensity: 0.9, symbol: symbol),
                                           why: .startled, state: .startled)
            candidate.interrupts = true
        case .busy:
            candidate = AttentionCandidate(target: .desk, interest: Self.busy.interest,
                                           pose: InteractionPose(expression: .wide, gaze: .relative(looks.point(at: now - start)),
                                                                 intensity: 0.8, symbol: symbol),
                                           why: .lookingAbout, state: .lookingAbout)
        default:
            candidate = AttentionCandidate(target: .desk, interest: Self.active.interest,
                                           pose: InteractionPose(gaze: .relative(looks.point(at: now - start))),
                                           why: .lookingAbout, state: .lookingAbout)
        }
        candidate.glance = 0.8
        return candidate
    }
}

struct Response: Equatable {
    var expression: EyeExpression
    var intensity: Double
    var variant = 0
    var symbol: ExpressionSymbol?
    var weight: Double
    var lively: Double = 0
    var then: Then?

    struct Then: Equatable {
        var after: TimeInterval
        var expression: EyeExpression
        var intensity: Double
        var variant = 0
    }

    func pose(gaze: InteractionGaze, elapsed: TimeInterval) -> InteractionPose {
        if let then, elapsed >= then.after {
            return InteractionPose(expression: then.expression, gaze: gaze, intensity: then.intensity,
                                   variant: then.variant, symbol: symbol)
        }
        return InteractionPose(expression: expression, gaze: gaze, intensity: intensity, variant: variant, symbol: symbol)
    }
}

enum ResponseTrigger: Int, CaseIterable {
    case tapOnBody, tapBeside, newcomer, welcome
}

struct Responses {
    static let table: [ResponseTrigger: [Response]] = [
        .tapOnBody: [
            Response(expression: .squint, intensity: 0.7, variant: 0, weight: 5, lively: 1),
            Response(expression: .squint, intensity: 0.7, variant: 1, symbol: .heart, weight: 3, lively: -1),
            Response(expression: .squint, intensity: 0.7, variant: 2, symbol: .exclamation, weight: 2, lively: 0),
        ],
        .tapBeside: [
            Response(expression: .wide, intensity: 0.4, variant: 1, weight: 6, lively: -1),
            Response(expression: .wide, intensity: 0.4, variant: 2, symbol: .question, weight: 4, lively: 1),
        ],
        .newcomer: [
            Response(expression: .wide, intensity: 1, variant: 0, symbol: .exclamation, weight: 5, lively: 1),
            Response(expression: .wide, intensity: 0.4, variant: 1, weight: 3, lively: -1),
            Response(expression: .wide, intensity: 0.6, variant: 2, symbol: .question, weight: 2, lively: 0),
        ],
        .welcome: [
            Response(expression: .wide, intensity: 1, variant: 0, symbol: .surprisedQuestion, weight: 5, lively: 1,
                     then: Response.Then(after: 0.6, expression: .squint, intensity: 0.7)),
            Response(expression: .squint, intensity: 0.8, variant: 1, symbol: .heart, weight: 3, lively: 0),
            Response(expression: .wide, intensity: 0.5, variant: 0, weight: 2, lively: -1,
                     then: Response.Then(after: 0.4, expression: .relaxed, intensity: 1)),
        ],
    ]
    static let lean = 0.8
    static let dazedChance = 1.0 / 3
    static let longestRun = 2
    static let strength = (low: 0.75, high: 1.25, random: 0.85...1.15)
    static let delay = (lively: 0.05, quiet: 0.15)
    static let glance = (quiet: 0.9, lively: 1.1)

    private var random: GazeRandom
    private var last: [ResponseTrigger: (index: Int, run: Int)] = [:]
    var liveliness = 0.5

    init(random: GazeRandom) {
        self.random = random
    }

    mutating func draw(_ trigger: ResponseTrigger) -> Response {
        var answer = Self.table[trigger]![choose(trigger)]
        let scale = (Self.strength.low + (Self.strength.high - Self.strength.low) * liveliness) * random.uniform(Self.strength.random)
        answer.intensity = min(1, answer.intensity * scale)
        if var then = answer.then, then.expression != .relaxed {
            then.intensity = min(1, then.intensity * scale)
            answer.then = then
        }
        return answer
    }

    var delay: TimeInterval { Self.delay.quiet + (Self.delay.lively - Self.delay.quiet) * liveliness }

    var glanceScale: Double { Self.glance.quiet + (Self.glance.lively - Self.glance.quiet) * liveliness }

    mutating func choose(_ trigger: ResponseTrigger) -> Int {
        let options = Self.table[trigger] ?? []
        guard options.count > 1 else { return 0 }
        let lean = Self.lean * (liveliness - 0.5) * 2
        let previous = last[trigger]
        let weights = options.indices.map { index -> Double in
            if let previous, previous.index == index, previous.run >= Self.longestRun { return 0 }
            return options[index].weight * max(0.05, 1 + lean * options[index].lively / 2)
        }
        var pick = random.unit() * weights.reduce(0, +)
        var chosen = weights.indices.last { weights[$0] > 0 } ?? 0
        for index in weights.indices where weights[index] > 0 {
            if pick < weights[index] { chosen = index; break }
            pick -= weights[index]
        }
        last[trigger] = (chosen, previous?.index == chosen ? (previous?.run ?? 0) + 1 : 1)
        return chosen
    }

    mutating func wakesDazed(spirit: Double) -> Bool {
        random.unit() < Self.dazedChance * (1 - Self.lean * (spirit - 0.5))
    }
}

struct Spirit {
    static let start = 0.5
    static let rest = 0.4
    static let strong = (add: 0.04, every: 0.5)
    static let weak = (add: 0.01, every: 10.0)
    static let settle: TimeInterval = 15 * 60

    private var value = Spirit.start
    private var time: TimeInterval
    private var lastStrong = -TimeInterval.infinity
    private var lastWeak = -TimeInterval.infinity

    init(at now: TimeInterval) {
        time = now
    }

    func level(at now: TimeInterval) -> Double {
        Self.rest + (value - Self.rest) * exp(-max(0, now - time) / Self.settle)
    }

    mutating func note(_ strength: Drowsiness.Strength, at now: TimeInterval) {
        let add: Double
        if strength == .strong {
            guard now - lastStrong >= Self.strong.every else { return }
            lastStrong = now
            add = Self.strong.add
        } else {
            guard now - lastWeak >= Self.weak.every else { return }
            lastWeak = now
            add = Self.weak.add
        }
        value = min(1, level(at: now) + add)
        time = now
    }

    func effective(at now: TimeInterval, drowsiness: Double) -> Double {
        level(at: now) * (1 - min(1, max(0, drowsiness)))
    }
}
