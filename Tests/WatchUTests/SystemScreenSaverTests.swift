import XCTest
@testable import WatchU

final class SystemScreenSaverTests: XCTestCase {
    func testOnlyTheMainDisplayShowsTheAvatar() {
        XCTAssertEqual(ScreenSaverScreenRole.role(isPreview: false, isMainDisplay: true), .avatar)
        XCTAssertEqual(ScreenSaverScreenRole.role(isPreview: false, isMainDisplay: false), .blank)
        XCTAssertEqual(ScreenSaverScreenRole.role(isPreview: true, isMainDisplay: false), .avatar)
        XCTAssertEqual(ScreenSaverScreenRole.role(isPreview: false, isMainDisplay: nil), .avatar)
    }

    @MainActor
    func testExactlyOneConnectedScreenIsTheMainDisplay() {
        XCTAssertEqual(NSScreen.screens.filter(\.isMainDisplay).count, NSScreen.screens.isEmpty ? 0 : 1)
    }

    @MainActor
    func testInstallUpdateAndReadSavedAppearance() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Bundled.saver", isDirectory: true)
        let sourceExecutable = try makeSaver(at: source, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let destination = root.appendingPathComponent("Screen Savers", isDirectory: true)
        let installed = destination.appendingPathComponent("Lookama.saver/Contents/MacOS/Saver")
        let controller = SystemScreenSaverController(installDirectory: destination, bundledSaver: source)

        let display = ScreenSaverDisplay(id: "screen", name: "", size: CGSize(width: 1600, height: 900),
                                         pixelSize: CGSize(width: 1600, height: 900))
        let placement = AvatarPlacement(scale: 0.8, position: AvatarPosition(x: 0.3, y: -0.2))
        var manifest = AvatarManifest.default
        manifest.backgroundColor = "#24579A"
        let snapshot = SystemScreenSaverSnapshot(manifest: manifest, layouts: [
            display.id: AvatarDisplayLayout(placement: placement, aspectRatio: display.aspectRatio)
        ])
        try controller.install(snapshot: snapshot)

        XCTAssertTrue(controller.isInstalled)
        XCTAssertEqual(try Data(contentsOf: installed), Data("original".utf8))
        let saved = try XCTUnwrap(SystemScreenSaverSnapshot.read(in: destination))
        XCTAssertEqual(saved.manifest, manifest)
        XCTAssertEqual(saved.placement(on: display), placement)

        try Data("updated".utf8).write(to: sourceExecutable)
        manifest.backgroundColor = "#146145"
        try controller.install(snapshot: SystemScreenSaverSnapshot(manifest: manifest, layouts: [:]))

        XCTAssertEqual(try Data(contentsOf: installed), Data("updated".utf8))
        XCTAssertEqual(SystemScreenSaverSnapshot.read(in: destination)?.manifest, manifest)
    }

    @MainActor
    func testInstallLeavesAnotherModuleInPlace() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Bundled.saver", isDirectory: true)
        _ = try makeSaver(at: source, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let installed = root.appendingPathComponent("Lookama.saver", isDirectory: true)
        let executable = try makeSaver(at: installed, identifier: "studio.watchu.test.different-saver")
        let controller = SystemScreenSaverController(installDirectory: root, bundledSaver: source)

        XCTAssertThrowsError(try controller.install(snapshot: SystemScreenSaverSnapshot(manifest: .default, layouts: [:])))
        XCTAssertEqual(try Data(contentsOf: executable), Data("original".utf8))
        XCTAssertNil(SystemScreenSaverSnapshot.read(in: root))
    }

    @MainActor
    func testModuleFromBeforeTheRenameIsReplacedAtLaunch() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Bundled.saver", isDirectory: true)
        _ = try makeSaver(at: source, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let destination = root.appendingPathComponent("Screen Savers", isDirectory: true)
        let legacy = destination.appendingPathComponent("WatchU.saver", isDirectory: true)
        _ = try makeSaver(at: legacy, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let controller = SystemScreenSaverController(installDirectory: destination, bundledSaver: source,
                                                     readSelection: { .notChosen })

        controller.updateInstalledModule(snapshot: SystemScreenSaverSnapshot(manifest: .default, layouts: [:]))

        XCTAssertTrue(controller.isInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacy.path))
        XCTAssertEqual(controller.setupState, .notChosen)
    }

