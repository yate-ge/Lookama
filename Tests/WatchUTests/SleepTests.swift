import CoreGraphics
import XCTest
@testable import WatchU

final class SleepTests: XCTestCase {
    private let minute: TimeInterval = 60
    private let point = CGPoint(x: 100, y: 80)

    private func firstStages(seed: UInt64, minutes: Double, step: TimeInterval = 1,
                             _ state: inout InteractionState) -> [Drowsiness.Stage: TimeInterval] {
        var first: [Drowsiness.Stage: TimeInterval] = [:]
        var time: TimeInterval = 0
        var last = 0.0
        while time < minutes * minute {
            let pose = state.pose(at: time)
            let stage = state.drowsiness.stage(at: time)
            if first[stage] == nil { first[stage] = time }
            XCTAssertGreaterThanOrEqual(pose.drowsiness, last - 1e-9, "困意 only grows while nothing stirs")
            last = pose.drowsiness
            time += step
        }
        return first
    }

    func testLeftAloneItSettlesGrowsDrowsyNodsOffSleepsAndSleepsDeeply() throws {
        var lengths: Set<Int> = []
        for seed in 1...12 as ClosedRange<UInt64> {
            var state = InteractionState(cameraEnabled: false, seed: seed, at: 0)
            let first = firstStages(seed: seed, minutes: 50, &state)
            XCTAssertNil(first[.settling].flatMap { $0 < 10 * minute ? $0 : nil }, "awake for the first ten minutes")
            XCTAssertEqual(try XCTUnwrap(first[.settling]), 10 * minute, accuracy: 1)
            let asleep = try XCTUnwrap(first[.asleep], "seed \(seed)")
            let range: ClosedRange<Double> = 20.4...27.6
            XCTAssertTrue(range.contains(asleep / minute), "seed \(seed): \(asleep / minute)")
            let deep = try XCTUnwrap(first[.deepSleep])
            XCTAssertEqual(deep - asleep, Drowsiness.deepAfter, accuracy: 1)
            XCTAssertTrue(first[.drowsy]! < first[.nodding]! && first[.nodding]! < asleep)
            lengths.insert(Int(asleep))
        }
        XCTAssertGreaterThan(lengths.count, 8, "not the same length every time")
    }

    func testTheFaceFollowsHowSleepyItIs() {
        var state = InteractionState(cameraEnabled: false, seed: 2, at: 0)
        var spreadAwake: [CGFloat] = [], spreadSettled: [CGFloat] = []
        var nods: [ClosedRange<TimeInterval>] = []
        var nodStart: TimeInterval?
        var time: TimeInterval = 0
        while time < 30 * minute {
            let pose = state.pose(at: time)
            let stage = state.drowsiness.stage(at: time)
            if case .relative(let gaze) = pose.gaze {
                if time < 9 * minute { spreadAwake.append(gaze.x) }
                if stage == .settling, state.drowsiness.level(at: time) > 0.2 { spreadSettled.append(gaze.x) }
            }
            switch stage {
            case .awake, .settling:
                XCTAssertEqual(pose.expression, .relaxed)
            case .drowsy:
                XCTAssertEqual(pose.expression, .drowsy)
                XCTAssertEqual(pose.intensity, pose.drowsiness, accuracy: 1e-9, "犯困的强度就是困意")
                XCTAssertEqual(state.state, .drowsy)
            case .nodding:
                XCTAssertTrue([.drowsy, .sleeping].contains(pose.expression))
                if pose.expression == .sleeping, nodStart == nil { nodStart = time }
                if pose.expression != .sleeping, let start = nodStart {
                    nods.append(start...time)
                    nodStart = nil
                }
            case .asleep, .deepSleep:
                XCTAssertEqual(pose.expression, .sleeping)
                XCTAssertEqual(pose.symbol, .snores)
            }
            XCTAssertEqual(pose.drowsiness, state.drowsiness.level(at: time), accuracy: 1e-9)
            time += 0.25
        }
        XCTAssertLessThan((spreadSettled.max() ?? 0) - (spreadSettled.min() ?? 0),
                          ((spreadAwake.max() ?? 0) - (spreadAwake.min() ?? 0)) * 0.6)
        XCTAssertGreaterThan(nods.count, 6)
        let early = nods.prefix(3).map { $0.upperBound - $0.lowerBound }.reduce(0, +)
        let late = nods.suffix(3).map { $0.upperBound - $0.lowerBound }.reduce(0, +)
        XCTAssertGreaterThan(late, early * 1.5)
    }

