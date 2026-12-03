import CoreGraphics
import Foundation

struct CameraInteraction {
    static let dwell = (mean: 3.3, deviation: 0.7, range: 2.0...5.0)
    static let away = (mean: 1.14, deviation: 0.27, range: 0.7...1.8)
    static let awayReach = 0.30...0.45
    static let awaySideways = 0.55
    static let awayDownwards = 0.30
    static let nearerBy: CGFloat = 1.3
    static let glance: TimeInterval = 0.8
    static let wideGlance: TimeInterval = 0.55
    static let greetingEvery: TimeInterval = 30
    static let newcomerNews: TimeInterval = 2.5
    static let engagement: TimeInterval = 10
    static let checkIn = (every: 20.0...60.0, length: 1.0...2.0)
    static let restOn = 1.5...4.0
    static let fidget = (first: 4.0, longest: 40.0, forgetAfter: 60.0)
    static let entrancePause: TimeInterval = 0.30
    static let entranceLook: TimeInterval = 0.55
    static let seeingOff = 0.4...0.8
    static let welcome = (within: 120.0, near: CGFloat(0.35), length: 0.8...1.5, secondStep: 0.6)
    static func welcomeScale(_ strength: Double) -> Double { 0.7 + (min(1, max(0.5, strength)) - 0.5) }

    static let engagedBase = 0.70
    static let companyBase = 0.20
    static let moved = (amount: 0.5, hold: 0.3, fade: 0.5)
    static let newcomerInterest = 0.9
    static let moverInterest = 0.8
    static let transitionInterest = 0.9
    static let highest = 0.95
    static let symbolChance = MouseInteraction.symbolChance
    static let symbolAlways = MouseInteraction.symbolAlways

    private static let tired = AttentionParameters.ownBusiness - AttentionParameters.inertia - 0.001
    private static let rested = AttentionParameters.ownBusiness + AttentionParameters.inertia + 0.001

    private enum Entrance {
        case pause(until: TimeInterval, welcome: Double?)
        case waking(start: TimeInterval, end: TimeInterval, welcome: Double?)
        case look(until: TimeInterval)
        case welcome(start: TimeInterval, until: TimeInterval, intensity: Double)
    }

    private enum Spell {
        case looking(start: TimeInterval, end: TimeInterval, base: Double, checkIn: Bool)
        case away(start: TimeInterval, end: TimeInterval, base: Double)
        case company(start: TimeInterval, end: TimeInterval, base: Double)
        case interrupted(since: TimeInterval)

        var start: TimeInterval {
            switch self {
            case .looking(let start, _, _, _), .away(let start, _, _), .company(let start, _, _): start
            case .interrupted(let since): since
            }
        }

        func shifted(by delay: TimeInterval) -> Spell {
            switch self {
            case .looking(let s, let e, let b, let c): .looking(start: s + delay, end: e + delay, base: b, checkIn: c)
            case .away(let s, let e, let b): .away(start: s + delay, end: e + delay, base: b)
            case .company(let s, let e, let b): .company(start: s + delay, end: e + delay, base: b)
            case .interrupted(let since): .interrupted(since: since + delay)
            }
        }
    }

    private var faces: [CameraFace] = []
    private var idleSince: TimeInterval?
    private var mainID: Int?
    private var mainTarget: CameraGazeTarget?
    private var focused = false
    private var entrance: Entrance?
    private var spell = Spell.interrupted(since: 0)
    private var cause: GazeReason?
    private var pausedAt: TimeInterval?
    private var seeingOff: (target: CameraGazeTarget, until: TimeInterval)?
    private var departure: (time: TimeInterval, point: CGPoint)?
    private var newcomer: (id: Int, arrivedAt: TimeInterval, response: Response?)?
    private var entranceResponse: Response?
    private var nextWideGreeting: TimeInterval = 0
    private var engagedUntil: TimeInterval = 0
    private var movedAt: TimeInterval = -.infinity
    private var fidgeting = CameraInteraction.newFidgeting
    private var bystanders = Habituation(first: AttentionParameters.glanceEvery, longest: 40, forgetAfter: 60)
    private var answeredMoves: [(id: Int, time: TimeInterval)] = []
    private var answeredMotion: TimeInterval = -.infinity
    private var lookAway = CGPoint.zero
    private var lastAwaySide: CGFloat = 0
    private var restingOn = CGPoint.zero
    private var restUntil: TimeInterval = 0
    private var lastPerson: (pose: InteractionPose, interest: Double)?
    private var lastOwn = InteractionPose()
    private var random: GazeRandom

