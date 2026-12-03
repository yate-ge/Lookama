import XCTest
@testable import WatchU

@MainActor
final class BuiltInSchemeTests: XCTestCase {
    private func withStore(_ body: (UserDefaults, URL) throws -> Void) rethrows {
        let suite = UserDefaults.testSuite("watchu-built-in-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let store = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: store) }
        try body(defaults, store)
    }

    private let all = ["pudding", "blueberry", "donut", "soda", "mango", "mochi"]
    private func ids(_ library: AvatarLibrary) -> [String] { library.availableAvatars.map(\.id) }

    func testAnEditIsSavedInPlaceAndKept() {
        withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.select(id: "blueberry")
            library.customize { $0.bodyColor = "#E8483F" }
            XCTAssertEqual(ids(library), all)

            let reopened = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertNil(reopened.error)
            XCTAssertEqual(ids(reopened), all)
            XCTAssertEqual(reopened.selectedAvatar.id, "blueberry")
            XCTAssertEqual(reopened.selectedAvatar.manifest.bodyColor, "#E8483F")
            XCTAssertEqual(reopened.selectedAvatar.displayName(in: .simplifiedChinese), "蓝莓")
            reopened.customize { $0.bodyColor = "#7187C9" }
            XCTAssertEqual(AvatarLibrary(store: store, defaults: defaults).selectedAvatar.manifest.bodyColor, "#7187C9")
        }
    }

