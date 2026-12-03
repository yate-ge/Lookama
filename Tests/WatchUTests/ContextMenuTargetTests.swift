import AppKit
import XCTest
@testable import WatchU

final class ContextMenuTargetTests: XCTestCase {
    @MainActor
    private func makeView() -> (NSWindow, ContextMenuTargetView, () -> [Bool]) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled],
                              backing: .buffered, defer: false)
        let view = ContextMenuTargetView(frame: NSRect(x: 20, y: 20, width: 100, height: 60))
        window.contentView?.addSubview(view)
        var changes: [Bool] = []
        view.onChange = { changes.append($0) }
        return (window, view, { changes })
    }

    @MainActor
    private func click(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow,
                       modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: modifiers, timestamp: 0,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                           clickCount: 1, pressure: 1)!
    }

    @MainActor
    func testRightClickMarksTheTargetUntilTheMenuCloses() {
        let (window, view, changes) = makeView()
        view.handle(click(.rightMouseDown, at: NSPoint(x: 50, y: 40), in: window))
        XCTAssertEqual(changes(), [true])
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: NSMenu())
        XCTAssertEqual(changes(), [true, false])
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: NSMenu())
        XCTAssertEqual(changes(), [true, false])
    }

    @MainActor
    func testControlClickCountsButPlainClicksAndOtherPlacesDoNot() {
        let (window, view, changes) = makeView()
        view.handle(click(.leftMouseDown, at: NSPoint(x: 50, y: 40), in: window))
        view.handle(click(.rightMouseDown, at: NSPoint(x: 250, y: 150), in: window))
        XCTAssertEqual(changes(), [])
        view.handle(click(.leftMouseDown, at: NSPoint(x: 50, y: 40), in: window, modifiers: .control))
        XCTAssertEqual(changes(), [true])
    }

    @MainActor
    func testCoveredTargetIgnoresClicks() {
        let (window, view, changes) = makeView()
        view.isEnabled = false
        view.handle(click(.rightMouseDown, at: NSPoint(x: 50, y: 40), in: window))
        XCTAssertEqual(changes(), [])
    }
}
