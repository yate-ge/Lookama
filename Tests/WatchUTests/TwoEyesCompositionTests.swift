import XCTest
import CoreGraphics
@testable import WatchU

final class TwoEyesCompositionTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1600, height: 900)
    private var twoEyes: AvatarManifest { .sample(for: .twoEyes) }

    func testSavedSidewaysOffsetIsIgnored() {
        let saved = AvatarPlacement(scale: 1, position: AvatarPosition(x: 0.8, y: 0.3))
        let composition = AvatarComposition.resolve(manifest: twoEyes, placement: saved, in: screen)
        XCTAssertEqual(composition.placement.position.x, 0)
        XCTAssertEqual(composition.placement.position.y, 0.3, accuracy: 0.0001)
        XCTAssertEqual(composition.center.x, screen.midX, accuracy: 0.5)
    }

    func testDragMovesOnlyUpAndDown() {
        let layout = NativeAvatarLayout.placement(in: screen, sizeMultiplier: 1, type: .twoEyes)
        let moved = layout.moving(.center, by: CGSize(width: 300, height: 120))
        XCTAssertEqual(moved.x, 0)
        XCTAssertGreaterThan(moved.y, 0)
        XCTAssertEqual(layout.center(at: AvatarPosition(x: -1, y: 0)).x, screen.midX, accuracy: 0.001)
    }

    func testEditsStayCentred() {
        let current = AvatarPlacement(scale: 1, position: .center)
        let proposed = AvatarPlacement(scale: 1, position: AvatarPosition(x: 0.6, y: -0.4))
        let result = AvatarComposition.constrain(proposed, from: current, manifest: twoEyes, in: screen)
        XCTAssertEqual(result.placement.position.x, 0)
        XCTAssertEqual(result.placement.position.y, -0.4, accuracy: 0.0001)
    }

    func testOtherTypesStillMoveSideways() {
        let saved = AvatarPlacement(scale: 1, position: AvatarPosition(x: 0.6, y: 0))
        for type in [AvatarType.sprite, .bust] {
            let composition = AvatarComposition.resolve(manifest: .sample(for: type), placement: saved, in: screen)
            XCTAssertEqual(composition.placement.position.x, 0.6, accuracy: 0.0001, "\(type)")
        }
    }

    func testQuickLayoutsForTwoEyesAreCentred() {
        let options = QuickComposition.options(for: .twoEyes)
        XCTAssertEqual(options, [.center, .higher, .lower])
        XCTAssertTrue(options.allSatisfy { $0.position.x == 0 })
        XCTAssertLessThan(QuickComposition.higher.position.y, 0, "Higher is up the screen")
        XCTAssertEqual(QuickComposition.options(for: .sprite), [.center, .left, .right, .corner])
        XCTAssertEqual(QuickComposition.options(for: .bust), [.center, .left, .right, .corner])
    }

    private func restEyes(_ manifest: AvatarManifest, _ composition: AvatarComposition, in bounds: CGRect) -> [CGRect] {
        let gaze = NativeBloubFrame.restGaze(at: composition.placement.position, type: manifest.avatarType)
        let frame = NativeBloubFrame.atRest(manifest, gaze: gaze)
        let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .windowed,
                                             sizeMultiplier: composition.placement.scale, position: composition.placement.position)
        return frame.eyes.filter { $0.paint == .eye }
            .map { $0.path.boundingBoxOfPath.applying($0.transform.concatenating(layout.eyeTransform)) }
    }

    private func eyesVariants() -> [(String, AvatarManifest)] {
        var withPupils = twoEyes
        withPupils.time = AvatarTimeDisplay(isEnabled: true)
        return [("pupils", withPupils)] + [EyeShape.round, .dot, .linked, .single].map { shape in
            var manifest = withPupils
            var eyes = manifest.eyes ?? AvatarEyes()
            eyes.shape = shape
            eyes.pupils = shape == .round ? false : eyes.pupils
            manifest.eyes = eyes
            return ("\(shape.rawValue)\(shape == .round ? " without pupils" : "")", manifest)
        }
    }

    func testRestGazeOfEyesLooksStraightAhead() {
        for position in [AvatarPosition.center, AvatarPosition(x: 0, y: -0.6), AvatarPosition(x: 0.7, y: 0.5)] {
            XCTAssertEqual(NativeBloubFrame.restGaze(at: position, type: .twoEyes), .zero)
        }
    }

    func testOtherTypesKeepTheirRestGaze() {
        for type in [AvatarType.sprite, .bust] {
            XCTAssertEqual(NativeBloubFrame.restGaze(at: .center, type: type), CGPoint(x: 0.35, y: -0.3))
            XCTAssertEqual(NativeBloubFrame.restGaze(at: AvatarPosition(x: 0.6, y: 0), type: type), CGPoint(x: -0.35, y: -0.3))
        }
        XCTAssertEqual(NativeBloubFrame.restGaze(at: .center), CGPoint(x: 0.35, y: -0.3), "Blob by default")
    }

    func testStillEyesAreCentredAndLevelAndTheTimeLinesUp() throws {
        let screens = [CGRect(x: 0, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: 0, width: 393, height: 852)]
        let placements = [AvatarPlacement(scale: 0.72, position: AvatarPosition(x: 0, y: 0.16)),
                          AvatarPlacement(scale: 1, position: .center),
                          AvatarPlacement(scale: 1, position: AvatarPosition(x: 0, y: -0.6))]
        for screen in screens {
            for placement in placements {
                for (name, manifest) in eyesVariants() {
                    let composition = AvatarComposition.resolve(manifest: manifest, placement: placement, in: screen)
                    let eyes = restEyes(manifest, composition, in: screen)
                    let pair = eyes.reduce(CGRect.null) { $0.union($1) }
                    let label = "\(name) on \(screen.size) at \(placement.position)"
                    XCTAssertEqual(pair.midX, composition.center.x, accuracy: 0.5, label)
                    XCTAssertEqual(pair.midY, composition.center.y, accuracy: 0.5, label)
                    if eyes.count == 2 {
                        XCTAssertEqual(eyes[0].minY, eyes[1].minY, accuracy: 0.5, label)
                        XCTAssertEqual(eyes[0].width, eyes[1].width, accuracy: 0.5, label)
                    }
                    let time = try XCTUnwrap(composition.time, label)
                    if time.side == .top || time.side == .bottom {
                        XCTAssertEqual(time.frame.midX, pair.midX, accuracy: 0.5, label)
                    }
                }
            }
        }
    }

    private struct Screen { let size: CGSize; var insets: TimeLayout.Insets = .zero; let name: String }
    private let screens = [
        Screen(size: CGSize(width: 1920, height: 1080), name: "16:9"),
        Screen(size: CGSize(width: 1024, height: 768), name: "4:3"),
        Screen(size: CGSize(width: 393, height: 852), insets: TimeLayout.Insets(top: 119, left: 0, bottom: 118, right: 0), name: "iPhone portrait"),
        Screen(size: CGSize(width: 852, height: 393), insets: TimeLayout.Insets(top: 60, left: 59, bottom: 105, right: 59), name: "iPhone landscape"),
        Screen(size: CGSize(width: 1024, height: 1366), insets: TimeLayout.Insets(top: 84, left: 0, bottom: 104, right: 0), name: "iPad portrait"),
        Screen(size: CGSize(width: 1366, height: 1024), insets: TimeLayout.Insets(top: 84, left: 0, bottom: 104, right: 0), name: "iPad landscape"),
        Screen(size: CGSize(width: 852, height: 393), insets: TimeLayout.Insets(top: 60, left: 59, bottom: 105, right: 0), name: "uneven sides"),
    ]

    func testTheTimeOfEyesIsAboveOrBelowOnTheirCentreLine() {
        var manifest = twoEyes
        let sizes: [TimeSize] = [.small, .medium, .large]
        for screen in screens {
            for scale in [0.5, 1.0, 1.6] {
                for y in [-0.6, 0.0, 0.6] {
                    for size in sizes {
                        manifest.time = AvatarTimeDisplay(isEnabled: true, size: size)
                        let composition = AvatarComposition.resolve(
                            manifest: manifest, placement: AvatarPlacement(scale: scale, position: AvatarPosition(x: 0, y: y)),
                            in: CGRect(origin: .zero, size: screen.size), timeInsets: screen.insets)
                        let label = "\(screen.name), scale \(scale), y \(y), \(size)"
                        guard let time = composition.time else { XCTFail("no time: \(label)"); continue }
                        XCTAssertTrue(time.side == .top || time.side == .bottom, "\(time.side): \(label)")
                        XCTAssertEqual(time.frame.midX, composition.center.x, accuracy: 0.01, label)
                        XCTAssertFalse(time.driftsSideways, label)
                        for minute in [0, 7, 13, 29] {
                            XCTAssertEqual(time.drifted(minute: minute).frame.midX, composition.center.x, accuracy: 0.01, label)
                        }
                        XCTAssertFalse(time.frame.intersects(composition.safeArea), label)
                    }
                }
            }
        }
    }

    func testWhileAdjustingEyesTheTimeOnlySwitchesBetweenAboveAndBelow() {
        var manifest = twoEyes
        manifest.time = AvatarTimeDisplay(isEnabled: true)
        let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        for side in TimeLayout.Side.allCases {
            let composition = AvatarComposition.resolve(manifest: manifest, placement: AvatarPlacement(scale: 1, position: .center),
                                                        in: bounds, currentSide: side)
            XCTAssertTrue(composition.time?.side == .top || composition.time?.side == .bottom, "held \(side)")
        }
    }

    func testOtherTypesStillTakeTheSides() {
        for type in [AvatarType.sprite, .bust] {
            var manifest = AvatarManifest.sample(for: type)
            manifest.time = AvatarTimeDisplay(isEnabled: true)
            let composition = AvatarComposition.resolve(manifest: manifest, placement: AvatarPlacement(scale: 1, position: .center),
                                                        in: screen)
            if type == .sprite {
                XCTAssertEqual(composition.time?.side, .right, "\(type)")
                XCTAssertTrue(composition.symbolOnLeft)
                XCTAssertFalse(composition.safeArea.intersects(composition.time?.frame ?? .null))
            }
            XCTAssertEqual(composition.time?.driftsSideways, true, "\(type)")
        }
    }
}
