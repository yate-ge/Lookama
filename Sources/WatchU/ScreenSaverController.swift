import AppKit
import Combine
import QuartzCore

@MainActor
final class ScreenSaverController: ObservableObject {
    private static let fadeInDuration = 0.85
    private static let fadeOutDuration = 0.7
    private static let exitsOnMouseMoveKey = "watchu.screenSaver.exitsOnMouseMove"

    @Published private(set) var window: NSWindow?
    @Published private(set) var display: ScreenSaverDisplay?
    @Published var exitsOnMouseMove: Bool {
        didSet {
            defaults.set(exitsOnMouseMove, forKey: Self.exitsOnMouseMoveKey)
            if window != nil && !isFadingOut {
                exitTrigger = exitsOnMouseMove ? ScreenSaverExitTrigger(origin: NSEvent.mouseLocation) : nil
            }
        }
    }
    @Published private(set) var showsExitHint = false
    private var hintAnchor: CGPoint?
    private var hintDeadline: TimeInterval?
    private let defaults: UserDefaults
    private weak var previewWindow: NSWindow?
    private(set) var blankWindows: [NSWindow] = []
    private var exitTrigger: ScreenSaverExitTrigger?
    private var isFadingOut = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        exitsOnMouseMove = defaults.object(forKey: Self.exitsOnMouseMoveKey) as? Bool ?? true
    }

    @discardableResult
    func refreshDisplay() -> NSScreen? {
        let screen = NSScreen.screens.first(where: \.isMainDisplay) ?? NSScreen.screens.first
        let updated = screen.map(ScreenSaverDisplay.init(screen:))
        if display != updated { display = updated }
        return screen
    }

    func present(on screen: NSScreen, over preview: NSWindow, content: NSView, title: String, backgroundColor: NSColor) {
        guard window == nil else { return }
        let overlay = ScreenSaverWindow(contentRect: screen.frame, styleMask: .borderless,
                                        backing: .buffered, defer: false)
        overlay.setFrame(screen.frame, display: false)
        overlay.title = title
        overlay.level = .screenSaver
        overlay.collectionBehavior = [.fullScreenNone, .transient, .ignoresCycle]
        overlay.isExcludedFromWindowsMenu = true
        overlay.isReleasedWhenClosed = false
        overlay.hasShadow = false
        overlay.backgroundColor = backgroundColor
        overlay.animationBehavior = .none
        overlay.alphaValue = 0
        overlay.contentView = content
        let blanks = NSScreen.screens.filter { $0 != screen }.map(Self.makeBlankWindow(on:))

        previewWindow = preview
        exitTrigger = exitsOnMouseMove ? ScreenSaverExitTrigger(origin: NSEvent.mouseLocation) : nil
        hintAnchor = NSEvent.mouseLocation
        hintDeadline = nil
        showsExitHint = false
        window = overlay
        blankWindows = blanks
        blanks.forEach { $0.orderFront(nil) }
        overlay.makeKeyAndOrderFront(nil)
        guard window === overlay else { return }
        NSCursor.setHiddenUntilMouseMoves(true)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeInDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            overlay.animator().alphaValue = 1
            blanks.forEach { $0.animator().alphaValue = 1 }
        }
    }

    func updatePointer(at time: TimeInterval) {
        guard window != nil else { return }
        let pointer = NSEvent.mouseLocation
        if let anchor = hintAnchor, hypot(pointer.x - anchor.x, pointer.y - anchor.y) >= 3 {
            hintAnchor = pointer
            hintDeadline = time + 2.5
            if !showsExitHint { showsExitHint = true }
        } else if let deadline = hintDeadline, time >= deadline {
            hintDeadline = nil
            showsExitHint = false
        }
        if exitTrigger?.shouldExit(at: time, pointer: pointer) == true {
            dismiss()
        }
    }

    func dismiss(animated: Bool = true) {
        guard let overlay = window else { return }
        NSCursor.setHiddenUntilMouseMoves(false)
        exitTrigger = nil
        guard animated else {
            remove(overlay, restorePreview: false)
            return
        }
        guard !isFadingOut else { return }
        isFadingOut = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeOutDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            overlay.animator().alphaValue = 0
            blankWindows.forEach { $0.animator().alphaValue = 0 }
        } completionHandler: { [weak self, weak overlay] in
            Task { @MainActor in
                guard let overlay else { return }
                self?.remove(overlay, restorePreview: true)
            }
        }
    }

    private func remove(_ overlay: NSWindow, restorePreview: Bool) {
        guard window === overlay else { return }
        let preview = previewWindow
        window = nil
        previewWindow = nil
        isFadingOut = false
        hintAnchor = nil
        hintDeadline = nil
        showsExitHint = false
        overlay.orderOut(nil)
        blankWindows.forEach { $0.orderOut(nil) }
        blankWindows = []
        if restorePreview, NSApp.isActive, let preview, preview.isVisible, !preview.isMiniaturized {
            preview.makeKeyAndOrderFront(nil)
        }
    }
}

extension ScreenSaverController {
    private static func makeBlankWindow(on screen: NSScreen) -> NSWindow {
        let blank = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        blank.setFrame(screen.frame, display: false)
        blank.level = .screenSaver
        blank.collectionBehavior = [.fullScreenNone, .transient, .ignoresCycle]
        blank.isExcludedFromWindowsMenu = true
        blank.isReleasedWhenClosed = false
        blank.hasShadow = false
        blank.backgroundColor = .black
        blank.animationBehavior = .none
        blank.alphaValue = 0
        return blank
    }
}

private final class ScreenSaverWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}
