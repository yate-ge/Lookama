import AppKit
import XCTest
@testable import WatchU

@MainActor
final class SchemeReorderTests: XCTestCase {
    private var window: NSWindow!
    private var view: SchemeReorderView!
    private var state: SchemeReorderState!
    private var moves: [(String, Int)] = []
    private let grid = SchemeGrid(columns: 4, width: 832, cardHeight: 151, thumbnailHeight: 111, count: 5)

    override func setUp() async throws {
        _ = NSApplication.shared
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 832, height: 400), styleMask: [.borderless],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        view = SchemeReorderView(frame: NSRect(x: 0, y: 0, width: 832, height: 400))
        window.contentView = view
        state = SchemeReorderState()
        moves = []
        view.state = state
        view.ids = ["a", "b", "c", "d", "e"]
        view.grid = grid
        view.animated = false
        view.move = { [weak self] in self?.moves.append(($0, $1)) }
    }

    override func tearDown() async throws {
        view.stopObserving()
        window.close()
    }

    private func point(_ index: Int) -> NSPoint {
        let frame = grid.thumbnail(at: index)
        return NSPoint(x: frame.midX, y: 400 - frame.midY)
    }

    private func send(_ type: NSEvent.EventType, _ point: NSPoint, flags: NSEvent.ModifierFlags = []) -> NSEvent? {
        view.handle(NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: 0,
                                       windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                       clickCount: 1, pressure: 1)!)
    }

    func testDraggingMovesACardAndIsNotAClick() {
        XCTAssertNotNil(send(.leftMouseDown, point(4)))
        XCTAssertNil(send(.leftMouseDragged, point(1)))
        XCTAssertEqual(state.drag?.id, "e")
        XCTAssertEqual(state.order(of: view.ids), ["a", "e", "b", "c", "d"])
        XCTAssertTrue(moves.isEmpty, "Saved only when let go")
        XCTAssertEqual(send(.leftMouseUp, point(1))?.locationInWindow.x, -10_000)
        XCTAssertNil(state.drag)
        XCTAssertEqual(moves.map(\.0), ["e"])
        XCTAssertEqual(moves.map(\.1), [1])
    }

    func testAClickStaysAClick() {
        _ = send(.leftMouseDown, point(2))
        let nearby = NSPoint(x: point(2).x + 2, y: point(2).y)
        XCTAssertNotNil(send(.leftMouseDragged, nearby))
        XCTAssertEqual(send(.leftMouseUp, nearby)?.locationInWindow, nearby)
        XCTAssertNil(state.drag)
        XCTAssertTrue(moves.isEmpty)
    }

    func testHoldingLiftsTheCardAndLettingGoSelectsNothing() {
        _ = send(.leftMouseDown, point(2))
        RunLoop.main.run(until: Date().addingTimeInterval(SchemeReorderView.holdDuration + 0.1))
        XCTAssertEqual(state.drag?.id, "c")
        XCTAssertEqual(send(.leftMouseUp, point(2))?.locationInWindow.x, -10_000)
        XCTAssertTrue(moves.isEmpty)
    }

    func testEscPutsTheCardBackAndTheRestOfTheDragDoesNothing() {
        _ = send(.leftMouseDown, point(4))
        _ = send(.leftMouseDragged, point(0))
        XCTAssertTrue(state.cancel())
        XCTAssertNil(state.drag)
        XCTAssertFalse(state.cancel(), "A second Esc closes the library")
        XCTAssertNil(send(.leftMouseDragged, point(1)))
        XCTAssertEqual(send(.leftMouseUp, point(1))?.locationInWindow.x, -10_000)
        XCTAssertTrue(moves.isEmpty)
        _ = send(.leftMouseDown, point(0))
        _ = send(.leftMouseDragged, point(3))
        _ = send(.leftMouseUp, point(3))
        XCTAssertEqual(moves.map(\.0), ["a"])
    }

    func testOnlyThumbnailsCanBePickedUp() {
        for start in [point(-1), point(5), NSPoint(x: point(0).x, y: 400 - 130)] {
            _ = send(.leftMouseDown, start)
            XCTAssertNotNil(send(.leftMouseDragged, point(1)))
            XCTAssertNil(state.drag)
            _ = send(.leftMouseUp, point(1))
        }
        _ = send(.leftMouseDown, point(0), flags: .control)
        XCTAssertNotNil(send(.leftMouseDragged, point(1)))
        view.isEnabled = false
        _ = send(.leftMouseDown, point(0))
        XCTAssertNotNil(send(.leftMouseDragged, point(1)))
        XCTAssertTrue(moves.isEmpty)
    }
}
