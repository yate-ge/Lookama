import CoreGraphics
import XCTest
@testable import WatchU

final class ResponseTests: XCTestCase {
    private let point = CGPoint(x: 100, y: 100)

    private func answers(seed: UInt64, onCharacter: Bool, taps: Int = 40) -> [InteractionPose] {
        var state = InteractionState(cameraEnabled: false, seed: seed, at: 0)
        var seen: [InteractionPose] = []
        for index in 0..<taps {
            let time = 5 + Double(index) * 3
            _ = state.pose(at: time - 0.02)
            state.click(at: point, time: time, onCharacter: onCharacter)
            let pose = state.pose(at: time + 0.16)
            XCTAssertEqual(state.state, .tapReaction)
            seen.append(pose)
        }
        return seen
    }

    func testTheSameSeedAnswersTheSameWayAndARecordingPlaysBackTheSame() {
        XCTAssertEqual(answers(seed: 4, onCharacter: true), answers(seed: 4, onCharacter: true))
        XCTAssertNotEqual(answers(seed: 4, onCharacter: true).map(\.variant), answers(seed: 9, onCharacter: true).map(\.variant))

        var recorded = RecordedInteraction(cameraEnabled: false, seed: 8, at: 0)
        var live: [InteractionPose] = []
        var time = 0.0
        while time < 30 {
            if (time - 1).truncatingRemainder(dividingBy: 2.5) < 0.01 {
                recorded.click(at: point, time: time, onCharacter: Int(time) % 2 == 0)
            }
            live.append(recorded.pose(at: time))
            time += 0.05
        }
        XCTAssertEqual(recorded.recording.replay().map(\.pose), live)
        XCTAssertGreaterThan(Set(live.map(\.variant)).count, 1, "more than one way of answering")
    }

    func testTapsAreAnsweredAtOnceInEachOfTheirWays() {
        for (onCharacter, trigger) in [(true, ResponseTrigger.tapOnBody), (false, .tapBeside)] {
            let seen = answers(seed: 2, onCharacter: onCharacter)
            let ways = Responses.table[trigger]!
            for pose in seen {
                let way = ways.first { $0.variant == pose.variant }
                XCTAssertNotNil(way, "\(pose)")
                XCTAssertEqual(pose.expression, way?.expression)
                let base = way?.intensity ?? 0
                XCTAssertTrue((base * 0.75 * 0.85 - 1e-9 ... min(1, base * 1.25 * 1.15) + 1e-9).contains(pose.intensity), "\(pose)")
                if let symbol = way?.symbol { XCTAssertEqual(pose.symbol, symbol) }
                if trigger == .tapBeside, way?.symbol == nil { XCTAssertNil(pose.symbol) }
            }
            XCTAssertEqual(Set(seen.map(\.variant)).count, ways.count, "every way comes up")
            for (a, (b, c)) in zip(seen, zip(seen.dropFirst(), seen.dropFirst(2))) {
                XCTAssertFalse(a.variant == b.variant && b.variant == c.variant, "never three in a row")
            }
        }
    }

    private func steadyShares(_ weights: [Double]) -> [Double] {
        let run = Responses.longestRun
        var p = Array(repeating: Array(repeating: 1.0 / Double(weights.count * run), count: run), count: weights.count)
        for _ in 0..<500 {
            var next = Array(repeating: Array(repeating: 0.0, count: run), count: weights.count)
            for i in weights.indices {
                for r in 0..<run where p[i][r] > 0 {
                    let allowed = weights.indices.map { j in j == i && r + 1 >= run ? 0 : weights[j] }
                    let total = allowed.reduce(0, +)
                    for j in weights.indices where allowed[j] > 0 {
                        next[j][j == i ? r + 1 : 0] += p[i][r] * allowed[j] / total
                    }
                }
            }
            p = next
        }
        return p.map { $0.reduce(0, +) }
    }