    func testAStrongSignWakesItAndATapIsAnsweredAtOnce() throws {
        var state = InteractionState(cameraEnabled: false, seed: 4, at: 0)
        _ = state.pose(at: 40 * minute)
        XCTAssertGreaterThanOrEqual(state.drowsiness.stage(at: 40 * minute), .asleep)
        let now = 40 * minute + 1
        state.click(at: point, time: now)
        XCTAssertEqual(state.pose(at: now + 0.05).expression, .drowsy)
        XCTAssertEqual(state.state, .waking)
        let answered = state.pose(at: now + 0.2)
        XCTAssertEqual([answered.expression.rawValue, "\(answered.gaze)"], [EyeExpression.wide.rawValue, "\(InteractionGaze.pointer(point))"])
        XCTAssertEqual(state.drowsiness.level(at: now + 0.2), 0)
        XCTAssertEqual(state.drowsiness.stage(at: now + 9 * minute), .awake)
        XCTAssertEqual(state.drowsiness.stage(at: now + 10 * minute + 1), .settling)
    }

    func testWakingTakesLongerFromADeepSleep() throws {
        func wakingLength(after minutes: Double) throws -> TimeInterval {
            var state = InteractionState(cameraEnabled: false, seed: 1, at: 0)
            _ = state.pose(at: minutes * minute)
            state.noteActivity(.desk(.pickedUp), at: minutes * minute)
            let span = try XCTUnwrap(state.drowsiness.wakingSpan)
            return span.end - span.start
        }
        let justAsleep = try wakingLength(after: 30)
        let deep = try wakingLength(after: 60)
        XCTAssertGreaterThanOrEqual(justAsleep, Drowsiness.waking.lowerBound - 1e-9)
        XCTAssertLessThanOrEqual(deep, Drowsiness.waking.upperBound + 1e-9)
        XCTAssertGreaterThan(deep, justAsleep)
    }

    func testAWeakSignSendsItBackOneStageAndNothingInDeepSleep() {
        var state = InteractionState(cameraEnabled: false, seed: 5, at: 0)
        var time: TimeInterval = 0
        while state.drowsiness.stage(at: time) != .nodding { time += 5 }
        time += 30
        _ = state.pose(at: time)
        state.sampleMouse(.init(point: point, didInteract: true), dragging: false, at: time)
        XCTAssertEqual(state.drowsiness.stage(at: time), .drowsy, "the pointer passing is a weak sign")
        XCTAssertNil(state.drowsiness.wakingSpan, "no waking from a weak sign")
        state.sampleMouse(.init(point: CGPoint(x: 120, y: 80), didInteract: true), dragging: false, at: time + 0.5)
        XCTAssertEqual(state.drowsiness.stage(at: time + 0.5), .drowsy)
        state.sampleMouse(.init(point: point, didInteract: true), dragging: false, at: time + 2.5)
        XCTAssertEqual(state.drowsiness.stage(at: time + 2.5), .settling)
        state.sampleMouse(.init(point: CGPoint(x: 120, y: 80), didInteract: true), dragging: false, at: time + 5)
        XCTAssertEqual(state.drowsiness.stage(at: time + 5), .awake)

        var deep = InteractionState(cameraEnabled: false, seed: 5, at: 0)
        let late = 70 * minute
        _ = deep.pose(at: late)
        XCTAssertEqual(deep.drowsiness.stage(at: late), .deepSleep)
        deep.noteActivity(.systemInput, at: late)
        XCTAssertEqual(deep.drowsiness.stage(at: late), .deepSleep)
        deep.noteActivity(.desk(.busy), at: late + 1)
        XCTAssertEqual(deep.drowsiness.stage(at: late + 1), .asleep)
        deep.noteActivity(.desk(.busy), at: late + 2)
        XCTAssertNotNil(deep.drowsiness.wakingSpan, "asleep, a lot going on wakes it")
    }

