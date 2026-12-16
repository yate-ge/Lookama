import AppKit
import SwiftUI
import XCTest
@testable import WatchU

@MainActor
private final class FakeEngine: UpdateEngine {
    var downloadsAutomatically: Bool
    var checks = 0
    var canCheck = true

    init(downloadsAutomatically: Bool) { self.downloadsAutomatically = downloadsAutomatically }

    func checkForUpdates() -> Bool {
        guard canCheck else { return false }
        checks += 1
        return true
    }
}

@MainActor
final class AppUpdaterTests: XCTestCase {
    private func updater(automatic: Bool) -> (AppUpdater, FakeEngine) {
        let engine = FakeEngine(downloadsAutomatically: automatic)
        return (AppUpdater(engine: engine), engine)
    }

    func testWithoutEngineNothingIsOffered() {
        let updater = AppUpdater()
        XCTAssertFalse(updater.isAvailable)
        updater.check()
        XCTAssertEqual(updater.status, .idle)
    }

    func testSettingTheToggleReachesTheEngine() {
        let (updater, engine) = updater(automatic: true)
        XCTAssertTrue(updater.downloadsAutomatically)
        updater.downloadsAutomatically = false
        XCTAssertFalse(engine.downloadsAutomatically)
    }

    func testManualCheckFindsNothing() {
        let (updater, engine) = updater(automatic: true)
        updater.check()
        XCTAssertEqual(engine.checks, 1)
        updater.checkStarted()
        XCTAssertEqual(updater.status, .checking)
        updater.notFound()
        XCTAssertEqual(updater.status, .upToDate)
        updater.clearResult()
        XCTAssertEqual(updater.status, .idle)
    }

    func testBackgroundCheckFindingNothingStaysQuiet() {
        let (updater, _) = updater(automatic: true)
        updater.notFound()
        XCTAssertEqual(updater.status, .idle)
    }

    func testBackgroundDownloadOffersUpdateThenInstallsOnClick() {
        let (updater, _) = updater(automatic: true)
        var installs = 0
        updater.backgroundDownloadStarted()
        XCTAssertEqual(updater.status, .downloading(nil))
        updater.readyOnQuit { installs += 1 }
        XCTAssertEqual(updater.status, .ready)
        XCTAssertFalse(updater.isInstalling)
        updater.update()
        XCTAssertEqual(installs, 1)
        XCTAssertEqual(updater.status, .installing)
        XCTAssertTrue(updater.isInstalling)
    }

    func testAutomaticModeDownloadsWhatAManualCheckFinds() {
        let (updater, _) = updater(automatic: true)
        var replies: [UpdateReply] = []
        updater.checkStarted()
        updater.found(stage: .notDownloaded, userInitiated: true) { replies.append($0) }
        XCTAssertEqual(replies, [.install])
        XCTAssertEqual(updater.status, .downloading(nil))
    }

    func testManualModeWaitsForASecondClickAfterDownloading() {
        let (updater, _) = updater(automatic: false)
        var replies: [UpdateReply] = []
        updater.checkStarted()
        updater.found(stage: .notDownloaded, userInitiated: true) { replies.append($0) }
        XCTAssertEqual(updater.status, .available)
        XCTAssertTrue(replies.isEmpty)

        updater.update()
        XCTAssertEqual(replies, [.install])
        updater.downloadStarted()
        updater.downloadExpects(length: 200)
        updater.downloadReceived(length: 50)
        XCTAssertEqual(updater.status, .downloading(0.25))
        updater.downloadReceived(length: 400)
        XCTAssertEqual(updater.status, .downloading(1))
        updater.extracting()

        updater.readyToInstall { replies.append($0) }
        XCTAssertEqual(updater.status, .ready)
        XCTAssertEqual(replies, [.install])
        XCTAssertFalse(updater.isInstalling)

        updater.update()
        XCTAssertEqual(replies, [.install, .install])
        XCTAssertEqual(updater.status, .installing)
        XCTAssertTrue(updater.isInstalling)
    }

    func testAlreadyDownloadedUpdateIsReady() {
        let (updater, _) = updater(automatic: false)
        updater.found(stage: .installing, userInitiated: false) { _ in }
        XCTAssertEqual(updater.status, .ready)
    }

    func testDownloadedButNotExtractedNeedsOnlyOneClick() {
        let (updater, _) = updater(automatic: false)
        var replies: [UpdateReply] = []
        updater.found(stage: .downloaded, userInitiated: false) { replies.append($0) }
        XCTAssertEqual(updater.status, .available)
        updater.update()
        XCTAssertEqual(replies, [.install])
        XCTAssertFalse(updater.isInstalling)
        updater.readyToInstall { replies.append($0) }
        updater.update()
        XCTAssertEqual(replies, [.install, .install])
        XCTAssertTrue(updater.isInstalling)
    }

