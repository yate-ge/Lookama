import AppKit
import Carbon.HIToolbox
import XCTest
@testable import WatchU

@MainActor
final class ScreenSaverShortcutTests: XCTestCase {
    func testShortcutNeedsCommandControlOptionOrAFunctionKey() {
        let s = kVK_ANSI_S, f5 = kVK_F5
        XCTAssertFalse(ScreenSaverShortcut.isAcceptable([], keyCode: s))
        XCTAssertFalse(ScreenSaverShortcut.isAcceptable([.shift], keyCode: s))
        XCTAssertTrue(ScreenSaverShortcut.isAcceptable([.control], keyCode: s))
        XCTAssertTrue(ScreenSaverShortcut.isAcceptable([.option], keyCode: s))
        XCTAssertTrue(ScreenSaverShortcut.isAcceptable([.command], keyCode: s))
        XCTAssertTrue(ScreenSaverShortcut.isAcceptable([], keyCode: f5))
        XCTAssertTrue(ScreenSaverShortcut.isAcceptable([.shift], keyCode: f5))
    }

    func testConflictsWithSystemAndMenuShortcuts() {
        let commandSpace = ScreenSaverShortcut(keyCode: UInt32(kVK_Space), modifiers: [.command], key: "Space")
        let spotlight = (keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey) | 0x80_0000)
        XCTAssertTrue(commandSpace.isTaken(bySystem: [spotlight]))
        XCTAssertFalse(ScreenSaverShortcut(keyCode: UInt32(kVK_Space), modifiers: [.control, .command], key: "Space")
            .isTaken(bySystem: [spotlight]))

        let menu = NSMenu()
        let app = NSMenuItem(title: "Lookama", action: nil, keyEquivalent: "")
        app.submenu = NSMenu()
        app.submenu?.addItem(NSMenuItem(title: "Quit Lookama", action: nil, keyEquivalent: "q"))
        let redo = NSMenuItem(title: "Redo", action: nil, keyEquivalent: "Z")
        app.submenu?.addItem(redo)
        menu.addItem(app)
        XCTAssertEqual(ScreenSaverShortcut(keyCode: 12, modifiers: [.command], key: "Q").menuItemTitle(in: menu), "Quit Lookama")
        XCTAssertEqual(ScreenSaverShortcut(keyCode: 6, modifiers: [.shift, .command], key: "Z").menuItemTitle(in: menu), "Redo")
        XCTAssertNil(ScreenSaverShortcut(keyCode: 12, modifiers: [.control, .command], key: "Q").menuItemTitle(in: menu))
    }

    func testSymbolsFollowMenuOrder() {
        let shortcut = ScreenSaverShortcut(keyCode: 1, modifiers: [.command, .shift, .option, .control, .capsLock], key: "S")
        XCTAssertEqual(shortcut.symbols, ["⌃", "⌥", "⇧", "⌘", "S"])
        XCTAssertFalse(shortcut.flags.contains(.capsLock))
    }

    func testRecordingFromAnEvent() throws {
        func event(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ characters: String) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                             context: nil, characters: characters, charactersIgnoringModifiers: characters,
                             isARepeat: false, keyCode: code)!
        }
        XCTAssertNil(ScreenSaverShortcut(event: event(1, [.shift], "s")))
        XCTAssertNil(ScreenSaverShortcut(event: event(53, [.command, .control], "\u{1b}")))
        let space = try XCTUnwrap(ScreenSaverShortcut(event: event(49, [.command, .option], " ")))
        XCTAssertEqual(space.symbols, ["⌥", "⌘", "Space"])
    }

    func testClearingForgetsTheSavedShortcut() throws {
        let suite = UserDefaults.testSuite("ScreenSaverShortcutTests")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removeTestDomain(suite) }
        let saved = ScreenSaverShortcut(keyCode: 1, modifiers: [.control, .command], key: "S")
        defaults.set(try JSONEncoder().encode(saved), forKey: "watchu.screenSaver.shortcut")

        let controller = ScreenSaverShortcutController(defaults: defaults)
        XCTAssertEqual(controller.shortcut, saved)
        controller.clear()
        XCTAssertNil(controller.shortcut)
        XCTAssertNil(ScreenSaverShortcutController(defaults: defaults).shortcut)
    }
}
