import XCTest
@testable import WatchU

final class CharacterResizeTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)

    private func manifest(_ type: AvatarType, time: Bool = false) -> AvatarManifest {
        var manifest = AvatarManifest.starter(type)
        manifest.time = AvatarTimeDisplay(isEnabled: time, showsDate: time, style: .rounded)
        return manifest
    }

    private func resolve(_ manifest: AvatarManifest, scale: Double, x: Double = 0, y: Double = 0) -> AvatarComposition {
        AvatarComposition.resolve(manifest: manifest, placement: AvatarPlacement(scale: scale, position: .init(x: x, y: y)), in: bounds)
    }

    private func resize(_ manifest: AvatarManifest, to scale: Double, from base: AvatarComposition)
        -> (placement: AvatarPlacement, limit: AvatarComposition.Limit?) {
        AvatarComposition.resizeCharacter(to: scale, from: base.placement, manifest: manifest, in: bounds)
    }

    private func show(_ manifest: AvatarManifest, _ placement: AvatarPlacement) -> AvatarComposition {
        AvatarComposition.resolve(manifest: manifest, placement: placement, in: bounds)
    }

    func testSpritesAndEyesKeepTheirCentre() {
        for (type, x) in [(AvatarType.sprite, 0.5), (.twoEyes, 0)] {
            let manifest = manifest(type)
            let base = resolve(manifest, scale: 0.6, x: x, y: 0.3)
            for scale in [0.3, 0.5, 0.75] {
                let result = resize(manifest, to: scale, from: base)
                let shown = show(manifest, result.placement)
                XCTAssertNil(result.limit)
                XCTAssertEqual(shown.placement.scale, scale, accuracy: 0.0001)
                XCTAssertEqual(shown.center.x, base.center.x, accuracy: 0.5)
                XCTAssertEqual(shown.center.y, base.center.y, accuracy: 0.5)
            }
        }
    }

    func testAFigureOnTheBottomEdgeStaysOnIt() {
        let manifest = manifest(.bust)
        let base = resolve(manifest, scale: 0.6, x: 0.3, y: -1)
        let pivot = AvatarComposition.resizePivot(of: base.placement, manifest: manifest, in: bounds)
        XCTAssertEqual(pivot.y, bounds.maxY)
        for scale in [0.4, 0.8] {
            let result = resize(manifest, to: scale, from: base)
            XCTAssertEqual(result.placement.scale, scale, accuracy: 0.0001)
            let shown = show(manifest, result.placement)
            XCTAssertEqual(shown.center.x, base.center.x, accuracy: 0.5)
            let after = AvatarComposition.resizePivot(of: shown.placement, manifest: manifest, in: bounds)
            XCTAssertEqual(after.y, bounds.maxY, "it left the edge at \(scale)")
        }
    }

    func testTheSizeStaysInItsRange() {
        let manifest = manifest(.sprite)
        let base = resolve(manifest, scale: 1)
        XCTAssertEqual(resize(manifest, to: 0, from: base).placement.scale, AvatarManifest.scaleRange.lowerBound)
        XCTAssertEqual(resize(manifest, to: 9, from: base).placement.scale, AvatarManifest.scaleRange.upperBound)
        XCTAssertEqual(resize(manifest, to: .nan, from: base).placement, base.placement)
    }

    func testItStopsWhereTheTimeWouldNotFitAndComesBack() {
        for type in [AvatarType.sprite, .twoEyes, .bust] {
            let manifest = manifest(type, time: true)
            let base = resolve(manifest, scale: 0.6)
            let result = resize(manifest, to: 2, from: base)
            XCTAssertEqual(result.limit, .size, "\(type)")
            XCTAssertLessThan(result.placement.scale, 2, "\(type)")
            XCTAssertGreaterThan(result.placement.scale, base.placement.scale, "\(type)")
            let shown = show(manifest, result.placement)
            XCTAssertNotNil(shown.time, "\(type)")
            XCTAssertEqual(shown.placement.scale, result.placement.scale, accuracy: 0.001, "\(type)")
            let back = resize(manifest, to: base.placement.scale, from: base)
            XCTAssertNil(back.limit)
            XCTAssertEqual(show(manifest, back.placement).center.y, base.center.y, accuracy: 0.5, "\(type)")
        }
    }

    func testTheCornerGoesAsFarAsThePointer() {
        let pivot = CGPoint(x: 100, y: 100)
        let corner = CGPoint(x: 160, y: 180)
        XCTAssertEqual(ResizeHandles.factor(from: corner, to: CGPoint(x: 220, y: 260), pivot: pivot, length: 100), 2, accuracy: 0.0001)
        XCTAssertEqual(ResizeHandles.factor(from: corner, to: CGPoint(x: 130, y: 140), pivot: pivot, length: 100), 0.5, accuracy: 0.0001)
        XCTAssertEqual(ResizeHandles.factor(from: corner, to: corner, pivot: pivot, length: 100), 1)
        XCTAssertEqual(ResizeHandles.factor(from: CGPoint(x: 105, y: 100), to: CGPoint(x: 115, y: 100), pivot: pivot, length: 100),
                       1.1, accuracy: 0.0001)
        XCTAssertEqual(ResizeHandles.factor(from: pivot, to: corner, pivot: pivot, length: 0), 1)
    }

    func testThePointerShowsTheNearerFrame() {
        let character = CGRect(x: 100, y: 100, width: 200, height: 100)
        let time = CGRect(x: 150, y: 40, width: 100, height: 54), outline = time.insetBy(dx: -2, dy: -2)
        func at(_ x: CGFloat, _ y: CGFloat, shown: StageArea? = nil) -> StageArea? {
            StageArea.pointed(at: CGPoint(x: x, y: y), character: character, characterOutline: character,
                              time: time, timeOutline: outline, shown: shown)
        }
        XCTAssertEqual(at(200, 150), .character)
        XCTAssertEqual(at(200, 102), .character, "inside it, even close to the time")
        XCTAssertEqual(at(200, 60), .time)
        XCTAssertEqual(at(92, 92), .character, "near its corner")
        XCTAssertEqual(at(310, 205), .character)
        XCTAssertNil(at(330, 230))
        XCTAssertEqual(at(250, 104), .character)
        XCTAssertEqual(at(250, 104, shown: .time), .time)
        XCTAssertEqual(at(250, 130, shown: .time), .character)
        XCTAssertNil(StageArea.pointed(at: nil, character: character, characterOutline: character,
                                       time: time, timeOutline: outline, shown: .time))
    }
}
