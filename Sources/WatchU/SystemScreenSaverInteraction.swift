import AppKit
import os

@MainActor
final class SystemScreenSaverInteraction {
    private static let log = Logger(subsystem: "studio.watchu.mac", category: "system-saver-interaction")

    private let avatars: AvatarLibrary
    private let makeCamera: @MainActor () -> CameraTracker
    private let channel: SystemScreenSaverPoseChannel
    private let sleepDelay: @MainActor () -> TimeInterval?
    private var cameraPower = CameraPower(at: 0)
    private var lastInputCheck: TimeInterval = 0
    private static let inputCheckInterval: TimeInterval = 0.25
    private var camera: CameraTracker?
    private var state = InteractionState(cameraEnabled: false, at: 0)
    private var gazeControl = GazeController()
    private var followsDirectly = false
    private var timer: Timer?
    private var bounds = CGRect.zero
    private var avatarCenter = CGPoint.zero
    private var lastTick: TimeInterval = 0
    private var receivedCameraFrame = false
    private var cameraEnabled = false
    private var manifest = AvatarManifest.default
    private var screenFrame = CGRect.zero
    private var characterArea = CGRect.zero
    private var loginPrompt = SystemLoginPrompt(saverStartedAt: 0)
    private var promptIsShowing = false
    private var mouseInput = MouseGazeSampler()
    private var mouseWasDown = false
    private let idleTime: @MainActor () -> TimeInterval
    private let keyIdleTime: @MainActor () -> TimeInterval
    private let buttonIdleTime: @MainActor () -> TimeInterval
    private var startledUntil: TimeInterval?
    private var promptRaisedAt: TimeInterval?
    private var promptStartleDecided = false
    static let startleLength: TimeInterval = 1
    private static let watchInterval: TimeInterval = 0.2

    var isRunning: Bool { timer != nil }

    init(avatars: AvatarLibrary, sleepDelay: @escaping @MainActor () -> TimeInterval? = { nil }, channel: SystemScreenSaverPoseChannel = SystemScreenSaverPoseChannel(),
         makeCamera: @escaping @MainActor () -> CameraTracker = { CameraTracker() },
         idleTime: @escaping @MainActor () -> TimeInterval = {
             CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
         },
         keyIdleTime: @escaping @MainActor () -> TimeInterval = {
             CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
         },
         buttonIdleTime: @escaping @MainActor () -> TimeInterval = {
             [CGEventType.leftMouseDown, .rightMouseDown, .otherMouseDown]
                 .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
                 .min() ?? .infinity
         }) {
        self.keyIdleTime = keyIdleTime
        self.buttonIdleTime = buttonIdleTime
        self.idleTime = idleTime
        self.avatars = avatars
        self.channel = channel
        self.sleepDelay = sleepDelay
        self.makeCamera = makeCamera
    }

    func start() {
        guard timer == nil, avatars.hasScheme else { return }
        let avatar = avatars.selectedAvatar
        guard let screen = NSScreen.screens.first(where: \.isMainDisplay) ?? NSScreen.screens.first else { return }
        let placement = avatars.placement(for: avatar, on: ScreenSaverDisplay(screen: screen))
        screenFrame = screen.frame
        bounds = CGRect(origin: .zero, size: screen.frame.size)
        let composition = AvatarComposition.resolve(manifest: avatar.manifest, placement: placement, in: bounds)
        avatarCenter = composition.center
        characterArea = composition.safeArea
        manifest = avatar.manifest
        cameraEnabled = avatars.cameraEnabled(for: avatar)

        let now = ProcessInfo.processInfo.systemUptime
        loginPrompt = SystemLoginPrompt(saverStartedAt: now)
        promptIsShowing = false
        startledUntil = nil
        promptRaisedAt = nil
        promptStartleDecided = false
        state = InteractionState(cameraEnabled: cameraEnabled, avatar: avatar.manifest, at: now)
        followsDirectly = avatar.manifest.avatarType == .twoEyes
        gazeControl = GazeController(followsDirectly: followsDirectly)
        gazeControl.relativeScale = GazeAmplitude.scale(for: avatar.manifest.avatarType)
        lastTick = now
        receivedCameraFrame = false
        cameraPower = CameraPower(at: now)
        lastInputCheck = now
        guard cameraEnabled else {
            schedule(every: Self.watchInterval)
            Self.log.notice("Screen saver started; watching for the login prompt")
            return
        }
        startCamera()
        schedule(every: 1 / 60)
        Self.log.notice("Screen saver started; camera interaction running")
    }

    private func startCamera() {
        let camera = makeCamera()
        camera.onObservation = { [weak self] observation in
            guard let self, self.timer != nil else { return }
            if case .frame = observation, !self.receivedCameraFrame {
                self.receivedCameraFrame = true
                Self.log.notice("Camera frames are arriving while the screen saver runs")
            }
            let now = ProcessInfo.processInfo.systemUptime
            if let change = self.cameraPower.observe(observation, at: now) {
                self.state.noteCameraPower(change, at: now)
            }
            self.state.observeCamera(observation, at: now)
        }
        self.camera = camera
        camera.start(requestPermissionIfNeeded: false)
    }

    private func stopCamera() {
        camera?.onObservation = nil
        camera?.stop()
        camera = nil
    }

