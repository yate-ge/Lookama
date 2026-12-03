import CoreGraphics
import XCTest
@testable import WatchU

final class PaletteTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    func testThePalettesInTheirOrder() {
        XCTAssertEqual(AvatarCatalog.palettes.map(\.id), ["mint", "dusk", "violet_lime", "honey", "berry", "cream"])
        for type in AvatarType.allCases { XCTAssertNil(AvatarManifest.sample(for: type).palette) }
    }

    func testAPaletteReplacesTheThreeColoursAndIsRecognisedAfterwards() {
        var manifest = AvatarManifest.default
        XCTAssertNil(manifest.palette)
        let cream = AvatarCatalog.palettes[5]
        cream.apply(to: &manifest)
        XCTAssertEqual(manifest.backgroundColor, cream.background)
        XCTAssertEqual(manifest.bodyColor, cream.body)
        XCTAssertEqual(manifest.eyeColor, cream.eyes)
        XCTAssertEqual(manifest.palette, cream)

        manifest.eyeColor = "#123456"
        XCTAssertNil(manifest.palette)
    }

    func testAPaletteIsRecognisedWhateverTheCaseOfTheSavedColours() {
        var manifest = AvatarManifest.default
        let mint = AvatarCatalog.palettes[0]
        manifest.backgroundColor = mint.background.lowercased()
        manifest.bodyColor = mint.body.lowercased()
        manifest.eyeColor = mint.eyes.lowercased()
        XCTAssertEqual(manifest.palette, mint)
    }

    func testTwoEyesTakeThePalettesMainColourAndLeaveTheBodyAlone() {
        var eyes = AvatarManifest.starter(.twoEyes)
        let body = eyes.bodyColor
        let dusk = AvatarCatalog.palettes[1]
        dusk.apply(to: &eyes)
        XCTAssertEqual(eyes.eyeColor, dusk.body)
        XCTAssertEqual(eyes.backgroundColor, dusk.background)
        XCTAssertEqual(eyes.bodyColor, body)
        XCTAssertEqual(eyes.palette, dusk)

        eyes.eyeColor = dusk.eyes
        XCTAssertNil(eyes.palette)
    }

    func testEyesInAPaletteBecomeASpriteInTheSamePalette() {
        for palette in AvatarCatalog.palettes {
            var manifest = AvatarManifest.starter(.twoEyes)
            palette.apply(to: &manifest)
            manifest.switchType(to: .sprite)
            XCTAssertEqual(manifest.palette, palette)
            XCTAssertEqual(manifest.bodyColor, palette.body)
            XCTAssertEqual(manifest.eyeColor, palette.eyes)
        }
    }

    func testEyesInTheUsersOwnColoursKeepThemOnASprite() {
        var manifest = AvatarManifest.starter(.twoEyes)
        let body = manifest.bodyColor
        manifest.eyeColor = "#123456"
        manifest.switchType(to: .sprite)
        XCTAssertEqual(manifest.eyeColor, "#123456")
        XCTAssertEqual(manifest.bodyColor, body)
    }

    func testEveryPaletteKeepsTheEyesReadable() {
        for type in AvatarType.allCases {
            for palette in AvatarCatalog.palettes {
                var manifest = AvatarManifest.sample(for: type)
                palette.apply(to: &manifest)
                manifest.eyes = AvatarEyes(pupils: true)
                XCTAssertFalse(manifest.pupilsHardToSee, "\(palette.id) on \(type.rawValue)")
            }
        }
    }

    func testPaletteNamesAreUniqueAndTranslated() {
        XCTAssertEqual(Set(AvatarCatalog.palettes.map(\.id)).count, AvatarCatalog.palettes.count)
        for language in AppLanguage.allCases {
            for palette in AvatarCatalog.palettes {
                XCTAssertNotEqual(language.text(palette.nameKey), palette.nameKey)
            }
        }
    }

    func testAGlassesFrameIsNeverTheToneOfTheEyeBehindIt() {
        for palette in AvatarCatalog.palettes {
            let tones = NativeAvatarAccessories.Palette(body: .avatar(hex: palette.body), eye: .avatar(hex: palette.eyes),
                                                        background: .avatar(hex: palette.background))
            let gap = abs(AvatarTone.luminance(tones.frame) - AvatarTone.luminance(.avatar(hex: palette.eyes)))
            XCTAssertGreaterThan(gap, 0.18, palette.id)
        }
    }
}
