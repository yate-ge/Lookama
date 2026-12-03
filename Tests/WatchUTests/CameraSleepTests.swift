import XCTest
@testable import WatchU

final class CameraSleepTests: XCTestCase {
    @MainActor
    func testSettingsPersistAndClampCustomTimes() {
        let suite = UserDefaults.testSuite("watchu-camera-sleep-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }

        let settings = CameraSleepSettings(defaults: defaults)
        XCTAssertTrue(settings.isEnabled)
        XCTAssertEqual(settings.delay, 600)

        settings.isCustom = true
        settings.minutes = 5000
        XCTAssertEqual(settings.minutes, 1440)
        settings.minutes = 0
        XCTAssertEqual(settings.minutes, 1)
        settings.minutes = 45
        settings.isEnabled = false
        XCTAssertNil(settings.delay)

        let reloaded = CameraSleepSettings(defaults: defaults)
        XCTAssertFalse(reloaded.isEnabled)
        XCTAssertTrue(reloaded.isCustom)
        XCTAssertEqual(reloaded.minutes, 45)
        XCTAssertEqual(CameraSleepSettings.title(minutes: 60, in: .english), "1 hour")
        XCTAssertEqual(CameraSleepSettings.title(minutes: 45, in: .simplifiedChinese), "45 分钟")
    }
}
