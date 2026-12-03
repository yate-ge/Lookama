import AppKit

@MainActor
final class SystemScreenSaverController: ObservableObject {
    @Published private(set) var error: AppMessage?
    private let installDirectory: URL
    private let bundledSaver: URL?
    private let launchEngine: Launcher
    private let files = FileManager.default
    private var installedSaver: URL {
        installDirectory.appendingPathComponent(SystemScreenSaverSelection.moduleName, isDirectory: true)
    }
    private var legacySaver: URL {
        installDirectory.appendingPathComponent(SystemScreenSaverSelection.legacyModuleName, isDirectory: true)
    }
    private var hasLegacyModule: Bool {
        Bundle(url: legacySaver)?.bundleIdentifier == SystemScreenSaverSnapshot.bundleIdentifier
    }

    @Published private(set) var installed = false
    @Published private(set) var selection = SystemScreenSaverSelection.unknown
    private let readSelection: @MainActor () -> SystemScreenSaverSelection
    @Published private(set) var lockScreenTimes = SystemLockScreenTimes.unknown
    private let readLockScreenTimes: @MainActor () -> SystemLockScreenTimes

    var setupState: SystemScreenSaverSetupState {
        if !installed { return .notInstalled }
        if selection == .notChosen { return .notChosen }
        return .ready(confirmed: selection == .chosen)
    }

    var isInstalled: Bool {
        Bundle(url: installedSaver)?.bundleIdentifier == SystemScreenSaverSnapshot.bundleIdentifier
    }

    var hasBundledModule: Bool {
        bundledSaver.flatMap { Bundle(url: $0) }?.bundleIdentifier == SystemScreenSaverSnapshot.bundleIdentifier
    }

    func refresh() {
        let current = isInstalled
        if installed != current { installed = current }
        let chosen = current ? readSelection() : .notChosen
        if selection != chosen { selection = chosen }
        let times = readLockScreenTimes()
        if lockScreenTimes != times { lockScreenTimes = times }
    }

    func installModule(snapshot: SystemScreenSaverSnapshot) {
        error = nil
        do {
            try install(snapshot: snapshot)
        } catch let failure as InstallationError {
            error = failure.message
        } catch {
            self.error = AppMessage("system_saver.install_failed", error.localizedDescription)
        }
        refresh()
    }

    func updateInstalledModule(snapshot: SystemScreenSaverSnapshot) {
        refresh()
        guard isInstalled || hasLegacyModule, hasBundledModule else { return }
        do {
            try install(snapshot: snapshot)
        } catch let failure as InstallationError {
            error = failure.message
        } catch {
            self.error = AppMessage("system_saver.update_failed", error.localizedDescription)
        }
        refresh()
    }

    typealias Launcher = @MainActor (_ completion: @escaping @MainActor (Error?) -> Void) -> Void

    init(installDirectory: URL = SystemScreenSaverSnapshot.userScreenSaversDirectory,
         bundledSaver: URL? = Bundle.main.builtInPlugInsURL?.appendingPathComponent(SystemScreenSaverSelection.moduleName,
                                                                                     isDirectory: true),
         launchEngine: @escaping Launcher = SystemScreenSaverController.launchSystemEngine,
         readSelection: @escaping @MainActor () -> SystemScreenSaverSelection = { SystemScreenSaverSelection.read() },
         readLockScreenTimes: @escaping @MainActor () -> SystemLockScreenTimes = { SystemLockScreenTimes.read() }) {
        self.installDirectory = installDirectory
        self.bundledSaver = bundledSaver
        self.launchEngine = launchEngine
        self.readSelection = readSelection
        self.readLockScreenTimes = readLockScreenTimes
    }

    @discardableResult
    func start(snapshot: SystemScreenSaverSnapshot, onFailure: @escaping @MainActor (AppMessage) -> Void) -> Bool {
        guard isInstalled else { return false }
        error = nil
        do {
            try install(snapshot: snapshot)
        } catch {
            self.error = AppMessage("system_saver.sync_failed", error.localizedDescription)
        }
        launchEngine { [weak self] failure in
            guard let failure else { return }
            let message = AppMessage("system_saver.start_failed", failure.localizedDescription)
            self?.error = message
            onFailure(message)
        }
        return true
    }

