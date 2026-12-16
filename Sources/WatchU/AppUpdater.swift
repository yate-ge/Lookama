import AppKit
import Sparkle

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate
    case available
    case downloading(Double?)
    case ready
    case installing
    case failed(UpdateFailure)
}

enum UpdateFailure: Equatable {
    case check, update

    var messageKey: String { self == .check ? "update.check_failed" : "update.update_failed" }
}

enum UpdateReply { case install, later }

enum UpdateStage { case notDownloaded, downloaded, installing }

@MainActor
protocol UpdateEngine: AnyObject {
    var downloadsAutomatically: Bool { get set }
    func checkForUpdates() -> Bool
}

@MainActor
final class AppUpdater: ObservableObject {
    @Published private(set) var status = UpdateStatus.idle
    @Published var downloadsAutomatically: Bool {
        didSet {
            guard downloadsAutomatically != oldValue else { return }
            engine?.downloadsAutomatically = downloadsAutomatically
        }
    }
    private(set) var isInstalling = false
    var prepareRelaunch: (() -> Void)?
    var retryLater: (@escaping @MainActor () -> Void) -> Void = { work in
        DispatchQueue.main.async { MainActor.assumeIsolated(work) }
    }
    private var engine: UpdateEngine?
    private var pendingReply: ((UpdateReply) -> Void)?
    private var installNow: (() -> Void)?
    private var isUserCheck = false
    private var waitsToCheck = false
    private var expectedLength: UInt64 = 0
    private var receivedLength: UInt64 = 0

    var isAvailable: Bool { engine != nil }

    init(engine: UpdateEngine? = nil) {
        self.engine = engine
        downloadsAutomatically = engine?.downloadsAutomatically ?? false
    }

    func attach(_ engine: UpdateEngine) {
        self.engine = engine
        downloadsAutomatically = engine.downloadsAutomatically
    }

    func check() {
        guard let engine, !isBusy else { return }
        isUserCheck = true
        if !engine.checkForUpdates() {
            waitsToCheck = true
            status = .checking
        }
    }

    func update() {
        switch status {
        case .available:
            isUserCheck = true
            status = .downloading(nil)
            reply(.install)
        case .ready:
            isUserCheck = true
            isInstalling = true
            status = .installing
            if let installNow {
                self.installNow = nil
                installNow()
            } else {
                reply(.install)
            }
        default:
            break
        }
    }

    func installPendingUpdate() -> Bool {
        guard status == .ready else { return false }
        update()
        return true
    }

    func clearResult() {
        switch status {
        case .upToDate, .failed: status = .idle
        default: break
        }
    }

    private var isBusy: Bool {
        switch status {
        case .checking, .downloading, .installing, .available, .ready: return true
        default: return false
        }
    }

    private func reply(_ choice: UpdateReply) {
        let pending = pendingReply
        pendingReply = nil
        pending?(choice)
    }

    func checkStarted() {
        isUserCheck = true
        waitsToCheck = false
        status = .checking
    }

    func found(stage: UpdateStage, userInitiated: Bool, reply: @escaping (UpdateReply) -> Void) {
        isUserCheck = isUserCheck || userInitiated
        pendingReply = reply
        if stage == .installing {
            status = .ready
        } else if downloadsAutomatically {
            status = .downloading(stage == .downloaded ? 1 : nil)
            self.reply(.install)
        } else {
            status = .available
        }
    }

    func notFound() {
        if isUserCheck { status = .upToDate } else if status == .checking { status = .idle }
        isUserCheck = false
    }

    func downloadStarted() {
        expectedLength = 0
        receivedLength = 0
        status = .downloading(nil)
    }

    func downloadExpects(length: UInt64) {
        expectedLength = length
        receivedLength = 0
    }

    func downloadReceived(length: UInt64) {
        receivedLength += length
        guard expectedLength > 0 else { return }
        status = .downloading(min(1, Double(receivedLength) / Double(expectedLength)))
    }

    func extracting() {
        status = .downloading(1)
    }

    func backgroundDownloadStarted() {
        switch status {
        case .idle, .upToDate, .failed: status = .downloading(nil)
        default: break
        }
    }

    func readyToInstall(reply: @escaping (UpdateReply) -> Void) {
        pendingReply = reply
        status = .ready
    }

    func readyOnQuit(install: @escaping () -> Void) {
        installNow = install
        status = .ready
    }

    func installing() {
        isInstalling = true
        status = .installing
    }

    func willRelaunch() {
        isInstalling = true
        status = .installing
        prepareRelaunch?()
    }

    func failed() {
        let during: UpdateFailure = status == .checking ? .check : .update
        let shows = isUserCheck
        pendingReply = nil
        isInstalling = false
        isUserCheck = false
        status = shows ? .failed(during) : .idle
    }