    private static var newFidgeting: Habituation {
        Habituation(first: fidget.first, longest: fidget.longest, forgetAfter: fidget.forgetAfter)
    }

    init(random: GazeRandom = GazeRandom()) {
        self.random = random
    }

    var seesAnyone: Bool { !faces.isEmpty }

    mutating func observe(_ observation: CameraObservation, at now: TimeInterval,
                          waking: (start: TimeInterval, end: TimeInterval)? = nil) {
        guard case .frame(let current, _) = observation else {
            self = CameraInteraction(random: random)
            return
        }
        let previous = faces
        faces = current
        if let mainID, !current.contains(where: { $0.id == mainID }) {
            if let mainTarget {
                seeingOff = (mainTarget, now + random.uniform(Self.seeingOff))
                departure = (now, mainTarget.point)
            }
            self.mainID = nil
            entrance = nil
            pausedAt = nil
        }
        if faces.isEmpty {
            if idleSince == nil { idleSince = now }
            newcomer = nil
            return
        }
        if previous.isEmpty, let first = nearest(in: faces) {
            idleSince = nil
            seeingOff = nil
            mainID = first.id
            fidgeting = Self.newFidgeting
            engagedUntil = now + Self.engagement
            var welcome: Double?
            if let departure, now - departure.time <= Self.welcome.within,
               hypot(first.point.x - departure.point.x, first.point.y - departure.point.y) <= Self.welcome.near {
                welcome = min(1, 0.5 + 0.5 * (now - departure.time) / Self.welcome.within)
            }
            departure = nil
            if let waking, waking.end > now {
                entrance = .waking(start: waking.start, end: waking.end, welcome: welcome)
            } else {
                entrance = .pause(until: now + Self.entrancePause, welcome: welcome)
            }
            spell = .interrupted(since: now)
        } else if let arrival = faces.first(where: { face in !previous.contains { $0.id == face.id } }) {
            _ = random.unit()
            newcomer = (arrival.id, now, nil)
        }
    }

    mutating func noteInput(at now: TimeInterval) {
        if faces.isEmpty {
            if idleSince != nil { idleSince = now }
        } else {
            engagedUntil = now + Self.engagement
        }
    }

    func idlePose(at now: TimeInterval) -> InteractionPose {
        guard let idleSince else { return InteractionPose() }
        return InteractionIdle.pose(elapsed: now - idleSince)
    }

