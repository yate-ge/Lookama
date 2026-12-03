import AppKit
import ServiceManagement

enum WindowCloseBehavior: String, CaseIterable {
    case hide, quit

    var titleKey: String { self == .hide ? "background.close.hide" : "background.close.quit" }
}

enum QuitRequest {
    private static let sessionEndReasons: Set<FourCharCode> = Set(
        ["logo", "rlgo", "rrst", "rsdn", "rest", "shut"].map { code in
            code.utf8.reduce(0) { $0 << 8 | FourCharCode($1) }
        })

    static func isSystemInitiated(reason: FourCharCode?) -> Bool {
        reason.map(sessionEndReasons.contains) ?? false
    }

    static var currentReason: FourCharCode? {
        let whyKeyword = "why?".utf8.reduce(0) { $0 << 8 | AEKeyword($1) }
        return NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: whyKeyword)?.typeCodeValue
    }

    static func messageKey(isScreenSaver: Bool) -> String {
        isScreenSaver ? "background.quit.message_saver" : "background.quit.message"
    }
}

@MainActor
final class BackgroundSettings: ObservableObject {
    private static let closeBehaviorKey = "watchu.windowCloseBehavior"
    private static let hintShownKey = "watchu.backgroundHintShown"
    private let defaults: UserDefaults
    private let loginItem = SMAppService.mainApp

    @Published var closeBehavior: WindowCloseBehavior {
        didSet { defaults.set(closeBehavior.rawValue, forKey: Self.closeBehaviorKey) }
    }
    @Published private(set) var loginStatus: SMAppService.Status = .notFound
    @Published private(set) var loginError: AppMessage?

    var canRegisterLoginItem: Bool { Bundle.main.bundleURL.pathExtension == "app" }
    var startsAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        closeBehavior = defaults.string(forKey: Self.closeBehaviorKey).flatMap(WindowCloseBehavior.init) ?? .hide
    }

    func takeBackgroundHint() -> Bool {
        guard !defaults.bool(forKey: Self.hintShownKey) else { return false }
        defaults.set(true, forKey: Self.hintShownKey)
        return true
    }

    static var launchedAtLogin: Bool {
        func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
        guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == code("oapp") else { return false }
        return event.paramDescriptor(forKeyword: code("prdt"))?.enumCodeValue == code("lgit")
    }

    func refreshLoginStatus() {
        guard canRegisterLoginItem else { return }
        loginStatus = loginItem.status
    }

    func setStartsAtLogin(_ enabled: Bool) {
        refreshLoginStatus()
        loginError = nil
        guard canRegisterLoginItem, enabled != startsAtLogin else { return }

        do {
            if enabled { try loginItem.register() }
            else { try loginItem.unregister() }
        } catch {
            refreshLoginStatus()
            if startsAtLogin != enabled {
                loginError = AppMessage(enabled ? "background.login_enable_failed" : "background.login_disable_failed",
                                        error.localizedDescription)
            }
        }
        refreshLoginStatus()
    }

    func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }
}
