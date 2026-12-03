import XCTest
@testable import WatchU

final class TimeTextTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    private var afternoon: Date {
        var components = DateComponents(year: 2026, month: 11, day: 17, hour: 15, minute: 5)
        components.timeZone = utc
        return Calendar(identifier: .gregorian).date(from: components)!
    }

    func testTwelveHourRegionsDropTheHourPastNoonWithoutAMOrPM() {
        let text = TimeRenderer.text(at: afternoon, language: .english, locale: Locale(identifier: "en_US"), timeZone: utc)
        XCTAssertEqual(text.time, "3:05")
    }

    func testTwentyFourHourRegionsKeepTheFullHour() {
        for identifier in ["en_GB", "de_DE", "ja_JP"] {
            let text = TimeRenderer.text(at: afternoon, language: .english, locale: Locale(identifier: identifier), timeZone: utc)
            XCTAssertEqual(text.time, "15:05", identifier)
        }
    }

    func testMorningHoursHaveNoLeadingZero() {
        let morning = afternoon.addingTimeInterval(-6 * 3600)
        XCTAssertEqual(TimeRenderer.text(at: morning, language: .english, locale: Locale(identifier: "en_GB"), timeZone: utc).time, "9:05")
        XCTAssertEqual(TimeRenderer.text(at: morning, language: .english, locale: Locale(identifier: "en_US"), timeZone: utc).time, "9:05")
    }

    func testTimeAndDateFollowTheTimeZone() {
        let locale = Locale(identifier: "en_GB")
        let shanghai = TimeRenderer.text(at: afternoon, language: .english, locale: locale,
                                         timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        XCTAssertEqual(shanghai.time, "23:05")
        let later = afternoon.addingTimeInterval(10 * 3600)
        let nextDay = TimeRenderer.text(at: later, language: .english, locale: locale,
                                        timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let newYork = TimeRenderer.text(at: later, language: .english, locale: locale,
                                        timeZone: TimeZone(identifier: "America/New_York")!)
        XCTAssertEqual(nextDay.time, "9:05")
        XCTAssertTrue(nextDay.date.contains("18"), nextDay.date)
        XCTAssertEqual(newYork.time, "20:05")
        XCTAssertTrue(newYork.date.contains("17"), newYork.date)
    }

    func testDaylightSavingSkipsTheMissingHour() {
        var components = DateComponents(year: 2026, month: 3, day: 8, hour: 6, minute: 59)
        components.timeZone = utc
        let before = Calendar(identifier: .gregorian).date(from: components)!
        let newYork = TimeZone(identifier: "America/New_York")!
        let locale = Locale(identifier: "en_GB")
        XCTAssertEqual(TimeRenderer.text(at: before, language: .english, locale: locale, timeZone: newYork).time, "1:59")
        XCTAssertEqual(TimeRenderer.text(at: before.addingTimeInterval(60), language: .english,
                                         locale: locale, timeZone: newYork).time, "3:00")
    }

    func testDateIsInTheAppLanguage() {
        let locale = Locale(identifier: "en_US")
        XCTAssertEqual(TimeRenderer.text(at: afternoon, language: .simplifiedChinese, locale: locale, timeZone: utc).date,
                       "11月17日 周二")
        XCTAssertEqual(TimeRenderer.text(at: afternoon, language: .english, locale: locale, timeZone: utc).date,
                       "Tue, Nov 17")
    }
}
