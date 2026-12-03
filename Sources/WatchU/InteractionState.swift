import CoreGraphics
import Foundation

enum InteractionGaze: Equatable {
    case relative(CGPoint)
    case pointer(CGPoint)
    case camera(CameraGazeTarget)
    case hand(CGPoint)
}


struct InteractionPose: Equatable {
    var expression: EyeExpression = .relaxed
    var gaze: InteractionGaze = .relative(.zero)
    var intensity: Double = 1
    var variant: Int = 0
    var drowsiness: Double = 0
    var symbol: ExpressionSymbol?
}

extension InteractionPose {
    var detail: ExpressionDetail {
        ExpressionDetail(intensity: intensity, variant: variant, drowsiness: drowsiness, symbol: symbol)
    }
}

struct InteractionState {
    static let pointerHold: TimeInterval = 1
    static let inputInterest = 1.0
    static let followInterest = 0.5

    private var pointer: MouseInteraction
    private var camera: CameraInteraction?
    private var hands: HandInteraction?
    private var selector: AttentionSelector
    private var hasCameraFrame = false
    private var hasVisibleFace = false
    private var lastInput: (point: CGPoint, time: TimeInterval)?
    private var lastInputHoldsGaze = true
    private(set) var why = GazeReason.resting
    private(set) var state = BehaviorState.idle
    private(set) var activity = ActivitySense()
    private(set) var cameraPower: (change: CameraPower.Change, time: TimeInterval)?
    private(set) var drowsiness: Drowsiness
    private var desk: DeskReaction?
    private var deskRandom: GazeRandom
    private var responses: Responses
    private(set) var spirit: Spirit

    init(cameraEnabled: Bool, avatar: AvatarManifest? = nil, seed: UInt64? = nil, at now: TimeInterval) {
        pointer = MouseInteraction(random: seed.map { GazeRandom(seed: $0 &+ 1) } ?? GazeRandom(), at: now)
        camera = cameraEnabled ? CameraInteraction(random: seed.map { GazeRandom(seed: $0) } ?? GazeRandom()) : nil
        hands = cameraEnabled ? HandInteraction(random: seed.map { GazeRandom(seed: $0 &+ 4) } ?? GazeRandom(), at: now) : nil
        selector = AttentionSelector(at: now)
        drowsiness = Drowsiness(random: seed.map { GazeRandom(seed: $0 &+ 2) } ?? GazeRandom(), at: now)
        deskRandom = seed.map { GazeRandom(seed: $0 &+ 3) } ?? GazeRandom()
        responses = Responses(random: seed.map { GazeRandom(seed: $0 &+ 5) } ?? GazeRandom())
        spirit = Spirit(at: now)
    }

    var seesFace: Bool { hasVisibleFace }

    var seesSomeone: Bool { activity.seesSomeone }

    mutating func noteActivity(_ stir: Stir, at now: TimeInterval) {
        activity.note(stir, at: now)
        rouse(Self.strength(of: stir), at: now)
        if case .desk(let felt) = stir {
            if felt == .pickedUp { desk = nil }
            if let reaction = DeskReaction(felt, at: now, random: &deskRandom) { desk = reaction }
        }
    }

    mutating func feel(_ stir: DeskStir, at now: TimeInterval) {
        noteActivity(.desk(stir), at: now)
    }

    mutating func noteCameraPower(_ change: CameraPower.Change, at now: TimeInterval) {
        cameraPower = (change, now)
        if change == .off { drowsiness.cameraTurnedOff(at: now) }
    }

    private mutating func rouse(_ strength: Drowsiness.Strength, at now: TimeInterval, isTap: Bool = false) {
        spirit.note(strength, at: now)
        if drowsiness.stir(strength, at: now, isTap: isTap) == .asleep, responses.wakesDazed(spirit: spirit.level(at: now)) {
            drowsiness.comeToDazed(at: now)
        }
    }

    static func strength(of stir: Stir) -> Drowsiness.Strength {
        switch stir {
        case .click, .finger, .desk(.pickedUp): .strong
        case .desk(.busy): .medium
        case .person, .hand, .pointer, .systemInput, .desk: .weak
        }
    }


    var focus: AttentionTarget { selector.focus }

