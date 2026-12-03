import XCTest
@testable import WatchU

final class TypeSwitchTests: XCTestCase {
    func testAFigurePutsOnItsDefaultLook() {
        var manifest = AvatarManifest.sample(for: .sprite)
        manifest.wear(.roundGlasses, in: .eyewear)
        manifest.switchType(to: .bust, figure: .marshmallow)
        XCTAssertEqual(manifest.avatarType, .bust)
        XCTAssertEqual(manifest.bustCharacter.id, BustCharacter.marshmallow.id)
        XCTAssertEqual(manifest.bodyColor, "#F5F2EC")
        XCTAssertEqual(manifest.eyeColor, "#2B2A33")
        XCTAssertEqual(manifest.eyeShape, .linked)
        XCTAssertEqual(manifest.mouthStyle, .none)
        XCTAssertEqual(manifest.bustFacing, AvatarManifest.starterFacing)
        XCTAssertEqual(manifest.worn(.eyewear), .roundGlasses)
        XCTAssertEqual(manifest.backgroundColor, AvatarManifest.sample(for: .sprite).backgroundColor)

        manifest.facing = 35
        manifest.eyeColor = "#FF0000"
        manifest.switchType(to: .bust, figure: .naiwa)
        XCTAssertEqual(manifest.bodyColor, BustCharacter.naiwa.bodyColor)
        XCTAssertEqual(manifest.eyeColor, BustCharacter.naiwa.eyeColor)
        XCTAssertEqual(manifest.eyeShape, .round)
        XCTAssertTrue(manifest.showsPupils)
        XCTAssertEqual(manifest.mouthStyle, .line)
        XCTAssertEqual(manifest.bustFacing, 35, "the way it faces is not part of the look")
    }

    func testChoosingTheSameFigureChangesNothing() {
        var manifest = AvatarManifest.starter(.bust)
        manifest.eyeColor = "#FF0000"
        let before = manifest
        manifest.switchType(to: .bust, figure: .naiwa)
        manifest.switchType(to: .bust)
        XCTAssertEqual(manifest, before)
    }

    func testTheEyesTypePutsOnItsDefaultLookAndKeepsTheBody() {
        var manifest = AvatarManifest.starter(.bust)
        manifest.switchType(to: .twoEyes)
        XCTAssertEqual(manifest.avatarType, .twoEyes)
        XCTAssertEqual(manifest.eyeColor, AvatarManifest.twoEyesColor)
        XCTAssertEqual(manifest.eyeShape, .round)
        XCTAssertTrue(manifest.showsPupils)
        XCTAssertEqual(manifest.mouthStyle, .none)
        XCTAssertEqual(manifest.bodyColor, BustCharacter.naiwa.bodyColor, "kept for a type with a body")
        XCTAssertEqual(manifest.bustCharacter.id, BustCharacter.naiwa.id)
    }

    func testTheBlobCarriesTheLookAsItShows() {
        var manifest = AvatarManifest.starter(.bust)
        manifest.switchType(to: .sprite)
        XCTAssertEqual(manifest.avatarType, .sprite)
        XCTAssertEqual(manifest.bodyColor, BustCharacter.naiwa.bodyColor)
        XCTAssertEqual(manifest.eyeColor, BustCharacter.naiwa.eyeColor)
        XCTAssertEqual(manifest.eyeShape, .round)
        XCTAssertTrue(manifest.showsPupils, "a Blob has no pupils of its own, but these ones came along")
        XCTAssertEqual(manifest.mouthStyle, .line)
    }

    func testWhatATypeDoesNotUseComesBack() {
        var manifest = AvatarManifest.sample(for: .sprite)
        manifest.bodyShape = "galet"
        manifest.wear(.bowTie, in: .neck)
        manifest.style = .jelly
        manifest.switchType(to: .twoEyes)
        XCTAssertEqual(manifest.bodyStyle, .flat)
        manifest.switchType(to: .sprite)
        XCTAssertEqual(manifest.bodyShape, "galet")
        XCTAssertEqual(manifest.worn(.neck), .bowTie)
        XCTAssertEqual(manifest.bodyStyle, .jelly)
    }

