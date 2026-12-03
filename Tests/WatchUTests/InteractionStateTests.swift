import XCTest
@testable import WatchU

final class InteractionStateTests: XCTestCase {
    func testMouseEntryFollowStopAndLeave() {
        var state = InteractionState(cameraEnabled: false, at: 0)
        let first = CGPoint(x: 100, y: 80)
        let second = CGPoint(x: 200, y: 85)
        move(first, in: &state, at: 1)
        XCTAssertEqual(state.pose(at: 1.1).expression, .relaxed)
        XCTAssertNotEqual(state.pose(at: 1.1).gaze, .pointer(first))
        XCTAssertEqual(state.pose(at: 1.2).gaze, .pointer(first))
        move(second, in: &state, at: 1.5)
        XCTAssertEqual(state.pose(at: 2).gaze, .pointer(second))
        state.sampleMouse(.init(point: second, didInteract: false), dragging: false, at: 3.4)
        XCTAssertNotEqual(state.pose(at: 3.4).gaze, .pointer(second))

        state.click(at: first, time: 4)
        XCTAssertEqual(state.pose(at: 4.1).gaze, .pointer(first))
        state.sampleMouse(nil, dragging: false, at: 4.2)
        XCTAssertEqual(state.pose(at: 4.2).expression, .relaxed)
        XCTAssertNotEqual(state.pose(at: 4.2).gaze, .pointer(first))
        move(second, in: &state, at: 4.3)
        XCTAssertEqual(state.pose(at: 4.6).gaze, .pointer(second))
    }

    func testSingleClickPinsGazeThenResumesMovementOrIdles() {
        var state = InteractionState(cameraEnabled: false, at: 0)
        let click = CGPoint(x: 160, y: 90)
        let moveTo = CGPoint(x: 90, y: 20)
        state.click(at: click, time: 1)
        move(moveTo, in: &state, at: 1.25)
        XCTAssertEqual(state.pose(at: 1.16), InteractionPose(expression: .wide, gaze: .pointer(click), symbol: .exclamation))
        XCTAssertEqual(state.pose(at: 1.3), InteractionPose(expression: .wide, gaze: .pointer(click), intensity: 0.7, symbol: .exclamation),
                       "softer after its first moment")
        let after = state.pose(at: 1.85)
        XCTAssertEqual(after.gaze, .pointer(moveTo))
        XCTAssertTrue([.relaxed, .squint].contains(after.expression))
        XCTAssertNotEqual(state.pose(at: 3.1).gaze, .pointer(moveTo))
    }

    func testAccessibilityActivationWithPointerOutsideKeepsReaction() {
        var state = InteractionState(cameraEnabled: false, at: 0)
        let center = CGPoint(x: 200, y: 100)
        state.click(at: center, time: 1, tracksPointer: false)
        state.sampleMouse(nil, dragging: false, at: 1.1)
        XCTAssertEqual(state.pose(at: 1.16), InteractionPose(expression: .wide, gaze: .pointer(center), symbol: .exclamation))
        XCTAssertEqual(state.pose(at: 1.85).expression, .relaxed)
    }

    func testSlowClicksNeverBecomeABother() {
        var state = InteractionState(cameraEnabled: false, seed: 2, at: 0)
        let point = CGPoint(x: 100, y: 100)
        for index in 0..<20 {
            let time = 1 + Double(index)
            state.click(at: point, time: time)
            XCTAssertEqual(state.pose(at: time + 0.16).expression, .wide)
            XCTAssertEqual(state.state, .tapReaction)
        }
    }

    func testFallingBehindCatchesUpWithThePointerInHops() {
        var state = InteractionState(cameraEnabled: false, seed: 2, at: 0)
        var time = 1.0
        var places: [InteractionGaze] = []
        var behind = 0
        while time < 3.4 {
            let swing: CGFloat = Int(time / 0.15).isMultiple(of: 2) ? 20 : 220
            state.sampleMouse(.init(point: CGPoint(x: swing, y: time * 40), didInteract: true), dragging: false, at: time)
            let pose = state.pose(at: time)
            if state.why == .cannotKeepUp {
                behind += 1
                if places.last != pose.gaze { places.append(pose.gaze) }
            }
            time += 1.0 / 60
        }
        XCTAssertGreaterThan(behind, 6)
        XCTAssertLessThan(places.count, behind / 3)
    }

