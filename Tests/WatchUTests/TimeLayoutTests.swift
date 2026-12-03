import XCTest
@testable import WatchU

final class TimeLayoutTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private let landscape = CGSize(width: 1920, height: 1080)
    private let portrait = CGSize(width: 1080, height: 1920)

    private func request(_ screen: CGSize, avatar: CGRect, cap: CGFloat = TimeSize.medium.cap,
                         wantsDate: Bool = true, current: TimeLayout.Side? = nil) -> TimeLayout.Request {
        TimeLayout.Request(screen: screen, margin: min(screen.width, screen.height) * TimeLayout.marginRatio,
                           avatar: avatar, cap: cap, wantsDate: wantsDate, current: current)
    }

    private func centered(_ side: CGFloat, in screen: CGSize) -> CGRect {
        CGRect(x: (screen.width - side) / 2, y: (screen.height - side) / 2, width: side, height: side)
    }

    func testTimeNeverOverlapsTheCharacterAndKeepsItsGap() throws {
        for screen in [landscape, portrait] {
            for side in stride(from: 200.0, through: 900, by: 100) {
                for offset in [-300.0, 0, 300] {
                    let avatar = centered(side, in: screen).offsetBy(dx: offset, dy: offset / 2)
                    guard let placed = TimeLayout.place(request(screen, avatar: avatar)) else { continue }
                    XCTAssertFalse(placed.frame.intersects(avatar.insetBy(dx: -TimeLayout.gap + 0.01, dy: -TimeLayout.gap + 0.01)))
                    let safe = CGRect(origin: .zero, size: screen).insetBy(dx: 54 - 0.01, dy: 54 - 0.01)
                    XCTAssertTrue(safe.contains(placed.frame), "\(screen) \(side) \(offset)")
                    XCTAssertGreaterThanOrEqual(placed.fontSize, 108 - 0.01)
                }
            }
        }
    }

    func testLandscapePrefersTheRightAndPortraitPrefersBelowWhenSidesAreAlike() throws {
        let wide = try XCTUnwrap(TimeLayout.place(request(landscape, avatar: centered(500, in: landscape))))
        XCTAssertEqual(wide.side, .right)
        let tall = try XCTUnwrap(TimeLayout.place(request(portrait, avatar: centered(500, in: portrait))))
        XCTAssertEqual(tall.side, .bottom)
    }

    func testTimeGoesToTheRegionThatHoldsTheLargestTime() throws {
        let avatar = CGRect(x: 1200, y: 240, width: 600, height: 600)
        let placed = try XCTUnwrap(TimeLayout.place(request(landscape, avatar: avatar, cap: TimeSize.large.cap)))
        XCTAssertEqual(placed.side, .left)
        XCTAssertEqual(placed.frame.midX, (54 + 1200 - TimeLayout.gap) / 2, accuracy: 0.01)
        XCTAssertEqual(placed.frame.midY, 540, accuracy: 0.01)
    }

    func testSizeSettingCapsTheTimeByTheShortSide() throws {
        let small = CGRect(x: 100, y: 100, width: 150, height: 150)
        for size in TimeSize.allCases {
            let placed = try XCTUnwrap(TimeLayout.place(request(landscape, avatar: small, cap: size.cap)))
            XCTAssertEqual(placed.fontSize, 1080 * size.cap, accuracy: 0.01)
            XCTAssertTrue(placed.showsDate)
        }
        XCTAssertEqual(TimeSize.allCases.map(\.cap), [0.18, 0.26, 0.38])
    }

    func testDateAlwaysShowsAndStopsShrinkingBelowFourteenPercent() throws {
        let avatar = CGRect(x: 0, y: 0, width: 1920, height: 1080 - 54 - 240 - TimeLayout.gap)
        for style in TimeStyle.allCases {
            var request = request(landscape, avatar: avatar)
            request.style = style
            guard let placed = TimeLayout.place(request) else { XCTAssertNotEqual(style, .rounded); continue }
            XCTAssertEqual(placed.side, .bottom)
            XCTAssertTrue(placed.showsDate, "\(style)")
            XCTAssertGreaterThanOrEqual(placed.fontSize, 108, "\(style)")
            XCTAssertEqual(max(placed.fontSize, placed.dateBasis ?? 0), max(placed.fontSize, 151.2), accuracy: 0.01, "\(style)")
            XCTAssertLessThanOrEqual(placed.frame.height, 240.01, "\(style)")
            XCTAssertGreaterThanOrEqual(placed.frame.width, 151.2 * TimeLayout.dateWidthPerPoint - 0.01, "\(style)")
        }
        let roomy = try XCTUnwrap(TimeLayout.place(request(landscape, avatar: centered(300, in: landscape))))
        XCTAssertNil(roomy.dateBasis, "a large time sets the size of its date")
        let off = try XCTUnwrap(TimeLayout.place(request(landscape, avatar: centered(300, in: landscape), wantsDate: false)))
        XCTAssertFalse(off.showsDate)
    }

    func testTheRoomKeptForTheDateHoldsIt() throws {
        for language in [AppLanguage.english, .simplifiedChinese] {
            for month in 1...12 {
                for day in [20, 22, 23, 28, 29, 30] {
                    let date = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12)))
                    let text = TimeRenderer.text(at: date, language: language).date
                    XCTAssertLessThanOrEqual(TimeRenderer.dateWidth(text, size: 100), 160 + 0.5, "\(text)")
                }
            }
        }
    }

    func testCharacterTooLargeLeavesNoRoom() {
        XCTAssertNil(TimeLayout.place(request(landscape, avatar: centered(1080, in: landscape).insetBy(dx: -250, dy: 0))))
        XCTAssertFalse(TimeLayout.fits(request(landscape, avatar: CGRect(origin: .zero, size: landscape))))
        let barely = CGRect(x: 0, y: 0, width: 1920 - 54 - 108 * TimeLayout.widthPerPoint - TimeLayout.gap, height: 1080)
        XCTAssertEqual(TimeLayout.place(request(landscape, avatar: barely))?.fontSize ?? 0, 108, accuracy: 0.01)
        XCTAssertNil(TimeLayout.place(request(landscape, avatar: barely.insetBy(dx: -1, dy: 0))))
    }

    func testTimeStaysOnItsSideUntilAnotherIsClearlyBetter() throws {
        func avatar(leftRoom: CGFloat, rightRoom: CGFloat) -> CGRect {
            let left = 54 + leftRoom + TimeLayout.gap
            return CGRect(x: left, y: 0, width: 1920 - 54 - rightRoom - TimeLayout.gap - left, height: 1080)
        }
        let close = avatar(leftRoom: 440, rightRoom: 400)
        XCTAssertEqual(TimeLayout.place(request(landscape, avatar: close, current: .right))?.side, .right)
        XCTAssertEqual(TimeLayout.place(request(landscape, avatar: close, current: .left))?.side, .left)
        XCTAssertEqual(TimeLayout.place(request(landscape, avatar: close))?.side, .right)
        let clear = avatar(leftRoom: 520, rightRoom: 400)
        XCTAssertEqual(TimeLayout.place(request(landscape, avatar: clear, current: .right))?.side, .left)
        let gone = avatar(leftRoom: 520, rightRoom: 200)
        XCTAssertEqual(TimeLayout.place(request(landscape, avatar: gone, current: .right))?.side, .left)
    }

    func testLargestFindsTheUpperLimit() throws {
        XCTAssertEqual(try XCTUnwrap(TimeLayout.largest(in: 0.2...2) { $0 <= 1.37 }), 1.37, accuracy: 0.0001)
        XCTAssertEqual(TimeLayout.largest(in: 0.2...2) { _ in true }, 2)
        XCTAssertNil(TimeLayout.largest(in: 0.2...2) { _ in false })
    }

    func testTimeDisplayDecodesOldAndPartialManifests() throws {
        var saved = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(AvatarManifest.default)) as? [String: Any])
        XCTAssertNil(saved["time"])
        let old = try JSONDecoder().decode(AvatarManifest.self, from: JSONSerialization.data(withJSONObject: saved))
        XCTAssertNil(old.time)
        saved["time"] = ["enabled": true, "size": "huge"]
        let partial = try JSONDecoder().decode(AvatarManifest.self, from: JSONSerialization.data(withJSONObject: saved))
        XCTAssertEqual(partial.time, AvatarTimeDisplay(isEnabled: true, size: .medium, showsDate: true))
        var manifest = AvatarManifest.default
        manifest.time = AvatarTimeDisplay(isEnabled: true, size: .large, showsDate: false)
        let decoded = try JSONDecoder().decode(AvatarManifest.self, from: JSONEncoder().encode(manifest))
        XCTAssertEqual(decoded.time, manifest.time)
        XCTAssertEqual(AvatarTimeDisplay(), AvatarTimeDisplay(isEnabled: false, size: .medium, showsDate: true))
    }
}

