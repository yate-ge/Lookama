import CoreGraphics
import XCTest
@testable import WatchU

final class AttentionSelectorTests: XCTestCase {
    private func candidate(_ target: AttentionTarget, _ interest: Double, interrupts: Bool = false,
                           glanceOnly: Bool = false) -> AttentionCandidate {
        var candidate = AttentionCandidate(target: target, interest: interest, pose: InteractionPose(),
                                           why: .resting, state: .idle)
        candidate.interrupts = interrupts
        candidate.glanceOnly = glanceOnly
        return candidate
    }

    private let own = AttentionParameters.ownBusiness

    func testAnythingWorthMoreThanItsOwnBusinessIsLookedAtAndKeptUntilItFallsBelow() {
        var selector = AttentionSelector(at: -10)
        XCTAssertEqual(selector.choose([candidate(.ownBusiness, own)], at: 0).candidate.target, .ownBusiness)
        XCTAssertEqual(selector.choose([candidate(.person, own + 0.05), candidate(.ownBusiness, own)], at: 1).candidate.target,
                       .ownBusiness)
        let taken = selector.choose([candidate(.person, own + 0.1), candidate(.ownBusiness, own)], at: 2)
        XCTAssertEqual(taken.candidate.target, .person)
        XCTAssertEqual(taken.leftFocus, .ownBusiness)
        XCTAssertEqual(selector.choose([candidate(.person, own - 0.05), candidate(.ownBusiness, own)], at: 3).candidate.target,
                       .person)
        let left = selector.choose([candidate(.person, own - 0.1), candidate(.ownBusiness, own)], at: 4)
        XCTAssertEqual(left.candidate.target, .ownBusiness)
        XCTAssertEqual(left.leftFocus, .person)
    }

    func testOnlyWhatMayInterruptCutsTheShortestStay() {
        var selector = AttentionSelector(at: -10)
        _ = selector.choose([candidate(.person, 0.8), candidate(.ownBusiness, own)], at: 0)
        XCTAssertEqual(selector.choose([candidate(.person, 0.8), candidate(.pointer, 0.95), candidate(.ownBusiness, own)],
                                       at: 0.2).candidate.target, .person)
        XCTAssertEqual(selector.choose([candidate(.person, 0.8), candidate(.pointer, 0.95, interrupts: true),
                                        candidate(.ownBusiness, own)], at: 0.3).candidate.target, .pointer)
        var later = AttentionSelector(at: -10)
        _ = later.choose([candidate(.person, 0.8), candidate(.ownBusiness, own)], at: 0)
        XCTAssertEqual(later.choose([candidate(.person, 0.8), candidate(.pointer, 0.95), candidate(.ownBusiness, own)],
                                    at: AttentionParameters.shortestStay).candidate.target, .pointer)
    }

    func testSomethingInterestingButNotEnoughEarnsAGlanceThenTheGazeGoesBack() {
        var selector = AttentionSelector(at: -10)
        _ = selector.choose([candidate(.person, 0.4), candidate(.ownBusiness, own)], at: 0)
        let list = [candidate(.person, 0.4), candidate(.bystander(1), 0.6), candidate(.ownBusiness, own)]
        let glance = selector.choose(list, at: 1)
        XCTAssertEqual(glance.candidate.target, .bystander(1))
        XCTAssertTrue(glance.startedGlance)
        XCTAssertNil(glance.leftFocus)
        XCTAssertEqual(selector.focus, .person)
        XCTAssertEqual(selector.choose(list, at: 1 + AttentionParameters.glance - 0.01).candidate.target, .bystander(1))
        XCTAssertEqual(selector.choose(list, at: 1 + AttentionParameters.glance).candidate.target, .person)
        XCTAssertEqual(selector.choose(list, at: 3).candidate.target, .person)
        XCTAssertEqual(selector.choose(list, at: 1 + AttentionParameters.glanceEvery).candidate.target, .bystander(1))
    }