    var teasing: Teasing.Phase { pointer.phase }

    mutating func sampleMouse(_ sample: MouseGazeSampler.Sample?, dragging: Bool, holding: Bool = false,
                              at now: TimeInterval) {
        let stir: Stir? = sample.flatMap { $0.didInteract || holding ? (holding ? .finger : .pointer) : nil }
        if let sample, let stir {
            activity.note(stir, at: now)
            lastInput = (sample.point, now)
            lastInputHoldsGaze = true
            camera?.noteInput(at: now)
        }
        let effectiveSample = holding ? sample.map { MouseGazeSampler.Sample(point: $0.point, didInteract: true) } : sample
        let shook = pointer.sample(effectiveSample, dragging: dragging, keepsClickOnExit: camera != nil, at: now)
        if let stir { rouse(shook ? .strong : Self.strength(of: stir), at: now, isTap: stir == .finger) }
    }

    mutating func endStroke() {
        pointer.endStroke()
    }

    mutating func observeCamera(_ observation: CameraObservation, at now: TimeInterval) {
        guard camera != nil else { return }
        for stir in activity.observe(observation, at: now) {
            let near = stir == .person && observation.faces.contains {
                $0.isVisible && $0.dimensions.width >= Drowsiness.nearFace
            }
            rouse(near ? .strong : Self.strength(of: stir), at: now)
        }
        if hands?.observe(observation.hands, at: now) == true { rouse(.strong, at: now) }
        switch observation {
        case .frame(let faces, _):
            hasCameraFrame = true
            hasVisibleFace = faces.contains(where: \.isVisible)
            if hasVisibleFace { pointer.keepAwake(at: now) }
        case .unavailable:
            hasCameraFrame = false
            hasVisibleFace = false
        }
        camera?.observe(observation, at: now, waking: drowsiness.wakingSpan)
    }

    mutating func click(at point: CGPoint, time now: TimeInterval, tracksPointer: Bool = true, onCharacter: Bool? = nil) {
        activity.note(.click, at: now)
        rouse(.strong, at: now, isTap: true)
        lastInput = (point, now)
        lastInputHoldsGaze = tracksPointer
        camera?.noteInput(at: now)
        responses.liveliness = spirit.effective(at: now, drowsiness: drowsiness.level(at: now))
        pointer.click(at: point, time: now, tracksPointer: tracksPointer, onCharacter: onCharacter, responses: &responses)
    }

    mutating func pose(at now: TimeInterval) -> InteractionPose {
        let input = pointer.pose(at: now)
        let cameraLive = camera != nil && hasCameraFrame
        let recentInput = lastInput.map { now - $0.time < Self.pointerHold } == true
        var candidates: [AttentionCandidate] = []
        if cameraLive, var camera {
            responses.liveliness = spirit.effective(at: now, drowsiness: drowsiness.level(at: now))
            candidates = camera.candidates(at: now, glancing: selector.glancing != nil, responses: &responses)
            self.camera = camera
        }
        if cameraLive, var hands {
            let place = candidates.firstIndex { $0.target == .ownBusiness } ?? candidates.endIndex
            candidates.insert(contentsOf: hands.candidates(at: now), at: place)
            self.hands = hands
        }

        var direct: AttentionCandidate?
        switch pointer.kind {
        case .reaction:
            direct = pointerCandidate(input, interest: Self.inputInterest)
        default:
            if cameraLive, recentInput, lastInputHoldsGaze, let lastInput {
                if pointer.kind == .idle {
                    var held = pointerCandidate(InteractionPose(gaze: .pointer(lastInput.point)), interest: Self.inputInterest)
                    held.why = .pointer
                    held.state = .following
                    direct = held
                } else {
                    direct = pointerCandidate(input, interest: Self.inputInterest)
                }
            } else if pointer.kind == .behind {
                direct = pointerCandidate(input, interest: cameraLive ? Self.followInterest : Self.inputInterest)
            } else if pointer.kind == .follow || pointer.kind == .ignoring {
                direct = pointerCandidate(input, interest: Self.followInterest)
            }
        }
        if let direct { candidates.append(direct) }
        if let reaction = desk {
            if reaction.isOver(at: now) { desk = nil } else { candidates.append(reaction.candidate(at: now)) }
        }

        if !candidates.contains(where: { $0.target == .ownBusiness }) {
            candidates.append(ownBusiness(input, cameraLive: cameraLive, at: now))
        }
        selector.glanceScale = responses.glanceScale
        let choice = selector.choose(candidates, at: now)
        var chosen = choice.candidate
        if choice.leftFocus != nil { hands?.focusChanged(to: selector.focus, at: now) }
        if cameraLive, var camera {
            if let left = choice.leftFocus {
                camera.focusChanged(from: left, to: selector.focus, at: now)
                if let fresh = camera.refreshed(chosen.target, at: now) { chosen = fresh }
            }
            if choice.startedGlance { camera.didGlance(at: chosen.target, at: now) }
            self.camera = camera
        }
        why = chosen.why
        state = chosen.state
        return sleepy(chosen, at: now)
    }