    func testRapidReversalsTeaseItWhileDragDoesNot() {
        let left = CGPoint(x: 20, y: 40)
        let right = CGPoint(x: 200, y: 55)
        for dragging in [false, true] {
            var state = InteractionState(cameraEnabled: false, seed: 2, at: 0)
            move(left, in: &state, at: 1, dragging: dragging)
            move(right, in: &state, at: 1.2, dragging: dragging)
            XCTAssertEqual(state.pose(at: 1.2).gaze, .pointer(right))
            var reached: Set<BehaviorState> = []
            for index in 0..<10 {
                let time = 1.4 + Double(index) * 0.2
                move(index.isMultiple(of: 2) ? left : right, in: &state, at: time, dragging: dragging)
                _ = state.pose(at: time)
                reached.insert(state.state)
            }
            if dragging {
                XCTAssertEqual(reached, [.following])
            } else {
                XCTAssertTrue(reached.isSuperset(of: [.eager, .wild, .behind]), "\(reached)")
                XCTAssertTrue(reached.isDisjoint(with: [.bored, .angry, .ignoring]), "shaking is not poking")
            }
            move(left, in: &state, at: 7.4)
            XCTAssertEqual(state.pose(at: 7.4), InteractionPose(gaze: .pointer(left)))
        }
    }

    func testCameraUnavailableUsesPointerIdleAndAnEmptyFrameStartsCameraIdle() {
        var state = InteractionState(cameraEnabled: true, at: 0)
        var pointerOnly = InteractionState(cameraEnabled: false, at: 0)
        XCTAssertEqual(state.pose(at: 60), pointerOnly.pose(at: 60))
        state.observeCamera(.frame([]), at: 61)
        _ = state.pose(at: 83)
        XCTAssertEqual(state.why, .nobody)
        state.observeCamera(.unavailable, at: 97)
        XCTAssertEqual(state.pose(at: 160), pointerOnly.pose(at: 160))
    }

    func testCameraArrivalPausesThenGlancesAndSleepWakeOpensBeforeTurning() {
        let face = CameraFace(id: 0, point: CGPoint(x: 0.65, y: -0.15), isVisible: true, lastMotion: nil,
                              size: 0.012, dimensions: CGSize(width: 0.1, height: 0.12))
        for time: TimeInterval in [5, 40 * 60] {
            var state = InteractionState(cameraEnabled: true, seed: 3, at: 0)
            state.observeCamera(.frame([]), at: 0)
            _ = state.pose(at: time - 1)
            state.observeCamera(.frame([face]), at: time)
            var lookStarts = time + CameraInteraction.entrancePause
            if time > 60 {
                let waking = try! XCTUnwrap(state.drowsiness.wakingSpan)
                let style = state.drowsiness.wakingStyle
                let early = state.pose(at: time + 0.1)
                XCTAssertEqual(state.state, .waking)
                switch style {
                case .slow: XCTAssertEqual([early.expression.rawValue, "\(early.variant)"], [EyeExpression.drowsy.rawValue, "1"])
                case .startled: XCTAssertEqual(early.expression, .wide)
                case .dazed: XCTAssertEqual(early.variant, 2)
                }
                if case .camera = state.pose(at: waking.end - 0.05).gaze { XCTFail("turned before waking was over") }
                lookStarts = waking.end
            } else {
                XCTAssertEqual(state.pose(at: time + 0.2), InteractionPose())
            }
            XCTAssertTrue(state.pose(at: lookStarts + 0.01).isAnswer(to: .newcomer, gaze: .camera(face.target), elapsed: 0.01)
                          || state.pose(at: lookStarts + 0.01).isAnswer(to: .newcomer, gaze: .camera(face.target), elapsed: 0))
            XCTAssertEqual(state.pose(at: lookStarts + 0.6), InteractionPose(gaze: .camera(face.target)))
        }
    }

