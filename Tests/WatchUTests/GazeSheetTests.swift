import CoreGraphics
import XCTest
@testable import WatchU

final class GazeSheetTests: XCTestCase {
    private struct Shot {
        var time: TimeInterval
        var why: GazeReason
        var expression: EyeExpression
        var gaze: CGPoint
        var frame: NativeBloubFrame
    }

    private func manifests() -> [(name: String, manifest: AvatarManifest, placement: AvatarPlacement)] {
        var blob = AvatarManifest.default
        blob.glow = nil
        var eyed = blob
        var eyes = eyed.eyes ?? AvatarEyes()
        eyes.shape = .round
        eyes.pupils = true
        eyed.eyes = eyes
        return [("blob", blob, AvatarPlacement(scale: 1.1, position: .center)),
                ("pupils", eyed, AvatarPlacement(scale: 1.1, position: .center)),
                ("bust", AvatarManifest.starter(.bust), AvatarPlacement(scale: 1.2, position: AvatarPosition(x: 0, y: 0.3))),
                ("two-eyes", AvatarManifest.starter(.twoEyes), AvatarPlacement(scale: 0.8, position: .center))]
    }

    private func run(_ manifest: AvatarManifest, camera: Bool, seed: UInt64, until end: TimeInterval,
                     script: (inout InteractionState, TimeInterval, Int) -> Void) -> [Shot] {
        var state = InteractionState(cameraEnabled: camera, avatar: manifest, seed: seed, at: 0)
        var controller = GazeController(followsDirectly: manifest.avatarType == .twoEyes)
        let engine = NativeBloubEngine()
        var shots: [Shot] = []
        var tick = 0
        while Double(tick) / 60 < end {
            let now = Double(tick) / 60
            script(&state, now, tick)
            let pose = state.pose(at: now)
            let gaze = controller.step(pose, why: state.why, seesFace: state.seesFace, at: now, elapsed: 1.0 / 60) { point in
                CGPoint(x: (point.x - 200) / 200, y: (point.y - 150) / 150)
            }
            engine.update(manifest: manifest, gaze: gaze, expression: pose.expression, atTime: now)
            shots.append(Shot(time: now, why: state.why, expression: pose.expression, gaze: gaze, frame: engine.frame(atTime: now)))
            tick += 1
        }
        return shots
    }

    private func face(x: CGFloat, moved: TimeInterval? = nil) -> CameraFace {
        CameraFace(id: 1, point: CGPoint(x: x, y: -0.1), isVisible: true, lastMotion: moved, size: 0.05,
                   dimensions: CGSize(width: 0.2, height: 0.25))
    }

    private func draw(_ shots: [Shot], every step: Int, columns: Int, manifest: AvatarManifest, placement: AvatarPlacement,
                      to output: String) throws {
        let cells = stride(from: 0, to: shots.count, by: step).map { index in
            StageSheet.Cell(manifest: manifest, placement: placement, size: CGSize(width: 150, height: 112), frame: shots[index].frame)
        }
        try StageSheet.draw(cells, columns: columns, to: output)
    }

    func testSheets() throws {
        guard let folder = ProcessInfo.processInfo.environment["WATCHU_GAZE_SHEETS"] else {
            throw XCTSkip("Set WATCHU_GAZE_SHEETS to a folder to draw the sheets.")
        }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        var notes: [String] = []
        for (name, manifest, placement) in manifests() {
            let meeting = run(manifest, camera: true, seed: 7, until: 12) { state, now, tick in
                if tick % 6 == 0 { state.observeCamera(.frame(now >= 1 ? [face(x: 0.5)] : []), at: now) }
            }
            if let start = meeting.firstIndex(where: { $0.why == .lookingAway }) {
                try draw(Array(meeting[(start - 2)..<min(meeting.count, start + 34)]), every: 1, columns: 12,
                         manifest: manifest, placement: placement, to: "\(folder)/\(name)-1-look-away.png")
                notes.append("\(name) look away begins at \(meeting[start].time), target gaze \(meeting[start + 30].gaze)")
            }

            let pointer = run(manifest, camera: false, seed: 2, until: 9) { state, now, tick in
                if now >= 0.5, now < 1.5 {
                    state.sampleMouse(.init(point: CGPoint(x: 40 + (now - 0.5) * 320, y: 60), didInteract: true), dragging: false, at: now)
                } else if now >= 1.5 {
                    state.sampleMouse(.init(point: CGPoint(x: 360, y: 60), didInteract: false), dragging: false, at: now)
                }
                if now >= 3, now < 6, tick % 12 == 0 { state.click(at: CGPoint(x: 360, y: 60), time: now) }
            }
            try draw(pointer, every: 15, columns: 12, manifest: manifest, placement: placement, to: "\(folder)/\(name)-2-pointer-and-clicks.png")
            var last = GazeReason.resting
            for shot in pointer where shot.why != last {
                notes.append("\(name) pointer \(String(format: "%.2f", shot.time)) \(shot.why.rawValue) \(shot.expression.rawValue)")
                last = shot.why
            }

            let alone = run(manifest, camera: false, seed: 2, until: 44) { state, now, _ in
                if now >= 40 { state.sampleMouse(.init(point: CGPoint(x: 300, y: 100), didInteract: now < 40.1), dragging: false, at: now) }
            }
            try draw(Array(alone[(60 * 15)...]), every: 30, columns: 12, manifest: manifest, placement: placement,
                     to: "\(folder)/\(name)-3-drowsy-sleep-wake.png")
            try draw(Array(alone[(60 * 40 - 6)..<(60 * 41 + 12)]), every: 3, columns: 12, manifest: manifest, placement: placement,
                     to: "\(folder)/\(name)-4-waking.png")
        }

        let (_, manifest, _) = manifests()[0]
        let session = run(manifest, camera: true, seed: 11, until: 300) { state, now, tick in
            guard tick % 6 == 0 else { return }
            let moved: TimeInterval? = now >= 150 ? 150 : (now >= 90 ? 90 : nil)
            state.observeCamera(.frame(now >= 1 ? [face(x: now >= 150 ? 0.1 : 0.5, moved: moved)] : []), at: now)
            if now >= 200, now < 201 {
                state.sampleMouse(.init(point: CGPoint(x: 100 + (now - 200) * 100, y: 200), didInteract: true), dragging: false, at: now)
            }
        }
        var table = "time,x,y,why,expression\n"
        for shot in session.enumerated() where shot.offset % 6 == 0 {
            table += String(format: "%.2f,%.4f,%.4f,%@,%@\n", shot.element.time, shot.element.gaze.x, shot.element.gaze.y,
                            shot.element.why.rawValue, shot.element.expression.rawValue)
        }
        try table.write(toFile: "\(folder)/session.csv", atomically: true, encoding: .utf8)
        try notes.joined(separator: "\n").write(toFile: "\(folder)/notes.txt", atomically: true, encoding: .utf8)
    }
}