    private mutating func sleepy(_ chosen: AttentionCandidate, at now: TimeInterval) -> InteractionPose {
        let level = drowsiness.level(at: now)
        let stage = drowsiness.stage(at: now)
        var pose = chosen.pose
        let sunk = InteractionGaze.relative(CGPoint(x: 0, y: 0.2))
        if let progress = drowsiness.wakingProgress(at: now) {
            pose = InteractionIdle.wakingPose(progress: progress, style: drowsiness.wakingStyle)
            pose.drowsiness = max(pose.drowsiness, level)
            why = .waking
            state = .waking
            return pose
        }
        if stage >= .asleep {
            why = .resting
            state = stage == .deepSleep ? .deepSleep : .asleep
            return InteractionPose(expression: .sleeping, gaze: sunk, drowsiness: level, symbol: .snores)
        }
        let nod = drowsiness.nod(at: now)
        if nod?.shut == true {
            why = .resting
            state = .nodding
            return InteractionPose(expression: .sleeping, gaze: sunk, drowsiness: level)
        }
        let falling = drowsiness.isFalling(at: now)
        guard stage >= .settling || falling else { return pose }
        let settled = CGFloat(min(1, level / Self.drowsyLevel))
        if chosen.target == .ownBusiness, case .relative(let point) = pose.gaze {
            let rest = stage >= .drowsy ? CGPoint(x: 0, y: nod?.startled == true ? 0.05 : 0.16)
                : CGPoint(x: point.x * (1 - 0.7 * settled), y: point.y * (1 - 0.7 * settled) + 0.12 * settled)
            pose.gaze = .relative(rest)
            if stage >= .settling { state = stage == .settling ? .settling : stage == .drowsy ? .drowsy : .nodding }
        }
        if stage >= .drowsy || falling, pose.expression == .relaxed {
            pose.expression = .drowsy
            pose.intensity = level
            if pose.symbol == nil, stage >= .drowsy { pose.symbol = stage == .nodding ? .z : .puff }
        }
        pose.drowsiness = level
        return pose
    }

    private static let drowsyLevel = Drowsiness.levels[Drowsiness.Stage.drowsy.rawValue]

    private func pointerCandidate(_ pose: InteractionPose, interest: Double) -> AttentionCandidate {
        let state: BehaviorState
        switch (pointer.kind, pointer.phase) {
        case (.behind, _): state = .behind
        case (_, .dizzy): state = .dizzy
        case (_, .angry): state = .angry
        case (_, .ignoring): state = .ignoring
        case (_, .peeking): state = .peeking
        case (.reaction, _): state = .tapReaction
        case (_, .bored): state = .bored
        case (_, .eager): state = .eager
        case (_, .wild): state = .wild
        default: state = .following
        }
        var candidate = AttentionCandidate(target: .pointer, interest: interest, pose: pose, why: pointer.reason, state: state)
        candidate.interrupts = true
        return candidate
    }

    private func ownBusiness(_ input: InteractionPose, cameraLive: Bool, at now: TimeInterval) -> AttentionCandidate {
        var pose = input
        var why = pointer.reason
        if cameraLive, let camera {
            let idleDelay = InteractionIdle.drowsyAfter
            if lastInput.map({ now - $0.time < idleDelay }) != true {
                pose = camera.idlePose(at: now)
                why = .nobody
            }
        }
        let state: BehaviorState = why == .bored ? .bored : .idle
        return AttentionCandidate(target: .ownBusiness, interest: AttentionParameters.ownBusiness, pose: pose,
                                  why: why, state: state)
    }
}

