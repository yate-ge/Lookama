import CoreGraphics
import XCTest
@testable import WatchU

final class StageTouchTests: XCTestCase {
    private let start = CGPoint(x: 200, y: 400)

    private func isTap(_ points: [CGPoint], step: TimeInterval) -> Bool {
        var touch = StageTouch()
        for (index, point) in points.dropLast().enumerated() { touch.move(to: point, at: Double(index) * step) }
        return touch.end(at: points.last!, at: Double(points.count - 1) * step)
    }

    func testAQuickStillTouchIsATap() {
        XCTAssertTrue(isTap([start, start], step: 0.08))
        XCTAssertTrue(isTap([start, CGPoint(x: 202, y: 401), CGPoint(x: 201, y: 403), start], step: 0.05))
    }

    func testAShakeThatEndsWhereItBeganIsNotATap() {
        var points: [CGPoint] = []
        for index in 0..<100 { points.append(CGPoint(x: start.x + (index.isMultiple(of: 2) ? 0 : 120), y: start.y)) }
        points.append(start)
        XCTAssertFalse(isTap(points, step: 0.032))
        XCTAssertFalse(isTap([start, CGPoint(x: 260, y: 400), start], step: 0.05))
    }

    func testACircleIsNotATap() {
        let circle = (0...24).map { index -> CGPoint in
            let angle = Double(index) / 24 * 2 * .pi
            return CGPoint(x: start.x + 40 * cos(angle), y: start.y + 40 * sin(angle))
        }
        XCTAssertFalse(isTap(circle, step: 0.02))
    }

    func testALongPressIsNotATap() {
        XCTAssertFalse(isTap([start, start, start], step: 0.4))
        XCTAssertTrue(isTap([start, start], step: StageTouch.longestTap))
    }

    func testEachTouchStartsAfresh() {
        var touch = StageTouch()
        touch.move(to: start, at: 0)
        touch.move(to: CGPoint(x: 300, y: 400), at: 0.1)
        XCTAssertFalse(touch.end(at: start, at: 0.2))
        touch.move(to: start, at: 5)
        XCTAssertTrue(touch.end(at: start, at: 5.1))
    }
}
