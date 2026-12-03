import XCTest
@testable import WatchU

final class ActiveSchemeTests: XCTestCase {
    @MainActor
    private func makeLibrary(_ body: (AvatarLibrary, UserDefaults, URL) throws -> Void) rethrows {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        try body(AvatarLibrary(store: directory, defaults: defaults), defaults, directory)
    }

    @MainActor
    func testUpgradeOpensOnTheSchemeTheScreenSaverWasShowing() {
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        defaults.set("amber-pebble", forKey: "watchu.selectedAvatar")
        defaults.set("mint-cloud", forKey: "watchu.activeScheme")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = AvatarLibrary(store: directory, defaults: defaults)
        XCTAssertEqual(library.selectedAvatar.id, "mint-cloud")
        XCTAssertEqual(library.systemScreenSaverSnapshot().manifest.id, "mint-cloud")
        XCTAssertNil(defaults.string(forKey: "watchu.activeScheme"))

        library.select(id: "amber-pebble")
        XCTAssertEqual(AvatarLibrary(store: directory, defaults: defaults).selectedAvatar.id, "amber-pebble")
    }

    @MainActor
    func testSelectingASchemeMakesItTheScreenSaver() {
        makeLibrary { library, defaults, directory in
            library.select(id: "mochi")
            XCTAssertEqual(library.systemScreenSaverSnapshot().manifest.id, "mochi")
            XCTAssertEqual(AvatarLibrary(store: directory, defaults: defaults).systemScreenSaverSnapshot().manifest.id,
                           "mochi")
        }
    }

    @MainActor
    func testEditingABuiltInSchemeHandsTheEditToTheScreenSaver() {
        makeLibrary { library, _, _ in
            library.select(id: "blueberry")
            library.customize { $0.bodyColor = "#E8483F" }
            XCTAssertEqual(library.selectedAvatar.id, "blueberry")
            XCTAssertEqual(library.systemScreenSaverSnapshot().manifest.bodyColor, "#E8483F")
        }
    }

    @MainActor
    func testDeletingTheSelectedSchemeSelectsTheNextOrThePrevious() {
        makeLibrary { library, _, _ in
            library.createScheme(named: "Mine", type: .sprite)
            let mine = library.selectedAvatar.id
            library.deleteScheme(id: mine)
            XCTAssertEqual(library.systemScreenSaverSnapshot().manifest.id, "mochi", "the last one: the one before")
            library.select(id: "pudding")
            library.deleteScheme(id: "pudding")
            XCTAssertEqual(library.systemScreenSaverSnapshot().manifest.id, "blueberry", "the one after")
        }
    }

    private func store(_ root: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }

    private func choice(provider: String, module: String?) throws -> [String: Any] {
        var choice: [String: Any] = ["Provider": provider, "Files": []]
        if let module {
            let configuration = ["module": ["relative": "file:///Users/someone/Library/Screen%20Savers/\(module)"]]
            choice["Configuration"] = try PropertyListSerialization.data(fromPropertyList: configuration,
                                                                         format: .binary, options: 0)
        } else {
            choice["Configuration"] = Data()
        }
        return choice
    }

    func testReadsWatchUFromTheWallpaperStore() throws {
        let watchu = try choice(provider: "com.apple.wallpaper.choice.screen-saver", module: "Lookama.saver")
        let data = try store(["AllSpacesAndDisplays": [
            "Type": "individual",
            "Idle": ["Content": ["Choices": [watchu]]],
            "Desktop": ["Content": ["Choices": [try choice(provider: "default", module: nil)]]],
        ]])
        XCTAssertEqual(SystemScreenSaverSelection.parse(wallpaperStore: data), .chosen)
    }

    func testAnotherScreenSaverOrLinkedWallpaperIsNotWatchU() throws {
        let other = try choice(provider: "com.apple.wallpaper.choice.screen-saver", module: "Flurry.saver")
        XCTAssertEqual(SystemScreenSaverSelection.parse(wallpaperStore: try store(["AllSpacesAndDisplays": [
            "Type": "individual", "Idle": ["Content": ["Choices": [other]]],
        ]])), .notChosen)

        let watchu = try choice(provider: "com.apple.wallpaper.choice.screen-saver", module: "Lookama.saver")
        XCTAssertEqual(SystemScreenSaverSelection.parse(wallpaperStore: try store(["AllSpacesAndDisplays": [
            "Type": "linked",
            "Linked": ["Content": ["Choices": [try choice(provider: "default", module: nil)]]],
            "Idle": ["Content": ["Choices": [watchu]]],
        ]])), .notChosen)
    }

    func testUnexpectedStoresAreUnknown() throws {
        XCTAssertEqual(SystemScreenSaverSelection.parse(wallpaperStore: Data("nonsense".utf8)), .unknown)
        XCTAssertEqual(SystemScreenSaverSelection.parse(wallpaperStore: try store(["Other": 1])), .unknown)
        XCTAssertEqual(SystemScreenSaverSelection.parse(legacyModule: nil), .unknown)
        XCTAssertEqual(SystemScreenSaverSelection.parse(legacyModule: [
            "path": "/Users/someone/Library/Screen Savers/Lookama.saver", "type": 0,
        ]), .chosen)
    }

    @MainActor
    func testSetupStateFollowsInstallAndSelection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var selection = SystemScreenSaverSelection.notChosen
        let controller = SystemScreenSaverController(installDirectory: root, bundledSaver: nil,
                                                     readSelection: { selection })
        controller.refresh()
        XCTAssertEqual(controller.setupState, .notInstalled)

        let installed = root.appendingPathComponent("Lookama.saver/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": SystemScreenSaverSnapshot.bundleIdentifier, "CFBundlePackageType": "BNDL"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: installed.appendingPathComponent("Info.plist"))
        controller.refresh()
        XCTAssertEqual(controller.setupState, .notChosen)
        selection = .unknown
        controller.refresh()
        XCTAssertEqual(controller.setupState, .ready(confirmed: false))
        selection = .chosen
        controller.refresh()
        XCTAssertEqual(controller.setupState, .ready(confirmed: true))
    }
}
