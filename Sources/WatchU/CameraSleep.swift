import Foundation

@MainActor
final class CameraSleepSettings: ObservableObject {
    static let presets = [1, 5, 10, 20, 30, 60]
    static let minutesRange = 1...1440
    private static let enabledKey = "watchu.cameraSleep.enabled"
    private static let minutesKey = "watchu.cameraSleep.minutes"
    private static let customKey = "watchu.cameraSleep.custom"

    private let defaults: UserDefaults
    @Published var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Self.enabledKey) }
    }
    @Published var isCustom: Bool {
        didSet { defaults.set(isCustom, forKey: Self.customKey) }
    }
    @Published var minutes: Int {
        didSet {
            let valid = min(max(minutes, Self.minutesRange.lowerBound), Self.minutesRange.upperBound)
            if valid != minutes { minutes = valid }
            defaults.set(valid, forKey: Self.minutesKey)
        }
    }

    var delay: TimeInterval? { isEnabled ? TimeInterval(minutes * 60) : nil }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
        let saved = defaults.integer(forKey: Self.minutesKey)
        minutes = Self.minutesRange.contains(saved) ? saved : 10
        isCustom = defaults.bool(forKey: Self.customKey)
    }

    static func title(minutes: Int, in language: AppLanguage) -> String {
        switch minutes {
        case 1: language.text("camera.sleep.one_minute")
        case 60: language.text("camera.sleep.one_hour")
        default: language.text("camera.sleep.minutes", minutes.formatted(.number.locale(language.locale)))
        }
    }
}