    func sessionEnded(failed: Bool) {
        if waitsToCheck, status == .checking {
            waitsToCheck = false
            retryLater { [weak self] in self?.retryCheck() }
            return
        }
        switch status {
        case .ready where installNow != nil || pendingReply != nil:
            return
        case .installing where !failed:
            return
        case .checking, .downloading, .available, .installing, .ready:
            let during: UpdateFailure = status == .checking ? .check : .update
            status = failed && isUserCheck ? .failed(during) : .idle
        default:
            break
        }
        pendingReply = nil
        installNow = nil
        isInstalling = false
        isUserCheck = false
    }

    private func retryCheck() {
        guard status == .checking, let engine else { return }
        if !engine.checkForUpdates() {
            isUserCheck = false
            status = .idle
        }
    }
}

@MainActor
final class SparkleUpdateEngine: NSObject, UpdateEngine, SPUUserDriver, SPUUpdaterDelegate {
    private weak var owner: AppUpdater?
    private var updater: SPUUpdater?

    static func start(for owner: AppUpdater, bundle: Bundle = .main) {
        guard bundle.bundleURL.pathExtension == "app",
              bundle.object(forInfoDictionaryKey: "SUFeedURL") != nil,
              bundle.object(forInfoDictionaryKey: "SUPublicEDKey") != nil else { return }
        let engine = SparkleUpdateEngine()
        engine.owner = owner
        let updater = SPUUpdater(hostBundle: bundle, applicationBundle: bundle, userDriver: engine, delegate: engine)
        engine.updater = updater
        do {
            try updater.start()
        } catch {
            return
        }
        owner.attach(engine)
        if updater.automaticallyChecksForUpdates { updater.checkForUpdatesInBackground() }
    }

    var downloadsAutomatically: Bool {
        get { (updater?.automaticallyChecksForUpdates ?? false) && (updater?.automaticallyDownloadsUpdates ?? false) }
        set {
            updater?.automaticallyChecksForUpdates = newValue
            updater?.automaticallyDownloadsUpdates = newValue
        }
    }

    func checkForUpdates() -> Bool {
        guard let updater, updater.canCheckForUpdates else { return false }
        updater.checkForUpdates()
        return true
    }

    private func choice(_ reply: UpdateReply) -> SPUUserUpdateChoice {
        reply == .install ? .install : .dismiss
    }

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, automaticUpdateDownloading: NSNumber(value: true), sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        owner?.checkStarted()
    }

    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState,
                         reply: @escaping (SPUUserUpdateChoice) -> Void) {
        let stage: UpdateStage = switch state.stage {
        case .notDownloaded: .notDownloaded
        case .downloaded: .downloaded
        default: .installing
        }
        owner?.found(stage: stage, userInitiated: state.userInitiated) { [weak self] answer in
            reply(self?.choice(answer) ?? .dismiss)
        }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        owner?.notFound()
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        owner?.failed()
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        owner?.downloadStarted()
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        owner?.downloadExpects(length: expectedContentLength)
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        owner?.downloadReceived(length: length)
    }

    func showDownloadDidStartExtractingUpdate() {
        owner?.extracting()
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        owner?.readyToInstall { [weak self] answer in
            reply(self?.choice(answer) ?? .dismiss)
        }
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool,
                              retryTerminatingApplication: @escaping () -> Void) {
        owner?.installing()
        if !applicationTerminated { retryTerminatingApplication() }
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    func showUpdateInFocus() {}

    func dismissUpdateInstallation() {
        owner?.sessionEnded(failed: false)
    }

    nonisolated func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate updateItem: SUAppcastItem) -> Bool {
        false
    }

    nonisolated func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem, with request: NSMutableURLRequest) {
        MainActor.assumeIsolated { owner?.backgroundDownloadStarted() }
    }

    nonisolated func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        let quiet = [SUError.noUpdateError, .installationCanceledError, .installationAuthorizeLaterError]
            .map { Int($0.rawValue) }
        let failed = error.map { !quiet.contains(($0 as NSError).code) } ?? false
        MainActor.assumeIsolated { owner?.sessionEnded(failed: failed) }
    }

    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                             immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        MainActor.assumeIsolated {
            guard let owner else { return false }
            owner.readyOnQuit(install: immediateInstallHandler)
            return true
        }
    }

    nonisolated func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        MainActor.assumeIsolated { owner?.willRelaunch() }
    }
}

enum UpdateRelaunch {
    private static let key = "update.relaunchHidden"
    private static let window: TimeInterval = 600

    static func record(hidden: Bool, defaults: UserDefaults = .standard, now: Date = Date()) {
        if hidden { defaults.set(now.timeIntervalSince1970, forKey: key) } else { defaults.removeObject(forKey: key) }
    }

    static func consumeHidden(defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        guard let recorded = defaults.object(forKey: key) as? Double else { return false }
        defaults.removeObject(forKey: key)
        let elapsed = now.timeIntervalSince1970 - recorded
        return elapsed >= 0 && elapsed < window
    }
}
