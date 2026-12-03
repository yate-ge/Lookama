import CoreGraphics
import XCTest
@testable import WatchU

final class GazeControllerTests: XCTestCase {
    private func face(_ id: Int, x: CGFloat, size: CGFloat = 0.04, moved: TimeInterval? = nil) -> CameraFace {
        CameraFace(id: id, point: CGPoint(x: x, y: 0), isVisible: true, lastMotion: moved, size: size,
                   dimensions: CGSize(width: 0.2, height: 0.2))
    }

    private func session(seed: UInt64) -> RecordedInteraction {
        var interaction = RecordedInteraction(cameraEnabled: true, seed: seed, at: 0)
        for tick in 0..<(60 * 30) {
            let now = Double(tick) / 30
            if tick % 6 == 0 {
                var faces: [CameraFace] = []
                if now >= 1, now < 50 { faces.append(face(1, x: 0.1)) }
                if now >= 20, now < 40 { faces.append(face(2, x: -0.6, size: 0.02)) }
                interaction.observeCamera(.frame(faces), at: now)
            }
            if now >= 10, now < 11 {
                interaction.sampleMouse(.init(point: CGPoint(x: 100 + now * 20, y: 80), didInteract: true), dragging: false, at: now)
            } else {
                interaction.sampleMouse(nil, dragging: false, at: now)
            }
            _ = interaction.pose(at: now)
        }
        return interaction
    }

    func testPlayingARecordingBackGivesTheSamePosesAndReasons() throws {
        var live = RecordedInteraction(cameraEnabled: true, seed: 11, at: 0)
        var seen: [InteractionRecording.Frame] = []
        for step in session(seed: 11).recording.steps {
            switch step.event {
            case .camera(let observation): live.observeCamera(observation, at: step.time)
            case .mouse(let sample, let dragging, let holding):
                live.sampleMouse(sample, dragging: dragging, holding: holding, at: step.time)
            case .endStroke: live.endStroke()
            case .click(let point, let tracksPointer, let onCharacter):
                live.click(at: point, time: step.time, tracksPointer: tracksPointer, onCharacter: onCharacter)
            case .activity(let stir): live.noteActivity(stir, at: step.time)
            case .cameraPower(let change): live.noteCameraPower(change, at: step.time)
            case .pose:
                let pose = live.pose(at: step.time)
                seen.append(.init(time: step.time, pose: pose, why: live.why))
            }
        }
        XCTAssertEqual(live.recording.replay(), seen)
        let stored = try JSONDecoder().decode(InteractionRecording.self, from: JSONEncoder().encode(live.recording))
        XCTAssertEqual(stored.replay(), seen)
        XCTAssertNotEqual(session(seed: 12).recording.replay().map(\.why), seen.map(\.why))
    }

    func testEveryLookInASessionHasItsReason() {
        let frames = session(seed: 11).recording.replay()
        func reasons(from start: Double, to end: Double) -> Set<GazeReason> {
            Set(frames.filter { $0.time >= start && $0.time < end }.map(\.why))
        }
        XCTAssertEqual(reasons(from: 0, to: 0.9), [.nobody])
        XCTAssertTrue(reasons(from: 1, to: 2).contains(.noticing))
        XCTAssertTrue(reasons(from: 2, to: 10).isSuperset(of: [.eyeContact, .lookingAway]))
        XCTAssertEqual(reasons(from: 10.1, to: 11.9), [.pointer])
        XCTAssertTrue(reasons(from: 20, to: 23).contains(.newcomer))
        XCTAssertEqual(reasons(from: 55, to: 60), [.nobody])
        for frame in frames where frame.why == .lookingAway {
            guard case .relative = frame.pose.gaze else { return XCTFail("Looking away looks at a person") }
        }
    }

    func testTheControllerTurnsARecordingIntoGazeAndATrace() {
        var controller = GazeController()
        var last = 0.0
        var farthest: CGFloat = 0
        for frame in session(seed: 11).recording.replay() {
            let gaze = controller.step(frame.pose, why: frame.why, seesFace: frame.time >= 1 && frame.time < 50,
                                       at: frame.time, elapsed: frame.time - last) { point in
                CGPoint(x: (point.x - 200) / 200, y: (point.y - 100) / 100)
            }
            last = frame.time
            farthest = max(farthest, abs(gaze.x), abs(gaze.y))
            XCTAssertTrue(gaze.x.isFinite && gaze.y.isFinite)
        }
        XCTAssertLessThanOrEqual(farthest, 1.05)
        let trace = controller.trace
        XCTAssertGreaterThan(trace.entries.count, 10)
        XCTAssertLessThanOrEqual(trace.entries.count, GazeTrace.capacity)
        XCTAssertEqual(trace.entries.last?.why, .nobody)
        XCTAssertTrue(trace.entries.contains { $0.why == .lookingAway && $0.jumped })
        XCTAssertEqual(trace.lines.count, trace.entries.count)
    }

    func testAStageGoingLiveSetsOffFromItsStillPoseWithAJump() {
        let rest = CGPoint(x: -0.35, y: -0.3)
        var controller = GazeController(startingAt: rest)
        XCTAssertEqual(controller.point, rest)
        var points: [CGPoint] = []
        for tick in 0..<30 {
            points.append(controller.step(InteractionPose(), why: .resting, seesFace: false, at: Double(tick) / 60,
                                          elapsed: 1.0 / 60) { $0 })
        }
        XCTAssertLessThan(hypot(points[0].x - rest.x, points[0].y - rest.y), 0.1)
        XCTAssertLessThan(hypot(points[20].x, points[20].y), 0.01)
    }

    func testBusyLooksAboutKeepNoBeat() {
        var random = GazeRandom(seed: 7)
        let looks = LookingAbout(lasting: 30, random: &random)
        var changes: [TimeInterval] = []
        var sides = Set<Bool>()
        var last = looks.point(at: 0)
        for tick in 1..<(30 * 100) {
            let t = Double(tick) / 100
            let point = looks.point(at: t)
            XCTAssertLessThanOrEqual(abs(point.x), 0.48)
            XCTAssertGreaterThanOrEqual(abs(point.x), 0.28)
            sides.insert(point.x > 0)
            if point != last { changes.append(t) }
            last = point
        }
        XCTAssertEqual(sides.count, 2)
        let holds = zip(changes.dropFirst(), changes).map { $0 - $1 }
        XCTAssertTrue(holds.allSatisfy { $0 >= 0.44 && $0 <= 0.96 })
        XCTAssertGreaterThan((holds.max() ?? 0) - (holds.min() ?? 0), 0.2)
    }

    func testTwoEyesGetTheTargetAsItIs() {
        var controller = GazeController(followsDirectly: true)
        let gaze = controller.step(InteractionPose(gaze: .relative(CGPoint(x: 0.7, y: -0.2))), why: .resting, seesFace: false,
                                   at: 0, elapsed: 1.0 / 60) { $0 }
        XCTAssertEqual(gaze, CGPoint(x: 0.7, y: -0.2))
    }

    func testAnOverrideWinsOverWhateverTheRulesAsk() {
        var controller = GazeController()
        var gaze = CGPoint.zero
        for tick in 0..<60 {
            gaze = controller.step(InteractionPose(gaze: .pointer(CGPoint(x: 1, y: 1))), why: .pointer, seesFace: false,
                                   at: Double(tick) / 60, elapsed: 1.0 / 60, override: CGPoint(x: -0.5, y: 0)) { $0 }
        }
        XCTAssertEqual(gaze.x, -0.5, accuracy: 0.001)
    }
}