    @MainActor
    func testAnotherModuleWithTheOldNameIsLeftAlone() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Bundled.saver", isDirectory: true)
        _ = try makeSaver(at: source, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let other = root.appendingPathComponent("WatchU.saver", isDirectory: true)
        _ = try makeSaver(at: other, identifier: "studio.watchu.test.different-saver")
        let controller = SystemScreenSaverController(installDirectory: root, bundledSaver: source)

        controller.updateInstalledModule(snapshot: SystemScreenSaverSnapshot(manifest: .default, layouts: [:]))
        XCTAssertFalse(controller.isInstalled, "an account that never installed ours is left alone")
        try controller.install(snapshot: SystemScreenSaverSnapshot(manifest: .default, layouts: [:]))
        XCTAssertTrue(controller.isInstalled)
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
    }

    @MainActor
    func testStartWaitsUntilWatchUIsInstalledThenRefreshesTheModule() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Bundled.saver", isDirectory: true)
        let sourceExecutable = try makeSaver(at: source, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let destination = root.appendingPathComponent("Screen Savers", isDirectory: true)
        var launches = 0
        var failures: [AppMessage] = []
        let controller = SystemScreenSaverController(installDirectory: destination, bundledSaver: source) { completion in
            launches += 1
            if launches == 2 { completion(CocoaError(.fileNoSuchFile)) } else { completion(nil) }
        }
        var manifest = AvatarManifest.default
        manifest.backgroundColor = "#24579A"
        let snapshot = SystemScreenSaverSnapshot(manifest: manifest, layouts: [:])

        XCTAssertFalse(controller.start(snapshot: snapshot) { failures.append($0) })
        XCTAssertEqual(launches, 0)
        XCTAssertFalse(controller.isInstalled)

        try controller.install(snapshot: SystemScreenSaverSnapshot(manifest: .default, layouts: [:]))
        try Data("updated".utf8).write(to: sourceExecutable)
        XCTAssertTrue(controller.start(snapshot: snapshot) { failures.append($0) })
        XCTAssertEqual(launches, 1)
        XCTAssertNil(controller.error)
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("Lookama.saver/Contents/MacOS/Saver")),
                       Data("updated".utf8))
        XCTAssertEqual(SystemScreenSaverSnapshot.read(in: destination)?.manifest, manifest)

        XCTAssertTrue(controller.start(snapshot: snapshot) { failures.append($0) })
        XCTAssertEqual(failures.count, 1)
        XCTAssertEqual(controller.error, failures.first)
    }

    func testLoginPromptFollowsInputAfterTheSaverStarts() {
        let prompt = SystemLoginPrompt(saverStartedAt: 100)
        XCTAssertFalse(prompt.isShowing(idle: 0.5, at: 100), "the click that started the saver")
        XCTAssertFalse(prompt.isShowing(idle: 0.4, at: 101.2), "still within the grace period")
        XCTAssertFalse(prompt.isShowing(idle: 42.5, at: 142), "nothing touched since")
        XCTAssertTrue(prompt.isShowing(idle: 0.02, at: 142.5))
        XCTAssertTrue(prompt.isShowing(idle: 29.9, at: 172.4))
        XCTAssertFalse(prompt.isShowing(idle: 30, at: 172.5))
        XCTAssertTrue(prompt.isShowing(idle: 0.5, at: 176), "and raises it on the next one")
        XCTAssertFalse(prompt.isShowing(idle: .infinity, at: 176))
        XCTAssertFalse(prompt.isShowing(idle: -1, at: 176))
    }

    func testOnlyAClickOrKeyPressThatRaisesTheLoginPromptStartlesTheCharacter() {
        let raisedAt: TimeInterval = 200
        XCTAssertTrue(SystemLoginPrompt.raisedByPress(at: raisedAt, keyIdle: 0.3, buttonIdle: .infinity, now: 200.3),
                      "the key press that raised the prompt")
        XCTAssertTrue(SystemLoginPrompt.raisedByPress(at: raisedAt, keyIdle: 600, buttonIdle: 0.05, now: 200.3),
                      "a tap whose cursor jitter raised the prompt a moment before")
        XCTAssertFalse(SystemLoginPrompt.raisedByPress(at: raisedAt, keyIdle: 600, buttonIdle: 0.1, now: 203),
                       "the mouse moved first, so the character already noticed the user")
        XCTAssertFalse(SystemLoginPrompt.raisedByPress(at: raisedAt, keyIdle: 600, buttonIdle: 4, now: 202),
                       "the last click was before the prompt")
        XCTAssertFalse(SystemLoginPrompt.raisedByPress(at: raisedAt, keyIdle: .infinity, buttonIdle: .infinity, now: 205))
        XCTAssertFalse(SystemLoginPrompt.raisedByPress(at: raisedAt, keyIdle: -1, buttonIdle: .infinity, now: 205))
        XCTAssertTrue(SystemLoginPrompt.stillDeciding(raisedAt: raisedAt, at: 200.2))
        XCTAssertFalse(SystemLoginPrompt.stillDeciding(raisedAt: raisedAt, at: 200.5))

        let resting = InteractionPose(expression: .relaxed, gaze: .pointer(CGPoint(x: 10, y: 20)), intensity: 0.3,
                                      variant: 2, drowsiness: 0.4, symbol: .z)
        let startled = SystemScreenSaverInteraction.startled(resting)
        let seen = Responses.table[.newcomer]![0]
        XCTAssertEqual(seen.symbol, .exclamation, "the same surprise as seeing someone on camera")
        XCTAssertEqual(startled.expression, seen.expression)
        XCTAssertEqual(startled.intensity, seen.intensity)
        XCTAssertEqual(startled.variant, seen.variant)
        XCTAssertEqual(startled.symbol, .exclamation)
        XCTAssertEqual(startled.gaze, resting.gaze)
        XCTAssertEqual(startled.drowsiness, resting.drowsiness)
    }

    func testCharacterLooksAwayFromThePasswordFieldWhileTyping() {
        XCTAssertTrue(SystemLoginPrompt.isTyping(keyIdle: 0.02))
        XCTAssertTrue(SystemLoginPrompt.isTyping(keyIdle: 3.9))
        XCTAssertFalse(SystemLoginPrompt.isTyping(keyIdle: 4))
        XCTAssertFalse(SystemLoginPrompt.isTyping(keyIdle: .infinity))
        XCTAssertTrue(SystemLoginPrompt.isTyping(keyIdle: 0.5, pointerIdle: 6))
        XCTAssertFalse(SystemLoginPrompt.isTyping(keyIdle: 2, pointerIdle: 0.1))

        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let left = SystemLoginPrompt.gazeAway(from: CGPoint(x: 500, y: 540), in: screen)
        let right = SystemLoginPrompt.gazeAway(from: CGPoint(x: 1400, y: 540), in: screen)
        let centered = SystemLoginPrompt.gazeAway(from: CGPoint(x: 960, y: 540), in: screen)
        XCTAssertLessThan(left.x, 0)
        XCTAssertGreaterThan(right.x, 0)
        XCTAssertGreaterThan(centered.x, 0)
        for gaze in [left, right, centered] { XCTAssertLessThan(gaze.y, 0) }
    }

    func testPoseCarriesTheLoginPromptFlag() throws {
        for expression in EyeExpression.allCases where expression != .neutral {
            for showing in [false, true] {
                let pose = SystemScreenSaverPose(gaze: CGPoint(x: 0.25, y: -0.5), expression: expression,
                                                 loginPromptIsShowing: showing)
                let unpacked = try XCTUnwrap(SystemScreenSaverPose.unpack(pose.packed(sequence: 7)))
                XCTAssertEqual(unpacked.pose.expression, expression)
                XCTAssertEqual(unpacked.pose.loginPromptIsShowing, showing)
                XCTAssertEqual(unpacked.pose.gaze.y, -0.5, accuracy: 0.001)
            }
        }
        let neutral = SystemScreenSaverPose(gaze: .zero, expression: .neutral).packed(sequence: 1)
        XCTAssertEqual(SystemScreenSaverPose.unpack(neutral)?.pose.expression, .relaxed)
    }

    func testPoseCarriesIntensityVariantAndDrowsiness() throws {
        let pose = SystemScreenSaverPose(gaze: CGPoint(x: -0.3, y: 0.7), expression: .squint,
                                         intensity: 0.6, variant: 2, drowsiness: 7.0 / 15)
        let unpacked = try XCTUnwrap(SystemScreenSaverPose.unpack(pose.packed(sequence: 3))).pose
        XCTAssertEqual(unpacked.intensity, 0.6, accuracy: 1.0 / 30)
        XCTAssertEqual(unpacked.variant, 2)
        XCTAssertEqual(unpacked.drowsiness, 7.0 / 15, accuracy: 0.0001)
        XCTAssertEqual(unpacked.gaze.x, -0.3, accuracy: 0.001)
        XCTAssertEqual(unpacked.gaze.y, 0.7, accuracy: 0.001)
        let wild = SystemScreenSaverPose(gaze: CGPoint(x: -4, y: CGFloat.nan), expression: .wide,
                                         intensity: 3, variant: 12, drowsiness: -1)
        let clamped = try XCTUnwrap(SystemScreenSaverPose.unpack(wild.packed(sequence: 3))).pose
        XCTAssertEqual(clamped.expression, .wide)
        XCTAssertEqual(clamped.intensity, 1)
        XCTAssertEqual(clamped.variant, 7)
        XCTAssertEqual(clamped.drowsiness, 0)
        XCTAssertEqual(clamped.gaze.x, -1, accuracy: 0.001)
        XCTAssertEqual(clamped.gaze.y, 0)
    }

    func testTheSymbolGoesFromTheStateToTheModuleRenderer() throws {
        var state = InteractionPose()
        state.expression = .squint
        state.intensity = 0.6
        state.symbol = .heart
        XCTAssertEqual(state.detail.symbol, .heart)
        let sent = SystemScreenSaverPose(gaze: .zero, expression: state.expression, intensity: state.intensity,
                                         variant: state.variant, drowsiness: state.drowsiness, symbol: state.symbol)
        let received = try XCTUnwrap(SystemScreenSaverPose.unpack(sent.packed(sequence: 7))).pose
        XCTAssertEqual(received.detail.symbol, .heart)
        XCTAssertEqual(received.detail.intensity, 0.6, accuracy: 1.0 / 15)
        state.symbol = nil
        XCTAssertNil(state.detail.symbol)
    }

    func testPoseCarriesTheSymbol() throws {
        for symbol in [nil] + ExpressionSymbol.allCases.map(Optional.some) {
            let pose = SystemScreenSaverPose(gaze: CGPoint(x: 0.4, y: -0.2), expression: .wide, loginPromptIsShowing: true,
                                             drowsiness: 1, symbol: symbol)
            let unpacked = try XCTUnwrap(SystemScreenSaverPose.unpack(pose.packed(sequence: SystemScreenSaverPose.maxSequence))).pose
            XCTAssertEqual(unpacked.symbol, symbol)
            XCTAssertEqual(unpacked.drowsiness, 1)
            XCTAssertTrue(unpacked.loginPromptIsShowing)
        }
        XCTAssertEqual(ExpressionSymbol.exclamation.rawValue, 1)
        XCTAssertEqual(ExpressionSymbol.stars.rawValue, 11)
        XCTAssertTrue(ExpressionSymbol.allCases.allSatisfy { (1...15).contains($0.rawValue) })
        let word = SystemScreenSaverPose(gaze: .zero, expression: .relaxed).packed(sequence: 1) | 15 << 44
        XCTAssertNil(SystemScreenSaverPose.unpack(word)?.pose.symbol)
        XCTAssertNotNil(SystemScreenSaverPose.unpack(word))
    }

    func testExpressionNumbersAreFixed() {
        let numbers: [(UInt64, EyeExpression)] = [(1, .wide), (2, .squint), (3, .drowsy), (4, .relaxed),
                                                  (5, .sleeping), (6, .bored), (7, .annoyed), (9, .dizzy)]
        for (number, expression) in numbers {
            XCTAssertEqual(SystemScreenSaverPose.expressionNumbers[expression], number)
        }
        XCTAssertFalse(SystemScreenSaverPose.expressionNumbers.values.contains(0))
        XCTAssertFalse(SystemScreenSaverPose.expressionNumbers.values.contains(8))
        XCTAssertEqual(Set(SystemScreenSaverPose.expressionNumbers.values).count, numbers.count)
    }

    func testAWordFromBeforeTheVersionFieldStillReads() throws {
        func old(sequence: UInt64, index: UInt64, login: Bool, x: Double, y: Double) -> UInt64 {
            func c(_ v: Double) -> UInt64 { UInt64(UInt16(bitPattern: Int16((v * 32767).rounded()))) }
            return sequence << 40 | (index | (login ? 0x80 : 0)) << 32 | c(y) << 16 | c(x)
        }
        let annoyed = try XCTUnwrap(SystemScreenSaverPose.unpack(old(sequence: 0xFF_FFFF, index: 7, login: true, x: -0.42, y: 0.5)))
        XCTAssertEqual(annoyed.sequence, 0xFF_FFFF)
        XCTAssertEqual(annoyed.pose.expression, .annoyed)
        XCTAssertTrue(annoyed.pose.loginPromptIsShowing)
        XCTAssertEqual(annoyed.pose.gaze.x, -0.42, accuracy: 0.0001)
        XCTAssertEqual(annoyed.pose.gaze.y, 0.5, accuracy: 0.0001)
        XCTAssertEqual(annoyed.pose.intensity, 1)
        XCTAssertEqual(SystemScreenSaverPose.unpack(old(sequence: 1, index: 8, login: false, x: 0, y: 0))?.pose.expression, .relaxed)
        XCTAssertEqual(SystemScreenSaverPose.unpack(old(sequence: 1, index: 0, login: false, x: 0, y: 0))?.pose.expression, .relaxed)
        XCTAssertNil(SystemScreenSaverPose.unpack(old(sequence: 0, index: 2, login: false, x: 0, y: 0)))
    }

    func testAModuleFromBeforeTheVersionFieldIgnoresTheNewWord() {
        let oldCount = 10
        for expression in EyeExpression.allCases {
            let word = SystemScreenSaverPose(gaze: CGPoint(x: 0.9, y: -0.9), expression: expression,
                                             loginPromptIsShowing: true, drowsiness: 1).packed(sequence: 0xFFFF)
            XCTAssertNotEqual(word >> 40, 0, "the old module saw a sequence")
            XCTAssertGreaterThanOrEqual(Int((word >> 32) & 0x7F), oldCount)
            XCTAssertNotEqual((word >> 32) & 0x80, 0, "the login prompt keeps its bit")
        }
    }

    func testUnknownNumbersAndNewerVersions() {
        let calm = SystemScreenSaverPose(gaze: .zero, expression: .relaxed).packed(sequence: 5)
        let numberMask: UInt64 = 0x1F << 31
        for number: UInt64 in [0, 8, 10, 31] {
            let word = calm & ~numberMask | number << 31
            XCTAssertEqual(SystemScreenSaverPose.unpack(word)?.pose.expression, .relaxed, "number \(number)")
        }
        for version: UInt64 in 2...7 {
            XCTAssertNil(SystemScreenSaverPose.unpack(calm & ~(0x7 << 36) | version << 36))
        }
    }

    func testPoseSurvivesTheNotificationStateWord() throws {
        let pose = SystemScreenSaverPose(gaze: CGPoint(x: -0.42, y: 3), expression: .annoyed)
        let unpacked = try XCTUnwrap(SystemScreenSaverPose.unpack(pose.packed(sequence: SystemScreenSaverPose.maxSequence)))
        XCTAssertEqual(unpacked.sequence, SystemScreenSaverPose.maxSequence)
        XCTAssertEqual(unpacked.pose.expression, .annoyed)
        XCTAssertEqual(unpacked.pose.gaze.x, -0.42, accuracy: 0.001)
        XCTAssertEqual(unpacked.pose.gaze.y, 1, accuracy: 0.001)
        XCTAssertNil(SystemScreenSaverPose.unpack(0))

        let name = "studio.watchu.test.pose.\(UUID().uuidString)"
        let writer = SystemScreenSaverPoseChannel(name: name)
        let reader = SystemScreenSaverPoseChannel(name: name)
        XCTAssertNil(reader.read())
        writer.publish(SystemScreenSaverPose(gaze: CGPoint(x: 0.5, y: -0.25), expression: .wide))
        let first = try XCTUnwrap(reader.read())
        XCTAssertEqual(first.pose.expression, .wide)
        XCTAssertEqual(first.pose.gaze.x, 0.5, accuracy: 0.001)
        writer.publish(SystemScreenSaverPose(gaze: .zero, expression: .relaxed))
        XCTAssertNotEqual(reader.read()?.sequence, first.sequence)
        writer.clear()
        XCTAssertNil(reader.read())
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    @MainActor
    func testLaunchReplacesAnOutdatedInstalledModule() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Bundled.saver", isDirectory: true)
        let sourceExecutable = try makeSaver(at: source, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let destination = root.appendingPathComponent("Screen Savers", isDirectory: true)
        let installed = destination.appendingPathComponent("Lookama.saver/Contents/MacOS/Saver")
        let controller = SystemScreenSaverController(installDirectory: destination, bundledSaver: source)
        try controller.install(snapshot: SystemScreenSaverSnapshot(manifest: .default, layouts: [:]))

        try Data("newer".utf8).write(to: sourceExecutable)
        var manifest = AvatarManifest.default
        manifest.backgroundColor = "#146145"
        controller.updateInstalledModule(snapshot: SystemScreenSaverSnapshot(manifest: manifest, layouts: [:]))

        XCTAssertNil(controller.error)
        XCTAssertTrue(controller.installed)
        XCTAssertEqual(try Data(contentsOf: installed), Data("newer".utf8))
        XCTAssertEqual(SystemScreenSaverSnapshot.read(in: destination)?.manifest, manifest)
    }

    @MainActor
    func testLaunchLeavesAnAccountWithoutTheModuleAlone() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Bundled.saver", isDirectory: true)
        _ = try makeSaver(at: source, identifier: SystemScreenSaverSnapshot.bundleIdentifier)
        let destination = root.appendingPathComponent("Screen Savers", isDirectory: true)
        let controller = SystemScreenSaverController(installDirectory: destination, bundledSaver: source)

        controller.updateInstalledModule(snapshot: SystemScreenSaverSnapshot(manifest: .default, layouts: [:]))

        XCTAssertNil(controller.error)
        XCTAssertFalse(controller.installed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    private func makeSaver(at url: URL, identifier: String) throws -> URL {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        let binaryDirectory = contents.appendingPathComponent("MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: binaryDirectory, withIntermediateDirectories: true)
        let info = [
            "CFBundleExecutable": "Saver",
            "CFBundleIdentifier": identifier,
            "CFBundlePackageType": "BNDL"
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let executable = binaryDirectory.appendingPathComponent("Saver")
        try Data("original".utf8).write(to: executable)
        return executable
    }
}