    private func firstLookAway(from face: CameraFace, in state: inout InteractionState,
                               after start: TimeInterval) -> (time: TimeInterval, pose: InteractionPose)? {
        var time = start
        while time < start + 8 {
            let pose = state.pose(at: time)
            if pose.gaze != .camera(face.target) { return (time, pose) }
            time += 0.05
        }
        return nil
    }

    func testCameraLooksAwayAndReturnsEarlyForVisibleMovement() throws {
        let point = CGPoint(x: 0.65, y: -0.15)
        let face = CameraFace(id: 0, point: point, isVisible: true, lastMotion: nil)
        for moved in [false, true] {
            var state = InteractionState(cameraEnabled: true, seed: 7, at: 0)
            state.observeCamera(.frame([face]), at: 1)
            _ = state.pose(at: 1.31)
            _ = state.pose(at: 1.90)
            let away = try XCTUnwrap(firstLookAway(from: face, in: &state, after: 1.95))
            XCTAssertGreaterThanOrEqual(away.time, 1.9 + CameraInteraction.dwell.range.lowerBound - 0.001)
            XCTAssertLessThanOrEqual(away.time, 1.9 + CameraInteraction.dwell.range.upperBound + 0.06)
            let latest = CameraFace(id: 0, point: CGPoint(x: 0.43, y: -0.19), isVisible: true,
                                    lastMotion: moved ? away.time + 0.1 : nil)
            state.observeCamera(.frame([latest]), at: away.time + 0.1)
            XCTAssertEqual(state.pose(at: away.time + 0.11).gaze, moved ? .camera(latest.target) : away.pose.gaze)
            XCTAssertEqual(state.pose(at: away.time + CameraInteraction.away.range.upperBound + 0.05).gaze,
                           .camera(latest.target))
        }
    }

    func testCameraLookAwayVariesInLengthAndDirection() {
        let face = CameraFace(id: 0, point: CGPoint(x: 0.3, y: 0), isVisible: true, lastMotion: nil)
        var looks: [CGPoint] = []
        var contacts: [TimeInterval] = []
        for seed in 1...40 {
            var state = InteractionState(cameraEnabled: true, seed: UInt64(seed), at: 0)
            state.observeCamera(.frame([face]), at: 0)
            var sides: [Bool] = []
            var contactStart: TimeInterval?
            var wasAway = false
            var time: TimeInterval = 1
            while time < 20 {
                let gaze = state.pose(at: time).gaze
                if state.why == .keepingCompany { break }
                if state.why == .lookingAway, case .relative(let point) = gaze {
                    if !wasAway {
                        looks.append(point)
                        if abs(point.x) > 0.2 { sides.append(point.x > 0) }
                        if let contactStart { contacts.append(time - contactStart) }
                    }
                    wasAway = true
                } else {
                    if wasAway { contactStart = time }
                    wasAway = false
                }
                time += 0.05
            }
            XCTAssertFalse(zip(sides, sides.dropFirst()).contains { $0 == $1 })
        }
        XCTAssertGreaterThan(looks.count, 40)
        XCTAssertTrue(looks.contains { $0.x > 0.2 })
        XCTAssertTrue(looks.contains { $0.x < -0.2 })
        XCTAssertTrue(looks.contains { abs($0.x) <= 0.2 && $0.y > 0.1 })
        XCTAssertGreaterThan(Set(looks.map { "\($0.x),\($0.y)" }).count, looks.count / 2)
        for look in looks {
            XCTAssertLessThanOrEqual(hypot(look.x, look.y), CGFloat(CameraInteraction.awayReach.upperBound) + 0.07)
        }
        XCTAssertGreaterThan((contacts.max() ?? 0) - (contacts.min() ?? 0), 0.5)
        XCTAssertGreaterThanOrEqual(contacts.min() ?? 0, CameraInteraction.dwell.range.lowerBound - 0.06)
        XCTAssertLessThanOrEqual(contacts.max() ?? 9, CameraInteraction.dwell.range.upperBound + 0.06)
    }