final class AvatarCompositionTests: XCTestCase {
    override func setUp() { ShelvedFeatures.areOffered = true }
    override func tearDown() { ShelvedFeatures.areOffered = false }

    private let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)

    private func manifest(_ type: AvatarType = .sprite, time: Bool = true) -> AvatarManifest {
        var manifest = AvatarManifest.default
        manifest.type = type
        manifest.time = AvatarTimeDisplay(isEnabled: time)
        return manifest
    }

    func testSchemeWithoutTimeKeepsItsPlacement() {
        let placement = AvatarPlacement(scale: 2, position: .init(x: 0.4, y: -0.3))
        let composition = AvatarComposition.resolve(manifest: manifest(time: false), placement: placement, in: screen)
        XCTAssertEqual(composition.placement, placement)
        XCTAssertNil(composition.time)
    }

    func testTimeStaysOutOfTheSafeAreaForEveryPlacement() throws {
        for type in AvatarType.allCases {
            for bounds in [screen, CGRect(x: 0, y: 0, width: 1080, height: 1920), CGRect(x: 0, y: 0, width: 96, height: 54)] {
                for scale in [0.2, 0.6, 1, 1.5, 2] {
                    for x in [-2.0, -0.8, 0, 0.8, 2] {
                        for y in [-1.5, 0, 1.5] {
                            let composition = AvatarComposition.resolve(
                                manifest: manifest(type), placement: .init(scale: scale, position: .init(x: x, y: y)),
                                in: bounds, referenceShortSide: 1080)
                            let time = try XCTUnwrap(composition.time, "\(type) \(bounds.size) \(scale) \(x) \(y)")
                            XCTAssertFalse(time.frame.intersects(composition.safeArea))
                            XCTAssertLessThanOrEqual(composition.placement.scale, scale)
                        }
                    }
                }
            }
        }
    }

    func testTheDateShowsForEveryPlacement() throws {
        for type in AvatarType.allCases {
            for style in TimeStyle.allCases {
                for bounds in [screen, CGRect(x: 0, y: 0, width: 1080, height: 1920), CGRect(x: 0, y: 0, width: 96, height: 54)] {
                    for scale in [0.2, 1, 2] {
                        for (x, y) in [(0.0, 0.0), (0, 1.5), (0, -1.5), (0.8, 0), (-0.8, 0.5)] {
                            var scheme = manifest(type)
                            scheme.time?.style = style
                            let composition = AvatarComposition.resolve(
                                manifest: scheme, placement: .init(scale: scale, position: .init(x: x, y: y)),
                                in: bounds, referenceShortSide: 1080)
                            let label = "\(type) \(style) \(bounds.size) \(scale) \(x) \(y)"
                            let time = try XCTUnwrap(composition.time, label)
                            XCTAssertTrue(time.showsDate, label)
                            XCTAssertGreaterThanOrEqual(max(time.fontSize, time.dateBasis ?? 0),
                                                        min(bounds.width, bounds.height) * TimeLayout.dateRatio - 0.01, label)
                        }
                    }
                }
            }
        }
    }

    func testEyesKeepFortyPercentForTheDate() throws {
        let phone = CGRect(x: 0, y: 0, width: 852, height: 393)
        let insets = TimeLayout.Insets(top: 60, left: 59, bottom: 105, right: 59)
        func resolve(_ style: TimeStyle, date: Bool = true, scale: Double = 1) -> AvatarComposition {
            var scheme = manifest(.twoEyes)
            scheme.time?.style = style
            scheme.time?.showsDate = date
            return AvatarComposition.resolve(manifest: scheme, placement: .init(scale: scale, position: .center), in: phone, timeInsets: insets)
        }
        for style in TimeStyle.allCases {
            let composition = resolve(style)
            let time = try XCTUnwrap(composition.time, "\(style)")
            if time.showsDate {
                XCTAssertGreaterThanOrEqual(composition.placement.scale, 0.4, "\(style)")
            } else {
                XCTAssertEqual(composition.placement.scale, resolve(style, date: false).placement.scale, accuracy: 0.001, "\(style)")
            }
        }
        XCTAssertEqual(resolve(.rounded).time?.showsDate, true)
        XCTAssertEqual(resolve(.stacked).time?.showsDate, false)
        XCTAssertEqual(resolve(.stacked, scale: 0.2).time?.showsDate, true)
        XCTAssertEqual(resolve(.stacked, scale: 0.2).placement.scale, 0.2)
    }

    func testResizingATimeWithoutRoomForItsDateGivesTheSizeItSays() throws {
        let phone = CGRect(x: 0, y: 0, width: 852, height: 393)
        let insets = TimeLayout.Insets(top: 60, left: 59, bottom: 105, right: 59)
        var scheme = manifest(.twoEyes)
        scheme.time?.style = .stacked
        let base = AvatarComposition.resolve(manifest: scheme, placement: .init(scale: 1, position: .center), in: phone, timeInsets: insets)
        XCTAssertEqual(base.time?.showsDate, false)
        for size in stride(from: 0.1, through: 0.5, by: 0.01) {
            let result = AvatarComposition.resizeTime(to: size, from: base.placement, manifest: scheme, in: phone, timeInsets: insets)
            let drawn = AvatarComposition.resolve(manifest: scheme, placement: result.placement, in: phone, timeInsets: insets)
            XCTAssertEqual(drawn.time?.showsDate, false, "\(size)")
            XCTAssertEqual(Double(drawn.time?.fontSize ?? 0) / 393, result.placement.timeSize ?? -1, accuracy: 0.008, "\(size)")
        }
    }

    func testAScreenTooSmallForTheDateKeepsTheTime() throws {
        var found = false
        for inset in stride(from: 0.0, through: 480, by: 10) {
            let composition = AvatarComposition.resolve(
                manifest: manifest(.twoEyes), placement: .init(scale: 1, position: .center), in: screen,
                timeInsets: .init(top: inset, left: 0, bottom: inset, right: 0))
            if let time = composition.time, !time.showsDate { found = true }
        }
        XCTAssertTrue(found)
    }

    func testOversizedCharacterShrinksToTheLimitWhenTimeIsShown() throws {
        let composition = AvatarComposition.resolve(manifest: manifest(), placement: .init(scale: 2, position: .center), in: screen)
        XCTAssertLessThan(composition.placement.scale, 2)
        XCTAssertGreaterThan(composition.placement.scale, 1)
        let time = try XCTUnwrap(composition.time)
        XCTAssertEqual(time.fontSize, 108, accuracy: 0.5)
        let larger = AvatarPlacement(scale: composition.placement.scale + 0.01, position: .center)
        XCTAssertLessThan(AvatarComposition.resolve(manifest: manifest(), placement: larger, in: screen).placement.scale,
                          larger.scale)
    }

    func testHatBelongsToTheSafeArea() {
        var hatted = manifest()
        hatted.accessories = [.hat]
        let bare = AvatarComposition.footprint(of: manifest()).safe
        let withHat = AvatarComposition.footprint(of: hatted).safe
        XCTAssertLessThan(withHat.minY, bare.minY)
        XCTAssertEqual(withHat.maxY, bare.maxY)
    }

    func testGlowIsNotPartOfTheSafeArea() {
        var plain = manifest(), glowing = manifest()
        plain.glow = AvatarGlow(isEnabled: false)
        glowing.glow = AvatarGlow(isEnabled: true, size: 2, brightness: 1)
        XCTAssertEqual(AvatarComposition.footprint(of: plain).safe, AvatarComposition.footprint(of: glowing).safe)
        plain.type = .twoEyes; glowing.type = .twoEyes
        XCTAssertEqual(AvatarComposition.footprint(of: plain).safe, AvatarComposition.footprint(of: glowing).safe)
    }

    func testTwoEyesSafeAreaLeavesRoomForTheHeadToTurn() {
        let footprint = AvatarComposition.footprint(of: manifest(.twoEyes))
        XCTAssertEqual(footprint.eyes.size, CGSize(width: 96 * 2.3, height: 96))
        XCTAssertEqual(footprint.safe.width, 96 * 2.3 + 96 * 0.9, accuracy: 0.001)
        XCTAssertEqual(footprint.safe.maxY, footprint.eyes.maxY + 96 * 0.4, accuracy: 0.001)
        XCTAssertEqual(footprint.safe.minY, footprint.eyes.minY - 96 * 0.4, accuracy: 0.001)
        XCTAssertLessThan(footprint.safe(symbolOnLeft: false).minY, footprint.eyes.minY - 96 * 0.4)
        XCTAssertEqual(footprint.safe(symbolOnLeft: false), footprint.safe(symbolOnLeft: true), "on Eyes the symbol has one place")
    }

    private static let expressions: [EyeExpression] = [.neutral, .wide, .squint, .drowsy, .relaxed, .sleeping, .bored, .annoyed, .dizzy]
    private static let gazes = [CGPoint.zero, CGPoint(x: 1, y: 1), CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 1),
                                CGPoint(x: 1, y: 0), CGPoint(x: 0, y: -1)]

    private func everyFrame(of manifest: AvatarManifest, _ body: (NativeBloubFrame, EyeExpression) -> Void) {
        for expression in Self.expressions {
            for gaze in Self.gazes {
                let engine = NativeBloubEngine()
                engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 0)
                engine.update(manifest: manifest, gaze: gaze, expression: expression, atTime: 1)
                for step in 0..<40 { body(engine.frame(atTime: 1 + Double(step) * 0.11), expression) }
                engine.update(manifest: manifest, gaze: .zero, expression: .neutral, atTime: 5.4)
                for step in 0..<14 { body(engine.frame(atTime: 5.4 + Double(step) * 0.11), .neutral) }
            }
        }
    }

    func testEveryBodyAndHatStaysInsideTheSafeArea() {
        for shape in AvatarCatalog.shapeOptions.map(\.id) {
            var scheme = manifest()
            scheme.bodyShape = shape
            scheme.accessories = [.hat]
            let hatted = AvatarComposition.footprint(of: scheme).safe.insetBy(dx: -0.5, dy: -0.5)
            scheme.accessories = nil
            let bare = AvatarComposition.footprint(of: scheme).safe.insetBy(dx: -0.5, dy: -0.5)
            var body = CGRect.null, hat = CGRect.null
            everyFrame(of: scheme) { frame, _ in
                body = body.union(frame.bodyPath.boundingBoxOfPath)
                for path in NativeAvatarAccessories.headwearSilhouette([.hat], frame: frame) { hat = hat.union(path.boundingBoxOfPath) }
            }
            XCTAssertTrue(bare.contains(body), "\(shape): body reaches \(body), safe area is \(bare)")
            XCTAssertTrue(hatted.contains(hat), "\(shape): hat reaches \(hat), safe area is \(hatted)")
        }
    }

    func testTwoEyesStayInsideTheSafeAreaAndZsRiseBetweenThem() {
        for (size, spacing, pupils) in [(1.0, 1.3, true), (1.6, 1.6, true), (0.5, 1.1, true), (1.0, 1.3, false), (1.6, 1.6, false), (1.0, 1.6, false)] {
            var scheme = manifest(.twoEyes)
            scheme.eyeSize = size
            scheme.eyeSpacing = spacing
            scheme.eyes = AvatarEyes(pupils: pupils)
            let footprint = AvatarComposition.footprint(of: scheme)
            everyFrame(of: scheme) { frame, expression in
                let eyeCount = expression == .neutral ? frame.eyes.count : 2
                for (index, eye) in frame.eyes.enumerated() {
                    let box = eye.path.boundingBoxOfPath.applying(eye.transform)
                    if index < min(eyeCount, expression == .drowsy || expression == .sleeping ? 2 : 4), expression != .neutral {
                        XCTAssertTrue(footprint.safe.insetBy(dx: -0.5, dy: -0.5).contains(box), "\(expression) \(size): \(box)")
                    } else if expression == .sleeping {
                        XCTAssertGreaterThanOrEqual(box.minX, footprint.eyes.minX)
                        XCTAssertLessThanOrEqual(box.maxX, footprint.eyes.maxX)
                    }
                }
            }
        }
    }

    func testEyesStayOnScreen() {
        for type in AvatarType.allCases {
            let scheme = manifest(type, time: false)
            let composition = AvatarComposition.resolve(manifest: scheme, placement: .init(scale: 1, position: .init(x: 2, y: -2)),
                                                        in: screen)
            let layout = NativeAvatarLayout.placement(in: screen, sizeMultiplier: composition.placement.scale, type: type)
            let center = layout.center(at: composition.placement.position)
            let eyes = AvatarComposition.footprint(of: scheme).eyes
            let onScreen = CGRect(x: center.x + eyes.minX * layout.scale, y: center.y + eyes.minY * layout.scale,
                                  width: eyes.width * layout.scale, height: eyes.height * layout.scale)
            XCTAssertTrue(screen.insetBy(dx: -2, dy: -2).contains(onScreen), "\(type)")
            if type.centersHorizontally {
                XCTAssertEqual(onScreen.midX, screen.midX, accuracy: 2, "\(type)")
                XCTAssertEqual(onScreen.minY, screen.minY, accuracy: 2, "\(type)")
            } else {
                XCTAssertEqual(onScreen.maxX, screen.maxX, accuracy: 2, "\(type)")
            }
        }
    }

    func testGrowingStopsAtTheLimitAndSaysSo() {
        let current = AvatarPlacement(scale: 1, position: .center)
        let result = AvatarComposition.constrain(.init(scale: 2, position: .center), from: current, manifest: manifest(), in: screen)
        XCTAssertEqual(result.limit, .size)
        XCTAssertLessThan(result.placement.scale, 2)
        XCTAssertGreaterThan(result.placement.scale, 1)
        let free = AvatarComposition.constrain(.init(scale: 2, position: .center), from: current,
                                               manifest: manifest(time: false), in: screen)
        XCTAssertNil(free.limit)
        XCTAssertEqual(free.placement.scale, 2)
    }

    func testMovingStopsWhereTheTimeNoLongerFits() throws {
        let limit = try XCTUnwrap(TimeLayout.largest(in: 0.2...2) {
            AvatarComposition.resolve(manifest: self.manifest(), placement: .init(scale: $0, position: .center), in: self.screen)
                .placement.scale == $0
        })
        let scale = limit + 0.15
        let start = AvatarComposition.resolve(manifest: manifest(), placement: .init(scale: scale, position: .init(x: -1, y: 0)), in: screen)
        XCTAssertEqual(start.placement.scale, scale, "the starting point should fit")
        let result = AvatarComposition.constrain(.init(scale: scale, position: .center), from: start.placement,
                                                 manifest: manifest(), in: screen)
        XCTAssertEqual(result.limit, .position)
        XCTAssertEqual(result.placement.scale, scale)
        XCTAssertLessThan(result.placement.position.x, 0)
        XCTAssertGreaterThan(result.placement.position.x, -1)
        let jump = AvatarComposition.constrain(.init(scale: scale, position: .center), from: start.placement,
                                               manifest: manifest(), in: screen, shrinksToFit: true)
        XCTAssertEqual(jump.limit, .size)
        XCTAssertEqual(jump.placement.position, .center)
        XCTAssertEqual(jump.placement.scale, limit, accuracy: 0.001)
    }

    func testSmallCopyOfTheScreenShowsTheSameComposition() throws {
        let placement = AvatarPlacement(scale: 0.9, position: .init(x: -0.5, y: 0.2))
        let full = AvatarComposition.resolve(manifest: manifest(), placement: placement, in: screen)
        let small = AvatarComposition.resolve(manifest: manifest(), placement: placement,
                                              in: CGRect(x: 0, y: 0, width: 960, height: 540), referenceShortSide: 1080)
        let fullTime = try XCTUnwrap(full.time), smallTime = try XCTUnwrap(small.time)
        XCTAssertEqual(smallTime.side, fullTime.side)
        XCTAssertEqual(smallTime.fontSize * 2, fullTime.fontSize, accuracy: 0.01)
        XCTAssertEqual(smallTime.frame.midX * 2, fullTime.frame.midX, accuracy: 0.01)
    }
}
