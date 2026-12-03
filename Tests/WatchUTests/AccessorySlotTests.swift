import CoreGraphics
import XCTest
@testable import WatchU

final class AccessorySlotTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private var blob: AvatarManifest { var manifest = AvatarManifest.default; manifest.glow = nil; return manifest }
    private var bust: AvatarManifest { AvatarManifest.starter(.bust) }

    func testEveryAccessoryHasOnePlace() {
        for accessory in AvatarAccessory.allCases {
            XCTAssertTrue(accessory.slot.choices.contains(accessory), "\(accessory)")
            XCTAssertEqual(AvatarAccessory.Slot.allCases.filter { $0.choices.contains(accessory) }.count, 1, "\(accessory)")
        }
        XCTAssertEqual(AvatarAccessory.Slot.allCases.flatMap(\.choices).count, AvatarAccessory.allCases.count)
    }

    func testPuttingOneOnTakesOffWhatWasWornThere() {
        var manifest = blob
        manifest.wear(.hat, in: .head)
        manifest.wear(.glasses, in: .eyewear)
        manifest.wear(.douli, in: .head)
        XCTAssertEqual(manifest.accessories, [.douli, .glasses])
        XCTAssertEqual(manifest.worn(.head), .douli)
        manifest.wear(.necklace, in: .neck)
        XCTAssertEqual(manifest.accessories, [.douli, .glasses, .necklace], "saved in the slots' order")
        manifest.wear(nil, in: .eyewear)
        XCTAssertEqual(manifest.accessories, [.douli, .necklace])
        manifest.wear(.bowTie, in: .head)
        XCTAssertEqual(manifest.worn(.head), nil, "a bow tie is not head wear: the head is left bare")
        manifest.wear(nil, in: .neck)
        XCTAssertNil(manifest.accessories)
    }

    func testAnOlderSchemeWithAllThreeStillWearsThem() throws {
        var saved = blob
        saved.accessories = [.glasses, .bowTie, .hat]
        let manifest = try JSONDecoder().decode(AvatarManifest.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(manifest.worn(.head), .hat)
        XCTAssertEqual(manifest.worn(.eyewear), .glasses)
        XCTAssertEqual(manifest.worn(.neck), .bowTie)
        XCTAssertNoThrow(try AvatarPackLoader.validate(manifest))
    }

    func testHeadWearIsPartOfTheCharacterAndItsRoom() {
        for base in [blob, bust] {
            let bare = AvatarComposition.footprint(of: base).safe
            for accessory in AvatarAccessory.Slot.head.choices {
                var manifest = base
                manifest.wear(accessory, in: .head)
                let safe = AvatarComposition.footprint(of: manifest).safe
                XCTAssertLessThanOrEqual(safe.minY, bare.minY + 0.01, "\(base.avatarType) \(accessory)")
                for gaze in [CGPoint(x: -1, y: -1), .zero, CGPoint(x: 1, y: 1), CGPoint(x: 1, y: -1)] {
                    let frame = NativeBloubFrame.atRest(manifest, gaze: gaze)
                    let pieces = NativeAvatarAccessories.headwearSilhouette(manifest.accessories ?? [], frame: frame)
                    XCTAssertFalse(pieces.isEmpty, "\(base.avatarType) \(accessory) can be clicked")
                    for piece in pieces {
                        XCTAssertTrue(safe.insetBy(dx: -0.5, dy: -0.5).contains(piece.boundingBoxOfPath),
                                      "\(base.avatarType) \(accessory) at \(gaze): \(piece.boundingBoxOfPath) outside \(safe)")
                    }
                }
            }
        }
    }

    func testTheBambooHatIsWiderThanTheHead() {
        var manifest = blob
        manifest.wear(.douli, in: .head)
        XCTAssertGreaterThan(AvatarComposition.footprint(of: manifest).safe.width, AvatarComposition.footprint(of: blob).safe.width)
    }

    func testTwoEyesWearGlassesAndNothingElse() throws {
        var manifest = AvatarManifest.starter(.twoEyes)
        manifest.wear(.roundGlasses, in: .eyewear)
        let frame = NativeBloubFrame.atRest(manifest)
        let mounts = try XCTUnwrap(frame.mounts)
        XCTAssertEqual(mounts.lensCentres.count, 2)
        let eyes = frame.eyes.filter { $0.paint == .eye }.map { $0.path.boundingBoxOfPath }
        XCTAssertEqual(mounts.lensCentres[0].x, eyes[0].midX, accuracy: 2)
        XCTAssertGreaterThan(mounts.lensSize.width, eyes[0].width, "the lens is larger than the eye behind it")
        let safe = AvatarComposition.footprint(of: manifest).safe
        for centre in mounts.lensCentres {
            let lens = CGRect(x: centre.x - mounts.lensSize.width / 2, y: centre.y - mounts.lensSize.height / 2,
                              width: mounts.lensSize.width, height: mounts.lensSize.height)
            XCTAssertTrue(safe.contains(lens), "\(lens) outside \(safe)")
        }
        manifest.eyes = AvatarEyes(shape: .single)
        XCTAssertEqual(NativeBloubFrame.atRest(manifest).mounts?.lensCentres.count, 1)
    }

    func testABustHasPlacesToWearThings() throws {
        var manifest = bust
        manifest.facing = 35
        let frame = NativeBloubFrame.atRest(manifest)
        let mounts = try XCTUnwrap(frame.mounts)
        XCTAssertEqual(mounts.lensCentres.count, 2)
        XCTAssertLessThan(mounts.lensScale[1], mounts.lensScale[0] * 0.85)
        XCTAssertLessThan(mounts.crown.plane.ty, mounts.face.plane.ty)
        XCTAssertGreaterThan(mounts.collar.plane.ty, mounts.face.plane.ty)
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_WEAR_SHEET"] else {
            throw XCTSkip("Set WATCHU_WEAR_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let size = CGSize(width: 220, height: 190)
        let blobAt = AvatarPlacement(scale: 0.9, position: AvatarPosition(x: 0, y: 0.25))
        let bustAt = AvatarPlacement(scale: 0.8, position: AvatarPosition(x: 0, y: 0.1))
        func add(_ base: AvatarManifest, _ placement: AvatarPlacement, _ edit: (inout AvatarManifest) -> Void) {
            var manifest = base
            edit(&manifest)
            cells.append(.init(manifest: manifest, placement: placement, size: size))
        }
        for (base, placement) in [(blob, blobAt), (bust, bustAt)] {
            for accessory in AvatarAccessory.Slot.allCases.flatMap(\.choices) {
                add(base, placement) { $0.wear(accessory, in: accessory.slot) }
            }
            add(base, placement) { $0.wear(.antenna, in: .head); $0.wear(.roundGlasses, in: .eyewear); $0.wear(.bowTie, in: .neck); $0.mouth = .smile }
        }
        for shape in ["squircle", "triangle", "nuage", "goutte", "capsule", "hexagone"] {
            add(blob, blobAt) { $0.bodyShape = shape; $0.wear(shape == "nuage" || shape == "capsule" ? .beanie : shape == "triangle" ? .antenna : .douli, in: .head) }
        }
        for facing in [-35.0, 35] {
            add(bust, bustAt) { $0.facing = facing; $0.wear(.douli, in: .head); $0.wear(.sunglasses, in: .eyewear) }
            add(bust, bustAt) { $0.facing = facing; $0.wear(.hat, in: .head); $0.wear(.goldGlasses, in: .eyewear); $0.wear(.necklace, in: .neck) }
        }
        let eyesAt = AvatarPlacement(scale: 0.7, position: .center)
        for glasses in AvatarAccessory.Slot.eyewear.choices {
            add(AvatarManifest.starter(.twoEyes), eyesAt) { $0.wear(glasses, in: .eyewear) }
        }
        add(AvatarManifest.starter(.twoEyes), eyesAt) { $0.eyes = AvatarEyes(shape: .single); $0.wear(.roundGlasses, in: .eyewear) }
        add(blob, blobAt) { $0.eyes = AvatarEyes(shape: .single); $0.wear(.monocle, in: .eyewear) }
        add(blob, blobAt) { $0.bodyColor = "#F0B429"; $0.eyeColor = "#0A0A0C"; $0.backgroundColor = "#F1EFE9"; $0.wear(.beanie, in: .head); $0.wear(.sunglasses, in: .eyewear) }
        try StageSheet.draw(cells, columns: 6, to: output, marksSafeArea: true)
    }
}