enum InteractionIdle {
    static let drowsyAfter: TimeInterval = 22
    static let startAwake: TimeInterval = 0.5

    static func pose(elapsed: TimeInterval) -> InteractionPose {
        InteractionPose(gaze: .relative(GazeDrift.point(at: elapsed)))
    }

    static func wakingPose(progress: Double, style: Drowsiness.WakingStyle = .slow) -> InteractionPose {
        let lift = CGFloat(min(1, max(0, progress) / 0.5))
        let rising = InteractionGaze.relative(CGPoint(x: 0, y: 0.16 - 0.10 * lift))
        switch style {
        case .startled:
            return InteractionPose(expression: .wide, gaze: .relative(CGPoint(x: 0, y: -0.05)), symbol: .exclamation)
        case .slow:
            guard progress < 0.5 else { return InteractionPose(symbol: .puff) }
            return InteractionPose(expression: .drowsy, gaze: rising, intensity: 0.8, variant: 1, drowsiness: 0.5)
        case .dazed:
            return InteractionPose(gaze: rising, variant: 2, symbol: .question)
        }
    }
}

struct Drowsiness {
    enum Stage: Int, Comparable, CaseIterable {
        case awake, settling, drowsy, nodding, asleep, deepSleep
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }

    enum Strength { case weak, medium, strong }

    enum WakingStyle { case startled, slow, dazed }

    enum Woken { case nodding, asleep, deepSleep }

    static let onset: TimeInterval = 600
    static let stages: [TimeInterval] = [240, 240, 360]
    static let scale = 0.75...1.25
    static let deepAfter: TimeInterval = 600
    static let levels: [Double] = [0, 0, 0.25, 0.5, 0.8, 0.9]
    static let weakEvery: TimeInterval = 2
    static let waking = 0.5...1.2
    static let tapWaking: TimeInterval = 0.15
    static let dazedLength: TimeInterval = 0.8
    static let fall = 0.2...0.6
    static let nodGap = (first: 18.0, last: 4.0)
    static let nodLength = (first: 1.0, last: 6.0)
    static let nearFace: CGFloat = 0.08

    private var anchor: TimeInterval
    private var factor: Double
    private var nodSeed: UInt64
    private var lastStepBack: TimeInterval = -.infinity
    private(set) var wakingSpan: (start: TimeInterval, end: TimeInterval)?
    private(set) var wakingStyle = WakingStyle.startled
    private var falling: (start: TimeInterval, end: TimeInterval, from: Double)?
    private var random: GazeRandom

    init(random: GazeRandom, at now: TimeInterval) {
        self.random = random
        anchor = now
        factor = 1
        nodSeed = 0
        newSpell()
    }

    private var starts: [TimeInterval] {
        let settling = Self.onset
        let drowsy = settling + Self.stages[0] * factor
        let nodding = drowsy + Self.stages[1] * factor
        let asleep = nodding + Self.stages[2] * factor
        return [0, settling, drowsy, nodding, asleep, asleep + Self.deepAfter]
    }

    func stage(at now: TimeInterval) -> Stage {
        let quiet = now - anchor
        let starts = starts
        return Stage.allCases.last { quiet >= starts[$0.rawValue] } ?? .awake
    }

    func level(at now: TimeInterval) -> Double {
        max(climb(at: now), fallingLevel(at: now) ?? 0)
    }

    func isFalling(at now: TimeInterval) -> Bool { fallingLevel(at: now) != nil }

    private func fallingLevel(at now: TimeInterval) -> Double? {
        guard let falling, now >= falling.start, now < falling.end else { return nil }
        let u = (now - falling.start) / max(0.01, falling.end - falling.start)
        return falling.from * (1 - u * u * (3 - 2 * u))
    }

    private func climb(at now: TimeInterval) -> Double {
        let quiet = now - anchor
        let starts = starts
        let stage = stage(at: now)
        guard stage != .awake else { return 0 }
        let index = stage.rawValue
        let from = Self.levels[index]
        let to = index + 1 < Self.levels.count ? Self.levels[index + 1] : 1
        let length = index + 1 < starts.count ? starts[index + 1] - starts[index] : Self.deepAfter
        return from + (to - from) * min(1, (quiet - starts[index]) / length)
    }