    func testStirredOutOfDrowsingTheSleepinessFallsAwayInAFewTenthsOfASecond() {
        for (stage, longest) in [(Drowsiness.Stage.drowsy, 0.5), (.nodding, Drowsiness.dazedLength)] {
            var state = InteractionState(cameraEnabled: false, seed: 7, at: 0)
            var time: TimeInterval = 0
            while state.drowsiness.stage(at: time) != stage { time += 5 }
            time += 60
            while state.drowsiness.nod(at: time)?.shut == true || state.drowsiness.nod(at: time)?.startled == true { time += 0.1 }
            let before = state.pose(at: time).drowsiness
            XCTAssertGreaterThan(before, 0.25)
            state.noteActivity(.desk(.pickedUp), at: time)
            XCTAssertEqual(state.drowsiness.stage(at: time), .awake, "a strong sign wakes it fully")
            var last = before
            var t = time + 1.0 / 60
            var biggestStep = 0.0
            var faceGone: TimeInterval?
            while t < time + 1 {
                let pose = state.pose(at: t)
                XCTAssertLessThanOrEqual(pose.drowsiness, last + 1e-9, "only falls")
                biggestStep = max(biggestStep, last - pose.drowsiness)
                let dazed = stage == .nodding && t - time < Drowsiness.dazedLength
                if dazed {
                    XCTAssertEqual(pose.variant, 2, "dazed: two blinks")
                    XCTAssertEqual(pose.symbol, .question)
                } else {
                    if faceGone == nil, pose.expression == .relaxed { faceGone = t - time }
                    if pose.expression == .drowsy { XCTAssertEqual(pose.intensity, pose.drowsiness, accuracy: 1e-9) }
                    XCTAssertNil(pose.symbol, "no sigh once awake")
                }
                last = pose.drowsiness
                t += 1.0 / 60
            }
            XCTAssertEqual(last, 0, "\(stage): awake within the second")
            XCTAssertLessThan(biggestStep, before * 0.2, "\(stage): no jump in one frame")
            XCTAssertLessThanOrEqual(faceGone ?? 1, longest + 0.02, "\(stage)")
            if stage == .drowsy { XCTAssertGreaterThan(faceGone ?? 0, 0.1, "the drowsy face fades, it does not snap") }
        }
    }

    func testTheCameraTurningOffForQuietStartsTheWayToSleepAtOnce() throws {
        var state = InteractionState(cameraEnabled: true, seed: 6, at: 0)
        state.observeCamera(.frame([]), at: 0)
        _ = state.pose(at: 5 * minute)
        state.noteCameraPower(.off, at: 5 * minute)
        state.observeCamera(.unavailable, at: 5 * minute)
        XCTAssertEqual(state.drowsiness.stage(at: 5 * minute + 1), .settling, "from the start of settling, nothing skipped")
        XCTAssertLessThan(state.drowsiness.level(at: 5 * minute + 1), 0.01)
        XCTAssertEqual(state.pose(at: 5 * minute + 1).expression, .relaxed, "not asleep because the camera is off")
        var first: TimeInterval?
        var time = 5 * minute
        while time < 40 * minute, first == nil {
            if state.drowsiness.stage(at: time) == .asleep { first = time }
            time += 5
        }
        let asleep = try XCTUnwrap(first)
        let range: ClosedRange<Double> = 15.3...22.7
        XCTAssertTrue(range.contains(asleep / minute), "\(asleep / minute)")
    }