    private func schedule(every interval: TimeInterval) {
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval / 4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func turnCamera(_ change: CameraPower.Change, at now: TimeInterval) {
        state.noteCameraPower(change, at: now)
        switch change {
        case .off:
            stopCamera()
            schedule(every: 0.5)
            Self.log.notice("Nothing stirred for the configured time; camera turned off")
        case .on:
            startCamera()
            schedule(every: 1 / 60)
            Self.log.notice("Input while the camera was off; camera turned back on")
        case .firstFrame:
            break
        }
    }

    private func senseInput(at now: TimeInterval) {
        let elapsed = now - lastInputCheck
        guard elapsed >= Self.inputCheckInterval else { return }
        lastInputCheck = now
        guard idleTime() < elapsed else { return }
        state.noteActivity(.systemInput, at: now)
        cameraPower.note(.systemInput, at: now)
    }

    func stop(reason: String) {
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        stopCamera()
        channel.clear()
        Self.log.notice("Interaction stopped; reason=\(reason, privacy: .public) receivedFrames=\(self.receivedCameraFrame, privacy: .public)")
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let idle = idleTime()
        let showing = loginPrompt.isShowing(idle: idle, at: now)
        if showing != promptIsShowing {
            promptIsShowing = showing
            Self.log.notice("Login prompt \(showing ? "appeared" : "went away", privacy: .public)")
            if !cameraEnabled {
                followPointer(showing, at: now)
            } else {
                mouseInput.reset()
                mouseWasDown = NSEvent.pressedMouseButtons & 1 != 0
                if !showing { state.sampleMouse(nil, dragging: false, at: now) }
            }
            startledUntil = nil
            promptStartleDecided = false
            promptRaisedAt = showing ? now - idle : nil
        }
        if showing, !promptStartleDecided, let promptRaisedAt {
            if SystemLoginPrompt.raisedByPress(at: promptRaisedAt, keyIdle: keyIdleTime(), buttonIdle: buttonIdleTime(),
                                               now: now) {
                promptStartleDecided = true
                startledUntil = now + Self.startleLength
                Self.log.notice("Login prompt raised by a click or key press; startled")
            } else if !SystemLoginPrompt.stillDeciding(raisedAt: promptRaisedAt, at: now) {
                promptStartleDecided = true
            }
        }
        if !cameraEnabled && !showing { return }
        if showing { samplePointer(at: now) }
        if cameraEnabled {
            senseInput(at: now)
            if let change = cameraPower.update(delay: sleepDelay(), at: now) { turnCamera(change, at: now) }
        }
        var pose = state.pose(at: now)
        var away: CGPoint?
        if let until = startledUntil {
            if now < until {
                pose = Self.startled(pose)
                if !cameraEnabled { away = .zero }
            } else {
                startledUntil = nil
            }
        }
        let isResting = pose.expression == .relaxed || pose.expression == .neutral
        let pointerIdle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved)
        if showing, isResting, SystemLoginPrompt.isTyping(keyIdle: keyIdleTime(), pointerIdle: pointerIdle) {
            away = SystemLoginPrompt.gazeAway(from: avatarCenter, in: bounds)
        }
        let center = avatarCenter, bounds = bounds
        gazeControl.step(pose, why: state.why, seesFace: state.seesSomeone, at: now, elapsed: now - lastTick, override: away) { point in
            GazeCoordinates.direction(from: center, to: point, in: bounds)
        }
        lastTick = now
        channel.publish(SystemScreenSaverPose(gaze: gazeControl.point, expression: pose.expression,
                                              loginPromptIsShowing: showing, intensity: pose.intensity,
                                              variant: pose.variant, drowsiness: pose.drowsiness, symbol: pose.symbol))
    }

    nonisolated static func startled(_ pose: InteractionPose) -> InteractionPose {
        let answer = Responses.table[.newcomer]![0]
        var pose = pose
        pose.expression = answer.expression
        pose.intensity = answer.intensity
        pose.variant = answer.variant
        pose.symbol = answer.symbol
        return pose
    }

    private func followPointer(_ follows: Bool, at now: TimeInterval) {
        if follows {
            state = InteractionState(cameraEnabled: false, avatar: manifest, at: now)
            let relativeScale = gazeControl.relativeScale
            gazeControl = GazeController(followsDirectly: followsDirectly, startingAt: gazeControl.point)
            gazeControl.relativeScale = relativeScale
            mouseInput.reset()
            mouseWasDown = NSEvent.pressedMouseButtons & 1 != 0
            lastTick = now
            schedule(every: 1 / 60)
        } else {
            channel.clear()
            schedule(every: Self.watchInterval)
        }
    }

    private func samplePointer(at now: TimeInterval) {
        let location = NSEvent.mouseLocation
        let point = CGPoint(x: location.x - screenFrame.minX, y: screenFrame.maxY - location.y)
        let isDown = NSEvent.pressedMouseButtons & 1 != 0
        state.sampleMouse(mouseInput.sample(in: bounds, pointer: point), dragging: isDown, at: now)
        if isDown, !mouseWasDown, characterArea.contains(point) { state.click(at: point, time: now) }
        mouseWasDown = isDown
    }
}
