import AppKit
import SwiftUI

struct SchemeDrag: Equatable {
    let id: String
    var destination: Int
    var frame: CGRect
    var isSettling = false
}

@MainActor
final class SchemeReorderState: ObservableObject {
    @Published fileprivate(set) var drag: SchemeDrag?
    fileprivate var cancelDrag: (() -> Void)?

    static let settleDuration = 0.2

    func cancel() -> Bool {
        guard let drag, !drag.isSettling else { return false }
        cancelDrag?()
        return true
    }

    func order(of ids: [String]) -> [String] {
        guard let drag, let current = ids.firstIndex(of: drag.id) else { return ids }
        var order = ids
        order.insert(order.remove(at: current), at: min(drag.destination, order.count))
        return order
    }

    fileprivate func settle(to frame: CGRect, animated: Bool) {
        guard var settling = drag else { return }
        settling.isSettling = true
        settling.frame = frame
        guard animated else { drag = nil; return }
        withAnimation(.easeOut(duration: Self.settleDuration)) { drag = settling }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDuration) { [weak self] in
            if self?.drag?.isSettling == true { self?.drag = nil }
        }
    }
}

extension View {
    func schemeReordering(_ state: SchemeReorderState, ids: [String], grid: SchemeGrid, isEnabled: Bool,
                          animated: Bool, move: @escaping (String, Int) -> Void) -> some View {
        background(SchemeReorderBridge(state: state, ids: ids, grid: grid, isEnabled: isEnabled,
                                       animated: animated, move: move))
    }
}

private struct SchemeReorderBridge: NSViewRepresentable {
    let state: SchemeReorderState
    let ids: [String]
    let grid: SchemeGrid
    let isEnabled: Bool
    let animated: Bool
    let move: (String, Int) -> Void

    func makeNSView(context: Context) -> SchemeReorderView {
        let view = SchemeReorderView()
        update(view)
        return view
    }

    func updateNSView(_ view: SchemeReorderView, context: Context) { update(view) }

    static func dismantleNSView(_ view: SchemeReorderView, coordinator: ()) { view.stopObserving() }

    private func update(_ view: SchemeReorderView) {
        view.state = state
        view.ids = ids
        view.grid = grid
        view.isEnabled = isEnabled
        view.animated = animated
        view.move = move
        view.checkDraggedSchemeExists()
    }
}

final class SchemeReorderView: NSView {
    static let holdDuration: TimeInterval = 0.3
    static let dragThreshold: CGFloat = 4
    private static let scrollEdge: CGFloat = 32
    private static let scrollStep: CGFloat = 6

    weak var state: SchemeReorderState?
    var ids: [String] = []
    var grid = SchemeGrid(columns: 1, width: 0, cardHeight: 0, thumbnailHeight: 0, count: 0)
    var isEnabled = true
    var animated = true
    var move: ((String, Int) -> Void)?

    private var monitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var holdTimer: Timer?
    private var scrollTimer: Timer?
    private var press: Press?
    private var ignoresUntilRelease = false
    private var showsClosedHand = false

