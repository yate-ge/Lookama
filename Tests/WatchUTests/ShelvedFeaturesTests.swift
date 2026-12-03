import XCTest
@testable import WatchU

final class ShelvedFeaturesTests: XCTestCase {
    func testTheEditorOffersNoHeadwearOrNecklace() {
        XCTAssertFalse(ShelvedFeatures.areOffered)
        XCTAssertEqual(AvatarAccessory.Slot.offered, [.eyewear, .neck])
        XCTAssertEqual(AvatarAccessory.Slot.neck.choices, [.bowTie])
        XCTAssertEqual(AvatarAccessory.Slot.eyewear.choices.count, 5)
    }

    func testASchemeThatHasThemKeepsThemButDoesNotWearThem() throws {
        var manifest = AvatarManifest.sample(for: .sprite)
        manifest.accessories = [.hat, .glasses, .necklace]
        manifest.eyes = AvatarEyes(lashes: .flick)

        XCTAssertNil(manifest.worn(.head))
        XCTAssertNil(manifest.worn(.neck))
        XCTAssertEqual(manifest.worn(.eyewear), .glasses)
        XCTAssertNil(manifest.eyes?.shownLashes)

        manifest.wear(.sunglasses, in: .eyewear)
        XCTAssertEqual(manifest.accessories, [.hat, .sunglasses, .necklace])
        let saved = try JSONDecoder().decode(AvatarManifest.self, from: JSONEncoder().encode(manifest))
        XCTAssertEqual(saved.accessories, [.hat, .sunglasses, .necklace])
        XCTAssertEqual(saved.eyes?.lashes, .flick)
    }

    func testTheEditorOffersNoGlassOrCrystal() {
        XCTAssertFalse(ShelvedFeatures.areOffered)
        XCTAssertEqual(AvatarStyle.offered(for: .sprite), [.flat, .jelly, .softGlow, .line])
        XCTAssertEqual(AvatarStyle.offered(for: .bust), [.flat, .jelly, .softGlow, .line])
    }

    func testASchemeWithAShelvedStyleKeepsItButIsDrawnFlat() throws {
        for shelved in [AvatarStyle.glass, .crystal] {
            var manifest = AvatarManifest.sample(for: .sprite)
            manifest.style = shelved
            XCTAssertEqual(manifest.bodyStyle, .flat)
            XCTAssertEqual(NativeBloubFrame.atRest(manifest).style, .flat)
            manifest.bodyColor = "#3ECF8E"
            let saved = try JSONDecoder().decode(AvatarManifest.self, from: JSONEncoder().encode(manifest))
            XCTAssertEqual(saved.style, shelved)
        }
    }

    func testTheEditorOffersNoHexagonOrDroplet() {
        XCTAssertFalse(ShelvedFeatures.areOffered)
        XCTAssertEqual(AvatarCatalog.offeredShapeOptions.map(\.id),
                       ["cercle", "galet", "squircle", "capsule", "triangle", "nuage", "caca", "robot"])
        XCTAssertTrue(AvatarCatalog.shapeOptions.contains { $0.id == "hexagone" })
        XCTAssertTrue(AvatarCatalog.shapeOptions.contains { $0.id == "goutte" })
    }

    func testASchemeWithAShelvedOutlineKeepsItButIsDrawnAsACircle() throws {
        for shelved in ["hexagone", "goutte"] {
            var manifest = AvatarManifest.sample(for: .sprite)
            manifest.bodyShape = shelved
            manifest.id = "shelved"; manifest.name = "Shelved"
            XCTAssertNoThrow(try AvatarPackLoader.validate(manifest))
            XCTAssertEqual(manifest.shownBodyShape, "cercle")
            var circle = manifest
            circle.bodyShape = "cercle"
            XCTAssertEqual(NativeBloubFrame.atRest(manifest).bodyPath.boundingBoxOfPath,
                           NativeBloubFrame.atRest(circle).bodyPath.boundingBoxOfPath)
            manifest.bodyColor = "#3ECF8E"
            let saved = try JSONDecoder().decode(AvatarManifest.self, from: JSONEncoder().encode(manifest))
            XCTAssertEqual(saved.bodyShape, shelved)
        }
    }
}