    func wakingProgress(at now: TimeInterval) -> Double? {
        guard let span = wakingSpan, now < span.end else { return nil }
        return max(0, (now - span.start) / max(0.01, span.end - span.start))
    }

    func nod(at now: TimeInterval) -> (shut: Bool, startled: Bool)? {
        guard stage(at: now) == .nodding else { return nil }
        let starts = starts
        let begin = anchor + starts[Stage.nodding.rawValue]
        let length = starts[Stage.asleep.rawValue] - starts[Stage.nodding.rawValue]
        var random = GazeRandom(seed: nodSeed)
        var time = begin
        while time <= now {
            let progress = min(1, (time - begin) / length)
            let gap = (Self.nodGap.first + (Self.nodGap.last - Self.nodGap.first) * progress) * random.uniform(0.7...1.3)
            let nod = (Self.nodLength.first + (Self.nodLength.last - Self.nodLength.first) * progress) * random.uniform(0.8...1.2)
            let shut = time + gap
            if now < shut { return (false, false) }
            if now < shut + nod { return (true, false) }
            if now < shut + nod + InteractionIdle.startAwake { return (false, true) }
            time = shut + nod
        }
        return (false, false)
    }

    static func quantized(_ level: Double) -> Int {
        Int((min(1, max(0, level)) * 15).rounded())
    }

    @discardableResult
    mutating func stir(_ strength: Strength, at now: TimeInterval, isTap: Bool = false) -> Woken? {
        if let span = wakingSpan, now < span.end {
            if isTap { wakingSpan = (span.start, min(span.end, now + Self.tapWaking)) }
            return nil
        }
        let stage = stage(at: now)
        switch (strength, stage) {
        case (.strong, .asleep), (.strong, .deepSleep), (.medium, .asleep):
            wakingStyle = stage == .deepSleep ? .slow : .startled
            wake(from: level(at: now), at: now)
            if isTap, let span = wakingSpan {
                wakingSpan = (span.start, min(span.end, now + Self.tapWaking))
                return nil
            }
            return strength == .strong ? (stage == .deepSleep ? .deepSleep : .asleep) : nil
        case (.strong, .nodding) where !isTap:
            fall(from: stage, at: now)
            restart(at: now)
            wakingStyle = .dazed
            wakingSpan = (now, now + Self.dazedLength)
            return .nodding
        case (.medium, .deepSleep):
            stepBack(from: stage, at: now)
        case (.weak, .deepSleep):
            break
        case (.weak, .awake), (.medium, _), (.strong, _):
            fall(from: stage, at: now)
            restart(at: now)
        case (.weak, _):
            guard now - lastStepBack >= Self.weakEvery else { return nil }
            lastStepBack = now
            stepBack(from: stage, at: now)
        }
        return nil
    }

    mutating func comeToDazed(at now: TimeInterval) {
        guard let span = wakingSpan, now < span.end else { return }
        wakingStyle = .dazed
        wakingSpan = (span.start, max(span.end, span.start + Self.dazedLength))
    }

    mutating func cameraTurnedOff(at now: TimeInterval) {
        if now - anchor < Self.onset { anchor = now - Self.onset }
    }

    private mutating func wake(from level: Double, at now: TimeInterval) {
        let depth = min(1, max(0, (level - Self.levels[Stage.asleep.rawValue]) / (1 - Self.levels[Stage.asleep.rawValue])))
        let length = Self.waking.lowerBound + (Self.waking.upperBound - Self.waking.lowerBound) * depth
        wakingSpan = (now, now + length)
        restart(at: now)
    }

    private mutating func restart(at now: TimeInterval) {
        let wasAwake = stage(at: now) == .awake
        anchor = now
        if !wasAwake { newSpell() }
    }

    private mutating func stepBack(from stage: Stage, at now: TimeInterval) {
        fall(from: stage, at: now)
        guard stage > .settling else { return restart(at: now) }
        anchor = now - starts[stage.rawValue - 1]
    }