    func testAutomaticModeExtractsADownloadedUpdateRightAway() {
        let (updater, _) = updater(automatic: true)
        var replies: [UpdateReply] = []
        updater.found(stage: .downloaded, userInitiated: false) { replies.append($0) }
        XCTAssertEqual(replies, [.install])
        XCTAssertFalse(updater.isInstalling)
    }

    func testChecksAreIgnoredWhileBusy() {
        let (updater, engine) = updater(automatic: true)
        updater.check()
        updater.checkStarted()
        updater.check()
        XCTAssertEqual(engine.checks, 1)
        updater.notFound()
        updater.backgroundDownloadStarted()
        updater.check()
        XCTAssertEqual(engine.checks, 1)
    }

    func testFailures() {
        let (updater, _) = updater(automatic: false)
        updater.check()
        updater.checkStarted()
        updater.failed()
        XCTAssertEqual(updater.status, .failed(.check))
        updater.clearResult()

        updater.check()
        updater.checkStarted()
        updater.found(stage: .notDownloaded, userInitiated: true) { _ in }
        updater.update()
        updater.failed()
        XCTAssertEqual(updater.status, .failed(.update))
        XCTAssertFalse(updater.isInstalling)
    }

    func testSilentFailuresStayQuiet() {
        let (updater, engine) = updater(automatic: true)
        updater.backgroundDownloadStarted()
        updater.sessionEnded(failed: true)
        XCTAssertEqual(updater.status, .idle)
        updater.failed()
        XCTAssertEqual(updater.status, .idle)
        updater.check()
        XCTAssertEqual(engine.checks, 1)
        updater.checkStarted()
        updater.failed()
        XCTAssertEqual(updater.status, .failed(.check))
    }

    func testEndedSessionKeepsAnUpdateWaitingToInstall() {
        let (updater, _) = updater(automatic: true)
        updater.backgroundDownloadStarted()
        updater.readyOnQuit {}
        updater.sessionEnded(failed: false)
        XCTAssertEqual(updater.status, .ready)
    }

    func testFailedInstallReturnsControl() {
        let (updater, _) = updater(automatic: true)
        updater.readyOnQuit {}
        updater.update()
        XCTAssertTrue(updater.isInstalling)
        updater.sessionEnded(failed: false)
        XCTAssertTrue(updater.isInstalling)
        updater.sessionEnded(failed: true)
        XCTAssertEqual(updater.status, .failed(.update))
        XCTAssertFalse(updater.isInstalling)
    }

    func testReadyWithNothingToInstallClears() {
        let (updater, _) = updater(automatic: false)
        updater.found(stage: .installing, userInitiated: false) { _ in }
        updater.update()
        updater.sessionEnded(failed: true)
        XCTAssertEqual(updater.status, .failed(.update))
    }

    func testCheckDuringBackgroundSessionWaitsForIt() {
        let (updater, engine) = updater(automatic: true)
        var later: [@MainActor () -> Void] = []
        updater.retryLater = { later.append($0) }
        engine.canCheck = false
        updater.check()
        XCTAssertEqual(updater.status, .checking)
        XCTAssertEqual(engine.checks, 0)
        updater.backgroundDownloadStarted()
        XCTAssertEqual(updater.status, .checking)
        engine.canCheck = true
        updater.sessionEnded(failed: false)
        XCTAssertEqual(later.count, 1)
        later.forEach { $0() }
        XCTAssertEqual(engine.checks, 1)
        updater.checkStarted()
        updater.notFound()
        XCTAssertEqual(updater.status, .upToDate)
    }

    func testWaitingCheckGivesWayToAReadyUpdate() {
        let (updater, engine) = updater(automatic: true)
        updater.retryLater = { _ in XCTFail("no retry once an update is ready") }
        engine.canCheck = false
        updater.check()
        updater.readyOnQuit {}
        updater.sessionEnded(failed: false)
        XCTAssertEqual(updater.status, .ready)
    }

    func testWaitingCheckGivesUpQuietly() {
        let (updater, engine) = updater(automatic: true)
        var later: [@MainActor () -> Void] = []
        updater.retryLater = { later.append($0) }
        engine.canCheck = false
        updater.check()
        updater.sessionEnded(failed: false)
        later.forEach { $0() }
        XCTAssertEqual(updater.status, .idle)
    }

    func testErasingDataInstallsAPendingUpdate() {
        let (updater, _) = updater(automatic: true)
        XCTAssertFalse(updater.installPendingUpdate())
        var installs = 0
        updater.readyOnQuit { installs += 1 }
        XCTAssertTrue(updater.installPendingUpdate())
        XCTAssertEqual(installs, 1)
    }

    func testRelaunchRestoresWindowVisibility() throws {
        let suite = UserDefaults.testSuite("WatchU.UpdateRelaunch")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removeTestDomain(suite) }
        let now = Date(timeIntervalSince1970: 1_000_000)

