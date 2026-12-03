import SwiftUI

struct TypeCardSample {
    let manifest: AvatarManifest
    let placement: AvatarPlacement

    static func editor(_ type: AvatarType) -> Self {
        let manifest = AvatarManifest.starter(type)
        return Self(manifest: manifest, placement: AvatarPlacement(scale: 0.62, position: manifest.position ?? .center))
    }

    static func newPreset(_ type: AvatarType) -> Self {
        let placement: AvatarPlacement
        var manifest: AvatarManifest
        switch type {
        case .sprite:
            manifest = AvatarManifest.builtIn.first { $0.id == "pudding" } ?? .starter(type)
            placement = AvatarPlacement(scale: 0.86, position: AvatarPosition(x: 0, y: -0.12))
        case .twoEyes:
            manifest = AvatarManifest.builtIn.first { $0.id == "donut" } ?? .starter(type)
            placement = AvatarPlacement(scale: 1.38, position: AvatarPosition(x: 0, y: -0.06))
        case .bust:
            manifest = .starter(type)
            placement = AvatarPlacement(scale: 1.13, position: AvatarPosition(x: 0.14, y: 0.03))
        }
        manifest.time = nil
        return Self(manifest: manifest, placement: placement)
    }
}

struct TypePreviewRoutine {
    struct Beat: Equatable {
        var at: Double
        var gaze: CGPoint
        var expression = EyeExpression.relaxed
    }

    static let length = 8.0
    static let lead = 0.5
    static let drowsing = 2.0
    static let livelyHold = 0.7

    let type: AvatarType
    let rest: CGPoint
    private let beats: [Beat]
    private var control: GazeController
    private var livelyUntil = 0.0
    private var lastExpression = EyeExpression.relaxed
    private var loopStart: Double
    private var wasPicked = false
    private var surprise: ExpressionPreview?

    init(_ type: AvatarType, rest: CGPoint) {
        self.type = type
        self.rest = rest
        beats = Self.beats(type, rest: rest)
        control = GazeController(followsDirectly: type == .twoEyes, startingAt: rest)
        loopStart = Self.lead - Self.offset(type)
    }

    static func offset(_ type: AvatarType) -> Double {
        switch type {
        case .sprite: return 0
        case .twoEyes: return 2.6
        case .bust: return 5.3
        }
    }

    static func resumes(_ type: AvatarType) -> Double {
        switch type {
        case .sprite, .bust: return 7.2
        case .twoEyes: return 5.4
        }
    }

    static func beats(_ type: AvatarType, rest: CGPoint) -> [Beat] {
        func to(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        switch type {
        case .sprite:
            return [Beat(at: 0, gaze: rest), Beat(at: 1.0, gaze: to(-0.75, 0.15)), Beat(at: 2.7, gaze: to(0.7, -0.25)),
                    Beat(at: 4.3, gaze: .zero), Beat(at: 4.7, gaze: .zero, expression: .squint),
                    Beat(at: 6.4, gaze: .zero), Beat(at: 7.2, gaze: rest)]
        case .twoEyes:
            return [Beat(at: 0, gaze: rest), Beat(at: 0.8, gaze: to(-0.9, 0.2), expression: .wide), Beat(at: 1.9, gaze: to(-0.9, 0.2)),
                    Beat(at: 2.4, gaze: to(0.9, 0.25)), Beat(at: 4.0, gaze: to(0.3, -0.7)), Beat(at: 5.4, gaze: rest),
                    Beat(at: 5.8, gaze: rest, expression: .squint), Beat(at: 7.2, gaze: rest)]
        case .bust:
            return [Beat(at: 0, gaze: rest), Beat(at: 0.9, gaze: to(0.05, 0.35), expression: .drowsy),
                    Beat(at: 3.4, gaze: rest, expression: .wide), Beat(at: 4.5, gaze: to(-0.8, 0)),
                    Beat(at: 5.9, gaze: to(0.8, 0)), Beat(at: 7.2, gaze: rest)]
        }
    }

    func beat(at t: Double) -> (beat: Beat, since: Double) {
        guard t >= Self.lead || loopStart > Self.lead - Self.offset(type) else { return (Beat(at: 0, gaze: rest), t) }
        let local = (t - loopStart).truncatingRemainder(dividingBy: Self.length)
        let beat = beats.last { $0.at <= local } ?? beats[0]
        return (beat, local - beat.at)
    }

    mutating func pick() { wasPicked = true }

    mutating func step(at t: Double, elapsed: Double) -> AvatarCue {
        if wasPicked {
            wasPicked = false
            surprise = ExpressionPreview(expression: .wide, startedAt: t, scheme: "")
        }
        var (beat, since) = beat(at: t)
        var detail: ExpressionDetail?
        if let surprise, t - surprise.startedAt < surprise.holds, let shown = surprise.pose(at: t) {
            beat = Beat(at: 0, gaze: .zero, expression: shown.expression)
            detail = shown.detail
        } else if surprise != nil {
            surprise = nil
            loopStart = t - Self.resumes(type)
            (beat, since) = self.beat(at: t)
        }
        var pose = InteractionPose(expression: beat.expression, gaze: .relative(beat.gaze))
        if beat.expression == .drowsy {
            let sleepy = min(1, since / Self.drowsing)
            pose.intensity = 0.35 + 0.65 * sleepy
            pose.drowsiness = 0.3 + 0.45 * sleepy
        }
        let before = control.point
        let gaze = control.step(pose, why: .resting, seesFace: false, at: t, elapsed: elapsed) { $0 }
        let speed = elapsed > 0 ? hypot(gaze.x - before.x, gaze.y - before.y) / elapsed : 0
        if speed > FramePacing.fastGazeSpeed || pose.expression != lastExpression { livelyUntil = t + Self.livelyHold }
        lastExpression = pose.expression
        return AvatarCue(gaze: gaze, expression: pose.expression, detail: detail ?? pose.detail,
                         framesPerSecond: detail != nil || t < livelyUntil ? FramePacing.livelyRate : FramePacing.calmRate)
    }
}

struct TypePreview: View {
    let type: AvatarType
    let manifest: AvatarManifest
    let placement: AvatarPlacement
    var picks = 0
    @State private var player = Player()
    @Environment(\.stageReferenceShortSide) private var referenceShortSide

    var body: some View {
        EyeView(avatar: Avatar(id: "preview.\(type.rawValue)", name: "", manifest: manifest, directory: URL(fileURLWithPath: "/")),
                gaze: .zero, expression: .relaxed, blink: 0, sizeMultiplier: placement.scale, position: placement.position,
                referenceShortSide: referenceShortSide ?? 1000) { view in
            let player = player
            player.routine = TypePreviewRoutine(type, rest: NativeBloubFrame.restGaze(at: placement.position, type: type))
            view.routine = { time, elapsed in
                player.routine?.step(at: time, elapsed: elapsed) ?? AvatarCue(gaze: .zero, expression: .relaxed, framesPerSecond: FramePacing.calmRate)
            }
        }
        .onChange(of: picks) { player.routine?.pick() }
        .accessibilityHidden(true)
    }

    @MainActor private final class Player {
        var routine: TypePreviewRoutine?
    }
}
