import XCTest
@testable import WatchU

@MainActor
final class BackgroundSettingsTests: XCTestCase {
    private func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }

    func testClosingTheWindowHidesByDefaultAndRemembersTheChoice() {
        let suite = UserDefaults.testSuite("watchu-background-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }

        let settings = BackgroundSettings(defaults: defaults)
        XCTAssertEqual(settings.closeBehavior, .hide)
        settings.closeBehavior = .quit
        XCTAssertEqual(BackgroundSettings(defaults: defaults).closeBehavior, .quit)
    }

    func testTheStillRunningHintShowsOnce() {
        let suite = UserDefaults.testSuite("watchu-background-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }

        XCTAssertTrue(BackgroundSettings(defaults: defaults).takeBackgroundHint())
        XCTAssertFalse(BackgroundSettings(defaults: defaults).takeBackgroundHint())
    }

    func testOnlyAQuitTheUserStartedAsksFirst() {
        for reason in ["logo", "rlgo", "rrst", "rsdn", "rest", "shut"] {
            XCTAssertTrue(QuitRequest.isSystemInitiated(reason: code(reason)), reason)
        }
        XCTAssertFalse(QuitRequest.isSystemInitiated(reason: nil))
        XCTAssertFalse(QuitRequest.isSystemInitiated(reason: code("quia")))
    }

    func testTheQuitMessageSaysWhatIsLost() {
        XCTAssertEqual(AppLanguage.simplifiedChinese.text(QuitRequest.messageKey(isScreenSaver: true)),
                       "退出后屏保仍会显示，但形象不再跟随你，也不回应点按。")
        XCTAssertEqual(AppLanguage.english.text(QuitRequest.messageKey(isScreenSaver: false)),
                       "Lookama will stop running in the background.")
    }
}
