import AppKit
import SwiftUI
import XCTest
@testable import WatchU

final class ColorSwatchesTests: XCTestCase {
    func testTargetsFollowTheType() {
        XCTAssertEqual(ColorTarget.available(for: .starter(.sprite)), [.body, .eyes, .background])
        XCTAssertEqual(ColorTarget.available(for: .starter(.bust)), [.body, .eyes, .background])
        XCTAssertEqual(ColorTarget.available(for: .starter(.twoEyes)), [.eyes, .background])
        var line = AvatarManifest.starter(.sprite)
        line.choose(.line)
        XCTAssertEqual(ColorTarget.available(for: line), [.body, .background])
    }

    func testATargetChangesOnlyItsOwnColor() {
        for target in [ColorTarget.body, .eyes, .background] {
            var manifest = AvatarManifest.starter(.sprite)
            target.set("#123456", in: &manifest)
            for other in [ColorTarget.body, .eyes, .background] {
                XCTAssertEqual(other.hex(in: manifest) == "#123456", other == target)
            }
        }
    }

    func testEverySwatchAndPaletteColorComesBackFromAColorPanelUnchanged() {
        let colors = AvatarCatalog.colorOptions.map(\.id) + AvatarCatalog.palettes.flatMap { [$0.background, $0.body, $0.eyes] }
        for hex in colors {
            XCTAssertEqual(CGColor.avatar(hex: hex).avatarHex, hex)
            XCTAssertEqual(NSColor(Color(avatarHex: hex)).cgColor.avatarHex, hex)
        }
    }

    func testColorsOutsideSRGBAndGraysAreStillStoredAsHex() {
        XCTAssertEqual(NSColor(displayP3Red: 1, green: 0, blue: 0, alpha: 1).cgColor.avatarHex, "#FF0000")
        XCTAssertEqual(NSColor(white: 1, alpha: 1).cgColor.avatarHex, "#FFFFFF")
        XCTAssertEqual(NSColor(deviceCyan: 0, magenta: 0, yellow: 0, black: 0, alpha: 1).cgColor.avatarHex?.count, 7)
    }

    @MainActor func testOnlyTheReadyMadeColorsAreSwatches() {
        XCTAssertEqual(AvatarCatalog.colorOptions.count, 12)
        XCTAssertEqual(Set(AvatarCatalog.colorOptions.map(\.id)).count, 12)
        for language in AppLanguage.allCases {
            for option in AvatarCatalog.colorOptions { XCTAssertNotEqual(language.text(option.nameKey), option.nameKey) }
        }
        XCTAssertFalse(ColorSwatchGrid<AnyView>.isSwatch("#3ECF8E"))
        XCTAssertTrue(ColorSwatchGrid<AnyView>.isSwatch("#FF9EBB"))
        XCTAssertTrue(ColorSwatchGrid<AnyView>.isSwatch("#3b93f0"))
        XCTAssertFalse(ColorSwatchGrid<AnyView>.isSwatch("#7FA36B"))
    }
}
