import XCTest
@testable import WatchU

@MainActor
final class OnboardingTests: XCTestCase {
    private func withLibrary(_ body: (UserDefaults, URL) throws -> Void) rethrows {
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            defaults.removeTestDomain(suite)
            try? FileManager.default.removeItem(at: directory)
        }
        try body(defaults, directory)
    }

    func testFreshInstallSeesTheTourUntilItIsSkippedOrFinished() {
        withLibrary { defaults, directory in
            XCTAssertTrue(OnboardingRecord.isPending(in: defaults, arguments: []))
            _ = AvatarLibrary(store: directory, defaults: defaults)
            XCTAssertTrue(OnboardingRecord.isPending(in: defaults, arguments: []), "Quitting halfway keeps it pending")
            OnboardingRecord.markSeen(in: defaults)
            XCTAssertFalse(OnboardingRecord.isPending(in: defaults, arguments: []))
        }
    }

    func testUpgradingUsersDoNotSeeTheTourOnTheirOwn() {
        withLibrary { defaults, directory in
            _ = AvatarLibrary(store: directory, defaults: defaults)
            XCTAssertFalse(OnboardingRecord.isPending(in: defaults, arguments: []))
            XCTAssertFalse(OnboardingRecord.isPending(in: defaults, arguments: []))
        }
    }

    func testLaunchArgumentShowsTheTourWithoutTouchingTheRecord() {
        withLibrary { defaults, _ in
            XCTAssertTrue(OnboardingRecord.isPending(in: defaults, arguments: [OnboardingRecord.forceArgument]))
            XCTAssertFalse(OnboardingRecord.finish(in: defaults, arguments: [OnboardingRecord.forceArgument]))
            XCTAssertNil(defaults.object(forKey: OnboardingRecord.seenKey), "Finishing a forced tour leaves the record untouched")

            OnboardingRecord.markSeen(in: defaults)
            XCTAssertTrue(OnboardingRecord.isPending(in: defaults, arguments: [OnboardingRecord.forceArgument]))
            XCTAssertFalse(OnboardingRecord.finish(in: defaults, arguments: [OnboardingRecord.forceArgument]))
            XCTAssertTrue(defaults.bool(forKey: OnboardingRecord.seenKey))
        }
    }

    func testFinishReportsFirstCompletionOnlyOnce() {
        withLibrary { defaults, _ in
            XCTAssertTrue(OnboardingRecord.finish(in: defaults, arguments: []))
            XCTAssertTrue(OnboardingRecord.isSeen(in: defaults))
            XCTAssertFalse(OnboardingRecord.finish(in: defaults, arguments: []))
        }
    }

    func testCameraChoiceAppliesOnlyToTheSelectedPreset() {
        withLibrary { defaults, directory in
            defaults.set("camera", forKey: "trackingMode")
            let library = AvatarLibrary(store: directory, defaults: defaults)
            let builtIn = library.selectedAvatar
            let other = library.availableAvatars[1]
            XCTAssertTrue(library.cameraEnabled(for: builtIn))
            library.setCameraEnabled(false)
            XCTAssertEqual(library.selectedAvatar.id, builtIn.id)
            XCTAssertTrue(library.cameraEnabled(for: other))
            let reopened = AvatarLibrary(store: directory, defaults: defaults)
            XCTAssertFalse(reopened.cameraEnabled(for: reopened.selectedAvatar))

            library.select(id: other.id)
            library.createScheme(named: "New")
            XCTAssertFalse(library.cameraEnabled(for: library.selectedAvatar))
            library.setCameraEnabled(true)
            XCTAssertTrue(library.cameraEnabled(for: library.selectedAvatar))
            let reloaded = AvatarLibrary(store: directory, defaults: defaults)
            XCTAssertTrue(reloaded.cameraEnabled(for: reloaded.selectedAvatar))
        }
    }

    func testNewPresetsStartWithTheChosenCameraDefault() {
        withLibrary { defaults, directory in
            let library = AvatarLibrary(store: directory, defaults: defaults)
            let builtIn = library.selectedAvatar
            XCTAssertFalse(library.newSchemesUseCamera, "Off until the user turns it on")
            library.createScheme(named: "Before", type: .sprite)
            let before = library.selectedAvatar.id

            library.newSchemesUseCamera = true
            XCTAssertFalse(library.cameraEnabled(for: library.selectedAvatar), "Existing presets keep theirs")
            XCTAssertFalse(library.cameraEnabled(for: builtIn))
            for type in AvatarType.allCases {
                library.createScheme(named: "New \(type.rawValue)", type: type)
                XCTAssertTrue(library.cameraEnabled(for: library.selectedAvatar), type.rawValue)
            }
            library.duplicateScheme(id: before, in: .english)
            XCTAssertFalse(library.cameraEnabled(for: library.selectedAvatar), "A duplicate keeps its source's choice")

            let reloaded = AvatarLibrary(store: directory, defaults: defaults)
            XCTAssertTrue(reloaded.newSchemesUseCamera)
            reloaded.newSchemesUseCamera = false
            reloaded.createScheme(named: "After", type: .sprite)
            XCTAssertFalse(reloaded.cameraEnabled(for: reloaded.selectedAvatar))
        }
    }

    func testPagesRunInOrder() {
        XCTAssertEqual(OnboardingStep.welcome.next, .interaction)
        XCTAssertNil(OnboardingStep.welcome.previous)
        XCTAssertEqual(OnboardingStep.interaction.previous, .welcome)
        XCTAssertEqual(OnboardingStep.place.previous, .interaction)
        XCTAssertEqual(OnboardingStep.finish.previous, .place)
        XCTAssertTrue(OnboardingStep.finish.isLast)
        XCTAssertFalse(OnboardingStep.place.isLast)
    }
}