    func testABystanderOnlyEverGetsAGlance() {
        var selector = AttentionSelector(at: -10)
        _ = selector.choose([candidate(.person, 0.5), candidate(.ownBusiness, own)], at: 0)
        let list = [candidate(.person, 0.5), candidate(.bystander(2), 0.95, interrupts: true, glanceOnly: true),
                    candidate(.ownBusiness, own)]
        XCTAssertEqual(selector.choose(list, at: 1).candidate.target, .bystander(2))
        XCTAssertEqual(selector.focus, .person)
        var empty = AttentionSelector(at: -10)
        let others = [candidate(.bystander(2), 0.95, glanceOnly: true), candidate(.ownBusiness, own)]
        XCTAssertEqual(empty.choose(others, at: 0).candidate.target, .bystander(2))
        XCTAssertEqual(empty.focus, .ownBusiness)
        XCTAssertEqual(empty.choose(others, at: AttentionParameters.glance).candidate.target, .ownBusiness)
    }

    func testOnlyWhatWouldTakeOverCutsAGlanceShort() {
        var selector = AttentionSelector(at: -10)
        _ = selector.choose([candidate(.person, 0.4), candidate(.ownBusiness, own)], at: 0)
        _ = selector.choose([candidate(.person, 0.4), candidate(.bystander(1), 0.6), candidate(.ownBusiness, own)], at: 1)
        XCTAssertEqual(selector.choose([candidate(.person, 0.4), candidate(.bystander(1), 0.6), candidate(.pointer, 0.7),
                                        candidate(.ownBusiness, own)], at: 1.1).candidate.target, .bystander(1))
        let cut = selector.choose([candidate(.person, 0.4), candidate(.bystander(1), 0.6),
                                   candidate(.pointer, 1, interrupts: true), candidate(.ownBusiness, own)], at: 1.2)
        XCTAssertEqual(cut.candidate.target, .pointer)
        XCTAssertEqual(cut.leftFocus, .person)
    }

    func testATieGoesToTheEarlierCandidate() {
        var selector = AttentionSelector(at: -10)
        XCTAssertEqual(selector.choose([candidate(.person, 0.8), candidate(.pointer, 0.8), candidate(.ownBusiness, own)],
                                       at: 0).candidate.target, .person)
    }
}

final class AttentionBehaviourTests: XCTestCase {
    func testEveryAvatarTypeAttendsTheSameWay() {
        func session(_ type: AvatarType) -> [InteractionPose] {
            var manifest = AvatarManifest.default
            manifest.type = type
            var state = InteractionState(cameraEnabled: true, avatar: manifest, seed: 9, at: 0)
            let main = CameraFace(id: 0, point: CGPoint(x: 0.3, y: 0), isVisible: true, lastMotion: nil, size: 0.05)
            let other = CameraFace(id: 1, point: CGPoint(x: -0.4, y: 0.1), isVisible: true, lastMotion: nil, size: 0.03)
            var poses: [InteractionPose] = []
            for tick in 0..<1600 {
                let time = Double(tick) * 0.05
                let faces = tick < 400 ? [main] : tick < 800 ? [main, other] : tick < 1000 ? [other] : []
                state.observeCamera(.frame(faces), at: time)
                if (200..<240).contains(tick) {
                    state.sampleMouse(.init(point: CGPoint(x: CGFloat(tick % 2) * 120, y: 40), didInteract: true),
                                      dragging: false, at: time)
                }
                if tick == 300 || tick == 1200 { state.click(at: CGPoint(x: 20, y: 20), time: time) }
                poses.append(state.pose(at: time))
            }
            return poses
        }
        let reference = session(.sprite)
        for type in AvatarType.allCases where type != .sprite {
            XCTAssertEqual(session(type), reference, "\(type)")
        }
    }

