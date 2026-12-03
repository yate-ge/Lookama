import XCTest
@testable import WatchU

final class TimeResizeTests: XCTestCase {
    private struct Screen { let name: String; let size: CGSize; var insets = TimeLayout.Insets.zero
        var bounds: CGRect { CGRect(origin: .zero, size: size) }
        var shortSide: CGFloat { min(size.width, size.height) }
    }
    private let mac = Screen(name: "16:9", size: CGSize(width: 1920, height: 1080))
    private let phone = Screen(name: "iPhone portrait", size: CGSize(width: 393, height: 852),
                               insets: .init(top: 119, left: 0, bottom: 118, right: 0))
    private var screens: [Screen] {
        [mac, phone,
         Screen(name: "iPhone landscape", size: CGSize(width: 852, height: 393), insets: .init(top: 60, left: 59, bottom: 105, right: 59)),
         Screen(name: "iPad landscape", size: CGSize(width: 1366, height: 1024), insets: .init(top: 84, left: 0, bottom: 104, right: 0))]
    }

    private func manifest(_ type: AvatarType = .sprite, date: Bool = true, style: TimeStyle = .rounded) -> AvatarManifest {
        var manifest = AvatarManifest.starter(type)
        manifest.time = AvatarTimeDisplay(isEnabled: true, showsDate: date, style: style)
        return manifest
    }

    private func resolve(_ manifest: AvatarManifest, _ placement: AvatarPlacement, _ screen: Screen) -> AvatarComposition {
        AvatarComposition.resolve(manifest: manifest, placement: placement, in: screen.bounds, timeInsets: screen.insets)
    }

    private func resize(_ manifest: AvatarManifest, _ size: Double, from base: AvatarComposition, _ screen: Screen,
                        held: Bool = false) -> (placement: AvatarPlacement, limit: AvatarComposition.TimeLimit?) {
        AvatarComposition.resizeTime(to: size, from: base.placement, manifest: manifest, in: screen.bounds,
                                     timeInsets: screen.insets, side: held ? base.time?.side : nil)
    }

    private func share(_ composition: AvatarComposition, _ screen: Screen) -> Double {
        Double((composition.time?.fontSize ?? 0) / screen.shortSide)
    }

    private func start(_ type: AvatarType, x: Double = 0, scale: Double = 1, _ screen: Screen, date: Bool = true)
        -> (AvatarManifest, AvatarComposition) {
        let manifest = manifest(type, date: date)
        let y = manifest.position?.y ?? 0
        return (manifest, resolve(manifest, AvatarPlacement(scale: scale, position: .init(x: x, y: y)), screen))
    }

    func testTheTimeTakesTheRoomThereIsBeforeTheCharacterGivesWay() {
        let (manifest, base) = start(.sprite, x: -0.6, mac)
        let small = resize(manifest, 0.16, from: base, mac)
        XCTAssertEqual(small.placement.scale, base.placement.scale)
        XCTAssertNil(small.limit)
        XCTAssertEqual(share(resolve(manifest, small.placement, mac), mac), 0.16, accuracy: 0.002)
        let large = resize(manifest, 0.30, from: base, mac)
        XCTAssertLessThan(large.placement.scale, base.placement.scale)
        XCTAssertNil(large.limit)
        XCTAssertEqual(share(resolve(manifest, large.placement, mac), mac), 0.30, accuracy: 0.002)
    }

    func testACentredSpriteCanHaveALargerTime() {
        let (manifest, base) = start(.sprite, mac)
        let result = resize(manifest, share(base, mac) + 0.03, from: base, mac)
        XCTAssertNil(result.limit)
        XCTAssertGreaterThan(share(resolve(manifest, result.placement, mac), mac), share(base, mac) + 0.028)
    }

    func testTheCharacterStopsAtHalfItsSize() {
        let (manifest, base) = start(.sprite, x: -0.6, mac)
        let result = resize(manifest, 0.5, from: base, mac)
        XCTAssertEqual(result.limit, .avatar)
        XCTAssertGreaterThanOrEqual(result.placement.scale, base.placement.scale / 2 - 0.0001)
        XCTAssertLessThan(try XCTUnwrap(result.placement.timeSize), 0.5)
    }

    func testMakingTheTimeSmallerAgainGivesTheCharacterItsSizeBack() {
        let (manifest, base) = start(.sprite, x: -0.6, mac)
        XCTAssertLessThan(resize(manifest, 0.3, from: base, mac).placement.scale, base.placement.scale)
        XCTAssertEqual(resize(manifest, share(base, mac), from: base, mac).placement.scale, base.placement.scale)
    }

