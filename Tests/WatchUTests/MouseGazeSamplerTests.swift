import CoreGraphics
import XCTest
@testable import WatchU

final class MouseGazeSamplerTests: XCTestCase {
    private let bounds = CGRect(x: 100, y: 200, width: 800, height: 600)

    func testUnfocusedWindowDoesNotReadOrReactToGlobalPointerStorm() {
        var sampler = MouseGazeSampler()
        var reads = 0
        var pointer = CGPoint(x: 700, y: 500)
        let read = { reads += 1; return pointer }
        let focused = sampler.sample(in: bounds, windowIsKey: true,
                                     applicationIsActive: true, pointer: read)
        XCTAssertEqual(focused?.point, pointer)
        XCTAssertEqual(reads, 1)

        for index in 0..<120 {
            pointer = CGPoint(x: -1000 + index * 30, y: 900 - index * 8)
            let unfocused = sampler.sample(in: bounds, windowIsKey: false,
                                           applicationIsActive: true, pointer: read)
            XCTAssertNil(unfocused)
        }
        XCTAssertEqual(reads, 1, "Background pointer movement must not even be sampled")
    }

    func testInactiveApplicationCannotTrackEvenIfMainWindowStillReportsKey() {
        var sampler = MouseGazeSampler()
        let sample = sampler.sample(in: bounds, windowIsKey: true,
                                    applicationIsActive: false) {
            XCTFail("An inactive application must not read the pointer")
            return CGPoint(x: 900, y: 200)
        }
        XCTAssertNil(sample)
    }

    func testPointerOutsidePreviewDropsGazeAndReentryResumesTracking() {
        var sampler = MouseGazeSampler()
        let inside = sampler.sample(in: bounds, windowIsKey: true, applicationIsActive: true) {
            CGPoint(x: 700, y: 500)
        }
        XCTAssertEqual(inside?.point, CGPoint(x: 700, y: 500))

        for point in [CGPoint(x: 99, y: 500), CGPoint(x: 901, y: 500),
                      CGPoint(x: 500, y: 199), CGPoint(x: 500, y: 801)] {
            let outside = sampler.sample(in: bounds, windowIsKey: true, applicationIsActive: true) { point }
            XCTAssertNil(outside)
        }

        let resumed = sampler.sample(in: bounds, windowIsKey: true, applicationIsActive: true) {
            CGPoint(x: 700, y: 500)
        }
        XCTAssertEqual(resumed?.point, inside?.point)
        XCTAssertEqual(resumed?.didInteract, true)
    }

    func testRegainingFocusSamplesCurrentPointerOnceThenUsesFreshMovementBaseline() {
        var sampler = MouseGazeSampler()
        var pointer = CGPoint(x: 100, y: 800)
        var reads = 0
        let read = { reads += 1; return pointer }
        _ = sampler.sample(in: bounds, windowIsKey: true,
                           applicationIsActive: true, pointer: read)
        _ = sampler.sample(in: bounds, windowIsKey: false,
                           applicationIsActive: true, pointer: read)
        pointer = CGPoint(x: 500, y: 500)
        let resumed = sampler.sample(in: bounds, windowIsKey: true,
                                     applicationIsActive: true, pointer: read)
        XCTAssertEqual(reads, 2)
        XCTAssertEqual(resumed?.didInteract, true, "Focus recovery should wake an idle character")
        XCTAssertEqual(resumed?.point, pointer)

        let stationary = sampler.sample(in: bounds, windowIsKey: true,
                                        applicationIsActive: true, pointer: read)
        XCTAssertEqual(stationary?.didInteract, false, "The old background position must not cause a phantom move")
        pointer.x += 0.8
        XCTAssertEqual(sampler.sample(in: bounds, windowIsKey: true,
                                      applicationIsActive: true, pointer: read)?.didInteract, false)
        pointer.x += 0.8
        XCTAssertEqual(sampler.sample(in: bounds, windowIsKey: true,
                                      applicationIsActive: true, pointer: read)?.didInteract, true,
                       "Sub-threshold motion should accumulate from the accepted baseline")
    }
}
