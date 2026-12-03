import XCTest
@testable import WatchU

@MainActor
final class AppDataResetTests: XCTestCase {
    func testErasingReturnsToTheFirstLaunch() throws {
        let suite = UserDefaults.testSuite("watchu-reset-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let store = URL(fileURLWithPath: suite + "-store", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: store) }

        XCTAssertTrue(OnboardingRecord.isPending(in: defaults, arguments: []))
        let library = AvatarLibrary(store: store, defaults: defaults)
        let builtIn = library.availableAvatars.map(\.id)
        let firstSelection = library.selectedAvatar.id
        library.createScheme(named: "Mine")
        XCTAssertGreaterThan(library.availableAvatars.count, builtIn.count)
        AppLanguage.english.save(to: defaults)
        OnboardingRecord.markSeen(in: defaults)
        let closing = BackgroundSettings(defaults: defaults)
        closing.closeBehavior = .quit

        AppDataReset.eraseSettings(in: defaults, domain: suite)
        try AppDataReset.eraseFolder(store)

        XCTAssertTrue(defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("watchu.") }.isEmpty)
        XCTAssertTrue(OnboardingRecord.isPending(in: defaults, arguments: []))
        let fresh = AvatarLibrary(store: store, defaults: defaults)
        XCTAssertEqual(fresh.availableAvatars.map(\.id), builtIn)
        XCTAssertEqual(fresh.selectedAvatar.id, firstSelection)
        XCTAssertEqual(BackgroundSettings(defaults: defaults).closeBehavior, .hide)
    }

    func testErasingWithoutADomainRemovesTheAppsKeys() {
        let suite = UserDefaults.testSuite("watchu-reset-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        defaults.set(true, forKey: OnboardingRecord.seenKey)
        defaults.set("x", forKey: "watchu.selectedAvatar")

        AppDataReset.eraseSettings(in: defaults, domain: nil)

        XCTAssertNil(defaults.object(forKey: OnboardingRecord.seenKey))
        XCTAssertNil(defaults.object(forKey: "watchu.selectedAvatar"))
    }

    func testFoldersAreErasedTogetherOrNotAtAll() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = root.appendingPathComponent("first/Avatars", isDirectory: true)
        let lockedParent = root.appendingPathComponent("locked", isDirectory: true)
        let second = lockedParent.appendingPathComponent("Avatars", isDirectory: true)
        for folder in [first, second] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("mine".utf8).write(to: folder.appendingPathComponent("scheme.json"))
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: lockedParent.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: lockedParent.path) }

        XCTAssertThrowsError(try AppDataReset.eraseFolders([first, second]))
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.appendingPathComponent("scheme.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.appendingPathComponent("scheme.json").path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: first.deletingLastPathComponent().path),
                       ["Avatars"], "nothing left aside")

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: lockedParent.path)
        try AppDataReset.eraseFolders([first, second])
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: lockedParent.path), [])
    }

    func testAFolderThatIsAlreadyGoneCountsAsErased() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertNoThrow(try AppDataReset.eraseFolder(missing))
    }
}
