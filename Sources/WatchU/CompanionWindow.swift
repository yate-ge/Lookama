import AppKit

@MainActor
final class CompanionWindow: NSWindow {
    private var usesInsetTrafficLights = false

    func configureTitlebar() {
        guard !usesInsetTrafficLights else { return }
        usesInsetTrafficLights = true
    }

    override func update() {
        super.update()
        layoutTrafficLights()
    }

    private func layoutTrafficLights() {
        guard usesInsetTrafficLights else { return }
        let types: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        let buttons = types.compactMap { standardWindowButton($0) }
        guard let first = buttons.first else { return }
        let top = Self.trafficLightTopInset(buttonHeight: first.frame.height)
        if let container = titlebarContainer(of: first), let themeFrame = container.superview {
            let height = Self.titlebarHeight(buttonHeight: first.frame.height)
            let wanted = NSRect(x: 0, y: themeFrame.bounds.height - height,
                                width: themeFrame.bounds.width, height: height)
            if container.frame != wanted { container.frame = wanted }
        }
        for (index, button) in buttons.enumerated() {
            guard let parent = button.superview else { continue }
            let origin = NSPoint(x: 19 + CGFloat(index) * 23,
                                 y: frame.height - top - button.frame.height)
            button.setFrameOrigin(parent.convert(origin, from: nil))
        }
    }

    private func titlebarContainer(of button: NSView) -> NSView? {
        var view: NSView? = button
        while let current = view, let parent = current.superview {
            if parent === contentView?.superview { return current }
            view = parent
        }
        return nil
    }

    static func trafficLightTopInset(buttonHeight: CGFloat) -> CGFloat {
        (CompanionWindowLayout.topRowCenter - buttonHeight / 2).rounded()
    }

    static func titlebarHeight(buttonHeight: CGFloat) -> CGFloat {
        2 * trafficLightTopInset(buttonHeight: buttonHeight) + buttonHeight
    }

    func constrainedFrame(_ proposed: NSRect) -> NSRect {
        let minimum = frameRect(forContentRect: NSRect(origin: .zero, size: CompanionWindowLayout.minimumSize)).size
        var result = proposed
        result.size.width = max(minimum.width, proposed.width)
        result.size.height = max(minimum.height, proposed.height)
        result.origin.y = proposed.maxY - result.height
        return result
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        super.setFrame(constrainedFrame(frameRect), display: flag)
        layoutTrafficLights()
    }

    override func setFrame(_ frameRect: NSRect, display displayFlag: Bool, animate animateFlag: Bool) {
        super.setFrame(constrainedFrame(frameRect), display: displayFlag, animate: animateFlag)
        layoutTrafficLights()
    }

    override func setContentSize(_ size: NSSize) {
        super.setContentSize(NSSize(width: max(size.width, CompanionWindowLayout.minimumSize.width),
                                    height: max(size.height, CompanionWindowLayout.minimumSize.height)))
    }
}
