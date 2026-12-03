import CoreGraphics
import Foundation
#if os(macOS)
import AppKit
#endif

struct ScreenSaverDisplay: Equatable {
    let id: String
    let name: String
    let size: CGSize
    let pixelSize: CGSize
    var timeInsets: TimeLayout.Insets = .zero

    var aspectRatio: CGFloat { size.width / size.height }
    var resolution: String { "\(Int(pixelSize.width.rounded())) × \(Int(pixelSize.height.rounded()))" }
    var ratioLabel: String {
        for (width, height) in [(16, 9), (16, 10), (4, 3), (3, 2), (1, 1), (9, 16)] {
            if size.width * CGFloat(height) == size.height * CGFloat(width) { return "\(width):\(height)" }
        }
        return "\(Double(aspectRatio).formatted(.number.precision(.fractionLength(2)))):1"
    }
}

#if os(macOS)
extension ScreenSaverDisplay {
    @MainActor init(screen: NSScreen) {
        let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        let uuid = displayID.flatMap { CGDisplayCreateUUIDFromDisplayID($0)?.takeRetainedValue() }
        let id = uuid.map { CFUUIDCreateString(nil, $0) as String }
            ?? "session:\(displayID ?? CGMainDisplayID())"
        self.init(id: id, name: screen.localizedName, size: screen.frame.size,
                  pixelSize: screen.convertRectToBacking(screen.frame).size)
    }
}
#endif

enum ScreenSaverScreenRole: Equatable {
    case avatar
    case blank

    static func role(isPreview: Bool, isMainDisplay: Bool?) -> Self {
        isPreview || isMainDisplay != false ? .avatar : .blank
    }
}

#if os(macOS)
extension NSScreen {
    @MainActor var isMainDisplay: Bool {
        guard let id = (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else {
            return self == NSScreen.screens.first
        }
        return CGDisplayIsMain(id) != 0
    }
}
#endif