    func testWithNothingGoingOnTheCharacterKeepsCompanyAndLooksOverNowAndThen() {
        let face = CameraFace(id: 0, point: CGPoint(x: 0.3, y: 0), isVisible: true, lastMotion: nil)
        var state = InteractionState(cameraEnabled: true, seed: 5, at: 0)
        state.observeCamera(.frame([face]), at: 0)
        var onPerson = 0.0, total = 0.0
        var checkIns: [TimeInterval] = []
        var spots: [CGPoint] = []
        var companySince: TimeInterval?
        var last = GazeReason.resting
        var time: TimeInterval = 0.05
        while time < 300 {
            let pose = state.pose(at: time)
            if state.why == .keepingCompany, companySince == nil { companySince = time }
            if companySince != nil {
                total += 0.05
                if case .camera = pose.gaze { onPerson += 0.05 }
                if state.why == .checkingIn, last != .checkingIn { checkIns.append(time) }
                if state.why == .keepingCompany, case .relative(let point) = pose.gaze, spots.last != point { spots.append(point) }
                XCTAssertEqual(pose.expression, .relaxed)
            }
            last = state.why
            time += 0.05
        }
        let since = try! XCTUnwrap(companySince)
        XCTAssertGreaterThan(since, CameraInteraction.engagement)
        XCTAssertLessThan(since, CameraInteraction.engagement + 8)
        XCTAssertGreaterThanOrEqual(checkIns.count, 4)
        XCTAssertLessThan(onPerson / total, 0.12)
        for (a, b) in zip(checkIns, checkIns.dropFirst()) {
            XCTAssertGreaterThanOrEqual(b - a, CameraInteraction.checkIn.every.lowerBound)
            XCTAssertLessThanOrEqual(b - a, CameraInteraction.checkIn.every.upperBound + CameraInteraction.checkIn.length.upperBound + 0.1)
        }
        XCTAssertGreaterThan(spots.count, 40)
        XCTAssertLessThan(spots.count, 200)

        let moved = CameraFace(id: 0, point: CGPoint(x: 0.35, y: 0), isVisible: true, lastMotion: 300)
        state.observeCamera(.frame([moved]), at: 300)
        XCTAssertEqual(state.pose(at: 300.05).gaze, .camera(moved.target))
        XCTAssertEqual(state.why, .theyMoved)
    }

    func testSomeoneWhoKeepsMovingStopsBeingNews() {
        var state = InteractionState(cameraEnabled: true, seed: 5, at: 0)
        var time: TimeInterval = 0
        var company = 0.0
        while time < 300 {
            let face = CameraFace(id: 0, point: CGPoint(x: 0.3, y: 0), isVisible: true,
                                  lastMotion: time < 0.5 ? nil : (time / 2).rounded(.down) * 2)
            state.observeCamera(.frame([face]), at: time)
            _ = state.pose(at: time)
            if time > 60, state.why == .keepingCompany || state.why == .checkingIn { company += 0.1 }
            time += 0.1
        }
        XCTAssertGreaterThan(company, 100)
    }

