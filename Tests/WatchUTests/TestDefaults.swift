import Foundation
import XCTest

extension UserDefaults {
    static func testSuite(_ name: String) -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("watchu-test-defaults", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("\(name)-\(UUID().uuidString)").path
    }

    func removeTestDomain(_ name: String) {
        removePersistentDomain(forName: name)
        synchronize()
        try? FileManager.default.removeItem(atPath: name + ".plist")
    }
}

final class TestDefaultsTests: XCTestCase {
    func testATestSuiteStaysOutOfThePreferencesFolder() throws {
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(3, forKey: "probe")
        XCTAssertEqual(UserDefaults(suiteName: suite)?.integer(forKey: "probe"), 3)
        defaults.removeTestDomain(suite)
        XCTAssertNil(UserDefaults(suiteName: suite)?.object(forKey: "probe"))

        let preferences = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")
        let name = URL(fileURLWithPath: suite).lastPathComponent
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: preferences.path).filter { $0.contains(name) }
        XCTAssertEqual(leftovers, [])
    }
}