    mutating func candidates(at now: TimeInterval, glancing: Bool, responses: inout Responses) -> [AttentionCandidate] {
        if let off = seeingOff, now >= off.until { seeingOff = nil }
        if let off = seeingOff {
            var look = candidate(.person, interest: Self.transitionInterest, pose: InteractionPose(gaze: .camera(off.target)),
                                 why: .seeingOff, state: .seeingOff)
            look.interrupts = true
            var list = [look]
            if !faces.isEmpty { list.append(ownBusiness(at: now)) }
            return list
        }
        guard !faces.isEmpty else { return [] }
        if mainID == nil || !faces.contains(where: { $0.id == mainID }) {
            guard let replacement = nearest(in: faces) else { return hidden(at: now) }
            mainID = replacement.id
            fidgeting = Self.newFidgeting
            if newcomer?.id == replacement.id { newcomer = nil }
            cause = nil
            interrupt(at: now)
        }
        guard let main = faces.first(where: { $0.id == mainID }), main.isVisible else { return hidden(at: now) }
        if glancing {
            if pausedAt == nil { pausedAt = now }
        } else {
            resume(at: now)
        }
        mainTarget = main.target

        if let entrance {
            if let look = advance(entrance, main: main, at: now, responses: &responses) {
                return [look, ownBusiness(at: now)]
            }
        }

        if focused || isCompany, !glancing, let nearer = nearest(in: faces), nearer.id != main.id,
           nearer.size > main.size * Self.nearerBy, isLooking(checkIn: false) || isCompany {
            mainID = nearer.id
            mainTarget = nearer.target
            fidgeting = Self.newFidgeting
            if newcomer?.id == nearer.id { newcomer = nil }
            engagedUntil = now + Self.engagement
            cause = .someoneNearer
            interrupt(at: now)
            return [personCandidate(nearer, at: now), ownBusiness(at: now)]
        }
        if let moved = main.lastMotion, moved > answeredMotion, moved > spell.start || !isAway {
            answeredMotion = moved
            if fidgeting.responds(at: now) {
                engagedUntil = now + Self.engagement
                if !focused || isLooking(checkIn: true) {
                    movedAt = now
                    cause = .theyMoved
                    if focused { beginLooking(at: now) }
                }
            }
        }
        var list = [personCandidate(main, at: now)]
        if !glancing, let other = otherPerson(main: main, at: now, responses: &responses) { list.append(other) }
        list.append(ownBusiness(at: now))
        return list
    }

    mutating func focusChanged(from old: AttentionTarget?, to new: AttentionTarget, at now: TimeInterval) {
        if old == .person, new != .person {
            focused = false
            if entrance != nil {
                entrance = nil
                interrupt(at: now)
            } else if new == .ownBusiness {
                if case .looking(_, _, let base, let checkIn) = spell, !checkIn, now < engagedUntil {
                    lookAway = nextLookAway()
                    let length = random.normal(mean: Self.away.mean, deviation: Self.away.deviation, in: Self.away.range)
                    spell = .away(start: now, end: now + length, base: max(base, Self.engagedBase))
                } else {
                    beginCompany(at: now)
                }
            } else {
                interrupt(at: now)
            }
        }
        if new == .person, old != .person {
            focused = true
            if entrance == nil, seeingOff == nil { beginLooking(at: now) }
        }
    }

    mutating func refreshed(_ target: AttentionTarget, at now: TimeInterval) -> AttentionCandidate? {
        guard seeingOff == nil, entrance == nil, let main = faces.first(where: { $0.id == mainID }), main.isVisible
        else { return nil }
        switch target {
        case .person: return personCandidate(main, at: now)
        case .ownBusiness: return ownBusiness(at: now)
        default: return nil
        }
    }

    mutating func didGlance(at target: AttentionTarget, at now: TimeInterval) {
        guard case .bystander(let id) = target else { return }
        if newcomer?.id == id {
            newcomer = nil
            if now >= nextWideGreeting { nextWideGreeting = now + Self.greetingEvery }
            engagedUntil = now + Self.engagement
            if !focused { interrupt(at: now) }
        } else {
            _ = bystanders.responds(at: now)
            answeredMoves.removeAll { $0.id == id }
            answeredMoves.append((id, faces.first { $0.id == id }?.lastMotion ?? now))
            if isAway { interrupt(at: now) }
        }
    }

    private func candidate(_ target: AttentionTarget, interest: Double, pose: InteractionPose, why: GazeReason,
                           state: BehaviorState) -> AttentionCandidate {
        AttentionCandidate(target: target, interest: min(Self.highest, interest), pose: pose, why: why, state: state)
    }