    func testSomeoneBackWhereTheyLeftIsWelcomedBack() {
        let face = CameraFace(id: 0, point: CGPoint(x: 0.2, y: 0), isVisible: true, lastMotion: nil)
        let back = CameraFace(id: 3, point: CGPoint(x: 0.25, y: 0.05), isVisible: true, lastMotion: nil)
        let elsewhere = CameraFace(id: 3, point: CGPoint(x: -0.6, y: 0), isVisible: true, lastMotion: nil)
        for (returning, welcomed) in [(back, true), (elsewhere, false)] {
            var state = InteractionState(cameraEnabled: true, seed: 2, at: 0)
            state.observeCamera(.frame([face]), at: 0)
            _ = state.pose(at: 0.31)
            _ = state.pose(at: 1)
            state.observeCamera(.frame([]), at: 2)
            XCTAssertEqual(state.pose(at: 2).gaze, .camera(face.target))
            XCTAssertEqual(state.state, .seeingOff)
            _ = state.pose(at: 3)
            state.observeCamera(.frame([returning]), at: 12)
            _ = state.pose(at: 12)
            let first = state.pose(at: 12.31)
            XCTAssertEqual(first.gaze, .camera(returning.target))
            if welcomed {
                XCTAssertEqual(state.why, .welcome)
                XCTAssertEqual(state.state, .welcome)
                let start = 12.31
                XCTAssertTrue(first.isAnswer(to: .welcome, gaze: .camera(returning.target), elapsed: 12.31 - start), "\(first)")
                let later = state.pose(at: 12.95)
                XCTAssertTrue(later.isAnswer(to: .welcome, gaze: .camera(returning.target), elapsed: 12.95 - start), "\(later)")
            } else {
                XCTAssertEqual(state.why, .noticing)
                XCTAssertTrue(first.isAnswer(to: .newcomer, gaze: .camera(returning.target), elapsed: 12.31 - 12 - CameraInteraction.entrancePause)
                              || first.isAnswer(to: .newcomer, gaze: .camera(returning.target), elapsed: 0), "\(first)")
            }
        }
    }

    func testLookingAwayNeverGoesTowardsSomeoneElse() {
        let main = CameraFace(id: 0, point: CGPoint(x: 0.1, y: 0), isVisible: true, lastMotion: nil, size: 0.06)
        let other = CameraFace(id: 1, point: CGPoint(x: -0.5, y: 0), isVisible: true, lastMotion: nil, size: 0.03)
        var looks: [CGPoint] = []
        for seed in 1...30 as ClosedRange<UInt64> {
            var state = InteractionState(cameraEnabled: true, seed: seed, at: 0)
            state.observeCamera(.frame([main, other]), at: 0)
            var time = 0.05
            var wasAway = false
            while time < 12 {
                let pose = state.pose(at: time)
                let away = state.why == .lookingAway
                if away, !wasAway, case .relative(let point) = pose.gaze { looks.append(point) }
                wasAway = away
                time += 0.05
            }
        }
        XCTAssertGreaterThan(looks.count, 30)
        XCTAssertFalse(looks.contains { $0.x < -0.2 }, "a look away towards the other person")
        XCTAssertTrue(looks.contains { $0.x > 0.2 })
    }

    func testTheTraceNamesEachState() {
        var state = InteractionState(cameraEnabled: true, seed: 4, at: 0)
        let face = CameraFace(id: 0, point: CGPoint(x: 0.3, y: 0), isVisible: true, lastMotion: nil)
        state.observeCamera(.frame([face]), at: 0)
        var states: [BehaviorState] = []
        var time = 0.05
        while time < 30 {
            _ = state.pose(at: time)
            if states.last != state.state { states.append(state.state) }
            time += 0.05
        }
        XCTAssertEqual(states.first, .entrance)
        XCTAssertTrue(states.contains(.eyeContact))
        XCTAssertTrue(states.contains(.lookingAway))
        XCTAssertTrue(states.contains(.company))
        state.click(at: .zero, time: 30)
        _ = state.pose(at: 30.16)
        XCTAssertEqual(state.state, .tapReaction)
        XCTAssertEqual(state.focus, .pointer)
    }
}