    private mutating func fall(from stage: Stage, at now: TimeInterval) {
        guard stage == .drowsy || stage == .nodding else { return }
        let from = level(at: now)
        let depth = min(1, from / Self.levels[Stage.asleep.rawValue])
        falling = (now, now + Self.fall.lowerBound + (Self.fall.upperBound - Self.fall.lowerBound) * depth, from)
    }

    private mutating func newSpell() {
        factor = random.uniform(Self.scale)
        nodSeed = random.next()
    }
}

enum GazeReason: String, Codable {
    case resting
    case pointer
    case reaction
    case nobody
    case noticing
    case waking
    case eyeContact
    case lookingAway
    case theyMoved
    case newcomer
    case someoneElseMoved
    case someoneNearer
    case hidden
    case keepingCompany
    case checkingIn
    case cannotKeepUp
    case ignoring
    case annoyed
    case seeingOff
    case welcome
    case eager
    case wild
    case dizzy
    case bored
    case peeking
    case hand
    case startled
    case lookingAbout
}

struct GazeController {
    static let handReach: CGFloat = 0.8
    var followsDirectly = false
    var relativeScale: CGFloat = 1
    private(set) var trace = GazeTrace()
    private var eyeContact = EyeContactGaze()
    private var faceGlide = CameraFaceGlide()
    private var shift = GazeShift()
    private var rotation = CameraRotationSettle()
    private var lastTarget = CGPoint.zero

    init(followsDirectly: Bool = false, startingAt start: CGPoint = .zero) {
        self.followsDirectly = followsDirectly
        shift = GazeShift(point: start)
        lastTarget = start
    }

    var point: CGPoint { shift.point }

    mutating func rotationChanged(at time: TimeInterval) {
        rotation.rotationChanged(at: time)
    }

    @discardableResult
    mutating func step(_ pose: InteractionPose, why: GazeReason, seesFace: Bool, at now: TimeInterval,
                       elapsed: TimeInterval, override: CGPoint? = nil,
                       pointer: (CGPoint) -> CGPoint) -> CGPoint {
        eyeContact.notePresence(seesFace, at: now)
        let settle = rotation.step(at: now)
        if settle == .settled {
            eyeContact.reset()
            faceGlide.reset()
        }
        var target: CGPoint
        switch pose.gaze {
        case .relative(let point):
            target = CGPoint(x: max(-1, min(1, point.x * relativeScale)), y: max(-1, min(1, point.y * relativeScale)))
        case .pointer(let point): target = pointer(point)
        case .camera(let face):
            target = settle == .holding ? lastTarget : eyeContact.gaze(for: faceGlide.target(face, at: now), at: now)
        case .hand(let point):
            target = settle == .holding ? lastTarget
                : CGPoint(x: max(-1, min(1, point.x * Self.handReach)), y: max(-1, min(1, point.y * Self.handReach)))
        }
        if let override { target = override }
        if !target.x.isFinite || !target.y.isFinite { target = lastTarget }
        lastTarget = target
        let wasJumping = shift.isJumping
        if followsDirectly { shift = GazeShift(point: target) }
        else { shift.step(toward: target, elapsed: elapsed) }
        trace.note(why: override == nil ? why : .resting, expression: pose.expression, target: target,
                   jumped: shift.isJumping && !wasJumping, at: now)
        return shift.point
    }
}

struct GazeTrace {
    struct Entry: Equatable {
        var time: TimeInterval
        var why: GazeReason
        var expression: EyeExpression
        var target: CGPoint
        var jumped: Bool
    }

    static let capacity = 120

    private(set) var entries: [Entry] = []

    mutating func note(why: GazeReason, expression: EyeExpression, target: CGPoint, jumped: Bool, at time: TimeInterval) {
        if let last = entries.last, last.why == why, last.expression == expression, !jumped { return }
        entries.append(Entry(time: time, why: why, expression: expression, target: target, jumped: jumped))
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
    }

    var lines: [String] {
        guard let first = entries.first else { return [] }
        return entries.map { entry in
            String(format: "%7.2f  %@  %@  (%.2f, %.2f)%@", entry.time - first.time, entry.why.rawValue,
                   entry.expression.rawValue, entry.target.x, entry.target.y, entry.jumped ? "  jump" : "")
        }
    }
}