    private mutating func personCandidate(_ face: CameraFace, at now: TimeInterval) -> AttentionCandidate {
        let interest = personInterest(at: now)
        var why = GazeReason.eyeContact
        var state = BehaviorState.eyeContact
        if case .looking(let start, _, _, let checkIn) = spell, focused {
            if checkIn { why = .checkingIn; state = .checkIn }
            if let cause, now - start <= 0.5 { why = cause } else { cause = nil }
        } else if let cause {
            why = cause
        }
        let pose = InteractionPose(gaze: .camera(face.target))
        lastPerson = (pose, interest)
        var person = candidate(.person, interest: interest, pose: pose, why: why, state: state)
        person.interrupts = now - movedAt < Self.moved.hold
        return person
    }

    private func personInterest(at now: TimeInterval) -> Double {
        let base = now < engagedUntil ? Self.engagedBase : Self.companyBase
        let since = now - movedAt
        let moved = since < Self.moved.hold ? Self.moved.amount
            : Self.moved.amount * exp(-(since - Self.moved.hold) / Self.moved.fade)
        switch spell {
        case .looking(let start, let end, let spellBase, _):
            let top = max(base, spellBase, Self.rested)
            return top - (top - Self.tired) * progress(now, start, end) + moved
        case .away(let start, let end, let spellBase), .company(let start, let end, let spellBase):
            return Self.tired + (Self.rested - Self.tired) * progress(now, start, end) + max(0, base - spellBase) + moved
        case .interrupted:
            return max(base, Self.engagedBase) + moved
        }
    }

    private func progress(_ now: TimeInterval, _ start: TimeInterval, _ end: TimeInterval) -> Double {
        end > start ? (now - start) / (end - start) : 1
    }

    private mutating func otherPerson(main: CameraFace, at now: TimeInterval,
                                      responses: inout Responses) -> AttentionCandidate? {
        if var newcomer {
            if now - newcomer.arrivedAt > Self.newcomerNews {
                self.newcomer = nil
            } else if let arrival = faces.first(where: { $0.id == newcomer.id && $0.isVisible }), arrival.id != main.id {
                let wide = now >= nextWideGreeting
                if wide, newcomer.response == nil {
                    newcomer.response = responses.draw(.newcomer)
                    self.newcomer = newcomer
                }
                let gaze = InteractionGaze.camera(arrival.target)
                let pose = wide ? (newcomer.response ?? Responses.table[.newcomer]![0]).pose(gaze: gaze, elapsed: now - newcomer.arrivedAt)
                    : InteractionPose(gaze: gaze)
                var glance = candidate(.bystander(arrival.id), interest: Self.newcomerInterest, pose: pose,
                                       why: .newcomer, state: .glance)
                glance.interrupts = true
                glance.glanceOnly = true
                glance.glance = wide ? Self.wideGlance : Self.glance
                return glance
            }
        }
        guard bystanders.wouldRespond(at: now) else { return nil }
        let mover = faces.first { face in
            guard face.isVisible, face.id != main.id, let moved = face.lastMotion, moved > spell.start else { return false }
            return moved > (answeredMoves.first { $0.id == face.id }?.time ?? -.infinity)
        }
        guard let mover else { return nil }
        var glance = candidate(.bystander(mover.id), interest: Self.moverInterest,
                               pose: InteractionPose(gaze: .camera(mover.target)), why: .someoneElseMoved, state: .glance)
        glance.glanceOnly = true
        return glance
    }

    private mutating func ownBusiness(at now: TimeInterval) -> AttentionCandidate {
        let pose: InteractionPose
        let why: GazeReason
        let state: BehaviorState
        if isCompany {
            if now >= restUntil { restSomewhere(at: now) }
            pose = InteractionPose(gaze: .relative(restingOn))
            why = .keepingCompany
            state = .company
        } else {
            pose = InteractionPose(gaze: .relative(lookAway))
            why = .lookingAway
            state = .lookingAway
        }
        lastOwn = pose
        return candidate(.ownBusiness, interest: AttentionParameters.ownBusiness, pose: pose, why: why, state: state)
    }

