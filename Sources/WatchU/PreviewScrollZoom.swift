import AppKit
import SwiftUI

struct PreviewScrollZoom: NSViewRepresentable {
    let shape: RoundedRectangle
    var isEnabled = true
    var onScroll: (Double, CGPoint) -> Void

    func makeNSView(context: Context) -> ScrollObserverView {
        let view = ScrollObserverView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: ScrollObserverView, context: Context) {
        view.shape = shape
        view.isEnabled = isEnabled
        view.onScroll = onScroll
    }

    static func dismantleNSView(_ view: ScrollObserverView, coordinator: ()) {
        view.stopObserving()
    }

    final class ScrollObserverView: NSView {
        var shape: RoundedRectangle?
        var isEnabled = true
        var onScroll: ((Double, CGPoint) -> Void)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, self.isEnabled, let window = self.window,
                      event.window === window, window.isKeyWindow,
                      !self.isHiddenOrHasHiddenAncestor,
                      event.scrollingDeltaY != 0,
                      abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) else { return event }

                let pointer = self.convert(window.mouseLocationOutsideOfEventStream, from: nil)
                guard self.visibleRect.contains(pointer),
                      self.shape?.path(in: self.bounds).contains(pointer) == true else { return event }

                if event.momentumPhase.isEmpty {
                    let sensitivity = event.hasPreciseScrollingDeltas ? 0.002 : 0.025
                    self.onScroll?(Double(event.scrollingDeltaY) * sensitivity,
                                   CGPoint(x: pointer.x, y: self.bounds.height - pointer.y))
                }
                return nil
            }
        }

        func stopObserving() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