        XCTAssertFalse(UpdateRelaunch.consumeHidden(defaults: defaults, now: now))
        UpdateRelaunch.record(hidden: true, defaults: defaults, now: now)
        XCTAssertTrue(UpdateRelaunch.consumeHidden(defaults: defaults, now: now.addingTimeInterval(20)))
        XCTAssertFalse(UpdateRelaunch.consumeHidden(defaults: defaults, now: now.addingTimeInterval(21)))

        UpdateRelaunch.record(hidden: true, defaults: defaults, now: now)
        XCTAssertFalse(UpdateRelaunch.consumeHidden(defaults: defaults, now: now.addingTimeInterval(3600)))

        UpdateRelaunch.record(hidden: true, defaults: defaults, now: now)
        UpdateRelaunch.record(hidden: false, defaults: defaults, now: now)
        XCTAssertFalse(UpdateRelaunch.consumeHidden(defaults: defaults, now: now))
    }

    func testRelaunchHookRunsBeforeRestart() {
        let (updater, _) = updater(automatic: true)
        var prepared = 0
        updater.prepareRelaunch = { prepared += 1 }
        updater.willRelaunch()
        XCTAssertEqual(prepared, 1)
        XCTAssertTrue(updater.isInstalling)
    }

    func testUpdateSheet() throws {
        guard let folder = ProcessInfo.processInfo.environment["WATCHU_UPDATE_SHEET"] else {
            throw XCTSkip("Set WATCHU_UPDATE_SHEET to a folder to draw the update states.")
        }
        let id = UserDefaults.testSuite("WatchU.UpdateSheet")
        let defaults = UserDefaults(suiteName: id)!
        let store = URL(fileURLWithPath: id + "-store", isDirectory: true)
        let library = AvatarLibrary(store: store, defaults: defaults)
        let tracker = CameraTracker(deviceAvailable: { false }, authorizationStatus: { .authorized },
                                    requestPermission: { _ in }, makeEngine: { _ in IdleCamera() })
        let model = CompanionModel(avatars: library, camera: tracker)
        let saverRoot = URL(fileURLWithPath: id + "-savers", isDirectory: true)
        let systemSaver = SystemScreenSaverController(installDirectory: saverRoot, bundledSaver: nil)
        let background = BackgroundSettings(defaults: defaults)
        defer {
            model.stop()
            defaults.removeTestDomain(id)
            try? FileManager.default.removeItem(at: store)
            try? FileManager.default.removeItem(at: saverRoot)
        }
        model.settingsPage = .about

        let states: [(String, (AppUpdater) -> Void)] = [
            ("1-idle", { _ in }),
            ("2-checking", { $0.check(); $0.checkStarted() }),
            ("3-up-to-date", { $0.check(); $0.checkStarted(); $0.notFound() }),
            ("4-available", { $0.check(); $0.checkStarted(); $0.found(stage: .notDownloaded, userInitiated: true) { _ in } }),
            ("5-downloading", { $0.downloadStarted(); $0.downloadExpects(length: 100); $0.downloadReceived(length: 42) }),
            ("6-ready", { $0.readyOnQuit {} }),
            ("7-check-failed", { $0.check(); $0.checkStarted(); $0.failed() }),
            ("8-update-failed", { $0.check(); $0.checkStarted(); $0.found(stage: .notDownloaded, userInitiated: true) { _ in }
                $0.update(); $0.failed() })
        ]
        for language in AppLanguage.allCases {
            model.language = language
            for (name, apply) in states {
                let updater = AppUpdater(engine: FakeEngine(downloadsAutomatically: !name.hasPrefix("4")))
                apply(updater)
                let settings = AppSettingsView(model: model, screenSaver: model.screenSaver, backgroundSettings: background,
                                               systemScreenSaver: systemSaver, avatars: library, updater: updater,
                                               startScreenSaver: {})
                try render(settings, size: CompanionWindowLayout.settingsSize, language: language,
                           to: "\(folder)/about-\(name)-\(language.rawValue).png")
            }
            let ready = AppUpdater(engine: FakeEngine(downloadsAutomatically: true))
            ready.readyOnQuit {}
            let panel = StatusPanelView(model: model, avatars: library, systemScreenSaver: systemSaver,
                                        shortcut: model.screenSaverShortcut, updater: ready, perform: { _ in })
            try render(panel, size: CGSize(width: 292, height: 560), language: language,
                       to: "\(folder)/panel-ready-\(language.rawValue).png")
        }
    }

    private func render(_ view: some View, size: CGSize, language: AppLanguage, to path: String) throws {
        let host = NSHostingView(rootView: view
            .environment(\.appLanguage, language)
            .environment(\.colorScheme, .dark)
            .frame(width: size.width, height: size.height, alignment: .top)
            .background(Color(red: 0.11, green: 0.11, blue: 0.12)))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: path))
    }
}
