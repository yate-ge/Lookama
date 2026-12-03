import AppKit
import XCTest
@testable import WatchU

@MainActor
final class AppIconTests: XCTestCase {
    func testWriteArtwork() throws {
        guard let path = ProcessInfo.processInfo.environment["WATCHU_ICON_DIR"], !path.isEmpty else {
            throw XCTSkip("Set WATCHU_ICON_DIR to write the icon artwork.")
        }
        let output = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        func write(_ image: CGImage, _ name: String) throws {
            let data = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            try data.write(to: output.appendingPathComponent(name))
        }
        try write(try XCTUnwrap(AppIconArtwork.appIcon()), "AppIcon-1024.png")
        try write(try XCTUnwrap(AppIconArtwork.iOSAppIcon()), "AppIcon-iOS-1024.png")

        for scale in [1, 2, 8] {
            let side = 18 * scale
            let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            AppIconArtwork.drawMenuBarGlyph(in: context, rect: CGRect(x: 0, y: 0, width: side, height: side))
            try write(try XCTUnwrap(context.makeImage()), "menu-bar-\(scale)x.png")
        }
    }
}