    func testCameraGlancesAtNewcomersAndStaysWithTheMainPerson() {
        var state = InteractionState(cameraEnabled: true, seed: 5, at: 0)
        let primary = CameraFace(id: 0, point: CGPoint(x: 0.6, y: 0), isVisible: true, lastMotion: nil)
        let newcomer = CameraFace(id: 1, point: CGPoint(x: -0.6, y: 0), isVisible: true, lastMotion: nil)
        let third = CameraFace(id: 2, point: CGPoint(x: 0, y: 0.4), isVisible: true, lastMotion: nil)
        state.observeCamera(.frame([primary]), at: 1)
        _ = state.pose(at: 1.31)
        XCTAssertEqual(state.pose(at: 1.9).gaze, .camera(primary.target))
        state.observeCamera(.frame([primary, newcomer]), at: 2)
        XCTAssertTrue(state.pose(at: 2).isAnswer(to: .newcomer, gaze: .camera(newcomer.target), elapsed: 0))
        XCTAssertEqual(state.pose(at: 2.56).gaze, .camera(primary.target))
        var time: TimeInterval = 2.6
        while time < 20 {
            XCTAssertNotEqual(state.pose(at: time).gaze, .camera(newcomer.target))
            time += 0.1
        }
        state.observeCamera(.frame([primary, newcomer, third]), at: 20)
        XCTAssertEqual(state.pose(at: 20), InteractionPose(gaze: .camera(third.target)))
        XCTAssertEqual(state.pose(at: 20 + CameraInteraction.glance + 0.01).gaze, .camera(primary.target))
    }

    func testCameraTurnsToSomeoneClearlyNearerAndGlancesAtMovement() {
        var state = InteractionState(cameraEnabled: true, seed: 5, at: 0)
        func face(_ id: Int, x: CGFloat, size: CGFloat, moved: TimeInterval? = nil) -> CameraFace {
            CameraFace(id: id, point: CGPoint(x: x, y: 0), isVisible: true, lastMotion: moved, size: size)
        }
        state.observeCamera(.frame([face(0, x: 0.5, size: 0.04), face(1, x: -0.5, size: 0.03)]), at: 1)
        _ = state.pose(at: 1.31)
        XCTAssertEqual(state.pose(at: 1.9).gaze, .camera(face(0, x: 0.5, size: 0.04).target))
        state.observeCamera(.frame([face(0, x: 0.5, size: 0.04), face(1, x: -0.5, size: 0.05)]), at: 2.2)
        XCTAssertEqual(state.pose(at: 2.2).gaze, .camera(face(0, x: 0.5, size: 0.04).target))
        state.observeCamera(.frame([face(0, x: 0.5, size: 0.04), face(1, x: -0.4, size: 0.05, moved: 2.4)]), at: 2.4)
        XCTAssertEqual(state.pose(at: 2.4).gaze, .camera(face(1, x: -0.4, size: 0.05).target))
        XCTAssertEqual(state.pose(at: 2.4 + CameraInteraction.glance + 0.01).gaze,
                       .camera(face(0, x: 0.5, size: 0.04).target))
        state.observeCamera(.frame([face(0, x: 0.5, size: 0.04), face(1, x: -0.4, size: 0.06)]), at: 3.4)
        XCTAssertEqual(state.pose(at: 3.4).gaze, .camera(face(1, x: -0.4, size: 0.06).target))
        XCTAssertEqual(state.pose(at: 4.0).gaze, .camera(face(1, x: -0.4, size: 0.06).target))
    }

    func testCameraPreservesPhaseAcrossOcclusionAndRetargetsAfterDeparture() {
        var state = InteractionState(cameraEnabled: true, seed: 5, at: 0)
        let primary = CameraFace(id: 0, point: CGPoint(x: 0.6, y: 0), isVisible: true, lastMotion: nil)
        let occluded = CameraFace(id: 0, point: primary.point, isVisible: false, lastMotion: nil)
        let other = CameraFace(id: 1, point: CGPoint(x: -0.6, y: 0), isVisible: true, lastMotion: nil)
        state.observeCamera(.frame([primary, other]), at: 1)
        _ = state.pose(at: 1.31)
        _ = state.pose(at: 1.9)
        state.observeCamera(.frame([occluded, other]), at: 2.5)
        XCTAssertEqual(state.pose(at: 2.5).gaze, .camera(primary.target))
        XCTAssertEqual(state.pose(at: 3.0).gaze, .camera(primary.target))
        state.observeCamera(.frame([primary, other]), at: 3.1)
        XCTAssertEqual(state.pose(at: 3.1).gaze, .camera(primary.target))
        state.observeCamera(.frame([other]), at: 7.1)
        XCTAssertEqual(state.pose(at: 7.1).gaze, .camera(primary.target))
        XCTAssertEqual(state.why, .seeingOff)
        XCTAssertEqual(state.pose(at: 7.1 + CameraInteraction.seeingOff.upperBound + 0.01).gaze, .camera(other.target))
        state.observeCamera(.frame([]), at: 9)
        XCTAssertEqual(state.pose(at: 9).expression, .relaxed)
        XCTAssertEqual(state.pose(at: 60).expression, .relaxed)
        XCTAssertEqual(state.pose(at: 60).drowsiness, 0)
    }