struct InteractionRecording: Equatable, Codable {
    enum Event: Equatable, Codable {
        case camera(CameraObservation)
        case mouse(MouseGazeSampler.Sample?, dragging: Bool, holding: Bool)
        case endStroke
        case click(CGPoint, tracksPointer: Bool, onCharacter: Bool? = nil)
        case activity(Stir)
        case cameraPower(CameraPower.Change)
        case pose
    }

    struct Step: Equatable, Codable {
        var time: TimeInterval
        var event: Event
    }

    struct Frame: Equatable {
        var time: TimeInterval
        var pose: InteractionPose
        var why: GazeReason
    }

    var seed: UInt64
    var cameraEnabled: Bool
    var start: TimeInterval
    var steps: [Step] = []

    func replay(avatar: AvatarManifest? = nil) -> [Frame] {
        var state = InteractionState(cameraEnabled: cameraEnabled, avatar: avatar, seed: seed, at: start)
        var frames: [Frame] = []
        for step in steps {
            switch step.event {
            case .camera(let observation): state.observeCamera(observation, at: step.time)
            case .mouse(let sample, let dragging, let holding):
                state.sampleMouse(sample, dragging: dragging, holding: holding, at: step.time)
            case .endStroke: state.endStroke()
            case .click(let point, let tracksPointer, let onCharacter):
                state.click(at: point, time: step.time, tracksPointer: tracksPointer, onCharacter: onCharacter)
            case .activity(let stir): state.noteActivity(stir, at: step.time)
            case .cameraPower(let change): state.noteCameraPower(change, at: step.time)
            case .pose:
                let pose = state.pose(at: step.time)
                frames.append(Frame(time: step.time, pose: pose, why: state.why))
            }
        }
        return frames
    }
}

struct RecordedInteraction {
    private(set) var state: InteractionState
    private(set) var recording: InteractionRecording

    init(cameraEnabled: Bool, avatar: AvatarManifest? = nil, seed: UInt64 = UInt64.random(in: .min ... .max), at now: TimeInterval) {
        state = InteractionState(cameraEnabled: cameraEnabled, avatar: avatar, seed: seed, at: now)
        recording = InteractionRecording(seed: seed, cameraEnabled: cameraEnabled, start: now)
    }

    var why: GazeReason { state.why }
    var seesFace: Bool { state.seesFace }
    var seesSomeone: Bool { state.seesSomeone }
    var lastActivity: TimeInterval? { state.activity.lastActivity }

    mutating func observeCamera(_ observation: CameraObservation, at now: TimeInterval) {
        recording.steps.append(.init(time: now, event: .camera(observation)))
        state.observeCamera(observation, at: now)
    }

    mutating func sampleMouse(_ sample: MouseGazeSampler.Sample?, dragging: Bool, holding: Bool = false, at now: TimeInterval) {
        recording.steps.append(.init(time: now, event: .mouse(sample, dragging: dragging, holding: holding)))
        state.sampleMouse(sample, dragging: dragging, holding: holding, at: now)
    }

    mutating func endStroke() {
        recording.steps.append(.init(time: recording.steps.last?.time ?? recording.start, event: .endStroke))
        state.endStroke()
    }

    mutating func click(at point: CGPoint, time now: TimeInterval, tracksPointer: Bool = true, onCharacter: Bool? = nil) {
        recording.steps.append(.init(time: now, event: .click(point, tracksPointer: tracksPointer, onCharacter: onCharacter)))
        state.click(at: point, time: now, tracksPointer: tracksPointer, onCharacter: onCharacter)
    }

    mutating func noteActivity(_ stir: Stir, at now: TimeInterval) {
        recording.steps.append(.init(time: now, event: .activity(stir)))
        state.noteActivity(stir, at: now)
    }

    mutating func noteCameraPower(_ change: CameraPower.Change, at now: TimeInterval) {
        recording.steps.append(.init(time: now, event: .cameraPower(change)))
        state.noteCameraPower(change, at: now)
    }

    mutating func pose(at now: TimeInterval) -> InteractionPose {
        recording.steps.append(.init(time: now, event: .pose))
        return state.pose(at: now)
    }
}

