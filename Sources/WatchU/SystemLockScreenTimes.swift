import Foundation
import SystemConfiguration

struct SystemLockScreenTimes: Equatable {
    var screenSaverDelay: TimeInterval?
    var displaySleepDelay: TimeInterval?
    var passwordDelay: PasswordDelay? = nil

    enum PasswordDelay: Equatable {
        case immediately
        case after(TimeInterval)
        case off
    }

    static let unknown = SystemLockScreenTimes(screenSaverDelay: nil, displaySleepDelay: nil)

    var displayTurnsOffFirst: Bool {
        guard let screenSaverDelay, let displaySleepDelay, screenSaverDelay > 0, displaySleepDelay > 0 else { return false }
        return displaySleepDelay <= screenSaverDelay
    }

    var displayNeverTurnsOff: Bool { displaySleepDelay == 0 }

    func warning(in language: AppLanguage) -> String? {
        if displayNeverTurnsOff { return language.text("display_off.never_warning") }
        if displayTurnsOffFirst { return language.text("display_off.warning") }
        return nil
    }

    static func read() -> SystemLockScreenTimes {
        SystemLockScreenTimes(screenSaverDelay: readScreenSaverDelay(), displaySleepDelay: readDisplaySleepDelay(),
                              passwordDelay: readPasswordDelay())
    }

    func passwordDelayNote(in language: AppLanguage) -> String? {
        guard case .after(let seconds) = passwordDelay else { return nil }
        return language.text("saver.step.password_delayed", Self.title(for: seconds, in: language))
    }

    private static func readScreenSaverDelay() -> TimeInterval? {
        let value = CFPreferencesCopyValue("idleTime" as CFString, "com.apple.screensaver" as CFString,
                                          kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        return (value as? NSNumber).map { max(0, $0.doubleValue) }
    }

    private static func readDisplaySleepDelay() -> TimeInterval? {
        guard let store = SCDynamicStoreCreate(nil, "WatchU" as CFString, nil, nil),
              let settings = SCDynamicStoreCopyValue(store, "State:/IOKit/PowerManagement/CurrentSettings" as CFString)
                as? [String: Any],
              let minutes = settings["Display Sleep Timer"] as? NSNumber else { return nil }
        return max(0, minutes.doubleValue) * 60
    }

    private static func readPasswordDelay() -> PasswordDelay? {
        let tool = URL(fileURLWithPath: "/usr/sbin/sysadminctl")
        guard FileManager.default.isExecutableFile(atPath: tool.path) else { return nil }
        let process = Process()
        let pipe = Pipe()
        process.executableURL = tool
        process.arguments = ["-screenLock", "status"]
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return parsePasswordDelay(String(decoding: data, as: UTF8.self))
    }

    static func parsePasswordDelay(_ output: String) -> PasswordDelay? {
        if output.contains("screenLock is off") { return .off }
        if output.contains("screenLock delay is immediate") { return .immediately }
        guard let range = output.range(of: "screenLock delay is ") else { return nil }
        let rest = output[range.upperBound...]
        guard let seconds = Int(rest.prefix { $0.isNumber }), rest.drop(while: { $0.isNumber }).hasPrefix(" second") else {
            return nil
        }
        return seconds <= 0 ? .immediately : .after(TimeInterval(seconds))
    }

    static func title(for delay: TimeInterval?, in language: AppLanguage) -> String {
        guard let delay else { return language.text("lock_screen.unknown") }
        let seconds = Int(delay.rounded())
        if seconds == 0 { return language.text("lock_screen.never") }
        if seconds < 60 { return language.text("lock_screen.seconds", number(seconds, language)) }
        let minutes = seconds / 60
        if minutes == 1 { return language.text("lock_screen.one_minute") }
        if minutes < 60 || minutes % 60 != 0 { return language.text("lock_screen.minutes", number(minutes, language)) }
        let hours = minutes / 60
        return hours == 1 ? language.text("lock_screen.one_hour") : language.text("lock_screen.hours", number(hours, language))
    }

    static func idleValue(_ delay: TimeInterval?, in language: AppLanguage) -> String {
        guard let delay, delay > 0 else { return title(for: delay, in: language) }
        return language.text("display_off.after", title(for: delay, in: language))
    }

    private static func number(_ value: Int, _ language: AppLanguage) -> String {
        value.formatted(.number.locale(language.locale))
    }
}
