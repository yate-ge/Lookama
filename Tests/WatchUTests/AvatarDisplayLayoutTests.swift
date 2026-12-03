import CoreGraphics
import XCTest
@testable import WatchU

final class AvatarDisplayLayoutTests: XCTestCase {
    func testCenterAndInteriorCompositionOnSuperUltrawide() {
        let original = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let wide = CGRect(x: 0, y: 0, width: 5120, height: 1440)
        let source = NativeAvatarLayout.placement(in: original, sizeMultiplier: 0.5)
        let target = NativeAvatarLayout.placement(in: wide, sizeMultiplier: 0.5)
        let thirds = source.moving(.center, by: CGSize(width: original.width / 6, height: -original.height / 6))
        let reference = AvatarDisplayLayout(placement: .init(scale: 0.5, position: thirds), aspectRatio: 16.0 / 9)
        XCTAssertEqual(reference.placement(for: 3840.0 / 2160), reference.placement)
        let migrated = reference.placement(for: 32.0 / 9)
        let center = target.center(at: migrated.position)
        XCTAssertEqual(migrated.scale, 0.5)
        XCTAssertEqual(center.x / wide.width, 2.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(center.y / wide.height, 1.0 / 3, accuracy: 1e-9)

        let centered = AvatarDisplayLayout(placement: .init(scale: 1.8, position: .center), aspectRatio: 32.0 / 9)
        XCTAssertEqual(centered.placement(for: 9.0 / 16), centered.placement)
    }

    func testIntentionalCornerCropKeepsTheSameRevealFromLandscapeToPortrait() {
        let landscape = CGRect(x: 0, y: 0, width: 5120, height: 1440)
        let portrait = CGRect(x: 0, y: 0, width: 1080, height: 1920)
        let source = NativeAvatarLayout.placement(in: landscape, sizeMultiplier: 0.8)
        let target = NativeAvatarLayout.placement(in: portrait, sizeMultiplier: 0.8)
        let position = source.moving(.center, by: CGSize(width: landscape.midX + source.radius * 0.1,
                                                        height: -landscape.midY - source.radius * 0.15))
        let reference = AvatarDisplayLayout(placement: .init(scale: 0.8, position: position), aspectRatio: 32.0 / 9)
        let center = target.center(at: reference.placement(for: 9.0 / 16).position)
        XCTAssertEqual((center.x - portrait.maxX) / target.radius, 0.1, accuracy: 1e-9)
        XCTAssertEqual((portrait.minY - center.y) / target.radius, 0.15, accuracy: 1e-9)
    }

    func testNarrowerScreenDoesNotIntroduceCrop() {
        let landscape = CGRect(x: 0, y: 0, width: 5120, height: 1440)
        let portrait = CGRect(x: 0, y: 0, width: 1080, height: 1920)
        let source = NativeAvatarLayout.placement(in: landscape, sizeMultiplier: 1)
        let target = NativeAvatarLayout.placement(in: portrait, sizeMultiplier: 1)
        let position = source.moving(.center, by: CGSize(width: 1500, height: 0))
        let reference = AvatarDisplayLayout(placement: .init(scale: 1, position: position), aspectRatio: 32.0 / 9)
        let center = target.center(at: reference.placement(for: 9.0 / 16).position)
        XCTAssertGreaterThan(center.x, portrait.midX)
        XCTAssertLessThanOrEqual(center.x + target.radius, portrait.maxX + 1e-9)
    }
}