    func testNeverTheSameWayMoreThanTwiceInARowAndEachAsOftenAsItsWeight() {
        for trigger in ResponseTrigger.allCases {
            var responses = Responses(random: GazeRandom(seed: 11))
            let ways = Responses.table[trigger]!
            var counts = Array(repeating: 0, count: ways.count)
            var recent: [Int] = []
            var twice = 0
            let draws = 6000
            for _ in 0..<draws {
                let index = responses.choose(trigger)
                recent.append(index)
                if recent.count >= 3 { XCTAssertFalse(recent.suffix(3).allSatisfy { $0 == index }, "\(trigger): three in a row") }
                if recent.count >= 2, recent[recent.count - 2] == index { twice += 1 }
                counts[index] += 1
            }
            XCTAssertGreaterThan(twice, draws / 20, "\(trigger): twice in a row happens, so two ways do not just alternate")
            let steady = steadyShares(ways.map(\.weight))
            for index in ways.indices {
                let share = Double(counts[index]) / Double(draws)
                XCTAssertEqual(share, steady[index], accuracy: 0.025, "\(trigger) way \(index)")
                XCTAssertEqual(steady[index], ways[index].weight / ways.map(\.weight).reduce(0, +),
                               accuracy: ways.count == 2 ? 0.08 : 0.06, "\(trigger) way \(index): near its weight")
            }
            if ways.count > 2 {
                let order = ways.indices.sorted { ways[$0].weight > ways[$1].weight }
                XCTAssertGreaterThan(counts[order[0]], counts[order[1]])
                XCTAssertGreaterThan(counts[order[1]], counts[order[2]])
            }
        }
    }

    func testSpiritLeansTowardTheLivelierWays() {
        func share(ofLiveliest trigger: ResponseTrigger, liveliness: Double) -> Double {
            var responses = Responses(random: GazeRandom(seed: 3))
            responses.liveliness = liveliness
            let ways = Responses.table[trigger]!
            let liveliest = ways.max { $0.lively < $1.lively }!
            let draws = 4000
            let index = ways.firstIndex(of: liveliest)!
            return Double((0..<draws).filter { _ in responses.choose(trigger) == index }.count) / Double(draws)
        }
        for trigger in [ResponseTrigger.tapOnBody, .newcomer, .welcome] {
            let low = share(ofLiveliest: trigger, liveliness: 0), mid = share(ofLiveliest: trigger, liveliness: 0.5)
            let high = share(ofLiveliest: trigger, liveliness: 1)
            XCTAssertLessThan(low, mid - 0.04, "\(trigger)")
            XCTAssertGreaterThan(high, mid + 0.02, "\(trigger)")
        }
    }

    func testSpiritRisesWithPlayAndSettlesBackWhenLeftAlone() {
        var spirit = Spirit(at: 0)
        XCTAssertEqual(spirit.level(at: 0), Spirit.start)
        var time = 0.0
        while time < 30 {
            spirit.note(.strong, at: time)
            time += 1.0 / 60
        }
        XCTAssertGreaterThan(spirit.level(at: 30), 0.95)
        XCTAssertLessThanOrEqual(spirit.level(at: 30), 1)
        var quiet = Spirit(at: 0)
        time = 0
        while time < 60 {
            quiet.note(.weak, at: time)
            time += 0.2
        }
        XCTAssertEqual(quiet.level(at: 60), 0.56, accuracy: 0.01)
        XCTAssertEqual(spirit.level(at: 30 + 15 * 60), 0.4 + 0.6 / M_E, accuracy: 0.02)
        XCTAssertEqual(spirit.level(at: 30 + 4 * 3600), Spirit.rest, accuracy: 0.01)
        XCTAssertEqual(spirit.effective(at: 30, drowsiness: 0.8), spirit.level(at: 30) * 0.2, accuracy: 1e-9)
    }

    func testSpiritMakesAnswersStrongerSoonerAndGlancesLonger() {
        func strengths(_ liveliness: Double) -> [Double] {
            var responses = Responses(random: GazeRandom(seed: 5))
            responses.liveliness = liveliness
            return (0..<400).map { _ in responses.draw(.tapBeside).intensity }
        }
        let quiet = strengths(0), usual = strengths(0.5), lively = strengths(1)
        func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }
        XCTAssertEqual(mean(quiet), 0.4 * 0.75, accuracy: 0.01)
        XCTAssertEqual(mean(usual), 0.4, accuracy: 0.01)
        XCTAssertEqual(mean(lively), 0.4 * 1.25, accuracy: 0.01)
        XCTAssertGreaterThan(Set(usual).count, 100, "each answer a little different")
        XCTAssertTrue(usual.allSatisfy { (0.4 * 0.85 - 1e-9 ... 0.4 * 1.15 + 1e-9).contains($0) })

