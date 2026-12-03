import XCTest
@testable import WatchU

@MainActor
final class StoredSettingsTests: XCTestCase {
    private let layoutsKey = "watchu.avatarDisplayLayouts"
    private let shortcutKey = "watchu.screenSaver.shortcut"

    private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        try body(defaults)
    }

    private func layoutJSON(scale: Double) -> String {
        #"{"placement":{"scale":\#(scale),"position":{"x":0.1,"y":-0.2}},"aspectRatio":1.6}"#
    }

    func testDamagedLayoutsAreSetAsideAndSurviveTheNextSave() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        withDefaults { defaults in
            let damaged = Data("{\"default\": {\"screen\": ".utf8)
            defaults.set(damaged, forKey: layoutsKey)

            let library = AvatarLibrary(store: directory, defaults: defaults)
            XCTAssertEqual(defaults.data(forKey: StoredJSON.unreadableKey(layoutsKey)), damaged)

            let display = ScreenSaverDisplay(id: "screen", name: "", size: CGSize(width: 1600, height: 1000),
                                             pixelSize: CGSize(width: 1600, height: 1000))
            library.editPlacement(on: display) { $0.position = .init(x: 0.2, y: 0.1) }
            XCTAssertNotEqual(defaults.data(forKey: layoutsKey), damaged)
            XCTAssertEqual(defaults.data(forKey: StoredJSON.unreadableKey(layoutsKey)), damaged)
        }
    }

    func testOneUnreadableLayoutDoesNotTakeTheOthersWithIt() {
        withDefaults { defaults in
            let json = #"{"default": {"a": \#(layoutJSON(scale: 0.8)), "future": {"placement": 3}}, "#
                + #""mint-cloud": {"b": \#(layoutJSON(scale: 1.2))}}"#
            defaults.set(Data(json.utf8), forKey: layoutsKey)

            let layouts = StoredJSON.decodeEntries(AvatarDisplayLayout.self, forKey: layoutsKey, in: defaults)
            XCTAssertEqual(layouts?["default"]?["a"]?.placement.scale, 0.8)
            XCTAssertNil(layouts?["default"]?["future"])
            XCTAssertEqual(layouts?["mint-cloud"]?["b"]?.placement.scale, 1.2)
            XCTAssertEqual(defaults.data(forKey: StoredJSON.unreadableKey(layoutsKey)), Data(json.utf8))
        }
    }

    func testReadableLayoutsAreNotSetAside() {
        withDefaults { defaults in
            defaults.set(Data(#"{"default": {"a": \#(layoutJSON(scale: 0.8))}}"#.utf8), forKey: layoutsKey)
            XCTAssertEqual(StoredJSON.decodeEntries(AvatarDisplayLayout.self, forKey: layoutsKey, in: defaults)?
                .count, 1)
            XCTAssertNil(defaults.data(forKey: StoredJSON.unreadableKey(layoutsKey)))
            XCTAssertNil(StoredJSON.decodeEntries(AvatarDisplayLayout.self, forKey: "missing", in: defaults))
        }
    }

    func testTheFirstUnreadableCopyIsKept() {
        withDefaults { defaults in
            defaults.set(Data("first".utf8), forKey: shortcutKey)
            XCTAssertNil(StoredJSON.decode(ScreenSaverShortcut.self, forKey: shortcutKey, in: defaults))
            defaults.set(Data("second".utf8), forKey: shortcutKey)
            XCTAssertNil(StoredJSON.decode(ScreenSaverShortcut.self, forKey: shortcutKey, in: defaults))
            XCTAssertEqual(defaults.data(forKey: StoredJSON.unreadableKey(shortcutKey)), Data("first".utf8))
        }
    }

    func testDamagedShortcutIsSetAsideAndLeavesNoShortcut() {
        withDefaults { defaults in
            defaults.set(Data("not json".utf8), forKey: shortcutKey)
            let controller = ScreenSaverShortcutController(defaults: defaults)
            XCTAssertNil(controller.shortcut)
            XCTAssertEqual(defaults.data(forKey: StoredJSON.unreadableKey(shortcutKey)), Data("not json".utf8))
        }
    }

    func testSavedShortcutStillLoads() throws {
        try withDefaults { defaults in
            let saved = ScreenSaverShortcut(keyCode: 1, modifiers: [.control, .option, .command], key: "S")
            defaults.set(try JSONEncoder().encode(saved), forKey: shortcutKey)
            XCTAssertEqual(ScreenSaverShortcutController(defaults: defaults).shortcut, saved)
            XCTAssertNil(defaults.data(forKey: StoredJSON.unreadableKey(shortcutKey)))
        }
    }
}
