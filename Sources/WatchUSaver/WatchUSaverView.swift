import AppKit
import os
import ScreenSaver
import SwiftUI

@MainActor
@objc(WatchUSaverView)
final class WatchUSaverView: ScreenSaver.ScreenSaverView {
    private static let log = Logger(subsystem: SystemScreenSaverSnapshot.bundleIdentifier, category: "lifecycle")
    private let avatarView = NativeAvatarView()
    private var snapshot: SystemScreenSaverSnapshot?
    private let poseChannel = SystemScreenSaverPoseChannel()
    private var livePose: SystemScreenSaverPose?
    private var lastSequence: UInt32 = 0
    private var lastPoseChange: CFTimeInterval = 0
    private var role: ScreenSaverScreenRole = .avatar
    private var loginPrompt = SystemLoginPrompt(saverStartedAt: .infinity)
    private var loginPromptIsShowing = false
    private var lastLoginPromptCheck: TimeInterval = 0
    private static let loginPromptCheckInterval: TimeInterval = 0.2
    nonisolated(unsafe) private var willStopObserver: (any NSObjectProtocol)?

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1 / 60
        wantsLayer = true
        avatarView.frame = bounds
        avatarView.autoresizingMask = [.width, .height]
        addSubview(avatarView)
        readSnapshot()
        configureAvatar(active: false)
        if !isPreview {
            willStopObserver = DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name("com.apple.screensaver.willstop"), object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemSaverWillStop() }
            }
        }
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        if let willStopObserver { DistributedNotificationCenter.default().removeObserver(willStopObserver) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateRole()
        configureAvatar(active: isAnimating)
    }

    override func startAnimation() {
        readSnapshot()
        if !isPreview {
            loginPrompt = SystemLoginPrompt(saverStartedAt: ProcessInfo.processInfo.systemUptime)
            loginPromptIsShowing = false
        }
        updateRole()
        configureAvatar(active: true)
        super.startAnimation()
        Self.log.info("Started animation (preview: \(self.isPreview, privacy: .public), role: \(String(describing: self.role), privacy: .public), saved appearance: \(self.snapshot != nil, privacy: .public))")
    }

    override func stopAnimation() {
        super.stopAnimation()
        livePose = nil
        loginPromptIsShowing = false
        configureAvatar(active: false)
        Self.log.info("Stopped animation (preview: \(self.isPreview, privacy: .public))")
    }

    private func systemSaverWillStop() {
        guard isAnimating else { return }
        Self.log.notice("Screen saver is stopping; stopping animation")
        stopAnimation()
    }

    override func animateOneFrame() {
        guard role == .avatar else { return }
        let now = CACurrentMediaTime()
        let promptChanged = updateLoginPrompt()
        if let update = poseChannel.read(), update.sequence != lastSequence {
            lastSequence = update.sequence
            lastPoseChange = now
            if livePose == nil { Self.log.notice("Receiving interaction from WatchU") }
            livePose = update.pose
            configureAvatar(active: true)
        } else if livePose != nil, now - lastPoseChange > 1 {
            livePose = nil
            configureAvatar(active: true)
            Self.log.notice("Interaction from WatchU ended")
        } else if livePose == nil || promptChanged {
            configureAvatar(active: true)
        }
    }

    private func updateLoginPrompt() -> Bool {
        guard !isPreview else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastLoginPromptCheck >= Self.loginPromptCheckInterval else { return false }
        lastLoginPromptCheck = now
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let showing = loginPrompt.isShowing(idle: idle, at: now)
        guard showing != loginPromptIsShowing else { return false }
        loginPromptIsShowing = showing
        Self.log.notice("Login prompt \(showing ? "appeared" : "went away", privacy: .public); \(showing ? "hiding" : "showing", privacy: .public) the time")
        return true
    }

    override func draw(_ dirtyRect: NSRect) {}

    private func readSnapshot() {
        let installedDirectory = SystemScreenSaverSnapshot.userScreenSaversDirectory
        let bundleDirectory = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        snapshot = SystemScreenSaverSnapshot.read(in: bundleDirectory)
            ?? SystemScreenSaverSnapshot.read(in: installedDirectory)
    }

    private func updateRole() {
        role = .role(isPreview: isPreview, isMainDisplay: window?.screen?.isMainDisplay)
    }

    private func configureAvatar(active: Bool) {
        guard role == .avatar, snapshot?.isBlank != true else {
            layer?.backgroundColor = NSColor.black.cgColor
            avatarView.isHidden = true
            avatarView.configure(manifest: snapshot?.manifest ?? .default, gaze: .zero, expression: .neutral,
                                 active: false, presentation: .immersive)
            return
        }
        avatarView.isHidden = false
        let manifest = snapshot?.manifest ?? .default
        let display = window?.screen.map(ScreenSaverDisplay.init(screen:))
        let placement = snapshot?.placement(on: display) ?? AvatarPlacement(
            scale: manifest.scale ?? 1, position: manifest.position ?? .center)
        layer?.backgroundColor = NSColor(Color(avatarHex: manifest.backgroundColor)).cgColor
        let idleGaze = active ? GazeDrift.point(at: CACurrentMediaTime()) : .zero
        avatarView.configure(manifest: manifest, gaze: livePose?.gaze ?? idleGaze,
                             expression: livePose?.expression ?? .neutral,
                             detail: livePose?.detail ?? ExpressionDetail(),
                             active: active, presentation: .immersive,
                             sizeMultiplier: placement.scale, position: placement.position, timeSize: placement.timeSize,
                             referenceShortSide: isPreview ? window?.screen.map { min($0.frame.width, $0.frame.height) } : nil,
                             language: snapshot?.language.flatMap(AppLanguage.init(rawValue:)),
                             hidesTime: loginPromptIsShowing || livePose?.loginPromptIsShowing == true)
    }
}