        var responses = Responses(random: GazeRandom(seed: 1))
        for (liveliness, delay, glance) in [(0.0, 0.15, 0.9), (0.5, 0.10, 1.0), (1.0, 0.05, 1.1)] {
            responses.liveliness = liveliness
            XCTAssertEqual(responses.delay, delay, accuracy: 1e-9)
            XCTAssertEqual(responses.glanceScale, glance, accuracy: 1e-9)
        }
    }

    func testAWelcomeShowsMoreTheLongerTheyWereGone() {
        XCTAssertEqual(CameraInteraction.welcomeScale(0.5), 0.7, accuracy: 1e-9)
        XCTAssertEqual(CameraInteraction.welcomeScale(0.75), 0.95, accuracy: 1e-9)
        XCTAssertEqual(CameraInteraction.welcomeScale(1), 1.2, accuracy: 1e-9)
        let face = CameraFace(id: 0, point: CGPoint(x: 0.2, y: 0), isVisible: true, lastMotion: nil)
        func welcome(after gone: TimeInterval) -> [Double] {
            (1...12 as ClosedRange<UInt64>).compactMap { seed in
                var state = InteractionState(cameraEnabled: true, seed: seed, at: 0)
                state.observeCamera(.frame([face]), at: 0)
                _ = state.pose(at: 1)
                state.observeCamera(.frame([]), at: 2)
                _ = state.pose(at: 3)
                state.observeCamera(.frame([face]), at: 2 + gone)
                var time = 2 + gone
                while time < 2 + gone + 1 {
                    let pose = state.pose(at: time)
                    if state.state == .welcome { return pose.intensity }
                    time += 0.02
                }
                return nil
            }
        }
        let soon = welcome(after: 5), late = welcome(after: 110)
        XCTAssertEqual(soon.count, 12)
        XCTAssertEqual(late.count, 12)
        XCTAssertGreaterThan(late.reduce(0, +) / 12, soon.reduce(0, +) / 12 + 0.15)
        XCTAssertTrue((soon + late).allSatisfy { $0 <= 1 })
    }

    func testWokenFromALightSleepItIsDazedAboutOneTimeInThree() {
        var dazed = 0, startled = 0
        for seed in 1...90 as ClosedRange<UInt64> {
            var state = InteractionState(cameraEnabled: false, seed: seed, at: 0)
            let late = 27.0 * 60
            _ = state.pose(at: late)
            guard state.drowsiness.stage(at: late) == .asleep else { continue }
            state.noteActivity(.desk(.pickedUp), at: late)
            let pose = state.pose(at: late + 0.1)
            switch state.drowsiness.wakingStyle {
            case .dazed:
                dazed += 1
                XCTAssertEqual(pose.variant, 2)
                XCTAssertEqual(pose.symbol, .question)
                let span = state.drowsiness.wakingSpan!
                XCTAssertGreaterThanOrEqual(span.end - span.start, Drowsiness.dazedLength - 1e-9)
            case .startled:
                startled += 1
                XCTAssertEqual(pose.expression, .wide)
                XCTAssertEqual(pose.symbol, .exclamation)
            case .slow:
                XCTFail("a light sleep does not open slowly")
            }
        }
        let share = Double(dazed) / Double(dazed + startled)
        XCTAssertGreaterThan(dazed + startled, 30)
        XCTAssertTrue((0.15...0.55).contains(share), "dazed \(dazed) of \(dazed + startled)")

        var deep = InteractionState(cameraEnabled: false, seed: 1, at: 0)
        _ = deep.pose(at: 60 * 60)
        deep.noteActivity(.desk(.pickedUp), at: 60 * 60)
        XCTAssertEqual(deep.drowsiness.wakingStyle, .slow)
        let opening = deep.pose(at: 60 * 60 + 0.1)
        XCTAssertEqual(opening.expression, .drowsy)
        XCTAssertEqual(opening.variant, 1)
        let span = deep.drowsiness.wakingSpan!
        XCTAssertEqual(deep.pose(at: span.end - 0.02).symbol, .puff)
    }
}
