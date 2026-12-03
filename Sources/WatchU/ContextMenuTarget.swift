import AppKit
import SwiftUI

extension View {
    func contextMenuTarget(_ isTarget: Binding<Bool>, isEnabled: Bool = true) -> some View {
        background(ContextMenuTargetDetector(isTarget: isTarget, isEnabled: isEnabled))
    }
}

private struct ContextMenuTargetDetector: NSViewRepresentable {
    @Binding var isTarget: Bool
    let isEnabled: Bool

    func makeNSView(context: Context) -> ContextMenuTargetView {
        let view = ContextMenuTargetView()
        update(view)
        return view
    }

    func updateNSView(_ view: ContextMenuTargetView, context: Context) { update(view) }

    static func dismantleNSView(_ view: ContextMenuTargetView, coordinator: ()) { view.stopObserving() }

    private func update(_ view: ContextMenuTargetView) {
        let binding = $isTarget
        view.isEnabled = isEnabled
        view.onChange = { binding.wrappedValue = $0 }
        if !isEnabled, isTarget { view.end() }
    }
}

final class ContextMenuTargetView: NSView {
    var isEnabled = true
    var onChange: ((Bool) -> Void)?
    private var monitor: Any?
    private var menuObserver: NSObjectProtocol?
    private var isActive = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            self?.handle(event)
            return event
        }
        menuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func stopObserving() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let menuObserver { NotificationCenter.default.removeObserver(menuObserver) }
        menuObserver = nil
        end()
    }

    func end() {
        guard isActive else { return }
        isActive = false
        onChange?(false)
    }

    func handle(_ event: NSEvent) {
        let opensMenu = event.type == .rightMouseDown
            || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        guard opensMenu, isEnabled, let window, event.window === window, !isHiddenOrHasHiddenAncestor else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point), visibleRect.contains(point) else { return }
        isActive = true
        onChange?(true)
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let menuObserver { NotificationCenter.default.removeObserver(menuObserver) }
    }
}
