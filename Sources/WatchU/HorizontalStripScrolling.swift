import AppKit
import SwiftUI

extension View {
    func horizontalStripScrolling(state: StripScrollState? = nil) -> some View {
        background(HorizontalStripScrolling(state: state))
    }
}

@MainActor
final class StripScrollState: ObservableObject {
    @Published private(set) var canScrollLeft = false
    @Published private(set) var canScrollRight = false
    fileprivate weak var scrollView: NSScrollView?
    private weak var documentView: NSView?
    private var observers: [NSObjectProtocol] = []

    enum Direction { case left, right }

    fileprivate func attach(_ scrollView: NSScrollView) {
        guard self.scrollView !== scrollView || documentView !== scrollView.documentView else { update(); return }
        detach()
        self.scrollView = scrollView
        documentView = scrollView.documentView
        let clip = scrollView.contentView
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        let center = NotificationCenter.default
        var objects: [NSView] = [clip]
        if let document = scrollView.documentView {
            document.postsFrameChangedNotifications = true
            objects.append(document)
        }
        for object in objects {
            for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
                observers.append(center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.update() }
                })
            }
        }
        update()
    }

    fileprivate func detach() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        scrollView = nil
    }

    fileprivate func update() {
        guard let scrollView else { return }
        let x = scrollView.contentView.bounds.origin.x
        let maxX = Self.maxOriginX(scrollView)
        let left = x > 0.5
        let right = x < maxX - 0.5
        if canScrollLeft != left { canScrollLeft = left }
        if canScrollRight != right { canScrollRight = right }
    }

    func page(_ direction: Direction, animated: Bool) {
        guard let scrollView else { return }
        let clip = scrollView.contentView
        let step = max(40, clip.bounds.width - 48)
        let current = clip.bounds.origin.x
        let target = min(Self.maxOriginX(scrollView), max(0, current + (direction == .left ? -step : step)))
        guard target != current else { return }
        let origin = NSPoint(x: target, y: clip.bounds.origin.y)
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.28
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                context.allowsImplicitAnimation = true
                clip.animator().setBoundsOrigin(origin)
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    scrollView.reflectScrolledClipView(clip)
                    self?.update()
                }
            }
        } else {
            clip.scroll(to: origin)
            scrollView.reflectScrolledClipView(clip)
        }
    }

    fileprivate static func maxOriginX(_ scrollView: NSScrollView) -> CGFloat {
        let documentWidth = scrollView.documentView?.frame.width ?? 0
        return max(0, documentWidth - scrollView.contentView.bounds.width)
    }
}

private struct HorizontalStripScrolling: NSViewRepresentable {
    let state: StripScrollState?

    func makeNSView(context: Context) -> StripScrollView {
        let view = StripScrollView()
        view.state = state
        return view
    }

    func updateNSView(_ view: StripScrollView, context: Context) {
        view.state = state
        view.attachState()
    }

    static func dismantleNSView(_ view: StripScrollView, coordinator: ()) {
        view.stopObserving()
        view.state?.detach()
    }

    final class StripScrollView: NSView {
        private static let dragThreshold: CGFloat = 4
        private static let lineHeight: CGFloat = 12

