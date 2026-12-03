import AppKit
import SwiftUI
import XCTest
@testable import WatchU

@MainActor
final class EditorPanelSheetTests: XCTestCase {
    func testSheet() throws {
        guard let folder = ProcessInfo.processInfo.environment["WATCHU_EDITOR_SHEET"] else {
            throw XCTSkip("Set WATCHU_EDITOR_SHEET to a folder to draw the editor panel.")
        }
        let id = UserDefaults.testSuite("WatchU.EditorSheet")
        let defaults = UserDefaults(suiteName: id)!
        let store = URL(fileURLWithPath: id + "-store", isDirectory: true)
        let library = AvatarLibrary(store: store, defaults: defaults)
        let tracker = CameraTracker(deviceAvailable: { false }, authorizationStatus: { .authorized },
                                    requestPermission: { _ in }, makeEngine: { _ in IdleCamera() })
        let model = CompanionModel(avatars: library, camera: tracker)
        defer {
            model.stop()
            defaults.removeTestDomain(id)
            try? FileManager.default.removeItem(at: store)
        }
        let display = ScreenSaverDisplay(id: "sheet", name: "DELL S2725QC", size: CGSize(width: 1920, height: 1080),
                                         pixelSize: CGSize(width: 3840, height: 2160))
        try StageSheet.draw(AvatarCatalog.palettes.map { palette in
            var manifest = AvatarManifest.sample(for: .sprite)
            palette.apply(to: &manifest)
            manifest.wear(.roundGlasses, in: .eyewear)
            return StageSheet.Cell(manifest: manifest, placement: .init(scale: 1.6, position: .center))
        }, columns: 3, to: folder + "/glasses.png")
        for type in AvatarType.allCases {
            library.createScheme(named: "Sample \(type.rawValue)", type: type)
            if type == .sprite {
                library.customize { $0.wear(.roundGlasses, in: .eyewear); $0.glow = AvatarGlow(isEnabled: true, size: 1.3, brightness: 0.35) }
                library.setShowsTime(true, on: display)
                if let style = ProcessInfo.processInfo.environment["WATCHU_EDITOR_STYLE"].flatMap(AvatarStyle.init(rawValue:)) {
                    library.customize { $0.choose(style) }
                }
            }
            if type == .twoEyes { library.setCameraEnabled(true) }
            if type == .bust, let figure = ProcessInfo.processInfo.environment["WATCHU_EDITOR_FIGURE"] {
                library.customize { $0.character = figure }
            }
            for language in AppLanguage.allCases {
                let size = CGSize(width: 344, height: 3000)
                let view = AppearanceConfigurationView(model: model, display: display)
                    .environment(\.appLanguage, language)
                    .environment(\.colorScheme, .dark)
                    .frame(width: size.width, height: size.height)
                    .background(Color(red: 0.07, green: 0.08, blue: 0.11))
                let host = NSHostingView(rootView: view)
                let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                                      backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: .darkAqua)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(type.rawValue)-\(language.rawValue).png"))
            }
        }
    }
}
