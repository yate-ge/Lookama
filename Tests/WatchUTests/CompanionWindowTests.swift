import AppKit
import SwiftUI
import XCTest
@testable import WatchU

@MainActor
final class CompanionWindowTests: XCTestCase {

    func testContentReceivesClicksUnderTheTitleBar() throws {
        _ = NSApplication.shared
        let window = CompanionWindow(contentRect: NSRect(origin: .zero, size: CompanionWindowLayout.defaultSize),
                                     styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                     backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.configureTitlebar()
        let host = NSHostingView(rootView: Color.clear.contentShape(Rectangle()).onTapGesture {})
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(CompanionWindowLayout.defaultSize)
        window.update()
        host.layoutSubtreeIfNeeded()

        let frameView = try XCTUnwrap(host.superview)
        let top = window.frame.height
        for point in [NSPoint(x: 1002, y: top - 14), NSPoint(x: 1002, y: top - 28), NSPoint(x: 1002, y: top - 44),
                      NSPoint(x: 150, y: top - 28), NSPoint(x: 520, y: top - 58)] {
            let hit = try XCTUnwrap(frameView.hitTest(point), "\(point)")
            XCTAssertTrue(hit.isDescendant(of: host), "\(point) reached \(type(of: hit))")
        }
        let close = try XCTUnwrap(window.standardWindowButton(.closeButton))
        let center = close.convert(NSPoint(x: close.bounds.midX, y: close.bounds.midY), to: nil)
        XCTAssertTrue(frameView.hitTest(center) === close)
        XCTAssertEqual(top - center.y, CompanionWindowLayout.topRowCenter, accuracy: 1)
        window.close()
    }

    func testHostingUpdatesCannotAllowUndersizedWindow() {
        _ = NSApplication.shared
        let window = CompanionWindow(contentRect: NSRect(origin: .zero, size: CompanionWindowLayout.defaultSize),
                                     styleMask: [.titled, .resizable, .fullSizeContentView],
                                     backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: Color.clear)
        host.sizingOptions = []
        window.contentView = host
        window.minSize = .zero
        window.contentMinSize = .zero
        host.layoutSubtreeIfNeeded()

        window.setFrame(NSRect(x: 100, y: 100, width: 256, height: 320), display: false)
        assertMinimum(window)
        window.setFrame(NSRect(x: 100, y: 100, width: 200, height: 200), display: false, animate: false)
        assertMinimum(window)
        window.setContentSize(NSSize(width: 100, height: 100))
        assertMinimum(window)

        window.setContentSize(CompanionWindowLayout.defaultSize)
        XCTAssertEqual(window.contentRect(forFrameRect: window.frame).size, CompanionWindowLayout.defaultSize)
        window.close()
    }

    private func assertMinimum(_ window: NSWindow, file: StaticString = #filePath, line: UInt = #line) {
        let content = window.contentRect(forFrameRect: window.frame)
        XCTAssertGreaterThanOrEqual(content.width, CompanionWindowLayout.minimumSize.width, file: file, line: line)
        XCTAssertGreaterThanOrEqual(content.height, CompanionWindowLayout.minimumSize.height, file: file, line: line)
    }
}