    private struct Press {
        let index: Int
        let id: String
        let start: NSPoint
        let grip: CGPoint
        var pointer: NSPoint
        var isLifted = false
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        guard let window else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancel() }
        }
    }

    func stopObserving() {
        cancel()
        ignoresUntilRelease = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
    }

    func checkDraggedSchemeExists() {
        guard let press, !ids.contains(press.id) else { return }
        DispatchQueue.main.async { [weak self] in self?.cancel() }
    }

    func handle(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window === window else { return event }
        switch event.type {
        case .leftMouseDown:
            cancel()
            ignoresUntilRelease = false
            begin(event)
            return event
        case .leftMouseDragged:
            if ignoresUntilRelease { return nil }
            guard let press else { return event }
            self.press?.pointer = event.locationInWindow
            if !press.isLifted {
                let distance = hypot(event.locationInWindow.x - press.start.x, event.locationInWindow.y - press.start.y)
                guard distance >= Self.dragThreshold else { return event }
                lift()
            }
            follow()
            return nil
        case .leftMouseUp:
            let wasLifted = press?.isLifted == true
            guard wasLifted || ignoresUntilRelease else {
                cancel()
                return event
            }
            if wasLifted {
                press?.pointer = event.locationInWindow
                follow()
                drop()
            }
            ignoresUntilRelease = false
            return NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000),
                                      modifierFlags: event.modifierFlags, timestamp: event.timestamp,
                                      windowNumber: event.windowNumber, context: nil,
                                      eventNumber: event.eventNumber, clickCount: event.clickCount,
                                      pressure: event.pressure) ?? event
        case .rightMouseDown:
            return press?.isLifted == true ? nil : event
        default:
            return event
        }
    }

    private func begin(_ event: NSEvent) {
        guard isEnabled, state?.drag == nil, ids.count > 1, !event.modifierFlags.contains(.control),
              !isHiddenOrHasHiddenAncestor else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard visibleRect.contains(point), let index = grid.index(at: point), index < ids.count else { return }
        let origin = grid.thumbnail(at: index).origin
        press = Press(index: index, id: ids[index], start: event.locationInWindow,
                      grip: CGPoint(x: point.x - origin.x, y: point.y - origin.y), pointer: event.locationInWindow)
        let timer = Timer(timeInterval: Self.holdDuration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.lift() }
        }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    private func lift() {
        holdTimer?.invalidate()
        holdTimer = nil
        guard let state, let press, !press.isLifted, isEnabled, ids.contains(press.id) else { return }
        self.press?.isLifted = true
        state.cancelDrag = { [weak self] in self?.cancel() }
        state.drag = SchemeDrag(id: press.id, destination: press.index, frame: viewportFrame(ofThumbnailAt: press.index))
        NSCursor.closedHand.push()
        showsClosedHand = true
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scrollNearEdges() }
        }
        RunLoop.main.add(timer, forMode: .common)
        scrollTimer = timer
        follow()
    }

    private func follow() {
        guard let press, press.isLifted, var drag = state?.drag else { return }
        let point = convert(press.pointer, from: nil)
        let origin = CGPoint(x: point.x - press.grip.x, y: point.y - press.grip.y)
        let thumbnail = CGRect(origin: origin, size: grid.thumbnail(at: 0).size)
        drag.frame = viewportRect(thumbnail)
        drag.destination = grid.destination(for: CGPoint(x: thumbnail.midX, y: thumbnail.midY))
        if drag != state?.drag { state?.drag = drag }
    }

    private func drop() {
        guard let press, let drag = state?.drag else { return cancel() }
        let destination = drag.destination
        endPress()
        state?.settle(to: viewportFrame(ofThumbnailAt: destination), animated: animated)
        if destination != press.index { move?(press.id, destination) }
    }

    private func cancel() {
        guard let press else { return }
        let wasLifted = press.isLifted
        endPress()
        guard wasLifted, state?.drag != nil else { return }
        ignoresUntilRelease = true
        state?.drag?.destination = press.index
        state?.settle(to: viewportFrame(ofThumbnailAt: press.index), animated: animated && ids.contains(press.id))
    }

    private func endPress() {
        press = nil
        holdTimer?.invalidate()
        holdTimer = nil
        scrollTimer?.invalidate()
        scrollTimer = nil
        if showsClosedHand { NSCursor.pop() }
        showsClosedHand = false
    }

    private func scrollNearEdges() {
        guard let press, press.isLifted, let scrollView = enclosingScrollView,
              let document = scrollView.documentView else { return }
        let pointer = viewportRect(CGRect(origin: convert(press.pointer, from: nil), size: .zero)).origin
        let clip = scrollView.contentView
        let height = clip.bounds.height
        let step: CGFloat = pointer.y < Self.scrollEdge ? -Self.scrollStep
            : pointer.y > height - Self.scrollEdge ? Self.scrollStep : 0
        if step != 0 {
            let limit = max(0, document.frame.height - height)
            let y = min(limit, max(0, clip.bounds.origin.y + step))
            if y != clip.bounds.origin.y {
                clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
                scrollView.reflectScrolledClipView(clip)
            }
        }
        follow()
    }

    private func viewportFrame(ofThumbnailAt index: Int) -> CGRect { viewportRect(grid.thumbnail(at: index)) }

    private func viewportRect(_ rect: CGRect) -> CGRect {
        guard let clip = enclosingScrollView?.contentView else { return rect }
        let inClip = convert(rect, to: clip)
        let y = clip.isFlipped ? inClip.minY - clip.bounds.minY : clip.bounds.maxY - inClip.maxY
        return CGRect(x: inClip.minX - clip.bounds.minX, y: y, width: rect.width, height: rect.height)
    }
}