    private mutating func hidden(at now: TimeInterval) -> [AttentionCandidate] {
        if pausedAt == nil { pausedAt = now }
        let person = lastPerson ?? (InteractionPose(), Self.engagedBase)
        return [candidate(.person, interest: person.interest, pose: person.pose, why: .hidden, state: .hidden),
                candidate(.ownBusiness, interest: AttentionParameters.ownBusiness, pose: lastOwn, why: .hidden, state: .hidden)]
    }

    private mutating func advance(_ current: Entrance, main: CameraFace, at now: TimeInterval,
                                  responses: inout Responses) -> AttentionCandidate? {
        var phase = current
        switch phase {
        case .pause(let until, let welcome) where now >= until, .waking(_, let until, let welcome) where now >= until:
            if let welcome {
                var length = random.uniform(Self.welcome.length)
                if welcome < Self.symbolAlways { _ = random.unit() }
                let answer = responses.draw(.welcome)
                if let then = answer.then { length = max(length, then.after + Self.welcome.secondStep) }
                phase = .welcome(start: now, until: now + length, intensity: welcome)
                entranceResponse = answer
            } else {
                phase = .look(until: now + Self.entranceLook)
                _ = random.unit()
                entranceResponse = responses.draw(.newcomer)
            }
        case .look(let until) where now >= until, .welcome(_, let until, _) where now >= until:
            entrance = nil
            if focused { beginLooking(at: now) } else { interrupt(at: now) }
            return nil
        default:
            break
        }
        entrance = phase
        let target = CameraGazeTarget(point: main.point, faceSize: main.dimensions, person: main.id)
        var pose: InteractionPose
        let why: GazeReason
        var state = BehaviorState.entrance
        switch phase {
        case .pause:
            pose = InteractionPose()
            why = .noticing
        case .waking(let start, let end, _):
            pose = InteractionIdle.wakingPose(progress: (now - start) / max(0.01, end - start))
            why = .waking
            state = .waking
        case .look(let until):
            let answer = entranceResponse ?? Responses.table[.newcomer]![0]
            pose = answer.pose(gaze: .camera(target), elapsed: now - (until - Self.entranceLook))
            why = .noticing
        case .welcome(let start, _, let strength):
            let answer = entranceResponse ?? Responses.table[.welcome]![0]
            pose = answer.pose(gaze: .camera(target), elapsed: now - start)
            if pose.expression != .relaxed { pose.intensity = min(1, pose.intensity * Self.welcomeScale(strength)) }
            why = .welcome
            state = .welcome
        }
        var look = candidate(.person, interest: Self.transitionInterest, pose: pose, why: why, state: state)
        look.interrupts = true
        return look
    }

    private var isAway: Bool {
        if case .away = spell { return true }
        return false
    }

    private var isCompany: Bool {
        if case .company = spell { return true }
        return false
    }

    private func isLooking(checkIn: Bool) -> Bool {
        if case .looking(_, _, _, let isCheckIn) = spell { return isCheckIn == checkIn }
        return false
    }

    private mutating func beginLooking(at now: TimeInterval) {
        let checkIn = now >= engagedUntil
        let length = checkIn ? random.uniform(Self.checkIn.length)
            : random.normal(mean: Self.dwell.mean, deviation: Self.dwell.deviation, in: Self.dwell.range)
        spell = .looking(start: now, end: now + length, base: checkIn ? Self.companyBase : Self.engagedBase, checkIn: checkIn)
    }

    private mutating func beginCompany(at now: TimeInterval) {
        spell = .company(start: now, end: now + random.uniform(Self.checkIn.every), base: Self.companyBase)
        restSomewhere(at: now)
    }

    private mutating func interrupt(at now: TimeInterval) {
        spell = .interrupted(since: now)
        if focused { beginLooking(at: now) }
    }

