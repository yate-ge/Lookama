import XCTest
@testable import WatchU

final class AppLanguageTests: XCTestCase {
    func testSavedLanguageOverridesSystemPreferences() {
        let suite = UserDefaults.testSuite("watchu-language-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }

        XCTAssertEqual(AppLanguage.preferred(defaults: defaults, preferredLanguages: ["fr", "zh-TW"]), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.preferred(defaults: defaults, preferredLanguages: ["en-GB", "zh-CN"]), .english)
        XCTAssertEqual(AppLanguage.preferred(defaults: defaults, preferredLanguages: ["ja"]), .english)

        AppLanguage.simplifiedChinese.save(to: defaults)
        let reloaded = UserDefaults(suiteName: suite)!
        XCTAssertEqual(AppLanguage.preferred(defaults: reloaded, preferredLanguages: ["en"]), .simplifiedChinese)
    }

    func testBothLanguagesShipTheSameKeys() throws {
        func catalog(in language: AppLanguage) throws -> [String: String] {
            let url = try XCTUnwrap(language.url(forResource: "Localizable", withExtension: "strings"))
            return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
        }

        let english = try catalog(in: .english)
        let chinese = try catalog(in: .simplifiedChinese)
        XCTAssertEqual(Set(english.keys), Set(chinese.keys))
        XCTAssertEqual(AppLanguage.english.text("settings.language"), "Language")
        XCTAssertEqual(AppLanguage.simplifiedChinese.text("settings.language"), "语言")
    }

    func testBothLanguagesTakeTheSameValues() throws {
        func catalog(in language: AppLanguage) throws -> [String: String] {
            let url = try XCTUnwrap(language.url(forResource: "Localizable", withExtension: "strings"))
            return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
        }
        let specifier = try NSRegularExpression(pattern: #"%(?:(\d+)\$)?(@|ld|lu|d|f|s)"#)
        func values(in text: String) -> [Int: String]? {
            let text = text.replacingOccurrences(of: "%%", with: "")
            var result: [Int: String] = [:]
            var next = 1, positional = false, sequential = false
            for match in specifier.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let type = (text as NSString).substring(with: match.range(at: 2))
                if match.range(at: 1).location != NSNotFound {
                    positional = true
                    result[Int((text as NSString).substring(with: match.range(at: 1)))!] = type
                } else {
                    sequential = true
                    result[next] = type
                    next += 1
                }
            }
            return positional && sequential ? nil : result
        }

        let english = try catalog(in: .english)
        let chinese = try catalog(in: .simplifiedChinese)
        for (key, englishText) in english {
            guard let chineseText = chinese[key] else { continue }
            let englishValues = values(in: englishText), chineseValues = values(in: chineseText)
            XCTAssertNotNil(englishValues, "\(key) mixes %@ and %1$@ in English")
            XCTAssertNotNil(chineseValues, "\(key) mixes %@ and %1$@ in Chinese")
            XCTAssertEqual(englishValues, chineseValues, "\(key) takes different values in English and Chinese")
        }
    }

    func testAnExistingMessageCanBeDisplayedInEitherLanguage() {
        let message = AppMessage.localized("avatar.load_pack_failed", [
            .verbatim("My 100% preset"),
            AppMessage("avatar.validation.color")
        ])
        XCTAssertEqual(message.text(in: .english),
                       "Could not load avatar pack “My 100% preset”: Colors must use the #RRGGBB format.")
        XCTAssertEqual(message.text(in: .simplifiedChinese),
                       "有形象包未能加载（My 100% preset）：颜色必须使用 #RRGGBB 格式。")
    }
}