#if DEBUG
enum ExpressionRehearsal {
    static func pose(at now: Double) -> InteractionPose? { rehearsal.map { $0(now - start) } }
    static var isOn: Bool { rehearsal != nil }
    private static let start = ProcessInfo.processInfo.systemUptime

    private static let rehearsal: ((Double) -> InteractionPose)? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-watchu.rehearse"), index + 1 < arguments.count else { return nil }
        if arguments[index + 1] == "moves" { return movesRehearsal }
        guard arguments[index + 1] == "drowse" else { return nil }
        return { elapsed in
            let t = elapsed.truncatingRemainder(dividingBy: 26)
            func ramp(_ from: Double, _ to: Double, _ start: Double, _ end: Double) -> Double {
                from + (to - from) * min(1, max(0, (t - start) / (end - start)))
            }
            switch t {
            case ..<6:
                let d = ramp(0, 0.25, 0, 6)
                return InteractionPose(gaze: .relative(CGPoint(x: 0, y: 0.12 * d / 0.25)), drowsiness: d)
            case ..<12:
                let d = ramp(0.25, 0.6, 6, 12)
                return InteractionPose(expression: .drowsy, gaze: .relative(CGPoint(x: 0, y: 0.16)), intensity: d,
                                       drowsiness: d, symbol: .puff)
            case ..<21:
                let d = ramp(0.6, 0.78, 12, 21)
                let shut = (13..<14.5).contains(t) || (17..<19).contains(t)
                if shut { return InteractionPose(expression: .sleeping, gaze: .relative(CGPoint(x: 0, y: 0.2)), drowsiness: d) }
                let startled = (14.5..<15).contains(t) || (19..<19.5).contains(t)
                return InteractionPose(expression: .drowsy, gaze: .relative(CGPoint(x: 0, y: startled ? 0.05 : 0.16)),
                                       intensity: d, drowsiness: d, symbol: .z)
            case ..<24:
                return InteractionPose(expression: .sleeping, gaze: .relative(CGPoint(x: 0, y: 0.2)), drowsiness: 0.85,
                                       symbol: .snores)
            case ..<24.4:
                let d = ramp(0.6, 0, 24, 24.4)
                return InteractionPose(expression: .drowsy, gaze: .relative(CGPoint(x: 0, y: 0.16 * d / 0.6)),
                                       intensity: d, drowsiness: d)
            default:
                return InteractionPose()
            }
        }
    }()

    private static let movesRehearsal: (Double) -> InteractionPose = { elapsed in
        let steps: [(Double, InteractionPose)] = [
            (1.5, InteractionPose(expression: .wide, variant: 0, symbol: .exclamation)),
            (1.5, InteractionPose(expression: .wide, variant: 1, symbol: .exclamation)),
            (1.5, InteractionPose(expression: .wide, variant: 2, symbol: .surprisedQuestion)),
            (1.5, InteractionPose(expression: .squint, variant: 0, symbol: .heart)),
            (1.5, InteractionPose(expression: .squint, variant: 1, symbol: .sparkle)),
            (1.5, InteractionPose(expression: .squint, variant: 2, symbol: .heart)),
            (4, InteractionPose(expression: .dizzy, symbol: .stars)),
            (2.5, InteractionPose(expression: .bored, symbol: .dots)),
            (2.5, InteractionPose(expression: .annoyed, symbol: .steam)),
            (2, InteractionPose(expression: .sleeping, drowsiness: 0.85, symbol: .snores)),
            (1.5, InteractionPose(expression: .relaxed, variant: 2)),
            (2, InteractionPose(expression: .sleeping, drowsiness: 0.85, symbol: .snores)),
            (2.5, InteractionPose(expression: .drowsy, intensity: 0.6, variant: 1, drowsiness: 0.6))
        ]
        let length = steps.reduce(0) { $0 + $1.0 + 1 }
        var t = elapsed.truncatingRemainder(dividingBy: length)
        for (index, (duration, pose)) in steps.enumerated() {
            if t < duration { return pose }
            t -= duration
            if pose.expression == .sleeping, index + 1 < steps.count { continue }
            if t < 1 { return InteractionPose() }
            t -= 1
        }
        return InteractionPose()
    }
}
#endif