    func testARenameIsKeptInBothLanguages() {
        withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.renameScheme(id: "mochi", to: "Rock")
            XCTAssertEqual(library.selectedAvatar.id, "pudding", "renaming does not select")
            let reopened = AvatarLibrary(store: store, defaults: defaults)
            let pebble = reopened.availableAvatars.first { $0.id == "mochi" }
            for language in AppLanguage.allCases { XCTAssertEqual(pebble?.displayName(in: language), "Rock") }
        }
    }

    func testSavingTheShownNameKeepsItLocalized() {
        withStore { defaults, store in
            for language in AppLanguage.allCases {
                language.save(to: defaults)
                let library = AvatarLibrary(store: store, defaults: defaults)
                let shown = library.availableAvatars[1].displayName(in: language)
                library.renameScheme(id: "blueberry", to: shown)
                XCTAssertEqual(library.availableAvatars[1].nameKey, "avatar.built_in.blueberry")
            }
        }
    }

    func testADeletedSchemeStaysDeleted() {
        withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.select(id: "blueberry")
            library.customize { $0.bodyColor = "#E8483F" }
            let folder = library.selectedAvatar.directory
            library.deleteScheme(id: "blueberry")
            library.deleteScheme(id: "pudding")
            XCTAssertNil(library.error)
            XCTAssertEqual(ids(library), ["donut", "soda", "mango", "mochi"])
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: Avatar.bundledDirectory.path), "the app's own files stay")

            let reopened = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertEqual(ids(reopened), ["donut", "soda", "mango", "mochi"])
            XCTAssertEqual(reopened.selectedAvatar.id, "donut")
        }
    }

    private func emptyLibrary(_ store: URL, _ defaults: UserDefaults) -> AvatarLibrary {
        let library = AvatarLibrary(store: store, defaults: defaults)
        for id in ids(library) { library.deleteScheme(id: id) }
        return library
    }

    func testEverySchemeCanBeDeletedAndNoneComesBack() {
        withStore { defaults, store in
            let library = emptyLibrary(store, defaults)
            XCTAssertNil(library.error)
            for library in [library, AvatarLibrary(store: store, defaults: defaults)] {
                XCTAssertEqual(ids(library), [])
                XCTAssertFalse(library.hasScheme)
                XCTAssertEqual(library.selectedAvatar, .blank)
                XCTAssertFalse(library.cameraEnabled(for: library.selectedAvatar))
                XCTAssertEqual(library.systemScreenSaverSnapshot().isBlank, true)
            }
            XCTAssertFalse(OnboardingRecord.isPending(in: defaults), "no presets is not a fresh install")
        }
    }

    func testNothingIsEditedOrSavedWithoutASchemeToEdit() throws {
        try withStore { defaults, store in
            let library = emptyLibrary(store, defaults)
            let display = ScreenSaverDisplay(id: "d", name: "d", size: CGSize(width: 1600, height: 900),
                                             pixelSize: CGSize(width: 1600, height: 900))
            library.customize { $0.bodyColor = "#E8483F" }
            library.switchType(to: .twoEyes)
            library.setCameraEnabled(true)
            library.setShowsTime(true, on: display)
            library.setShowsDate(true, on: display)
            library.editPlacement(on: display) { $0.scale = 0.5 }
            library.rememberLayout(for: library.selectedAvatar, on: display)
            library.duplicateScheme(id: library.selectedAvatar.id, in: .english)
            library.deleteScheme(id: library.selectedAvatar.id)
            XCTAssertEqual(library.selectedAvatar, .blank)
            XCTAssertEqual(ids(library), [])
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.path), [])
            let layouts = defaults.data(forKey: "watchu.avatarDisplayLayouts").map { String(decoding: $0, as: UTF8.self) } ?? ""
            XCTAssertFalse(layouts.contains("none"))
        }
    }

    func testANewSchemeIsSelectedAndStartsAfresh() {
        for type in AvatarType.allCases {
            withStore { defaults, store in
                let library = emptyLibrary(store, defaults)
                library.createScheme(named: "Mine", type: type)
                XCTAssertNil(library.error)
                XCTAssertTrue(library.hasScheme)
                XCTAssertEqual(library.selectedAvatar.name, "Mine")
                XCTAssertEqual(library.selectedAvatar.manifest.avatarType, type)
                XCTAssertNil(library.systemScreenSaverSnapshot().isBlank)
                let reopened = AvatarLibrary(store: store, defaults: defaults)
                XCTAssertEqual(reopened.availableAvatars.map(\.name), ["Mine"])
                XCTAssertEqual(reopened.selectedAvatar.name, "Mine")
            }
        }
    }

    func testTheScreenSaverReadsThatThereIsNoScheme() throws {
        try withStore { defaults, store in
            try emptyLibrary(store, defaults).systemScreenSaverSnapshot().write(in: store)
            XCTAssertEqual(SystemScreenSaverSnapshot.read(in: store)?.isBlank, true)
        }
    }

    func testTheStageStopsWhenTheLastSchemeGoes() {
        withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            let model = CompanionModel(avatars: library)
            model.showAppearanceConfiguration()
            XCTAssertTrue(model.isShowingAppearanceConfiguration)
            for id in ids(library) { library.deleteScheme(id: id) }
            XCTAssertFalse(model.isShowingAppearanceConfiguration)
            model.showAppearanceConfiguration()
            model.startLivePreview()
            XCTAssertFalse(model.isShowingAppearanceConfiguration)
            XCTAssertFalse(model.isLivePreview)
        }
    }

    func testNothingIsMadeUpWhenTheOnlySchemeCannotBeRead() throws {
        try withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.createScheme(named: "Mine")
            for id in all { library.deleteScheme(id: id) }
            try Data("x".utf8).write(to: library.selectedAvatar.directory.appendingPathComponent("manifest.json"))
            let reopened = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertNotNil(reopened.error)
            XCTAssertFalse(reopened.hasScheme)
        }
    }

    func testACameraChoiceMadeBeforeIsKept() {
        withStore { defaults, store in
            defaults.set("bloub", forKey: "watchu.selectedAvatar")
            defaults.set(["bloub": true], forKey: "watchu.builtInCameraChoices")
            let library = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertTrue(library.cameraEnabled(for: library.selectedAvatar))
            library.customize { $0.bodyColor = "#E8483F" }
            XCTAssertTrue(library.cameraEnabled(for: library.selectedAvatar))
            library.setCameraEnabled(false)
            let reopened = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertFalse(reopened.cameraEnabled(for: reopened.selectedAvatar))
        }
    }

    func testErasingBringsThemBack() throws {
        try withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.renameScheme(id: "blueberry", to: "Mine")
            library.deleteScheme(id: "pudding")
            AppDataReset.eraseSettings(in: defaults, domain: nil)
            try AppDataReset.eraseFolder(store)
            let fresh = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertEqual(ids(fresh), all)
            XCTAssertEqual(fresh.availableAvatars[1].nameKey, "avatar.built_in.blueberry")
        }
    }

    func testAFreshInstallStartsWithTheSixOnTheFirst() throws {
        try withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertEqual(ids(library), all)
            XCTAssertEqual(library.selectedAvatar.id, "pudding")
            for avatar in library.availableAvatars {
                try AvatarPackLoader.validate(avatar.manifest)
                XCTAssertFalse(library.cameraEnabled(for: avatar), avatar.id)
            }
            XCTAssertEqual(ids(AvatarLibrary(store: store, defaults: defaults)), all)
        }
    }

    func testALibraryInUseKeepsTheSchemesItHad() {
        withStore { defaults, store in
            defaults.set("amber-pebble", forKey: "watchu.selectedAvatar")
            defaults.set(["mint-cloud"], forKey: "watchu.deletedBuiltIns")
            for _ in 0..<2 {
                let library = AvatarLibrary(store: store, defaults: defaults)
                XCTAssertEqual(ids(library), ["bloub", "amber-pebble"])
                XCTAssertEqual(library.selectedAvatar.id, "amber-pebble")
                XCTAssertEqual(library.selectedAvatar.displayName(in: .simplifiedChinese), "琥珀石")
            }
        }
    }

    func testTheTourSetsTheCameraOfSchemesNotYetEdited() {
        withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.select(id: "mochi")
            library.setCameraEnabled(true)
            library.setCameraEnabled(false)
            library.select(id: "pudding")
            library.newSchemesUseCamera = true
            XCTAssertFalse(library.availableAvatars.contains { library.cameraEnabled(for: $0) }, "not before the tour ends")
            library.applyTourCameraChoice()
            for library in [library, AvatarLibrary(store: store, defaults: defaults)] {
                XCTAssertEqual(library.availableAvatars.filter { library.cameraEnabled(for: $0) }.map(\.id),
                               ["blueberry", "donut", "soda", "mango"])
            }
            library.newSchemesUseCamera = false
            library.select(id: "donut")
            library.customize { $0.bodyColor = "#E8483F" }
            XCTAssertTrue(library.cameraEnabled(for: library.selectedAvatar))
        }
    }

    private func display(_ id: String, _ width: CGFloat, _ height: CGFloat,
                         insets: TimeLayout.Insets = .zero) -> ScreenSaverDisplay {
        let size = CGSize(width: width, height: height)
        return ScreenSaverDisplay(id: id, name: id, size: size, pixelSize: size, timeInsets: insets)
    }

    func testEverySchemeFitsEveryScreen() {
        let phone = TimeLayout.Insets(top: 122, left: 0, bottom: 118, right: 0)
        let phoneSide = TimeLayout.Insets(top: 60, left: 62, bottom: 105, right: 62)
        let tablet = TimeLayout.Insets(top: 84, left: 0, bottom: 104, right: 0)
        let small = TimeLayout.Insets(top: 80, left: 0, bottom: 84, right: 0)
        let smallSide = TimeLayout.Insets(top: 60, left: 0, bottom: 84, right: 0)
        let screens = [display("16:9", 1920, 1080), display("16:10", 1512, 982), display("21:9", 2560, 1080),
                       display("9:16", 1080, 1920), display("iPad", 1180, 820, insets: tablet),
                       display("iPad upright", 820, 1180, insets: tablet), display("iPad 13", 1366, 1024, insets: tablet),
                       display("iPad 13 upright", 1024, 1366, insets: tablet), display("iPad mini upright", 744, 1133, insets: tablet),
                       display("iPhone", 402, 874, insets: phone), display("iPhone side", 874, 402, insets: phoneSide),
                       display("iPhone Max", 440, 956, insets: phone), display("iPhone Max side", 956, 440, insets: phoneSide),
                       display("iPhone SE", 375, 667, insets: small), display("iPhone SE side", 667, 375, insets: smallSide)]
        for manifest in AvatarManifest.builtIn {
            for screen in screens {
                let arranged = AvatarDisplayLayout.reference(in: [:], for: screen, manifest: manifest)
                    .placement(for: screen.aspectRatio, type: manifest.avatarType)
                let shown = AvatarComposition.resolve(manifest: manifest, placement: arranged,
                                                      in: CGRect(origin: .zero, size: screen.size), timeInsets: screen.timeInsets)
                let what = "\(manifest.id) on \(screen.id)"
                let tolerance = screen.id == "iPhone SE side" ? 0.2 : 0.03
                XCTAssertEqual(shown.placement.scale, arranged.scale, accuracy: arranged.scale * tolerance, what)
                guard manifest.time != nil else { continue }
                guard let time = shown.time else { XCTFail(what); continue }
                XCTAssertGreaterThan(time.fontSize / min(screen.size.width, screen.size.height), 0.09, what)
                if screen.aspectRatio < 1 || manifest.avatarType == .twoEyes {
                    XCTAssertEqual(time.side, .top, what)
                }
            }
        }
    }

    func testArrangingAScreenKeepsTheOtherOrientation() {
        withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.select(id: "mochi")
            let upright = display("ios.portrait", 402, 874), side = display("ios.landscape", 874, 402)
            let before = library.placement(for: library.selectedAvatar, on: side)
            library.rememberLayout(for: library.selectedAvatar, on: upright)
            XCTAssertEqual(library.placement(for: library.selectedAvatar, on: side), before, "only seen, not arranged")
            library.editPlacement(on: upright) { $0.scale = 0.8 }
            XCTAssertEqual(library.placement(for: library.selectedAvatar, on: side), before)
            XCTAssertEqual(library.placement(for: library.selectedAvatar, on: display("other", 375, 667)).scale, 0.8)
            library.duplicateScheme(id: "mochi", in: .english)
            XCTAssertEqual(library.placement(for: library.selectedAvatar, on: side), before)
            let reopened = AvatarLibrary(store: store, defaults: defaults)
            XCTAssertEqual(reopened.placement(for: reopened.selectedAvatar, on: side), before)
            XCTAssertEqual(reopened.placement(for: reopened.selectedAvatar, on: upright).scale, 0.8)
        }
    }

    func testSwitchingTypeAndBackFindsTheComposition() {
        withStore { defaults, store in
            let library = AvatarLibrary(store: store, defaults: defaults)
            library.select(id: "donut")
            let upright = display("d", 402, 874)
            let before = library.placement(for: library.selectedAvatar, on: upright)
            library.switchType(to: .bust)
            XCTAssertNil(library.selectedAvatar.manifest.layouts)
            library.switchType(to: .twoEyes)
            XCTAssertEqual(library.placement(for: library.selectedAvatar, on: upright), before)
        }
    }
}