    func testAScreenTooNarrowLeavesTheCharacterAlone() {
        let (manifest, base) = start(.twoEyes, phone, date: false)
        let result = resize(manifest, 0.5, from: base, phone)
        XCTAssertEqual(result.limit, .screen)
        XCTAssertEqual(result.placement.scale, base.placement.scale, accuracy: 0.0001)
    }

    func testDraggingIsSmoothEverywhere() {
        for screen in screens {
            for type in AvatarType.allCases {
                for x in [0.0, -0.6] {
                    for date in [true, false] {
                        let (manifest, base) = start(type, x: x, screen, date: date)
                        var lastSize = 0.0, lastScale = Double.infinity
                        for step in 0...80 {
                            let wanted = 0.1 + Double(step) * 0.005
                            let result = resize(manifest, wanted, from: base, screen, held: true)
                            let label = "\(screen.name) \(type) x \(x) date \(date) wanted \(wanted)"
                            let drawn = AvatarComposition.resolve(manifest: manifest, placement: result.placement, in: screen.bounds,
                                                                  timeInsets: screen.insets, currentSide: base.time?.side)
                            guard let time = drawn.time else { XCTFail("no time: \(label)"); continue }
                            XCTAssertEqual(time.side, base.time?.side, label)
                            XCTAssertFalse(time.frame.intersects(drawn.safeArea.insetBy(dx: 0.01, dy: 0.01)), label)
                            let size = Double(time.fontSize / screen.shortSide)
                            XCTAssertEqual(size, result.placement.timeSize ?? -1, accuracy: 0.008, label)
                            XCTAssertGreaterThanOrEqual(size, lastSize - 0.002, label)
                            XCTAssertLessThanOrEqual(result.placement.scale, lastScale + 0.0001, label)
                            XCTAssertLessThanOrEqual(result.placement.scale, base.placement.scale + 0.0001, label)
                            if lastScale.isFinite { XCTAssertLessThan(lastScale - result.placement.scale, 0.12, "jump: \(label)") }
                            if base.time?.showsDate == true, wanted >= 0.14 { XCTAssertTrue(time.showsDate, label) }
                            let settled = resolve(manifest, result.placement, screen)
                            XCTAssertEqual(share(settled, screen), size, accuracy: 0.008, label)
                            lastSize = size
                            lastScale = result.placement.scale
                        }
                    }
                }
            }
        }
    }

    func testEnlargingTheCharacterStillShrinksTheTimeAndTheSizeIsRemembered() throws {
        let (manifest, base) = start(.sprite, x: -0.6, scale: 0.6, mac)
        let set = resize(manifest, 0.3, from: base, mac).placement
        let grown = AvatarComposition.constrain(set.at(scale: 1.2, position: set.position), from: set, manifest: manifest, in: mac.bounds).placement
        XCTAssertEqual(grown.timeSize, 0.3)
        XCTAssertLessThan(share(resolve(manifest, grown, mac), mac), 0.29)
        let back = AvatarComposition.constrain(grown.at(scale: set.scale, position: set.position), from: grown, manifest: manifest, in: mac.bounds).placement
        XCTAssertEqual(share(resolve(manifest, back, mac), mac), 0.3, accuracy: 0.002)
    }

