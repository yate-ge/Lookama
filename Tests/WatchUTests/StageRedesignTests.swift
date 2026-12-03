import XCTest
@testable import WatchU

@MainActor
final class StageRedesignTests: XCTestCase {
    func testGlowIsOptionalInPacksAndValidated() throws {
        let legacy = Data(##"{"schemaVersion":1,"id":"old","name":"Old","bodyShape":"cercle","bodyColor":"#677498","eyeColor":"#F2EDFF","backgroundColor":"#000000","restExpression":"neutre"}"##.utf8)
        XCTAssertNil(try JSONDecoder().decode(AvatarManifest.self, from: legacy).glow)

        let partial = Data(##"{"schemaVersion":1,"id":"new","name":"New","bodyShape":"cercle","bodyColor":"#677498","eyeColor":"#F2EDFF","backgroundColor":"#000000","restExpression":"neutre","glow":{"brightness":0.5}}"##.utf8)
        let manifest = try JSONDecoder().decode(AvatarManifest.self, from: partial)
        XCTAssertEqual(manifest.glow, AvatarGlow(isEnabled: true, size: 1.3, brightness: 0.5))
        XCTAssertNoThrow(try AvatarPackLoader.validate(manifest))

        let roundTrip = try JSONDecoder().decode(AvatarManifest.self, from: JSONEncoder().encode(manifest))
        XCTAssertEqual(roundTrip, manifest)

        var invalid = manifest
        invalid.glow?.size = 5
        XCTAssertThrowsError(try AvatarPackLoader.validate(invalid))
        invalid.glow = AvatarGlow(isEnabled: false, size: 1.3, brightness: 0)
        XCTAssertThrowsError(try AvatarPackLoader.validate(invalid))
        XCTAssertNotNil(AvatarManifest.default.glow)
    }

    func testResultMessagesReachTheStageAndDismiss() {
        let suite = UserDefaults.testSuite("watchu-stage-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let root = URL(fileURLWithPath: suite + "-store", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = AvatarLibrary(store: root.appendingPathComponent("store"), defaults: defaults)
        XCTAssertNil(library.feedback)

        library.error = AppMessage("avatar.validation.color")
        XCTAssertEqual(library.feedback?.isFailure, true)

        library.dismissFeedback()
        XCTAssertNil(library.feedback)
        XCTAssertNil(library.error)
    }

    func testTimeNoticesAreNotResultMessages() {
        let suite = UserDefaults.testSuite("watchu-stage-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let root = URL(fileURLWithPath: suite + "-store", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = AvatarLibrary(store: root.appendingPathComponent("store"), defaults: defaults)

        library.reportLayoutLimit(.position)
        XCTAssertEqual(library.timeNotice?.textKey, "time.limit.position")
        XCTAssertEqual(library.timeNotice?.avatarID, library.selectedAvatar.id)
        XCTAssertNil(library.feedback)
    }

    func testOverlaysCloseFromTheTopDown() {
        let model = CompanionModel()
        defer { model.stop() }
        XCTAssertFalse(model.dismissTopmost())
        model.showAppearanceConfiguration()
        model.showLibrary()
        model.dialog = .create
        XCTAssertTrue(model.hasModal)
        XCTAssertTrue(model.dismissTopmost())
        XCTAssertNil(model.dialog)
        XCTAssertTrue(model.isShowingLibrary)
        XCTAssertTrue(model.dismissTopmost())
        XCTAssertFalse(model.hasModal)
        XCTAssertTrue(model.isShowingAppearanceConfiguration)
        model.showSettings(.screenSaver)
        XCTAssertEqual(model.settingsPage, .screenSaver)
        XCTAssertTrue(model.dismissTopmost())
        XCTAssertTrue(model.dismissTopmost())
        XCTAssertFalse(model.isShowingAppearanceConfiguration)
        XCTAssertFalse(model.dismissTopmost())
    }

    func testStageStartsStillAndEscapeEndsTheLivePreview() {
        let model = CompanionModel()
        defer { model.stop() }
        XCTAssertFalse(model.isLivePreview)
        model.react()
        XCTAssertTrue(model.isLivePreview)
        XCTAssertTrue(model.dismissTopmost())
        XCTAssertFalse(model.isLivePreview)
        XCTAssertFalse(model.dismissTopmost())

        model.startLivePreview()
        model.showAppearanceConfiguration()
        XCTAssertTrue(model.isShowingAppearanceConfiguration)
        XCTAssertFalse(model.isLivePreview)
        model.startLivePreview()
        XCTAssertTrue(model.isLivePreview)
        XCTAssertFalse(model.isShowingAppearanceConfiguration)
        model.stopLivePreview()

        model.startLivePreview()
        model.refreshActivity()
        XCTAssertFalse(model.isLivePreview)
    }

    func testCameraProblemsAreSeparatedFromWaitingStates() {
        let tracker = CameraTracker(deviceAvailable: { false }, authorizationStatus: { .authorized },
                                    requestPermission: { _ in }, makeEngine: { _ in IdleCamera() })
        XCTAssertNil(tracker.issue)
        tracker.start()
        XCTAssertEqual(tracker.issue, .missing)

        let denied = CameraTracker(deviceAvailable: { true }, authorizationStatus: { .denied },
                                   requestPermission: { _ in }, makeEngine: { _ in IdleCamera() })
        denied.start()
        XCTAssertEqual(denied.issue, .permission)
        denied.stop()
        XCTAssertNil(denied.issue)
    }

    func testCameraProblemOutlivesTheCameraSoTheEditorCanStillNameIt() {
        let tracker = CameraTracker(deviceAvailable: { false }, authorizationStatus: { .authorized },
                                    requestPermission: { _ in }, makeEngine: { _ in IdleCamera() })
        let id = UserDefaults.testSuite("WatchU.CameraIssueTest")
        let defaults = UserDefaults(suiteName: id)!
        let store = URL(fileURLWithPath: id + "-store", isDirectory: true)
        let library = AvatarLibrary(store: store, defaults: defaults)
        let model = CompanionModel(avatars: library, camera: tracker)
        defer {
            model.stop()
            defaults.removeTestDomain(id)
            try? FileManager.default.removeItem(at: store)
        }
        XCTAssertNil(model.cameraIssue)

        model.avatars.setCameraEnabled(true)
        tracker.start()
        XCTAssertEqual(model.cameraIssue, .missing)
        tracker.stop()
        XCTAssertNil(tracker.issue)
        XCTAssertEqual(model.cameraIssue, .missing)
        XCTAssertEqual(model.cameraStatus, AppMessage("camera.not_found"))

        XCTAssertFalse(model.editorScrollsToInteraction)
        model.showAppearanceConfiguration(atInteraction: true)
        XCTAssertTrue(model.isShowingAppearanceConfiguration)
        XCTAssertTrue(model.editorScrollsToInteraction)

        model.avatars.setCameraEnabled(false)
        XCTAssertNil(model.cameraIssue)
    }
}

final class IdleCamera: CameraCaptureBackend {
    func start(id: UUID) {}
    func stop() {}
}