    private mutating func resume(at now: TimeInterval) {
        guard let pausedAt else { return }
        let delay = now - pausedAt
        self.pausedAt = nil
        spell = spell.shifted(by: delay)
        restUntil += delay
        switch entrance {
        case .pause(let until, let welcome): entrance = .pause(until: until + delay, welcome: welcome)
        case .waking(let start, let end, let welcome): entrance = .waking(start: start + delay, end: end + delay, welcome: welcome)
        case .look(let until): entrance = .look(until: until + delay)
        case .welcome(let start, let until, let intensity): entrance = .welcome(start: start + delay, until: until + delay, intensity: intensity)
        case nil: break
        }
    }

    private mutating func nextLookAway() -> CGPoint {
        let reach = CGFloat(random.uniform(Self.awayReach))
        let drift = CGFloat(random.uniform(-0.06...0.06))
        let pick = random.unit()
        let lean = CGFloat(random.uniform(-0.15...0.15))
        if pick < Self.awaySideways {
            let side: CGFloat = lastAwaySide == 0 ? (random.unit() < 0.5 ? -1 : 1) : -lastAwaySide
            if !othersSides.contains(side) {
                lastAwaySide = side
                return CGPoint(x: side * reach, y: drift)
            }
            return CGPoint(x: lean, y: reach * 0.7)
        }
        if pick < Self.awaySideways + Self.awayDownwards {
            return CGPoint(x: lean, y: reach * 0.7)
        }
        return CGPoint(x: lean, y: -reach * 0.6)
    }

    private var othersSides: Set<CGFloat> {
        guard let main = faces.first(where: { $0.id == mainID }) else { return [] }
        return Set(faces.compactMap { face -> CGFloat? in
            guard face.isVisible, face.id != main.id, abs(face.point.x - main.point.x) > 0.15 else { return nil }
            return face.point.x > main.point.x ? 1 : -1
        })
    }

    private mutating func restSomewhere(at now: TimeInterval) {
        restingOn = CGPoint(x: CGFloat(random.uniform(-0.28...0.28)), y: CGFloat(random.uniform(-0.10...0.14)))
        restUntil = now + random.uniform(Self.restOn)
    }

    private func nearest(in faces: [CameraFace]) -> CameraFace? {
        faces.filter(\.isVisible).reduce(nil) { best, face in
            guard let best else { return face }
            return face.size > best.size ? face : best
        }
    }
}

struct HandInteraction {
    static let interest = (base: 0.6, motion: 0.3, highest: 0.9, hold: 0.4, fade: 0.5)
    static let stillBefore: TimeInterval = 1.5
    static let freshness = (first: 3.0, longest: 30.0, forgetAfter: 45.0)
    static let tiresAfter = 5.0...9.0
    static let catchUpEvery = MouseInteraction.catchUpEvery

    private var hands: [CameraHand] = []
    private var move: (id: Int, start: TimeInterval, lastMotion: TimeInterval, motion: CGFloat, news: Bool)?
    private var habituation = Habituation(first: freshness.first, longest: freshness.longest,
                                          forgetAfter: freshness.forgetAfter)
    private var path = PointerPath()
    private var teasing: Teasing
    private var watched: (id: Int, tiresAt: TimeInterval)?
    private var tired = false
    private var seeingOff: (id: Int, point: CGPoint, until: TimeInterval)?
    private var caughtUp: CGPoint?
    private var nextCatchUp: TimeInterval = 0
    private var dizzyAt: CGPoint?
    private var lastPhase = Teasing.Phase.calm
    private var lastSeen: (id: Int, point: CGPoint)?
    private var random: GazeRandom

    init(random: GazeRandom, at now: TimeInterval) {
        var random = random
        teasing = Teasing(random: GazeRandom(seed: random.next()), at: now)
        self.random = random
    }

    var phase: Teasing.Phase { teasing.phase }

