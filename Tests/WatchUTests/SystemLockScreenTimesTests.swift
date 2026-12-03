import XCTest
@testable import WatchU

@MainActor
final class SystemLockScreenTimesTests: XCTestCase {
    func testWarnsOnlyWhenTheDisplayTurnsOffBeforeTheScreenSaver() {
        func warns(_ saver: TimeInterval?, _ display: TimeInterval?) -> Bool {
            SystemLockScreenTimes(screenSaverDelay: saver, displaySleepDelay: display).displayTurnsOffFirst
        }
        XCTAssertTrue(warns(600, 300))
        XCTAssertTrue(warns(600, 600), "Equal timers leave no time to show the screen saver")
        XCTAssertFalse(warns(300, 600))
        XCTAssertFalse(warns(0, 300), "A screen saver set to never is the user's choice")
        XCTAssertFalse(warns(600, 0), "A display that never turns off cannot get ahead")
        XCTAssertFalse(warns(nil, 300))
        XCTAssertFalse(warns(600, nil))
    }

    func testTitlesInBothLanguages() {
        func title(_ delay: TimeInterval?, _ language: AppLanguage) -> String {
            SystemLockScreenTimes.title(for: delay, in: language)
        }
        XCTAssertEqual(title(nil, .english), "—")
        XCTAssertEqual(title(0, .simplifiedChinese), "永不")
        XCTAssertEqual(title(0, .english), "Never")
        XCTAssertEqual(title(30, .english), "30 seconds")
        XCTAssertEqual(title(60, .english), "1 minute")
        XCTAssertEqual(title(600, .simplifiedChinese), "10 分钟")
        XCTAssertEqual(title(600, .english), "10 minutes")
        XCTAssertEqual(title(3600, .simplifiedChinese), "1 小时")
        XCTAssertEqual(title(7200, .english), "2 hours")
        XCTAssertEqual(title(5400, .english), "90 minutes", "Hours are only used when they come out even")
    }

    func testIdleValueAndWarningRead() {
        XCTAssertEqual(SystemLockScreenTimes.idleValue(600, in: .simplifiedChinese), "闲置 10 分钟后")
        XCTAssertEqual(SystemLockScreenTimes.idleValue(600, in: .english), "After 10 minutes")
        XCTAssertEqual(SystemLockScreenTimes.idleValue(0, in: .simplifiedChinese), "永不")
        XCTAssertEqual(SystemLockScreenTimes.idleValue(nil, in: .english), "—")
        XCTAssertEqual(SystemLockScreenTimes.idleValue(30, in: .simplifiedChinese), "闲置 30 秒后")
        XCTAssertEqual(AppLanguage.simplifiedChinese.text("display_off.warning"),
                       "显示器会比屏保先关闭，屏保不会自动出现。")
    }

    func testADisplayThatNeverTurnsOffGetsItsOwnWarning() {
        func warning(_ saver: TimeInterval?, _ display: TimeInterval?, _ language: AppLanguage) -> String? {
            SystemLockScreenTimes(screenSaverDelay: saver, displaySleepDelay: display).warning(in: language)
        }
        XCTAssertEqual(warning(600, 0, .simplifiedChinese), "显示器不会自动关闭，屏保会一直运行并持续耗电。")
        XCTAssertEqual(warning(600, 0, .english),
                       "The display never turns off, so the screen saver keeps running and using power.")
        XCTAssertEqual(warning(0, 0, .english), warning(600, 0, .english))
        XCTAssertEqual(warning(1200, 600, .simplifiedChinese), "显示器会比屏保先关闭，屏保不会自动出现。")
        XCTAssertEqual(warning(1200, 600, .english),
                       "The display turns off before the screen saver starts, so the screen saver won’t appear on its own.")
        XCTAssertNil(warning(300, 600, .english))
        XCTAssertNil(warning(600, nil, .english), "An unreadable timer says nothing either way")
    }

    func testRefreshPublishesTheSystemTimes() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let times = SystemLockScreenTimes(screenSaverDelay: 300, displaySleepDelay: 600)
        let controller = SystemScreenSaverController(installDirectory: root, bundledSaver: nil,
                                                     readLockScreenTimes: { times })
        XCTAssertEqual(controller.lockScreenTimes, .unknown)
        controller.refresh()
        XCTAssertEqual(controller.lockScreenTimes, times)
    }

    func testParsesThePasswordDelayFromSysadminctl() {
        func parse(_ line: String) -> SystemLockScreenTimes.PasswordDelay? {
            SystemLockScreenTimes.parsePasswordDelay(line)
        }
        let prefix = "2026-11-22 21:28:17.414 sysadminctl[50537:21298027] "
        XCTAssertEqual(parse(prefix + "screenLock delay is immediate\n"), .immediately)
        XCTAssertEqual(parse(prefix + "screenLock delay is 300 seconds\n"), .after(300))
        XCTAssertEqual(parse(prefix + "screenLock delay is 0 seconds"), .immediately)
        XCTAssertEqual(parse(prefix + "screenLock is off\n"), .off)
        XCTAssertNil(parse(prefix + "Unknown state for screenLock (x)"))
        XCTAssertNil(parse(prefix + "screenLock delay is soon"))
        XCTAssertNil(parse(""))
    }

    func testPasswordDelayNoteOnlyForADelay() {
        func note(_ delay: SystemLockScreenTimes.PasswordDelay?, _ language: AppLanguage) -> String? {
            SystemLockScreenTimes(screenSaverDelay: nil, displaySleepDelay: nil, passwordDelay: delay)
                .passwordDelayNote(in: language)
        }
        XCTAssertEqual(note(.after(300), .simplifiedChinese), "当前需等待 5 分钟后才要求密码。")
        XCTAssertEqual(note(.after(5), .english), "Currently requires a password after 5 seconds.")
        XCTAssertNil(note(.immediately, .english))
        XCTAssertNil(note(.off, .english))
        XCTAssertNil(note(nil, .simplifiedChinese))
    }
}