    func testAFigureTileDrawsTheFiguresDefaultLook() {
        let sample = AvatarManifest.figureSample(.marshmallow)
        XCTAssertEqual(sample.bodyColor, BustCharacter.marshmallow.bodyColor)
        XCTAssertEqual(sample.eyeShape, .linked)
        XCTAssertNil(sample.glow)
    }

    @MainActor
    private func makeLibrary(_ body: (AvatarLibrary) throws -> Void) rethrows {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        try body(AvatarLibrary(store: directory, defaults: defaults))
    }

    private let display = ScreenSaverDisplay(id: "test", name: "Test", size: CGSize(width: 1920, height: 1080),
                                             pixelSize: CGSize(width: 3840, height: 2160))

    @MainActor
    func testEachTypeKeepsItsOwnComposition() {
        makeLibrary { library in
            library.createScheme(named: "Mine", type: .sprite)
            library.editPlacement(on: display) { $0 = AvatarPlacement(scale: 0.8, position: AvatarPosition(x: -0.6, y: 0)) }
            let blob = library.placement(for: library.selectedAvatar, on: display)

            library.switchType(to: .bust)
            let fresh = library.placement(for: library.selectedAvatar, on: display)
            XCTAssertEqual(fresh.position.y, AvatarManifest.bustPosition.y, accuracy: 0.001,
                           "a type not placed yet starts where a new scheme of it would")
            library.editPlacement(on: display) { $0.position = AvatarPosition(x: 0.6, y: 0.5) }
            let bust = library.placement(for: library.selectedAvatar, on: display)

            library.switchType(to: .sprite)
            XCTAssertEqual(library.placement(for: library.selectedAvatar, on: display), blob)
            library.switchType(to: .bust, figure: .marshmallow)
            XCTAssertEqual(library.placement(for: library.selectedAvatar, on: display), bust)
        }
    }

    @MainActor
    func testADefaultNameFollowsTheTypeAndAChosenOneStays() {
        makeLibrary { library in
            library.createScheme(named: library.defaultSchemeName(for: .sprite, in: .simplifiedChinese), type: .sprite)
            library.switchType(to: .bust)
            let names = AppLanguage.allCases.map { $0.text("avatar.default_name", $0.text(AvatarType.bust.nameKey), "1") }
            XCTAssertTrue(names.contains(library.selectedAvatar.name), library.selectedAvatar.name)

            library.renameScheme(id: library.selectedAvatar.id, to: "我的奶娃")
            library.switchType(to: .twoEyes)
            XCTAssertEqual(library.selectedAvatar.name, "我的奶娃")
        }
    }

    @MainActor
    func testAnOldDefaultNameCountsAsDefault() {
        makeLibrary { library in
            library.createScheme(named: "半身 2", type: .bust)
            library.switchType(to: .sprite)
            XCTAssertNotEqual(library.selectedAvatar.name, "半身 2")
        }
    }

    @MainActor
    func testTheNamesBeforeSpriteAndFigureCountAsDefault() {
        makeLibrary { library in
            library.createScheme(named: "团子 3", type: .sprite)
            library.switchType(to: .bust)
            XCTAssertTrue(["玩偶 1", "Figure 1"].contains(library.selectedAvatar.name), library.selectedAvatar.name)
        }
        makeLibrary { library in
            library.createScheme(named: "Characters 2", type: .bust)
            library.switchType(to: .twoEyes)
            XCTAssertTrue(["眼睛 1", "Eyes 1"].contains(library.selectedAvatar.name), library.selectedAvatar.name)
        }
        makeLibrary { library in
            library.createScheme(named: "角色朋友", type: .bust)
            library.switchType(to: .sprite)
            XCTAssertEqual(library.selectedAvatar.name, "角色朋友", "a name of the user's own stays")
        }
    }

    @MainActor
    func testSwitchingABuiltInSchemeChangesItInPlace() {
        makeLibrary { library in
            library.select(id: "pudding")
            library.switchType(to: .twoEyes)
            XCTAssertEqual(library.selectedAvatar.id, "pudding")
            XCTAssertEqual(library.selectedAvatar.manifest.avatarType, .twoEyes)
            XCTAssertEqual(library.availableAvatars.count, 6)
        }
    }
}