    func testCameraAndPointerHandOffAttentionAfterOneSecond() {
        for type in AvatarType.allCases {
            var manifest = AvatarManifest.default
            manifest.type = type
            var state = InteractionState(cameraEnabled: true, avatar: manifest, seed: 5, at: 0)
            let face = CameraFace(id: 0, point: CGPoint(x: 0.2, y: 0), isVisible: true, lastMotion: nil)
            state.observeCamera(.frame([face]), at: 1)
            _ = state.pose(at: 1.4)
            XCTAssertEqual(state.pose(at: 2).gaze, .camera(face.target))

            let point = CGPoint(x: 120, y: 140)
            move(point, in: &state, at: 3)
            XCTAssertEqual(state.pose(at: 3).gaze, .pointer(point))
            let sample = MouseGazeSampler.Sample(point: point, didInteract: false)
            state.sampleMouse(sample, dragging: false, holding: true, at: 5)
            XCTAssertEqual(state.pose(at: 5.9).gaze, .pointer(point))
            state.sampleMouse(sample, dragging: false, at: 5.99)
            XCTAssertEqual(state.pose(at: 6).gaze, .camera(face.target))

            state.click(at: point, time: 7)
            state.sampleMouse(nil, dragging: false, at: 7.05)
            XCTAssertEqual(state.pose(at: 7.1).expression, .wide)
            XCTAssertEqual(state.pose(at: 7.95).gaze, .pointer(point))
            XCTAssertEqual(state.pose(at: 8).gaze, .camera(face.target))
        }
    }

    func testDirectInputStillWorksWhenCameraIsEmptyUnavailableOrDisabled() {
        let face = CameraFace(id: 0, point: .zero, isVisible: true, lastMotion: nil)
        let observations: [CameraObservation] = [.frame([]), .unavailable, .frame([face])]
        for (enabled, observation) in zip([true, true, false], observations) {
            var state = InteractionState(cameraEnabled: enabled, at: 0)
            state.observeCamera(observation, at: 1)
            let point = CGPoint(x: 50, y: 65)
            move(point, in: &state, at: 2)
            XCTAssertEqual(state.pose(at: 2.2).gaze, .pointer(point))
            XCTAssertEqual(state.pose(at: 3.2).gaze, .pointer(point))
            state.click(at: point, time: 4)
            XCTAssertEqual(state.pose(at: 4.1).plain, InteractionPose(expression: .wide, gaze: .pointer(point)))
        }
    }

    private func move(_ point: CGPoint, in state: inout InteractionState,
                      at time: TimeInterval, dragging: Bool = false) {
        state.sampleMouse(.init(point: point, didInteract: true), dragging: dragging, at: time)
    }
}

extension InteractionPose {
    var plain: InteractionPose {
        var pose = self
        pose.symbol = .none
        return pose
    }

    func isAnswer(to trigger: ResponseTrigger, gaze: InteractionGaze, elapsed: TimeInterval) -> Bool {
        Responses.table[trigger]!.contains { way in
            var expected = way.pose(gaze: gaze, elapsed: elapsed), seen = self
            expected.intensity = 0
            seen.intensity = 0
            return expected == seen && intensity > 0 && intensity <= 1
        }
    }
}
