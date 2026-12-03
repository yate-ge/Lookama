import AppKit
import ScreenSaver

@main
struct SystemSaverSmoke {
    @MainActor
    static func main() throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.prohibited)
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let appearance = CommandLine.arguments[2]
        guard let bundle = Bundle(url: url) else { fatalError("Invalid saver bundle") }
        try bundle.loadAndReturnError()
        guard let viewType = bundle.principalClass as? ScreenSaverView.Type else {
            fatalError("NSPrincipalClass must be a ScreenSaverView")
        }

        for preview in [true, false] {
            let frame = NSRect(x: 0, y: 0, width: 480, height: 270)
            guard let view = viewType.init(frame: frame, isPreview: preview) else {
                fatalError("Could not instantiate screen saver")
            }
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
            window.contentView = view
            precondition(!window.isVisible)
            view.startAnimation()
            precondition(view.isAnimating && view.isPreview == preview)
            let color = NSColor(cgColor: view.layer!.backgroundColor!)!.usingColorSpace(.sRGB)!
            precondition(abs(color.redComponent - 0x24 / 255.0) < 0.01
                         && abs(color.greenComponent - 0x57 / 255.0) < 0.01
                         && abs(color.blueComponent - 0x9A / 255.0) < 0.01,
                         "The saver did not read the isolated snapshot")
            let avatar = view.subviews[0]
            guard let bitmap = avatar.bitmapImageRepForCachingDisplay(in: avatar.bounds) else {
                fatalError("The renderer did not produce a bitmap")
            }
            avatar.cacheDisplay(in: avatar.bounds, to: bitmap)
            let middleX = bitmap.pixelsWide / 2
            let middleY = bitmap.pixelsHigh / 2
            func isOpaque(atX x: Int) -> Bool {
                (bitmap.colorAt(x: x, y: middleY)?.alphaComponent ?? 0) > 0.9
            }
            if appearance == "two-eyes" {
                precondition(!isOpaque(atX: middleX), "A two-eyes saver must not draw a body")
                precondition((0..<middleX).contains(where: isOpaque) &&
                             ((middleX + 1)..<bitmap.pixelsWide).contains(where: isOpaque),
                             "The saver did not render both eyes")
            } else {
                precondition(isOpaque(atX: middleX), "The saver did not render the body")
            }
            view.stopAnimation()
            precondition(!view.isAnimating && !window.isVisible)
            print("Loaded, rendered, and stopped \(appearance) (isPreview: \(preview))")
        }
    }
}
