import XCTest
@testable import WatchU

final class AvatarTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    func testSpritePreservesSavedTypeIdentifier() throws {
        let saved = Data("\"\u{67}rok-like\"".utf8)
        XCTAssertEqual(try JSONDecoder().decode(AvatarType.self, from: saved), .sprite)
        XCTAssertEqual(try JSONEncoder().encode(AvatarType.sprite), saved)
    }

    @MainActor
    func testCustomizeAndPersistence() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let store = directory.appendingPathComponent("installed")
        let library = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertEqual(library.availableAvatars.count, 6)
        library.createScheme(named: "Three accessories", type: .sprite)
        library.customize {
            $0.accessories = AvatarAccessory.allCases
            $0.bodyShape = "goutte"
            $0.bodyColor = "#3B93F0"
            $0.eyeColor = "#F0B429"
            $0.backgroundColor = "#123456"
            $0.scale = 1.6
            $0.position = AvatarPosition(x: 1.8, y: -1.5)
        }
        let expected = library.selectedAvatar.manifest
        XCTAssertNil(library.error)
        let reloaded = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertEqual(reloaded.selectedAvatar.manifest, expected)
        XCTAssertEqual(reloaded.availableAvatars.count, 7)
        XCTAssertEqual(try AvatarPackLoader.load(directory: reloaded.selectedAvatar.directory).manifest, expected)

        for accessory in AvatarAccessory.allCases {
            reloaded.customize { $0.accessories?.removeAll { $0 == accessory } }
            XCTAssertFalse(reloaded.selectedAvatar.manifest.accessories?.contains(accessory) == true)
        }
        let reopened = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertEqual(reopened.selectedAvatar.manifest.accessories, [])
        XCTAssertEqual(reopened.selectedAvatar.id, reloaded.selectedAvatar.id)
    }

    @MainActor
    func testInvalidPackOnDiskDoesNotReplaceInstalledAvatars() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let store = directory.appendingPathComponent("installed")
        let library = AvatarLibrary(store: store, defaults: defaults)
        library.customize { $0.bodyShape = "nuage"; $0.bodyColor = "#2FBFA0" }
        let existing = library.selectedAvatar
        let bytes = try Data(contentsOf: existing.directory.appendingPathComponent("manifest.json"))
        let source = store.appendingPathComponent("bad")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        var invalid = existing.manifest
        invalid.id = "bad"
        invalid.bodyShape = "not-a-shape"
        try JSONEncoder().encode(invalid).write(to: source.appendingPathComponent("manifest.json"))
        let reloaded = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertNotNil(reloaded.error)
        XCTAssertFalse(reloaded.availableAvatars.contains { $0.id == "custom.bad" })
        XCTAssertEqual(reloaded.selectedAvatar.id, existing.id)
        XCTAssertEqual(reloaded.selectedAvatar.manifest, existing.manifest)
        XCTAssertEqual(try Data(contentsOf: existing.directory.appendingPathComponent("manifest.json")), bytes)
        invalid = existing.manifest
        invalid.id = "../../elsewhere"
        XCTAssertThrowsError(try AvatarPackLoader.validate(invalid))
        invalid = existing.manifest
        invalid.bodyColor = "red; url(https://example.com)"
        XCTAssertThrowsError(try AvatarPackLoader.validate(invalid))
    }

    func testBundledManifestMatchesNativeDefault() throws {
        XCTAssertEqual(try AvatarPackLoader.load(directory: Avatar.bundledDirectory, builtIn: true).manifest, AvatarManifest.default)
    }

    @MainActor
    func testSchemesKeepIndependentSettingsAndSupportLegacySizes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        defaults.set(0.77, forKey: "characterScale")
        defaults.set("camera", forKey: "trackingMode")
        let oldDirectory = directory.appendingPathComponent("legacy")
        try FileManager.default.createDirectory(at: oldDirectory, withIntermediateDirectories: true)
        var old = AvatarManifest.default
        old.id = "legacy"
        old.name = "旧版 100%"
        old.scale = nil
        old.backgroundColor = "#ECEBE6"
        old.restExpression = "curieux"
        try JSONEncoder().encode(old).write(to: oldDirectory.appendingPathComponent("manifest.json"))
        defaults.set("custom.legacy", forKey: "watchu.selectedAvatar")

        let library = AvatarLibrary(store: directory, defaults: defaults)
        XCTAssertNil(library.selectedAvatar.manifest.type)
        XCTAssertEqual(library.selectedAvatar.manifest.avatarType, .sprite)
        XCTAssertEqual(library.selectedAvatar.manifest.id, old.id)
        XCTAssertEqual(library.selectedAvatar.manifest.restExpression, "neutre", "older schemes rest with the default eyes")
        XCTAssertEqual(library.selectedAvatar.name, old.name)
        XCTAssertEqual(library.selectedAvatar.scale, 0.77)
        XCTAssertEqual(library.selectedAvatar.position, .center)
        XCTAssertTrue(library.cameraEnabled(for: library.selectedAvatar))
        library.createScheme(named: "夜间")
        library.customize { $0.backgroundColor = "#111827"; $0.scale = 0.65; $0.cameraEnabled = false }
        library.renameScheme(id: library.selectedAvatar.id, to: "深夜")
        let saved = library.selectedAvatar
        XCTAssertEqual(saved.name, "深夜")
        XCTAssertEqual(saved.scale, 0.65)
        XCTAssertEqual(saved.manifest.backgroundColor, "#111827")
        library.select(id: "custom.legacy")
        XCTAssertEqual(library.selectedAvatar.scale, 0.77)
        XCTAssertTrue(library.cameraEnabled(for: library.selectedAvatar))
        XCTAssertEqual(library.selectedAvatar.manifest.backgroundColor, "#ECEBE6")

        library.select(id: saved.id)
        let reloaded = AvatarLibrary(store: directory, defaults: defaults)
        XCTAssertEqual(reloaded.selectedAvatar.id, saved.id)
        XCTAssertEqual(reloaded.selectedAvatar.manifest, saved.manifest)
        XCTAssertFalse(reloaded.cameraEnabled(for: reloaded.selectedAvatar))
        reloaded.deleteScheme(id: saved.id)
        XCTAssertNotEqual(reloaded.selectedAvatar.id, saved.id)
        XCTAssertFalse(reloaded.availableAvatars.contains { $0.id == saved.id })
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.directory.path))
    }

    @MainActor
    func testTwoEyesPresetSavesSizeWithoutDisplayComposition() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let store = directory.appendingPathComponent("installed")
        let display = ScreenSaverDisplay(id: "external", name: "External",
                                        size: CGSize(width: 1920, height: 1080), pixelSize: CGSize(width: 3840, height: 2160))
        let library = AvatarLibrary(store: store, defaults: defaults)
        library.editPlacement(on: display) { $0.position = .init(x: -0.5, y: 0.8) }
        library.createScheme(named: "双眼 100%", type: .twoEyes)
        library.customize { $0.eyeSize = 1.4; $0.backgroundColor = "#ECEBE6" }
        library.rememberLayout(for: library.selectedAvatar, on: display)

        let saved = library.selectedAvatar
        XCTAssertEqual(saved.manifest.type, .twoEyes)
        XCTAssertFalse(saved.hasBody)
        XCTAssertEqual(library.placement(for: saved, on: display), .init(scale: 1, position: .center))
        library.editPlacement(on: display) { $0.scale = 0.5; $0.position = .init(x: -0.5, y: 0.5) }
        XCTAssertEqual(library.placement(for: saved, on: display), .init(scale: 0.5, position: .init(x: 0, y: 0.5)))
        XCTAssertEqual(saved.manifest.eyeSize, 1.4)
        XCTAssertNil(saved.manifest.scale)
        XCTAssertNil(saved.manifest.position)
        XCTAssertNil(saved.manifest.layoutAspectRatio)

        let reopened = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertEqual(reopened.selectedAvatar.id, saved.id)
        XCTAssertEqual(reopened.selectedAvatar.manifest, saved.manifest)
        XCTAssertEqual(reopened.selectedAvatar.name, "双眼 100%")

        reopened.createScheme(named: "New Sprite", type: .sprite)
        XCTAssertEqual(reopened.selectedAvatar.manifest.type, .sprite)
        XCTAssertTrue(reopened.selectedAvatar.hasBody)
        XCTAssertNil(reopened.selectedAvatar.manifest.eyeSize)
    }

    @MainActor
    func testPresetActionsApplyToTheirRowAndPersistTheCopy() throws {
        let store = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: store) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let display = ScreenSaverDisplay(id: "external", name: "External",
                                         size: CGSize(width: 1920, height: 1080), pixelSize: CGSize(width: 1920, height: 1080))
        let library = AvatarLibrary(store: store, defaults: defaults)
        library.createScheme(named: "原始方案")
        library.customize { $0.bodyShape = "nuage"; $0.cameraEnabled = true }
        library.editPlacement(on: display) { $0.position = .init(x: 0.5, y: -0.5) }
        let source = library.selectedAvatar
        let longName = String(repeating: "夜", count: 80)
        library.select(id: "blueberry")
        library.renameScheme(id: source.id, to: longName)
        XCTAssertEqual(library.selectedAvatar.id, "blueberry")
        XCTAssertEqual(library.availableAvatars.first(where: { $0.id == source.id })?.name, longName)

        library.duplicateScheme(id: source.id, in: .simplifiedChinese)
        let copy = library.selectedAvatar
        XCTAssertNotEqual(copy.id, source.id)
        XCTAssertEqual(copy.name, String(longName.prefix(77)) + " 副本")
        XCTAssertEqual(copy.manifest.bodyShape, source.manifest.bodyShape)
        XCTAssertTrue(library.cameraEnabled(for: copy))
        let placement = library.placement(for: source, on: display)
        XCTAssertEqual(library.placement(for: copy, on: display), placement)

        library.deleteScheme(id: source.id)
        XCTAssertEqual(library.selectedAvatar.id, copy.id)
        let reloaded = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertEqual(reloaded.selectedAvatar.id, copy.id)
        XCTAssertEqual(reloaded.selectedAvatar.manifest, copy.manifest)
        XCTAssertEqual(reloaded.placement(for: copy, on: display), placement)
        XCTAssertFalse(reloaded.availableAvatars.contains { $0.id == source.id })
    }

    @MainActor
    func testNewSchemesStartWithTheTypeAndTheLowestUnusedNumber() throws {
        let store = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: store) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let library = AvatarLibrary(store: store, defaults: defaults)

        XCTAssertEqual(library.defaultSchemeName(for: .sprite, in: .simplifiedChinese), "精灵 1")
        XCTAssertEqual(library.defaultSchemeName(for: .twoEyes, in: .english), "Eyes 1")
        library.createScheme(named: "精灵 1", type: .sprite)
        library.createScheme(named: "精灵 3", type: .sprite)
        XCTAssertEqual(library.defaultSchemeName(for: .sprite, in: .simplifiedChinese), "精灵 2")
        XCTAssertEqual(library.defaultSchemeName(for: .sprite, in: .english), "Sprite 1")
        library.createScheme(named: "精灵 2", type: .sprite)
        XCTAssertEqual(library.defaultSchemeName(for: .sprite, in: .simplifiedChinese), "精灵 4")
        XCTAssertEqual(library.defaultSchemeName(for: .bust, in: .simplifiedChinese), "玩偶 1")
    }

    @MainActor
    func testDisplaysInheritOnceAndRestoreIndependentPlacementsAcrossLaunches() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let store = directory.appendingPathComponent("installed")
        let first = ScreenSaverDisplay(id: "first", name: "Identical name",
                                       size: CGSize(width: 1920, height: 1080), pixelSize: CGSize(width: 3840, height: 2160))
        let second = ScreenSaverDisplay(id: "second", name: first.name,
                                        size: first.size, pixelSize: first.pixelSize)
        let rotated = ScreenSaverDisplay(id: first.id, name: first.name,
                                         size: CGSize(width: 1080, height: 1920), pixelSize: CGSize(width: 2160, height: 3840))
        let library = AvatarLibrary(store: store, defaults: defaults)
        library.createScheme(named: "屏幕布局")
        let avatar = library.selectedAvatar
        let original = AvatarPlacement(scale: 0.9, position: .init(x: 0.85, y: -1.4))
        library.editPlacement(on: first) { $0 = original }
        library.rememberLayout(for: avatar, on: second)
        XCTAssertEqual(library.placement(for: avatar, on: second), original)
        library.editPlacement(on: first) { $0.scale = 0.7 }
        XCTAssertEqual(library.placement(for: avatar, on: second), original)
        library.editPlacement(on: second) { $0.position = .center }
        XCTAssertNotEqual(library.placement(for: avatar, on: rotated), library.placement(for: avatar, on: first))

        library.select(id: "blueberry")
        XCTAssertEqual(library.placement(for: library.selectedAvatar, on: first).position, AvatarManifest.builtIn[1].position)
        library.select(id: avatar.id)
        let reloaded = AvatarLibrary(store: store, defaults: defaults)
        let firstPlacement = AvatarPlacement(scale: 0.7, position: original.position)
        let secondPlacement = AvatarPlacement(scale: 0.9, position: .center)
        XCTAssertEqual(reloaded.placement(for: reloaded.selectedAvatar, on: first), firstPlacement)
        XCTAssertEqual(reloaded.placement(for: reloaded.selectedAvatar, on: second), secondPlacement)
    }
}