        private var monitor: Any?
        weak var state: StripScrollState?
        private var dragStart: (point: NSPoint, originX: CGFloat)?
        private var isDragging = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard window != nil else { return }
            attachState()
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.scrollWheel, .leftMouseDown, .leftMouseDragged, .leftMouseUp]
            ) { [weak self] event in
                self?.handle(event) ?? event
            }
        }

        override func layout() {
            super.layout()
            attachState()
        }

        func attachState() {
            guard let state, window != nil, let scrollView = enclosingScrollView else { return }
            state.attach(scrollView)
        }

        func stopObserving() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            dragStart = nil
            isDragging = false
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard let window, event.window === window, let scrollView = enclosingScrollView else { return event }
            switch event.type {
            case .scrollWheel:
                return scrollWheel(event, in: scrollView)
            case .leftMouseDown:
                dragStart = nil
                isDragging = false
                guard !isHiddenOrHasHiddenAncestor, isScrollable(scrollView),
                      contains(event.locationInWindow, in: scrollView) else { return event }
                dragStart = (event.locationInWindow, scrollView.contentView.bounds.origin.x)
                return event
            case .leftMouseDragged:
                guard let start = dragStart else { return event }
                let dx = event.locationInWindow.x - start.point.x
                if !isDragging {
                    guard abs(dx) >= Self.dragThreshold else { return event }
                    isDragging = true
                    NSCursor.closedHand.push()
                }
                scroll(scrollView, toX: start.originX - dx)
                return nil
            case .leftMouseUp:
                defer { dragStart = nil; isDragging = false }
                guard isDragging else { return event }
                NSCursor.pop()
                return NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000),
                                          modifierFlags: event.modifierFlags, timestamp: event.timestamp,
                                          windowNumber: event.windowNumber, context: nil,
                                          eventNumber: event.eventNumber, clickCount: event.clickCount,
                                          pressure: event.pressure) ?? event
            default:
                return event
            }
        }

        private func scrollWheel(_ event: NSEvent, in scrollView: NSScrollView) -> NSEvent? {
            guard !isHiddenOrHasHiddenAncestor, isScrollable(scrollView),
                  event.scrollingDeltaY != 0,
                  abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
                  let window,
                  contains(window.mouseLocationOutsideOfEventStream, in: scrollView) else { return event }
            let scale = event.hasPreciseScrollingDeltas ? 1 : Self.lineHeight
            scroll(scrollView, toX: scrollView.contentView.bounds.origin.x - event.scrollingDeltaY * scale)
            return nil
        }

        private func contains(_ windowPoint: NSPoint, in scrollView: NSScrollView) -> Bool {
            let point = scrollView.convert(windowPoint, from: nil)
            return scrollView.visibleRect.contains(point)
        }

        private func isScrollable(_ scrollView: NSScrollView) -> Bool {
            maxOriginX(scrollView) > 0
        }

        private func maxOriginX(_ scrollView: NSScrollView) -> CGFloat {
            let documentWidth = scrollView.documentView?.frame.width ?? 0
            return max(0, documentWidth - scrollView.contentView.bounds.width)
        }

        private func scroll(_ scrollView: NSScrollView, toX x: CGFloat) {
            let clip = scrollView.contentView
            let clamped = min(maxOriginX(scrollView), max(0, x))
            guard clamped != clip.bounds.origin.x else { return }
            clip.scroll(to: NSPoint(x: clamped, y: clip.bounds.origin.y))
            scrollView.reflectScrolledClipView(clip)
        }
    }
}

extension View {
    func stripEdgeControls(_ state: StripScrollState, fadeWidth: CGFloat = CompanionWindowLayout.stripFadeWidth) -> some View {
        modifier(StripEdgeControls(state: state, fadeWidth: fadeWidth))
    }
}

private struct StripEdgeControls: ViewModifier {
    @ObservedObject var state: StripScrollState
    let fadeWidth: CGFloat
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .mask {
                GeometryReader { proxy in
                    let edge = min(0.4, fadeWidth / max(proxy.size.width, 1))
                    LinearGradient(stops: [
                        .init(color: state.canScrollLeft ? .clear : .black, location: 0),
                        .init(color: .black, location: edge),
                        .init(color: .black, location: 1 - edge),
                        .init(color: state.canScrollRight ? .clear : .black, location: 1),
                    ], startPoint: .leading, endPoint: .trailing)
                }
            }
            .overlay(alignment: .leading) {
                if state.canScrollLeft { arrow(.left).transition(.opacity) }
            }
            .overlay(alignment: .trailing) {
                if state.canScrollRight { arrow(.right).transition(.opacity) }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: state.canScrollLeft)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: state.canScrollRight)
    }

    private func arrow(_ direction: StripScrollState.Direction) -> some View {
        let label = language.text(direction == .left ? "appearance.scroll_left" : "appearance.scroll_right")
        return Button {
            state.page(direction, animated: !reduceMotion)
        } label: {
            Image(systemName: direction == .left ? "chevron.left" : "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 24, height: 24)
                .hoverWash(Circle())
                .glassSurface(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 2)
        .accessibilityLabel(label)
        .help(label)
    }
}