    func testSomeoneInViewKeepsItAwakeAndSomeoneCloseWakesIt() throws {
        let face = CameraFace(id: 0, point: .zero, isVisible: true, lastMotion: nil,
                              size: 0.01, dimensions: CGSize(width: 0.1, height: 0.12))
        var state = InteractionState(cameraEnabled: true, seed: 7, at: 0)
        var time: TimeInterval = 0
        while time < 40 * minute {
            state.observeCamera(.frame([face]), at: time)
            _ = state.pose(at: time)
            time += 2
        }
        XCTAssertEqual(state.drowsiness.stage(at: time), .awake, "有人在场时不犯困")

        let far = CameraFace(id: 1, point: CGPoint(x: 0.5, y: 0), isVisible: true, lastMotion: nil,
                             size: 0.001, dimensions: CGSize(width: 0.03, height: 0.04))
        var sleeper = InteractionState(cameraEnabled: true, seed: 7, at: 0)
        sleeper.observeCamera(.frame([]), at: 0)
        let late = 30 * minute
        _ = sleeper.pose(at: late)
        let before = sleeper.drowsiness.stage(at: late)
        XCTAssertGreaterThanOrEqual(before, .asleep)
        sleeper.observeCamera(.frame([far]), at: late)
        XCTAssertNil(sleeper.drowsiness.wakingSpan)
        XCTAssertEqual(sleeper.drowsiness.stage(at: late), before == .deepSleep ? .deepSleep : .nodding)
        sleeper.observeCamera(.frame([]), at: late + 1)
        sleeper.observeCamera(.frame([face]), at: late + 2)
        XCTAssertNotNil(sleeper.drowsiness.wakingSpan)
        XCTAssertEqual(sleeper.drowsiness.wakingStyle, before == .deepSleep ? .slow : .dazed)
        XCTAssertEqual(sleeper.drowsiness.stage(at: late + 2), .awake)
    }

    func testTheSameSignsAndSeedSleepTheSameWay() {
        func session() -> [InteractionPose] {
            var state = InteractionState(cameraEnabled: false, seed: 9, at: 0)
            var poses: [InteractionPose] = []
            var time: TimeInterval = 0
            while time < 35 * minute {
                if time == 20 * minute { state.noteActivity(.systemInput, at: time) }
                poses.append(state.pose(at: time))
                time += 3
            }
            return poses
        }
        XCTAssertEqual(session(), session())
    }

    func testTheFrameRateStepsDownAtTheStagesOfSleep() {
        let pacing = FramePacing()
        let levels = Drowsiness.levels
        XCTAssertEqual(pacing.rate(at: 0, drowsiness: levels[Drowsiness.Stage.drowsy.rawValue]), FramePacing.drowsyRate)
        XCTAssertEqual(pacing.rate(at: 0, drowsiness: levels[Drowsiness.Stage.drowsy.rawValue] - 0.001), FramePacing.settlingRate)
        XCTAssertEqual(pacing.rate(at: 0, drowsiness: levels[Drowsiness.Stage.asleep.rawValue]), FramePacing.asleepRate)
        XCTAssertEqual(pacing.rate(at: 0, drowsiness: levels[Drowsiness.Stage.deepSleep.rawValue]), FramePacing.deepSleepRate)
    }

    func testTheScreenSaverCarriesDrowsinessInFourBits() {
        XCTAssertEqual(Drowsiness.quantized(0), 0)
        XCTAssertEqual(Drowsiness.quantized(0.25), 4)
        XCTAssertEqual(Drowsiness.quantized(0.8), 12)
        XCTAssertEqual(Drowsiness.quantized(1), 15)
        XCTAssertEqual(Drowsiness.quantized(2), 15)
    }
}
