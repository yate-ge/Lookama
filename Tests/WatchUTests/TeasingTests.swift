import CoreGraphics
import XCTest
@testable import WatchU

final class TeasingTests: XCTestCase {
    private let point = CGPoint(x: 100, y: 100)

    private struct Session {
        var state: InteractionState
        var first: [BehaviorState: TimeInterval] = [:]
        var firstPhase: [Teasing.Phase: TimeInterval] = [:]
        var seen: [BehaviorState] = []
        private var side: CGFloat = 20

        init(seed: UInt64) {
            state = InteractionState(cameraEnabled: false, seed: seed, at: 0)
        }

        mutating func run(from start: TimeInterval, to end: TimeInterval, poke: TimeInterval? = nil,
                          shake: TimeInterval? = nil, stopWhen stop: (BehaviorState, Teasing.Phase) -> Bool = { _, _ in false },
                          check: (TimeInterval, InteractionPose, BehaviorState) -> Void = { _, _, _ in }) -> TimeInterval {
            var tick = 0
            var nextPoke = start
            var nextShake = start
            while true {
                let time = start + Double(tick) * 0.02
                guard time < end else { return end }
                if let poke, time >= nextPoke - 1e-9 {
                    state.click(at: CGPoint(x: 100, y: 100), time: time, onCharacter: true)
                    nextPoke += poke
                }
                if let shake {
                    if time >= nextShake - 1e-9 {
                        side = side == 20 ? 220 : 20
                        nextShake += shake
                    }
                    state.sampleMouse(.init(point: CGPoint(x: side, y: 50), didInteract: true), dragging: false, at: time)
                }
                let pose = state.pose(at: time)
                let current = state.state
                if first[current] == nil { first[current] = time }
                if firstPhase[state.teasing] == nil { firstPhase[state.teasing] = time }
                if seen.last != current { seen.append(current) }
                check(time, pose, current)
                if stop(current, state.teasing) { return time }
                tick += 1
            }
        }
    }

    func testAPokeASecondStaysEagerAndIsAlwaysAnswered() {
        for seed in 1...10 as ClosedRange<UInt64> {
            var session = Session(seed: seed)
            var answered = 0
            _ = session.run(from: 1, to: 31, poke: 1) { time, pose, state in
                let sincePoke = (time - 1).truncatingRemainder(dividingBy: 1)
                if sincePoke > 0.15, sincePoke < 0.2 {
                    XCTAssertEqual(state, .tapReaction, "seed \(seed) at \(time)")
                    XCTAssertEqual(pose.expression, .squint)
                    answered += 1
                }
            }
            XCTAssertTrue(session.first[.bored] == nil && session.first[.angry] == nil && session.firstPhase[.wild] == nil,
                          "seed \(seed): \(session.seen)")
            XCTAssertGreaterThan(answered, 60)
        }
    }

    func testPokingThreeTimesASecondGoesWildThenBoredThenAngryAndItIgnoresThenPeeks() throws {
        for seed in 1...12 as ClosedRange<UInt64> {
            var session = Session(seed: seed)
            let stop = session.run(from: 1, to: 30, poke: 1.0 / 3, stopWhen: { state, _ in state == .angry })
            let wild = try XCTUnwrap(session.firstPhase[.wild], "seed \(seed)")
            let bored = try XCTUnwrap(session.first[.bored], "seed \(seed)")
            XCTAssertLessThan(wild - 1, 1.5, "seed \(seed)")
            XCTAssertTrue((3.5...6.5).contains(bored - 1), "seed \(seed): bored after \(bored - 1)")
            XCTAssertTrue((6.5...11).contains(stop - 1), "seed \(seed): angry after \(stop - 1)")
            var aside: Set<String> = []
            var annoyance: [Double] = []
            var calm: TimeInterval?
            _ = session.run(from: stop + 0.02, to: stop + 25) { time, pose, state in
                if state == .ignoring || state == .angry, case .relative(let point) = pose.gaze { aside.insert("\(point)") }
                if state == .ignoring { annoyance.append(pose.intensity) }
                if calm == nil, state == .idle { calm = time }
                if state == .ignoring || state == .peeking { calm = nil }
            }
            let peek = try XCTUnwrap(session.first[.peeking], "seed \(seed): \(session.seen)")
            XCTAssertTrue((4.5...12).contains(peek - stop), "seed \(seed): peeked after \(peek - stop)")
            let over = try XCTUnwrap(calm, "seed \(seed): \(session.seen)") - stop
            XCTAssertTrue((8...16).contains(over), "seed \(seed): calm after \(over)")
            XCTAssertEqual(aside.count, 1, "seed \(seed)")
            XCTAssertGreaterThan(annoyance.first ?? 0, annoyance.last ?? 1)
            XCTAssertNil(session.first[.dizzy], "poking never makes it dizzy")
        }
    }

