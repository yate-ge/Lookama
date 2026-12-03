#if os(macOS)
import AppKit

typealias PlatformView = NSView
typealias PlatformFont = NSFont

enum PlatformAccessibility {
    @MainActor static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}
#else
import UIKit

typealias PlatformView = UIView
typealias PlatformFont = UIFont

enum PlatformAccessibility {
    @MainActor static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }
}

extension UIView {
    var needsDisplay: Bool {
        get { false }
        set { if newValue { setNeedsDisplay() } }
    }
}
#endif

import CoreGraphics

extension CGColor {
    static func avatar(hex: String) -> CGColor {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        return CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                       blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}
