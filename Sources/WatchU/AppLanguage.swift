import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    private static let preferenceKey = "watchu.language"

    var locale: Locale { Locale(identifier: rawValue) }

    var nativeName: String {
        switch self {
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }

    static func preferred(defaults: UserDefaults = .standard,
                          preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        if let saved = defaults.string(forKey: preferenceKey), let language = AppLanguage(rawValue: saved) {
            return language
        }
        for identifier in preferredLanguages {
            switch Locale(identifier: identifier).language.languageCode?.identifier {
            case "en": return .english
            case "zh": return .simplifiedChinese
            default: continue
            }
        }
        return .english
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.preferenceKey)
    }

    func text(_ key: String, _ arguments: String...) -> String {
        text(key, arguments: arguments)
    }

    func url(forResource name: String, withExtension fileExtension: String) -> URL? {
        Self.bundles[self]?.url(forResource: name, withExtension: fileExtension)
            ?? Self.bundles[.english]?.url(forResource: name, withExtension: fileExtension)
    }

    #if os(iOS)
    fileprivate func hasText(_ key: String) -> Bool { Self.string(key, in: .english) != nil }
    #endif

    fileprivate func text(_ key: String, arguments: [String]) -> String {
        let format = Self.string(key, in: self) ?? Self.string(key, in: .english) ?? key
        guard !arguments.isEmpty else { return format }
        return String(format: format, locale: locale, arguments: arguments.map { $0 as NSString })
    }

    private static func string(_ key: String, in language: AppLanguage) -> String? {
        guard let bundle = bundles[language] else { return nil }
        let missing = "\u{1}"
        for table in ["Localizable", "Platform"] {
            let text = bundle.localizedString(forKey: key, value: missing, table: table)
            if text != missing { return text }
        }
        return nil
    }

    private static let bundles: [AppLanguage: Bundle] = {
        Dictionary(uniqueKeysWithValues: allCases.compactMap { language in
            let identifier = language.rawValue
            let main = Bundle.main.url(forResource: identifier, withExtension: "lproj")
            #if SWIFT_PACKAGE
            let url = main ?? Bundle.module.url(forResource: identifier, withExtension: "lproj")
                ?? Bundle.module.url(forResource: identifier.lowercased(), withExtension: "lproj")
            #else
            let url = main
            #endif
            guard let url, let bundle = Bundle(url: url) else { return nil }
            return (language, bundle)
        })
    }()
}

enum AppMessage: Equatable, Sendable {
    case localized(String, [AppMessage])
    case verbatim(String)

    init(_ key: String, _ arguments: String...) {
        self = .localized(key, arguments.map(Self.verbatim))
    }

    func text(in language: AppLanguage) -> String {
        switch self {
        case .localized(var key, let arguments):
            #if os(iOS)
            if language.hasText("ios." + key) { key = "ios." + key }
            #endif
            return language.text(key, arguments: arguments.map { $0.text(in: language) })
        case .verbatim(let text):
            return text
        }
    }
}

private struct AppLanguageKey: EnvironmentKey {
    static let defaultValue = AppLanguage.english
}

extension EnvironmentValues {
    var appLanguage: AppLanguage {
        get { self[AppLanguageKey.self] }
        set { self[AppLanguageKey.self] = newValue }
    }
}