    func testShakingFastFallsBehindThenGetsDizzyAndCanPlayAgainAfter() throws {
        for seed in 1...12 as ClosedRange<UInt64> {
            var session = Session(seed: seed)
            let dizzy = session.run(from: 1, to: 12, shake: 1.0 / 3, stopWhen: { state, _ in state == .dizzy })
            let behind = try XCTUnwrap(session.first[.behind], "seed \(seed): \(session.seen)")
            XCTAssertLessThan(behind - 1, 3, "seed \(seed)")
            XCTAssertTrue((3...7.5).contains(dizzy - 1), "seed \(seed): dizzy after \(dizzy - 1)")
            var dizzyGaze: Set<String> = []
            var over: TimeInterval?
            _ = session.run(from: dizzy + 0.02, to: dizzy + 4, shake: 1.0 / 3) { time, pose, state in
                if state == .dizzy, over == nil { dizzyGaze.insert("\(pose.gaze)") }
                if over == nil, state != .dizzy { over = time }
            }
            let length = try XCTUnwrap(over) - dizzy
            XCTAssertTrue((1.45...2.2).contains(length), "seed \(seed): dizzy for \(length)")
            XCTAssertEqual(dizzyGaze.count, 1)
            XCTAssertNil(session.first[.bored], "shaking is not poking")
            let afterwards = session.seen.drop { $0 != .dizzy }.drop { $0 == .dizzy }
            XCTAssertTrue(afterwards.contains(.wild) || afterwards.contains(.eager) || afterwards.contains(.behind),
                          "seed \(seed): \(Array(afterwards))")
        }
    }

    func testHoweverHardItIsTeasedEagerAndWildAreSeenFirst() {
        for (way, amount) in [(Teasing.Way.shake, Teasing.shake), (.poke, Teasing.poke)] {
            for rate in [3.0, 4.0, 6.0] {
                for seed in 1...8 as ClosedRange<UInt64> {
                    var teasing = Teasing(random: GazeRandom(seed: seed), at: 0)
                    var spells: [(phase: Teasing.Phase, length: TimeInterval)] = []
                    var current = teasing.phase, since = 0.0
                    var next = 0.0
                    var time = 0.0
                    while time < 12 {
                        if time >= next - 1e-9 {
                            teasing.add(way, amount, at: time)
                            next += 1 / rate
                        }
                        teasing.advance(to: time)
                        if teasing.phase != current {
                            spells.append((current, time - since))
                            current = teasing.phase
                            since = time
                        }
                        time += 0.01
                    }
                    let label = "\(way) \(rate)/s seed \(seed): \(spells.map { "\($0.phase) \(String(format: "%.2f", $0.length))" })"
                    for (spell, after) in zip(spells, spells.dropFirst().map(\.phase) + [current]) {
                        if spell.phase == .eager, after != .calm { XCTAssertGreaterThanOrEqual(spell.length, Teasing.eagerStay - 0.011, label) }
                        if spell.phase == .wild, after != .eager { XCTAssertGreaterThanOrEqual(spell.length, Teasing.wildStay - 0.011, label) }
                    }
                    if way == .shake {
                        let all = spells.map(\.phase) + [current]
                        XCTAssertTrue(all.contains(.dizzy), label)
                        for index in all.indices where all[index] == .dizzy {
                            XCTAssertEqual(all[index - 1], .behind, label)
                            XCTAssertGreaterThanOrEqual(spells[index - 1].length, Teasing.behindStay - 0.011, label)
                        }
                    }
                    XCTAssertTrue(spells.contains { $0.phase == .wild }, label)
                    XCTAssertTrue(spells.contains { $0.phase == (way == .shake ? .behind : .bored) }, label)
                }
            }
        }
    }