    @discardableResult
    mutating func observe(_ current: [CameraHand], at now: TimeInterval) -> Bool {
        hands = current
        if let watched, !current.contains(where: { $0.id == watched.id && $0.isVisible }) {
            if let lastSeen, lastSeen.id == watched.id {
                seeingOff = (watched.id, lastSeen.point, now + random.uniform(CameraInteraction.seeingOff))
            }
            self.watched = nil
        }
        let moving = current.filter { $0.isVisible && $0.lastMotion != nil }
            .max { ($0.lastMotion ?? 0, $0.motion) < ($1.lastMotion ?? 0, $1.motion) }
        guard let hand = moving, let moved = hand.lastMotion else { return false }
        lastSeen = (hand.id, hand.point)
        if let move, move.id == hand.id, moved - move.lastMotion < Self.stillBefore {
            self.move = (move.id, move.start, max(move.lastMotion, moved), hand.motion, move.news)
        } else if move?.id != hand.id || moved > (move?.lastMotion ?? -.infinity) {
            if move?.id != hand.id { path = PointerPath() }
            move = (hand.id, moved, moved, hand.motion, habituation.responds(at: moved))
            tired = false
        }
        let scale = 22 / max(0.02, hand.dimensions.width)
        guard path.move(to: CGPoint(x: hand.point.x * scale, y: hand.point.y * scale), at: now) else { return false }
        teasing.add(.shake, Teasing.wave, at: now)
        return true
    }

    mutating func focusChanged(to target: AttentionTarget, at now: TimeInterval) {
        if case .hand(let id) = target {
            if watched?.id != id { watched = (id, now + random.uniform(Self.tiresAfter)) }
        } else {
            watched = nil
        }
    }

    mutating func candidates(at now: TimeInterval) -> [AttentionCandidate] {
        teasing.advance(to: now)
        if teasing.phase != lastPhase {
            lastPhase = teasing.phase
            if teasing.phase == .dizzy { dizzyAt = caughtUp ?? lastSeen?.point }
        }
        if let off = seeingOff {
            if now < off.until {
                var look = AttentionCandidate(target: .hand(off.id), interest: CameraInteraction.transitionInterest,
                                              pose: InteractionPose(gaze: .hand(off.point)), why: .seeingOff, state: .seeingOff)
                look.interrupts = true
                return [look]
            }
            seeingOff = nil
        }
        guard let move, let point = hands.first(where: { $0.id == move.id && $0.isVisible })?.point else { return [] }
        if teasing.phase == .dizzy {
            var dizzy = AttentionCandidate(target: .hand(move.id), interest: CameraInteraction.highest,
                                           pose: InteractionPose(expression: .dizzy, gaze: .hand(dizzyAt ?? point),
                                                                 intensity: MouseInteraction.lastingStrength, symbol: .stars),
                                           why: .dizzy, state: .dizzy)
            dizzy.interrupts = true
            return [dizzy]
        }
        guard move.news else { return [] }
        let teased = [.eager, .wild, .behind].contains(teasing.phase)
        if let watched, watched.id == move.id, now >= watched.tiresAt, !teased { tired = true }
        guard !tired else { return [] }
        let since = now - move.lastMotion
        let fading = since < Self.interest.hold ? 1 : exp(-(since - Self.interest.hold) / Self.interest.fade)
        let interest = min(Self.interest.highest, Self.interest.base + Self.interest.motion * Double(move.motion)) * fading
        guard interest > 0.05 else { return [] }
        var pose = InteractionPose(gaze: .hand(point))
        var why = GazeReason.hand
        var state = BehaviorState.following
        switch teasing.phase {
        case .eager, .wild:
            pose.expression = .squint
            pose.intensity = teasing.excitement(at: now)
            why = teasing.phase == .eager ? .eager : .wild
            state = teasing.phase == .eager ? .eager : .wild
            caughtUp = nil
        case .behind:
            if caughtUp == nil || now >= nextCatchUp {
                caughtUp = point
                nextCatchUp = now + random.uniform(Self.catchUpEvery)
            }
            pose.gaze = .hand(caughtUp ?? point)
            pose.symbol = .question
            why = .cannotKeepUp
            state = .behind
        default:
            caughtUp = nil
        }
        return [AttentionCandidate(target: .hand(move.id), interest: min(CameraInteraction.highest, interest),
                                   pose: pose, why: why, state: state)]
    }
}