    private static func launchSystemEngine(completion: @escaping @MainActor (Error?) -> Void) {
        let engine = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app", isDirectory: true)
        NSWorkspace.shared.openApplication(at: engine, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            Task { @MainActor in completion(error) }
        }
    }

    func installAndOpenSettings(snapshot: SystemScreenSaverSnapshot) {
        error = nil
        do {
            try install(snapshot: snapshot)
            refresh()
            openSettings()
        } catch let failure as InstallationError {
            error = failure.message
        } catch {
            self.error = AppMessage("system_saver.install_failed", error.localizedDescription)
        }
    }

    func syncAppearance(_ snapshot: SystemScreenSaverSnapshot) {
        guard isInstalled else { return }
        do {
            try snapshot.write(in: installDirectory)
            if case .localized("system_saver.sync_failed", _) = error { error = nil }
        } catch {
            self.error = AppMessage("system_saver.sync_failed", error.localizedDescription)
        }
    }

    func openSettings() {
        let pane: String
        if #available(macOS 26, *) { pane = "com.apple.Wallpaper-Settings.extension" }
        else { pane = "com.apple.ScreenSaver-Settings.extension" }
        open(pane: pane, failure: "system_saver.open_settings_failed")
    }

    func openLockScreenSettings() {
        error = nil
        open(pane: "com.apple.Lock-Screen-Settings.extension", failure: "system_saver.open_lock_settings_failed")
    }

    private func open(pane: String, failure: String) {
        guard let url = URL(string: "x-apple.systempreferences:\(pane)"),
              NSWorkspace.shared.open(url) else {
            error = AppMessage(failure)
            return
        }
    }

    func install(snapshot: SystemScreenSaverSnapshot) throws {
        try installModule()
        try snapshot.write(in: installDirectory)
    }

    private func installModule() throws {
        guard let bundledSaver,
              let source = Bundle(url: bundledSaver),
              source.bundleIdentifier == SystemScreenSaverSnapshot.bundleIdentifier,
              let sourceExecutable = source.executableURL else { throw InstallationError.missingBundle }

        let installed = isInstalled
        if files.fileExists(atPath: installedSaver.path), !installed { throw InstallationError.nameInUse }
        if installed,
           let installedExecutable = Bundle(url: installedSaver)?.executableURL,
           files.contentsEqual(atPath: sourceExecutable.path, andPath: installedExecutable.path),
           files.contentsEqual(atPath: bundledSaver.appendingPathComponent("Contents/Info.plist").path,
                               andPath: installedSaver.appendingPathComponent("Contents/Info.plist").path) {
            removeLegacyModule()
            return
        }

        try files.createDirectory(at: installDirectory, withIntermediateDirectories: true)
        let staging = installDirectory.appendingPathComponent(".watchu-install-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        let candidate = staging.appendingPathComponent(SystemScreenSaverSelection.moduleName, isDirectory: true)
        try files.copyItem(at: bundledSaver, to: candidate)
        if installed {
            _ = try files.replaceItemAt(installedSaver, withItemAt: candidate, options: .usingNewMetadataOnly)
        } else {
            try files.moveItem(at: candidate, to: installedSaver)
        }
        removeLegacyModule()
    }

    private func removeLegacyModule() {
        guard hasLegacyModule else { return }
        try? files.removeItem(at: legacySaver)
    }

    private enum InstallationError: Error {
        case missingBundle
        case nameInUse

        var message: AppMessage {
            switch self {
            case .missingBundle: AppMessage("system_saver.missing_bundle")
            case .nameInUse: AppMessage("system_saver.name_in_use")
            }
        }
    }
}

enum SystemScreenSaverSetupState: Equatable {
    case notInstalled
    case notChosen
    case ready(confirmed: Bool)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}