    func testShakingTwiceASecondIsWildWithoutFallingBehind() {
        for seed in 1...12 as ClosedRange<UInt64> {
            var session = Session(seed: seed)
            _ = session.run(from: 1, to: 8, shake: 0.5)
            XCTAssertNotNil(session.firstPhase[.wild], "seed \(seed): \(session.seen)")
            XCTAssertNil(session.first[.behind], "seed \(seed): \(session.seen)")
            XCTAssertNil(session.first[.dizzy], "seed \(seed)")
        }
    }

    private func answers(_ before: InteractionPose, _ after: InteractionPose) -> Bool {
        after.expression != before.expression || after.intensity - before.intensity >= ExpressionResponse.rise - 1e-9
    }

    func testEveryTapIsAnsweredWithinAFifthOfASecondInEveryState() {
        func check(_ target: BehaviorState, phase: Teasing.Phase? = nil, poke: TimeInterval? = nil,
                   shake: TimeInterval? = nil, thenQuiet: Bool = false, seed: UInt64) {
            var session = Session(seed: seed)
            var at = session.run(from: 1, to: 40, poke: poke, shake: shake,
                                 stopWhen: { state, current in state == target && (phase == nil || current == phase) })
            if thenQuiet || poke != nil {
                _ = session.run(from: at + 0.02, to: at + 0.3, shake: shake)
                at = session.run(from: at + 0.3, to: at + 40, shake: shake, stopWhen: { state, current in
                    state == target && (phase == nil || current == phase)
                })
            }
            XCTAssertLessThan(at, 80, "seed \(seed): \(target) never reached: \(session.seen)")
            XCTAssertEqual(session.state.state, target, "seed \(seed)")
            var untouched = session
            session.state.click(at: point, time: at + 0.02, onCharacter: true)
            var plain: [InteractionPose] = [], tapped: [InteractionPose] = []
            _ = untouched.run(from: at + 0.02, to: at + 0.22, shake: shake) { _, pose, _ in plain.append(pose) }
            _ = session.run(from: at + 0.02, to: at + 0.22, shake: shake) { _, pose, _ in tapped.append(pose) }
            XCTAssertTrue(zip(plain, tapped).contains { answers($0, $1) },
                          "seed \(seed), \(target): \(plain.last.map { "\($0)" } ?? "") then \(tapped.last.map { "\($0)" } ?? "")")
        }
        for seed in [3, 7] as [UInt64] {
            check(.idle, thenQuiet: true, seed: seed)
            check(.following, phase: .eager, shake: 1, seed: seed)
            check(.wild, phase: .wild, shake: 0.5, seed: seed)
            check(.behind, shake: 1.0 / 3, seed: seed)
            check(.dizzy, shake: 1.0 / 3, seed: seed)
            check(.bored, poke: 1.0 / 3, seed: seed)
            check(.angry, poke: 1.0 / 3, seed: seed)
            check(.ignoring, poke: 1.0 / 3, seed: seed)
            check(.peeking, poke: 1.0 / 3, seed: seed)
        }

        var asleep = InteractionState(cameraEnabled: false, seed: 3, at: 0)
        let late = 40.0 * 60
        _ = asleep.pose(at: late)
        asleep.noteActivity(.desk(.pickedUp), at: late)
        _ = asleep.pose(at: late + 0.1)
        XCTAssertEqual(asleep.state, .waking)
        var untouched = asleep
        asleep.click(at: point, time: late + 0.12, onCharacter: true)
        let changed = stride(from: late + 0.14, to: late + 0.32, by: 0.02).contains {
            answers(untouched.pose(at: $0), asleep.pose(at: $0))
        }
        XCTAssertTrue(changed, "a tap while waking is answered")
    }

