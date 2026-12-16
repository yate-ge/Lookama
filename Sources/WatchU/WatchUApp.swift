import SwiftUI
import AppKit
import Combine

@main
@MainActor
enum WatchUApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private var showsOnboardingWithWindow = OnboardingRecord.isPending(in: .standard)
    let model = CompanionModel()
    private let background = BackgroundSettings()
    private let systemScreenSaver = SystemScreenSaverController()
    private lazy var statusMenu = StatusMenuController(
        model: model, systemScreenSaver: systemScreenSaver,
        showWindow: { [weak self] in self?.showWindow() },
        startScreenSaver: { [weak self] in self?.startScreenSaver() },
        showSettings: { [weak self] in self?.showAppSettings() }
    )
    private var window: NSWindow?
    private var appearanceObservation: AnyCancellable?
    private var languageObservation: AnyCancellable?
    private var statusMenuObservation: AnyCancellable?
    private var saverSnapshotObservation: AnyCancellable?

    private var quitConfirmed = false
    private var isErasing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let startsHidden = UpdateRelaunch.consumeHidden() || BackgroundSettings.launchedAtLogin
        NSApp.setActivationPolicy(startsHidden ? .accessory : .regular)
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") == nil,
           let icon = AppIconArtwork.appIcon(side: 512) {
            NSApp.applicationIconImage = NSImage(cgImage: icon, size: NSSize(width: 512, height: 512))
        }
        languageObservation = model.$language.sink { [weak self] language in
            self?.installMainMenu(in: language)
        }
        statusMenuObservation = model.$language.sink { [weak self] language in
            self?.statusMenu.update(language: language)
        }
        if !Self.onlyLooks {
            systemScreenSaver.updateInstalledModule(snapshot: model.avatars.systemScreenSaverSnapshot())
            model.screenSaverShortcut.activate { [weak self] in self?.startScreenSaver() }
        }
        model.updater.prepareRelaunch = { [weak self] in
            UpdateRelaunch.record(hidden: self?.window?.isVisible != true)
        }
        SparkleUpdateEngine.start(for: model.updater)
        saverSnapshotObservation = model.avatars.objectWillChange
            .debounce(for: .milliseconds(180), scheduler: RunLoop.main)
            .sink { [weak self] in self?.syncSystemScreenSaverAppearance() }
        let window = CompanionWindow(contentRect: NSRect(origin: .zero, size: CompanionWindowLayout.defaultSize),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Lookama"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.configureTitlebar()
        window.isReleasedWhenClosed = false
        appearanceObservation = model.avatars.$selectedAvatar.sink { [weak window] avatar in
            window?.backgroundColor = NSColor(avatar.backgroundColor)
            window?.appearance = NSAppearance(named: avatar.backgroundColorScheme == .dark ? .darkAqua : .aqua)
        }
        window.collectionBehavior = [.fullScreenNone]
        window.delegate = self
        model.refreshDisplay()
        let hostingView = NSHostingView(rootView: CompanionView(
            model: model, screenSaver: model.screenSaver, avatars: model.avatars,
            backgroundSettings: background,
            systemScreenSaver: systemScreenSaver,
            startScreenSaver: { [weak self] in self?.startScreenSaver() }
        ))
        hostingView.sizingOptions = []
        window.contentView = hostingView
        window.contentMinSize = CompanionWindowLayout.minimumSize
        window.setContentSize(CompanionWindowLayout.defaultSize)
        window.center()
        self.window = window
        syncSystemScreenSaverAppearance()
        if !startsHidden { showWindow() }
        #if DEBUG
        if let at = ProcessInfo.processInfo.arguments.firstIndex(of: "-watchu.open"),
           ProcessInfo.processInfo.arguments.dropFirst(at + 1).first == "editor" {
            showAppearanceConfiguration()
        }
        #endif
        model.installLifecycleObservers()
        background.refreshLoginStatus()
        model.eraseAllData = { [weak self] in self?.confirmEraseAllData() }
    }

    private func confirmEraseAllData() {
        let language = model.language
        let alert = NSAlert()
        alert.messageText = language.text("settings.erase.confirm_title")
        alert.informativeText = language.text("settings.erase.confirm_detail_mac")
        alert.addButton(withTitle: language.text("common.cancel"))
        let erase = alert.addButton(withTitle: language.text("settings.erase.confirm"))
        erase.hasDestructiveAction = true
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        eraseAllData()
    }

    private func eraseAllData() {
        do {
            try AppDataReset.eraseFolder(AvatarLibrary.defaultStore)
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = model.language.text("settings.erase.failed", error.localizedDescription)
            alert.runModal()
            return
        }
        isErasing = true
        model.stop()
        background.setStartsAtLogin(false)
        systemScreenSaver.syncAppearance(SystemScreenSaverSnapshot(manifest: .default, layouts: [:], language: nil))
        AppDataReset.eraseSettings(in: .standard, domain: Bundle.main.bundleIdentifier)
        quitConfirmed = true
        if model.updater.installPendingUpdate() { return }
        AppRelaunch.afterExit()
        NSApp.terminate(nil)
    }

    @objc func showWindow() {
        guard let window else { return }
        model.window = window
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        (model.screenSaver.window ?? window).makeKeyAndOrderFront(nil)
        NSApp.activate()
        model.refreshActivity()
        if showsOnboardingWithWindow, model.screenSaver.window == nil {
            showsOnboardingWithWindow = false
            model.showOnboarding()
            if let step = OnboardingRecord.forcedStep() { model.setOnboardingStep(step) }
        }
    }

    @objc func showAppearanceConfiguration() {
        guard model.screenSaver.window == nil else { return }
        showWindow()
        model.showAppearanceConfiguration()
    }

    @objc func showAppSettings() {
        guard model.screenSaver.window == nil else { return }
        showWindow()
        model.showSettings()
    }

    @objc func showLibrary() {
        guard model.screenSaver.window == nil else { return }
        showWindow()
        model.showLibrary()
    }

    private func syncSystemScreenSaverAppearance() {
        guard !Self.onlyLooks else { return }
        systemScreenSaver.syncAppearance(model.avatars.systemScreenSaverSnapshot())
    }

    private static var onlyLooks: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-watchu.avatar")
        #else
        false
        #endif
    }

    private func setAsScreenSaver() {
        systemScreenSaver.installAndOpenSettings(snapshot: model.avatars.systemScreenSaverSnapshot())
    }

    private func startScreenSaver() {
        guard model.canStartScreenSaver, model.avatars.hasScheme else { return }
        model.screenSaver.dismiss(animated: false)
        let started = systemScreenSaver.start(snapshot: model.avatars.systemScreenSaverSnapshot()) { [weak self] message in
            self?.showScreenSaverAlert(title: "system_saver.start_failed_title", message: message)
        }
        if !started {
            showScreenSaverAlert(title: "system_saver.setup_title", message: AppMessage("system_saver.setup_message"),
                                 action: "system_saver.set") { [weak self] in self?.setAsScreenSaver() }
        }
    }

    private func showScreenSaverAlert(title: String, message: AppMessage, action: String? = nil,
                                      perform: (() -> Void)? = nil) {
        guard let window, window.attachedSheet == nil else { return }
        showWindow()
        let language = model.language
        let alert = NSAlert()
        alert.messageText = language.text(title)
        alert.informativeText = message.text(in: language)
        if let action { alert.addButton(withTitle: language.text(action)) }
        alert.addButton(withTitle: language.text(action == nil ? "system_saver.dismiss" : "system_saver.cancel"))
        alert.beginSheetModal(for: window) { result in
            if action != nil, result == .alertFirstButtonReturn { perform?() }
        }
    }

    @objc private func toggleScreenSaver() { model.toggleScreenSaver() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if model.onboardingStep != nil {
            switch menuItem.action {
            case #selector(showAppSettings), #selector(showAppearanceConfiguration),
                 #selector(showLibrary), #selector(toggleScreenSaver):
                return false
            default:
                break
            }
        }
        switch menuItem.action {
        case #selector(toggleScreenSaver), #selector(showAppearanceConfiguration): return model.avatars.hasScheme
        default: return true
        }
    }

    private func installMainMenu(in language: AppLanguage) {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            item.submenu = menu
            main.addItem(item)
            return menu
        }
        func add(_ title: String, to menu: NSMenu, action: Selector, key: String = "",
                 target: AnyObject? = nil, modifiers: NSEvent.ModifierFlags = .command) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = target
            item.keyEquivalentModifierMask = modifiers
            menu.addItem(item)
        }

        let application = submenu("Lookama")
        add(language.text("settings.about"), to: application, action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        application.addItem(.separator())
        add(language.text("menu.settings"), to: application, action: #selector(showAppSettings), key: ",", target: self)
        application.addItem(.separator())
        let services = NSMenu(title: language.text("menu.services"))
        let servicesItem = NSMenuItem(title: language.text("menu.services"), action: nil, keyEquivalent: "")
        servicesItem.submenu = services
        application.addItem(servicesItem)
        NSApp.servicesMenu = services
        application.addItem(.separator())
        add(language.text("menu.hide"), to: application, action: #selector(NSApplication.hide(_:)), key: "h")
        add(language.text("menu.hide_others"), to: application, action: #selector(NSApplication.hideOtherApplications(_:)), key: "h", modifiers: [.command, .option])
        add(language.text("menu.show_all"), to: application, action: #selector(NSApplication.unhideAllApplications(_:)))
        application.addItem(.separator())
        add(language.text("menu.quit"), to: application, action: #selector(NSApplication.terminate(_:)), key: "q")

        let edit = submenu(language.text("menu.edit"))
        for (title, action, key) in [(language.text("menu.undo"), "undo:", "z"), (language.text("menu.redo"), "redo:", "Z"),
                                     (language.text("menu.cut"), "cut:", "x"), (language.text("menu.copy"), "copy:", "c"),
                                     (language.text("menu.paste"), "paste:", "v"), (language.text("menu.select_all"), "selectAll:", "a")] {
            add(title, to: edit, action: NSSelectorFromString(action), key: key)
        }

        let windows = submenu(language.text("menu.window"))
        add(language.text("menu.minimize"), to: windows, action: #selector(NSWindow.performMiniaturize(_:)), key: "m")
        add(language.text("menu.zoom"), to: windows, action: #selector(NSWindow.performZoom(_:)))
        add(language.text("menu.close"), to: windows, action: #selector(NSWindow.performClose(_:)), key: "w")
        windows.addItem(.separator())
        add(language.text("menu.toggle_screensaver"), to: windows, action: #selector(toggleScreenSaver), key: "f", target: self, modifiers: [.command, .control])
        add(language.text("menu.appearance"), to: windows, action: #selector(showAppearanceConfiguration), target: self)
        add(language.text("menu.library"), to: windows, action: #selector(showLibrary), target: self)
        add(language.text("menu.show"), to: windows, action: #selector(showWindow), target: self)
        NSApp.windowsMenu = windows
        NSApp.mainMenu = main
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitConfirmed || model.updater.isInstalling || QuitRequest.isSystemInitiated(reason: QuitRequest.currentReason) {
            return .terminateNow
        }
        systemScreenSaver.refresh()
        let language = model.language
        let alert = NSAlert()
        alert.messageText = language.text("background.quit.title")
        alert.informativeText = language.text(QuitRequest.messageKey(isScreenSaver: systemScreenSaver.setupState.isReady))
        alert.addButton(withTitle: language.text("background.quit.confirm"))
        alert.addButton(withTitle: language.text("system_saver.cancel")).keyEquivalent = "\u{1b}"
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
        quitConfirmed = true
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !isErasing else { return }
        syncSystemScreenSaverAppearance()
        model.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        background.refreshLoginStatus()
        systemScreenSaver.refresh()
        model.refreshActivity()
        if model.onboardingStep == .interaction, model.cameraEnabled, !model.camera.isRunning {
            model.retryCamera()
        }
    }
    func applicationDidResignActive(_ notification: Notification) {
        model.screenSaver.dismiss(animated: false)
        model.stopLivePreview()
        model.refreshActivity()
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        model.screenSaver.dismiss(animated: false)
        model.refreshDisplay()
        model.refreshActivity()
    }
    func applicationDidHide(_ notification: Notification) { model.refreshActivity() }
    func applicationDidUnhide(_ notification: Notification) { model.refreshActivity() }
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard let window = sender as? CompanionWindow else { return frameSize }
        return window.constrainedFrame(NSRect(origin: sender.frame.origin, size: frameSize)).size
    }

    func windowDidMiniaturize(_ notification: Notification) { model.refreshActivity() }
    func windowDidDeminiaturize(_ notification: Notification) { model.refreshActivity() }
    func windowDidChangeOcclusionState(_ notification: Notification) { model.refreshActivity() }
    func windowWillClose(_ notification: Notification) {
        model.window = nil
        model.refreshActivity()
        guard !quitConfirmed else { return }
        switch background.closeBehavior {
        case .quit:
            quitConfirmed = true
            DispatchQueue.main.async { NSApp.terminate(nil) }
        case .hide:
            NSApp.setActivationPolicy(.accessory)
            if background.takeBackgroundHint() {
                let text = model.language.text("background.hint")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.statusMenu.showHint(text) }
            }
        }
    }
}

enum SettingsPage: Hashable, CaseIterable {
    case general, screenSaver, about
}

enum SchemeDialog: Equatable {
    case create
    case rename(String)
    case delete(String)
}

@MainActor
final class CompanionMotion: ObservableObject {
    @Published var gaze = CGPoint.zero
    @Published var expression: EyeExpression = .relaxed
    @Published var detail = ExpressionDetail()
}

@MainActor
final class CompanionModel: ObservableObject {
    let avatars: AvatarLibrary
    let camera: CameraTracker
    let motion = CompanionMotion()
    let screenSaver = ScreenSaverController()
    let screenSaverShortcut = ScreenSaverShortcutController()
    let updater = AppUpdater()
    var eraseAllData: (() -> Void)?
    let cameraSleep = CameraSleepSettings()
    @Published private(set) var cameraAsleep = false
    private var cameraPower = CameraPower(at: ProcessInfo.processInfo.systemUptime)
    private var lastSystemInputCheck: TimeInterval = 0
    private static let systemInputInterval: TimeInterval = 0.25
    private lazy var systemSaverInteraction = SystemScreenSaverInteraction(
        avatars: avatars, sleepDelay: { [weak self] in self?.cameraSleep.delay })
    weak var window: NSWindow?
    weak var previewView: NativeAvatarView?
    weak var screenSaverView: NativeAvatarView?
    weak var onboardingView: NativeAvatarView?
    @Published private(set) var cameraEnabled: Bool
    @Published var isShowingAppearanceConfiguration = false {
        didSet {
            if !isShowingAppearanceConfiguration {
                #if DEBUG
                expressionPreview = nil
                #endif
                isAdjustingLayout = false
            }
        }
    }
    @Published var isAdjustingLayout = false
    #if DEBUG
    @Published private var expressionPreview: ExpressionPreview?
    private static let playedOnLoop: EyeExpression? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-watchu.play"), at + 1 < arguments.count else { return nil }
        return EyeExpression(rawValue: arguments[at + 1])
    }()
    private var loopResumesAt = 0.0
    #endif
    var isRehearsing: Bool {
        #if DEBUG
        ExpressionRehearsal.isOn || expressionPreview != nil
        #else
        false
        #endif
    }
    @Published var editorScrollsToInteraction = false
    @Published private(set) var cameraProblem: AppMessage?
    @Published var isShowingAppSettings = false {
        didSet {
            if oldValue != isShowingAppSettings { refreshActivity() }
        }
    }
    @Published var settingsPage = SettingsPage.general
    @Published var isShowingLibrary = false
    var cancelSchemeReorder: (() -> Bool)?
    @Published var dialog: SchemeDialog?
    @Published private(set) var onboardingStep: OnboardingStep?
    var hasModal: Bool { isShowingAppSettings || isShowingLibrary || dialog != nil || onboardingStep != nil }
    @Published var isActive = false
    @Published private(set) var isLivePreview = false
    @Published var language = AppLanguage.preferred() {
        didSet { language.save() }
    }
    private var schemeObservation: AnyCancellable?
    private var fullScreenObservation: AnyCancellable?
    private var cameraStatusObservation: AnyCancellable?
    private var gazeControl = GazeController()
    private var interactionAvatarType = AvatarType.sprite
    private var mouseInput = MouseGazeSampler()
    private weak var sampledMouseView: NativeAvatarView?
    private var interaction: InteractionState
    private var timer: Timer?
    private var pacing = FramePacing()
    private weak var pacedView: NativeAvatarView?
    private var lockObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var inputMonitor: Any?
    private weak var mouseDownView: NativeAvatarView?
    private var mouseDownPoint: CGPoint?
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var systemSleeping = false
    private var displaySleeping = false
    private var screenLocked = false
    private var sessionActive = true

    var canStartScreenSaver: Bool {
        !screenLocked && !systemSleeping && !displaySleeping && sessionActive
    }

    init(avatars: AvatarLibrary? = nil, camera: CameraTracker? = nil) {
        let avatars = avatars ?? AvatarLibrary()
        let camera = camera ?? CameraTracker()
        self.avatars = avatars
        self.camera = camera
        let enabled = avatars.cameraEnabled(for: avatars.selectedAvatar)
        cameraEnabled = enabled
        interaction = InteractionState(cameraEnabled: enabled, avatar: avatars.selectedAvatar.manifest,
                                       at: ProcessInfo.processInfo.systemUptime)
        interactionAvatarType = avatars.selectedAvatar.manifest.avatarType
        camera.onObservation = { [weak self] observation in
            guard let self, self.isActive else { return }
            let now = ProcessInfo.processInfo.systemUptime
            if let change = self.cameraPower.observe(observation, at: now) {
                self.interaction.noteCameraPower(change, at: now)
            }
            self.interaction.observeCamera(observation, at: now)
        }
        cameraStatusObservation = camera.$status.sink { [weak self] status in
            guard let self else { return }
            if CameraIssue(status: status) != nil {
                self.cameraProblem = status
            } else if status != AppMessage("camera.off") {
                self.cameraProblem = nil
            }
        }
        schemeObservation = avatars.$selectedAvatar.dropFirst().sink { [weak self] avatar in
            guard let self else { return }
            let enabled = self.onboardingStep != .welcome && self.avatars.cameraEnabled(for: avatar)
            let cameraChanged = self.cameraEnabled != enabled
            if cameraChanged { self.cameraProblem = nil }
            self.cameraEnabled = enabled
            #if DEBUG
            if self.expressionPreview?.scheme != avatar.id { self.expressionPreview = nil }
            #endif
            if avatar.isBlank {
                self.stopLivePreview()
                self.isShowingAppearanceConfiguration = false
            }
            if cameraChanged || self.interactionAvatarType != avatar.manifest.avatarType {
                self.resetInteraction(at: ProcessInfo.processInfo.systemUptime, avatar: avatar.manifest)
                self.updateCamera()
            }
            if let display = self.screenSaver.display {
                self.avatars.rememberLayout(for: avatar, on: display)
            }
        }
        fullScreenObservation = screenSaver.$window.dropFirst().sink { [weak self] _ in
            Task { @MainActor in self?.updateCamera() }
        }
    }

    func installLifecycleObservers() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.systemSleeping = true
                self?.systemSaverInteraction.stop(reason: "system-sleep")
                self?.refreshActivity()
            }
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.systemSleeping = false; self?.refreshActivity() }
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.displaySleeping = true
                self?.systemSaverInteraction.stop(reason: "display-sleep")
                self?.refreshActivity()
            }
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.displaySleeping = false; self?.refreshActivity() }
        })
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            lockObservers.append(DistributedNotificationCenter.default().addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.updateScreenLock(locked)
                }
            })
        }
        for (name, running) in [("com.apple.screensaver.didstart", true), ("com.apple.screensaver.didstop", false)] {
            lockObservers.append(DistributedNotificationCenter.default().addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if running, !self.systemSleeping, !self.displaySleeping { self.systemSaverInteraction.start() }
                    else { self.systemSaverInteraction.stop(reason: running ? "display-unavailable" : "screen-saver-stopped") }
                }
            })
        }
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.sessionActive = false
                self.refreshActivity()
            }
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.sessionActive = true; self?.refreshActivity() }
        })
        inputMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            guard let self else { return event }
            if [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type) {
                self.handleMouseButton(event)
                return event
            }
            guard event.type == .keyDown, event.keyCode == 53 else { return event }
            if self.screenSaverShortcut.isRecording { return event }
            if let overlay = self.screenSaver.window, event.window === overlay {
                self.screenSaver.dismiss()
                return nil
            }
            if event.window === self.window {
                if self.dismissTopmost() { return nil }
            }
            return event
        }
        refreshActivity()
    }

    private func updateScreenLock(_ locked: Bool) {
        guard screenLocked != locked else { return }
        screenLocked = locked
        if !locked { systemSaverInteraction.stop(reason: "macOS-unlocked") }
        refreshActivity()
    }

    func refreshActivity() {
        let active = !isShowingAppSettings && !NSApp.isHidden && !systemSleeping && !displaySleeping && !screenLocked && sessionActive
            && window?.isVisible == true && window?.isMiniaturized == false
        if !active {
            screenSaver.dismiss(animated: false)
            isLivePreview = false
        }
        guard active != isActive || (active && timer == nil) else { return }
        isActive = active
        let now = ProcessInfo.processInfo.systemUptime
        resetInteraction(at: now)
        timer?.invalidate()
        timer = nil
        if active {
            lastTick = now
            let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        updateCamera()
    }

    private func updateCamera() {
        if cameraEnabled && isActive && isTracking && !cameraAsleep { camera.start() }
        else { camera.stop() }
    }

    private var isTracking: Bool { isLivePreview || screenSaver.window != nil || onboardingIsLive }

    private var onboardingIsLive: Bool { onboardingStep.map { $0 <= .interaction } ?? false }

    func startLivePreview() { setLivePreview(true) }

    #if DEBUG
    private func playExpression(_ expression: EyeExpression) {
        guard !isTracking else { return }
        if expressionPreview == nil, let rest = previewView?.restGaze { motion.gaze = rest }
        expressionPreview = ExpressionPreview(expression: expression, startedAt: ProcessInfo.processInfo.systemUptime,
                                              scheme: avatars.selectedAvatar.id)
    }
    #endif

    func stopLivePreview() { setLivePreview(false) }

    private func setLivePreview(_ live: Bool) {
        guard isLivePreview != live, !live || avatars.hasScheme else { return }
        #if DEBUG
        expressionPreview = nil
        #endif
        isLivePreview = live
        if live { isShowingAppearanceConfiguration = false }
        if live, let rest = previewView?.restGaze { motion.gaze = rest }
        resetInteraction(at: ProcessInfo.processInfo.systemUptime)
        updateCamera()
    }

    func retryCamera() {
        refreshActivity()
        guard cameraEnabled && isActive else { return }
        cameraPower.reset(at: ProcessInfo.processInfo.systemUptime)
        cameraAsleep = false
        cameraProblem = nil
        if isTracking { camera.start() } else { startLivePreview() }
    }

    var cameraStatus: AppMessage {
        camera.isRunning || camera.issue != nil ? camera.status : cameraProblem ?? camera.status
    }

    var cameraIssue: CameraIssue? { CameraIssue(status: cameraStatus) }

    @discardableResult
    func refreshDisplay() -> NSScreen? {
        let screen = screenSaver.refreshDisplay()
        if let display = screenSaver.display {
            avatars.rememberLayout(for: avatars.selectedAvatar, on: display)
        }
        return screen
    }

    func toggleScreenSaver() {
        guard !hasModal else { return }
        if screenSaver.window != nil {
            screenSaver.dismiss()
        } else if isActive, avatars.hasScheme, let window, let screen = refreshDisplay(), let display = screenSaver.display {
            let view = ScreenSaverView(model: self, avatars: avatars, controller: screenSaver, display: display)
                .environment(\.appLanguage, language)
                .environment(\.locale, language.locale)
            screenSaver.present(on: screen, over: window, content: NSHostingView(rootView: view),
                                title: language.text("screensaver.window_title"),
                                backgroundColor: NSColor(avatars.selectedAvatar.backgroundColor))
        }
    }

    func showSettings(_ page: SettingsPage? = nil) {
        if let page { settingsPage = page }
        finishOnboarding()
        dialog = nil
        isShowingLibrary = false
        isShowingAppSettings = true
    }

    func showLibrary() {
        finishOnboarding()
        isShowingAppSettings = false
        dialog = nil
        isShowingLibrary = true
    }

    func dismissOverlays() {
        finishOnboarding()
        dialog = nil
        isShowingLibrary = false
        isShowingAppSettings = false
    }

    @discardableResult
    func dismissTopmost() -> Bool {
        if onboardingStep != nil { finishOnboarding() }
        else if dialog != nil { dialog = nil }
        else if cancelSchemeReorder?() == true { return true }
        else if isShowingLibrary { isShowingLibrary = false }
        else if isShowingAppSettings { isShowingAppSettings = false }
        else if isShowingAppearanceConfiguration { isShowingAppearanceConfiguration = false }
        else if isLivePreview { stopLivePreview() }
        else { return false }
        return true
    }

    func showOnboarding() {
        dismissOverlays()
        isShowingAppearanceConfiguration = false
        stopLivePreview()
        setOnboardingStep(.welcome)
    }

    func setOnboardingStep(_ step: OnboardingStep) {
        onboardingStep = step
        refreshOnboardingInteraction()
    }

    private func refreshOnboardingInteraction() {
        let enabled = onboardingStep != .welcome && avatars.cameraEnabled(for: avatars.selectedAvatar)
        if enabled != cameraEnabled { cameraProblem = nil }
        cameraEnabled = enabled
        resetInteraction(at: ProcessInfo.processInfo.systemUptime)
        updateCamera()
    }

    var isFirstRunOnboarding: Bool { !OnboardingRecord.isSeen(in: .standard) }

    func finishOnboarding() {
        guard onboardingStep != nil else { return }
        onboardingStep = nil
        onboardingView = nil
        if OnboardingRecord.finish(in: .standard) { avatars.applyTourCameraChoice() }
        refreshOnboardingInteraction()
    }

    func showAppearanceConfiguration(atInteraction: Bool = false) {
        guard avatars.hasScheme else { return }
        dismissOverlays()
        stopLivePreview()
        if atInteraction { editorScrollsToInteraction = true }
        guard !isShowingAppearanceConfiguration else { return }
        previewAppearance()
        isShowingAppearanceConfiguration = true
    }

    func previewAppearance() {
        resetInteraction(at: ProcessInfo.processInfo.systemUptime)
        updateCamera()
    }

    func react() {
        guard isTracking else {
            startLivePreview()
            return
        }
        guard let view = focusedTrackingView else { return }
        interaction.click(at: view.avatarCenter, time: ProcessInfo.processInfo.systemUptime, tracksPointer: false)
    }

    private func handleMouseButton(_ event: NSEvent) {
        guard let view = focusedTrackingView, event.window === view.window else {
            mouseDownPoint = nil
            return
        }
        let point = view.convert(event.locationInWindow, from: nil)
        if event.type == .leftMouseDown {
            mouseDownView = view
            mouseDownPoint = view.bounds.contains(point) ? point : nil
            return
        }
        guard mouseDownView === view, let origin = mouseDownPoint,
              hypot(point.x - origin.x, point.y - origin.y) < 5 else {
            mouseDownPoint = nil
            return
        }
        if event.type == .leftMouseUp {
            mouseDownPoint = nil
            guard view.bounds.contains(point), !hasModal || view !== previewView else { return }
            if isTracking {
                interaction.click(at: point, time: ProcessInfo.processInfo.systemUptime,
                                  onCharacter: view.containsCharacter(point))
            } else {
                startLivePreview()
            }
        }
    }

    private var focusedTrackingView: NativeAvatarView? {
        guard isActive, NSApp.isActive, let view = trackingView,
              view.window?.isKeyWindow == true else { return nil }
        return view
    }

    private func resetInteraction(at now: TimeInterval, avatar: AvatarManifest? = nil) {
        let manifest = avatar ?? avatars.selectedAvatar.manifest
        mouseInput.reset()
        mouseDownPoint = nil
        mouseDownView = nil
        sampledMouseView = nil
        cameraPower.reset(at: now)
        if cameraAsleep { cameraAsleep = false }
        interaction = InteractionState(cameraEnabled: cameraEnabled, avatar: manifest, at: now)
        interactionAvatarType = manifest.avatarType
        gazeControl = GazeController(startingAt: motion.gaze)
        motion.expression = .relaxed
        motion.detail = ExpressionDetail()
    }

    private var trackingView: NativeAvatarView? {
        guard let overlay = screenSaver.window else { return onboardingStep != nil ? onboardingView : previewView }
        return screenSaverView?.window === overlay ? screenSaverView : nil
    }

    private func tick() {
        guard isActive else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - lastTick
        lastTick = now
        screenSaver.updatePointer(at: now)
        guard isTracking else {
            #if DEBUG
            if let looped = Self.playedOnLoop, isShowingAppearanceConfiguration, expressionPreview == nil {
                if loopResumesAt == 0 { loopResumesAt = now + 1 } else if now >= loopResumesAt {
                    loopResumesAt = 0
                    playExpression(looped)
                }
            }
            if let preview = expressionPreview {
                if preview.scheme == avatars.selectedAvatar.id, let shown = preview.pose(at: now) {
                    if motion.expression != shown.expression { motion.expression = shown.expression }
                    if motion.detail != shown.detail { motion.detail = shown.detail }
                    return
                }
                expressionPreview = nil
            }
            if let rehearsed = ExpressionRehearsal.pose(at: now) {
                show(gazeControl.step(rehearsed, why: .resting, seesFace: false, at: now, elapsed: elapsed) { _ in .zero })
                if motion.expression != rehearsed.expression { motion.expression = rehearsed.expression }
                if motion.detail != rehearsed.detail { motion.detail = rehearsed.detail }
                return
            }
            #endif
            show(gazeControl.step(InteractionPose(), why: .resting, seesFace: false, at: now, elapsed: elapsed) { _ in .zero })
            if motion.expression != .relaxed { motion.expression = .relaxed }
            pacedView?.framesPerSecondCap = nil
            pacedView = nil
            if motion.detail != ExpressionDetail() { motion.detail = ExpressionDetail() }
            return
        }
        senseSystemInput(at: now)
        if cameraEnabled, let change = cameraPower.update(delay: cameraSleep.delay, at: now) {
            interaction.noteCameraPower(change, at: now)
            cameraAsleep = cameraPower.isOff
            updateCamera()
        }
        let view = trackingView
        if sampledMouseView !== view {
            mouseInput.reset()
            interaction.sampleMouse(nil, dragging: false, at: now)
            sampledMouseView = view
        }
        let sample: MouseGazeSampler.Sample?
        if let view, let window = view.window {
            sample = mouseInput.sample(in: view.bounds, windowIsKey: window.isKeyWindow,
                                       applicationIsActive: NSApp.isActive) {
                view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
            }
        } else {
            mouseInput.reset()
            sample = nil
        }
        interaction.sampleMouse(sample, dragging: sample != nil && NSEvent.pressedMouseButtons != 0, at: now)

        let pose = interaction.pose(at: now)
        let previousGaze = gazeControl.point
        gazeControl.followsDirectly = interactionAvatarType == .twoEyes
        gazeControl.relativeScale = GazeAmplitude.scale(for: interactionAvatarType)
        let gaze = gazeControl.step(pose, why: interaction.why, seesFace: interaction.seesSomeone, at: now, elapsed: elapsed) { point in
            view.map { GazeCoordinates.direction(from: $0.avatarCenter, to: point, in: $0.bounds) } ?? .zero
        }
        let gazeSpeed = elapsed > 0 ? hypot(gaze.x - previousGaze.x, gaze.y - previousGaze.y) / elapsed : 0
        if sample?.didInteract == true || motion.expression != pose.expression || gazeSpeed > FramePacing.fastGazeSpeed {
            pacing.noteActivity(at: now)
        }
        show(gaze)
        if motion.expression != pose.expression { motion.expression = pose.expression }
        if motion.detail != pose.detail { motion.detail = pose.detail }
        let rate = pacing.rate(at: now, drowsiness: pose.drowsiness)
        let cap: Float? = rate == FramePacing.livelyRate ? nil : rate
        if let view, view.framesPerSecondCap != cap { view.framesPerSecondCap = cap }
        if pacedView !== view {
            pacedView?.framesPerSecondCap = nil
            pacedView = view
        }
    }

    private func senseSystemInput(at now: TimeInterval) {
        let elapsed = now - lastSystemInputCheck
        guard elapsed >= Self.systemInputInterval else { return }
        lastSystemInputCheck = now
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard idle < elapsed else { return }
        interaction.noteActivity(.systemInput, at: now)
        cameraPower.note(.systemInput, at: now)
    }

    private func show(_ gaze: CGPoint) {
        if hypot(gaze.x, gaze.y) <= 0.0005 {
            if motion.gaze != .zero { motion.gaze = .zero }
        } else if hypot(gaze.x - motion.gaze.x, gaze.y - motion.gaze.y) > 0.0005 {
            motion.gaze = gaze
        }
    }

    func stop() {
        systemSaverInteraction.stop(reason: "application-stop")
        screenSaver.dismiss(animated: false)
        timer?.invalidate(); timer = nil
        camera.stop()
        isActive = false
        if let inputMonitor { NSEvent.removeMonitor(inputMonitor); self.inputMonitor = nil }
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        workspaceObservers.removeAll()
        for observer in lockObservers { DistributedNotificationCenter.default().removeObserver(observer) }
        lockObservers.removeAll()
    }
}