    func testTheSizeSurvivesResolvingOtherScreensAndSaving() throws {
        let placement = AvatarPlacement(scale: 0.6, position: .init(x: 0.4, y: 0.1), timeSize: 0.22)
        for type in AvatarType.allCases {
            XCTAssertEqual(resolve(manifest(type), placement, mac).placement.timeSize, 0.22)
            XCTAssertEqual(AvatarDisplayLayout(placement: placement, aspectRatio: 16 / 9).placement(for: 0.46, type: type).timeSize, 0.22)
            XCTAssertEqual(placement.confined(to: type).timeSize, 0.22)
        }
        let saved = try JSONDecoder().decode(AvatarPlacement.self, from: JSONEncoder().encode(placement))
        XCTAssertEqual(saved, placement)
        let old = try JSONDecoder().decode(AvatarPlacement.self, from: Data(#"{"scale":1,"position":{"x":0,"y":0}}"#.utf8))
        XCTAssertNil(old.timeSize)
    }

    func testASizeOutOfRangeIsBroughtBack() {
        for size in [-1.0, 0, 9, .infinity, .nan] {
            let time = resolve(manifest(), AvatarPlacement(scale: 0.5, position: .init(x: -0.6, y: 0), timeSize: size), mac).time
            XCTAssertNotNil(time, "\(size)")
            XCTAssertLessThanOrEqual((time?.fontSize ?? 0) / 1080, 0.5001, "\(size)")
        }
    }

    func testSmallCopiesAgree() {
        for type in AvatarType.allCases {
            for x in [0.0, -0.6] {
                let (manifest, base) = start(type, x: x, mac)
                for wanted in stride(from: 0.1, through: 0.4, by: 0.02) {
                    let placement = resize(manifest, wanted, from: base, mac).placement
                    let full = resolve(manifest, placement, mac)
                    for width in [648.0, 96.0] {
                        let copy = AvatarComposition.resolve(manifest: manifest, placement: placement,
                                                             in: CGRect(x: 0, y: 0, width: width, height: width * 9 / 16), referenceShortSide: 1080)
                        XCTAssertEqual(copy.time?.side, full.time?.side, "\(type) \(x) \(wanted) \(width)")
                        XCTAssertEqual(copy.time?.showsDate, full.time?.showsDate, "\(type) \(x) \(wanted) \(width)")
                    }
                }
            }
        }
    }

    @MainActor
    private func withLibrary(_ body: (AvatarLibrary, () -> AvatarLibrary, ScreenSaverDisplay) throws -> Void) rethrows {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = UserDefaults.testSuite("watchu-tests")
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removeTestDomain(suite) }
        let display = ScreenSaverDisplay(id: "test", name: "Test", size: mac.size, pixelSize: mac.size)
        try body(AvatarLibrary(store: directory, defaults: defaults), { AvatarLibrary(store: directory, defaults: defaults) }, display)
    }

    @MainActor
    func testTheSizeIsSavedForThisScreenOnlyAndReachesTheScreenSaver() throws {
        try withLibrary { library, reopen, display in
            library.setShowsTime(true, on: display)
            library.editPlacement(on: display) { $0 = AvatarPlacement(scale: 0.7, position: .init(x: -0.6, y: 0)) }
            library.resizeTime(to: 0.2, from: library.composition(on: display), on: display)
            XCTAssertEqual(try XCTUnwrap(library.timeSize(on: display)), 0.2, accuracy: 0.002)
            library.editPlacement(on: display) { $0.position.y = 0.1 }
            XCTAssertEqual(try XCTUnwrap(library.timeSize(on: display)), 0.2, accuracy: 0.002)
            let again = reopen()
            XCTAssertEqual(try XCTUnwrap(again.timeSize(on: display)), 0.2, accuracy: 0.002)
            XCTAssertEqual(again.systemScreenSaverSnapshot().placement(on: display).timeSize, 0.2)
            XCTAssertEqual(again.selectedAvatar.manifest.time?.size, .medium)
        }
    }

    @MainActor
    func testGivingWayIsNotSaidAndTurningTheDateOnMakesRoom() throws {
        try withLibrary { library, _, display in
            library.setShowsTime(true, on: display)
            library.editPlacement(on: display) { $0 = AvatarPlacement(scale: 1, position: .init(x: 0, y: 0)) }
            library.setShowsDate(false, on: display)
            let base = library.composition(on: display)
            let size = try XCTUnwrap(library.timeSize(on: display))
            library.resizeTime(to: size + 0.04, from: base, on: display)
            XCTAssertLessThan(library.composition(on: display).placement.scale, base.placement.scale)
            XCTAssertNil(library.timeNotice, "the character is seen giving way, so nothing is said")
            library.resizeTime(to: size, from: base, on: display)
            XCTAssertNil(library.timeNotice)
            XCTAssertEqual(library.composition(on: display).placement.scale, base.placement.scale, accuracy: 0.001)
            library.resizeTime(to: 0.5, from: base, on: display)
            XCTAssertNotNil(library.timeNotice)
            library.setShowsDate(true, on: display)
            XCTAssertEqual(library.composition(on: display).time?.showsDate, true)
        }
    }

    func testTheCharacterShrinksNoMoreThanItMust() {
        for screen in screens {
            for x in [0.0, -0.6] {
                let (manifest, base) = start(.sprite, x: x, screen)
                for size in stride(from: 0.14, through: 0.5, by: 0.04) {
                    let result = resize(manifest, size, from: base, screen)
                    guard result.placement.scale < base.placement.scale - 0.03 else { continue }
                    let got = resolve(manifest, result.placement, screen)
                    var placement = result.placement
                    placement.scale += 0.02
                    let larger = resolve(manifest, placement, screen)
                    let losesDate = got.time?.showsDate == true && larger.time?.showsDate != true
                    XCTAssertTrue(losesDate || share(larger, screen) < share(got, screen),
                                  "\(screen.name) x \(x) size \(size)")
                }
            }
        }
    }
}
