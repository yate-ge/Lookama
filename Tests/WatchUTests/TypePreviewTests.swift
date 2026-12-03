import XCTest
@testable import WatchU

final class TypePreviewTests: XCTestCase {
    private func routine(_ type: AvatarType) -> TypePreviewRoutine {
        TypePreviewRoutine(type, rest: NativeBloubFrame.restGaze(at: TypeCardSample.newPreset(type).placement.position, type: type))
    }

    func testNewPresetCardsUseTheOriginalCharacterWithCardSpecificFraming() throws {
        let cases: [(AvatarType, String?, AvatarPlacement)] = [
            (.sprite, "pudding", .init(scale: 0.86, position: .init(x: 0, y: -0.12))),
            (.twoEyes, "donut", .init(scale: 1.38, position: .init(x: 0, y: -0.06))),
            (.bust, nil, .init(scale: 1.13, position: .init(x: 0.14, y: 0.03)))
        ]
        for (type, id, placement) in cases {
            var expected = AvatarManifest.starter(type)
            if let id { expected = try XCTUnwrap(AvatarManifest.builtIn.first { $0.id == id }) }
            expected.time = nil
            let sample = TypeCardSample.newPreset(type)
            XCTAssertEqual(sample.manifest, expected)
            XCTAssertEqual(sample.placement, placement)
            let editor = TypeCardSample.editor(type)
            XCTAssertEqual(editor.manifest, AvatarManifest.starter(type))
            XCTAssertEqual(editor.placement, .init(scale: 0.62, position: editor.manifest.position ?? .center))
        }
        let pudding = TypeCardSample.newPreset(.sprite).manifest
        XCTAssertEqual([pudding.bodyColor, pudding.eyeColor, pudding.backgroundColor], ["#AC8DE4", "#FAF0FF", "#170E24"])
        XCTAssertTrue(AvatarManifest.builtIn.first { $0.id == "donut" }?.time?.isEnabled == true)
    }

    func testEachLoopStartsAndEndsAtRest() {
        for type in AvatarType.allCases {
            let routine = routine(type)
            let beats = TypePreviewRoutine.beats(type, rest: routine.rest)
            XCTAssertEqual(beats.first, .init(at: 0, gaze: routine.rest))
            XCTAssertEqual(beats.last?.gaze, routine.rest)
            XCTAssertEqual(beats.last?.expression, .relaxed)
            XCTAssertEqual(beats.map(\.at), beats.map(\.at).sorted())
            XCTAssertLessThan(beats.last!.at, TypePreviewRoutine.length)
        }
    }

    func testACardOpensOnTheStillPose() {
        for type in AvatarType.allCases {
            var routine = routine(type)
            let cue = routine.step(at: 0, elapsed: 1.0 / 60)
            XCTAssertEqual(cue.gaze, routine.rest)
            XCTAssertEqual(cue.expression, .relaxed)
        }
    }

    func testThePlayIsTheSameEveryTimeAndSlowsWhenCalm() {
        for type in AvatarType.allCases {
            var a = routine(type), b = routine(type)
            var rates = Set<Float>()
            for frame in 0..<960 {
                let t = Double(frame) / 60
                let x = a.step(at: t, elapsed: 1.0 / 60), y = b.step(at: t, elapsed: 1.0 / 60)
                XCTAssertEqual(x.gaze, y.gaze)
                XCTAssertEqual(x.expression, y.expression)
                XCTAssertLessThanOrEqual(max(abs(x.gaze.x), abs(x.gaze.y)), 1)
                rates.insert(x.framesPerSecond)
            }
            XCTAssertEqual(rates, [FramePacing.calmRate, FramePacing.livelyRate], "\(type)")
        }
    }

    func testAPickedCharacterIsSurprisedAndThenGoesBackToItsLoop() {
        for type in AvatarType.allCases {
            for picked in [0.1, 3.0, 6.5] {
                var routine = routine(type), clock = 0.0
                func run(to end: Double, _ body: (AvatarCue) -> Void = { _ in }) {
                    while clock < end - 0.001 { body(routine.step(at: clock, elapsed: 1.0 / 60)); clock += 1.0 / 60 }
                }
                run(to: picked)
                routine.pick()
                let start = clock
                run(to: start + 0.09) { XCTAssertEqual($0.expression, .wide); XCTAssertNil($0.detail.symbol) }
                run(to: start + 0.12)
                run(to: start + 1.15) {
                    XCTAssertEqual($0.expression, .wide)
                    XCTAssertEqual($0.detail, ExpressionDetail(symbol: .exclamation))
                    XCTAssertEqual($0.framesPerSecond, FramePacing.livelyRate)
                }
                run(to: start + 1.25)
                run(to: start + 1.5) { XCTAssertEqual($0.expression, .relaxed); XCTAssertNil($0.detail.symbol) }
                var faces = Set<EyeExpression>()
                run(to: start + 12) { faces.insert($0.expression); XCTAssertNil($0.detail.symbol) }
                XCTAssertEqual(faces, Set(TypePreviewRoutine.beats(type, rest: routine.rest).map(\.expression)), "\(type)")
            }
        }
    }

    func testPickingAgainStartsTheSurpriseOver() {
        var routine = routine(.sprite)
        _ = routine.step(at: 2, elapsed: 1.0 / 60)
        routine.pick()
        _ = routine.step(at: 2.1, elapsed: 1.0 / 60)
        routine.pick()
        XCTAssertNil(routine.step(at: 3, elapsed: 1.0 / 60).detail.symbol)
        XCTAssertEqual(routine.step(at: 4.1, elapsed: 1.0 / 60).expression, .wide)
        XCTAssertEqual(routine.step(at: 4.3, elapsed: 1.0 / 60).expression, .relaxed)
    }

    func testANewFigureFacesLeftAndTheEditorsSamplesFaceTheFront() {
        XCTAssertEqual(AvatarManifest.starter(.bust).bustFacing, -35)
        XCTAssertEqual(AvatarManifest.sample(for: .bust).bustFacing, 0)
        XCTAssertEqual(AvatarManifest.figureSample(.marshmallow).bustFacing, 0)
    }

    func testSwitchingToAFigureFacesLeftTheFirstTimeAndKeepsItsFacingAfter() {
        var scheme = AvatarManifest.starter(.sprite)
        scheme.switchType(to: .bust)
        XCTAssertEqual(scheme.bustFacing, -35)
        scheme.facing = 35
        scheme.switchType(to: .twoEyes)
        scheme.switchType(to: .bust)
        XCTAssertEqual(scheme.bustFacing, 35)
    }

    func testAnOldFigureWithNoFacingStaysInFront() {
        var scheme = AvatarManifest.starter(.bust)
        scheme.facing = nil
        XCTAssertEqual(scheme.bustFacing, 0)
        var other = scheme
        other.switchType(to: .bust, figure: .marshmallow)
        XCTAssertEqual(other.bustFacing, 0)
        scheme.switchType(to: .sprite)
        scheme.switchType(to: .bust)
        XCTAssertEqual(scheme.bustFacing, 0)
    }
}