    func testTappingThreeTimesASecondEveryTapIsAnswered() {
        for seed in 1...6 as ClosedRange<UInt64> {
            var session = Session(seed: seed)
            var before: InteractionPose?
            var lastPoke = -1.0
            var answered = true
            var unanswered: [String] = []
            _ = session.run(from: 1, to: 20, poke: 1.0 / 3) { time, pose, state in
                let sincePoke = (time - 1).truncatingRemainder(dividingBy: 1.0 / 3)
                if sincePoke < 0.01 {
                    if !answered { unanswered.append(String(format: "%.2f", lastPoke)) }
                    lastPoke = time
                    answered = before == nil
                }
                if let before, !answered, time - lastPoke <= 0.2 + 1e-9, self.answers(before, pose) { answered = true }
                if sincePoke > 1.0 / 3 - 0.03 { before = pose }
            }
            XCTAssertTrue(unanswered.isEmpty, "seed \(seed): taps at \(unanswered) got no answer; \(session.seen)")
        }
    }

    func testATapBesideItIsCuriousAtOnceWithoutAFlashOfPleasureFirst() {
        for seed in 1...8 as ClosedRange<UInt64> {
            var state = InteractionState(cameraEnabled: false, seed: seed, at: 0)
            _ = state.pose(at: 4.98)
            state.click(at: point, time: 5, onCharacter: false)
            var time = 5.0
            var curious = false
            while time < 5.4 {
                let pose = state.pose(at: time)
                XCTAssertNotEqual(pose.expression, .squint, "seed \(seed) at \(time): no pleasure before the curious look")
                XCTAssertNotEqual(state.state, .following, "seed \(seed) at \(time)")
                if pose.expression == .wide { curious = true }
                time += 0.01
            }
            XCTAssertTrue(curious, "seed \(seed)")
        }
    }

    func testOnTheIPhoneStageATapBesideItIsACuriousLookToo() {
        for seed in 1...6 as ClosedRange<UInt64> {
            var state = InteractionState(cameraEnabled: false, seed: seed, at: 0)
            let finger = CGPoint(x: 40, y: 300)
            state.sampleMouse(.init(point: finger, didInteract: true), dragging: false, holding: true, at: 5)
            state.click(at: finger, time: 5.05, onCharacter: false)
            let pose = state.pose(at: 5.05 + 0.16)
            XCTAssertEqual(state.state, .tapReaction, "seed \(seed)")
            XCTAssertEqual(pose.expression, .wide, "curious, not pleased")
            XCTAssertEqual(pose.gaze, .pointer(finger))
            XCTAssertTrue([1, 2].contains(pose.variant), "one of the ways of looking over: \(pose)")
        }
    }

    func testATapOnTheCharacterPleasesItAndOneBesideItGetsACuriousLook() {
        for onCharacter in [true, false] {
            var state = InteractionState(cameraEnabled: false, seed: 1, at: 0)
            state.click(at: point, time: 1, onCharacter: onCharacter)
            let pose = state.pose(at: 1.16)
            XCTAssertEqual(pose.gaze, .pointer(point))
            XCTAssertEqual(pose.expression, onCharacter ? .squint : .wide)
            XCTAssertLessThan(pose.intensity, 1)
            XCTAssertEqual(state.state, .tapReaction)
        }
    }

    func testTeasingDoesNotDependOnHowOftenThePoseIsAsked() {
        var often = InteractionState(cameraEnabled: false, seed: 6, at: 0)
        var rarely = InteractionState(cameraEnabled: false, seed: 6, at: 0)
        var time = 1.0
        while time < 10 {
            often.click(at: point, time: time, onCharacter: true)
            rarely.click(at: point, time: time, onCharacter: true)
            for step in 1...16 { _ = often.pose(at: time + Double(step) * 0.02) }
            time += 1.0 / 3
        }
        var tick = time
        for check in [12.0, 16, 19, 22, 30] {
            while tick < check {
                _ = often.pose(at: tick)
                tick += 0.02
            }
            XCTAssertEqual(often.pose(at: check), rarely.pose(at: check), "at \(check)")
            XCTAssertEqual(often.state, rarely.state, "at \(check)")
        }
    }

    func testOldRecordingsWithoutWhereTheTapLandedStillPlayBack() throws {
        let json = #"{"time":1,"event":{"click":{"_0":[10,20],"tracksPointer":true}}}"#
        let step = try JSONDecoder().decode(InteractionRecording.Step.self, from: Data(json.utf8))
        XCTAssertEqual(step.event, .click(CGPoint(x: 10, y: 20), tracksPointer: true, onCharacter: nil))
    }
}
