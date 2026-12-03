import SwiftUI

enum ColorTarget: Hashable {
    case body, eyes, background

    var titleKey: String {
        switch self {
        case .body: return "editor.color.body"
        case .eyes: return "editor.color.eyes"
        case .background: return "editor.color.background"
        }
    }

    static func available(for manifest: AvatarManifest) -> [ColorTarget] {
        if manifest.bodyStyle.isOneColour { return [.body, .background] }
        return manifest.avatarType == .twoEyes ? [.eyes, .background] : [.body, .eyes, .background]
    }

    func hex(in manifest: AvatarManifest) -> String {
        switch self {
        case .body: return manifest.bodyColor
        case .eyes: return manifest.eyeColor
        case .background: return manifest.backgroundColor
        }
    }

    func set(_ hex: String, in manifest: inout AvatarManifest) {
        switch self {
        case .body: manifest.bodyColor = hex
        case .eyes: manifest.eyeColor = hex
        case .background: manifest.backgroundColor = hex
        }
    }
}

extension CGColor {
    var avatarHex: String? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let color = converted(to: space, intent: .defaultIntent, options: nil),
              let parts = color.components, parts.count >= 3 else { return nil }
        let channels = parts.prefix(3).map { Int((min(1, max(0, $0)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channels[0], channels[1], channels[2])
    }
}

struct ColorSwatchGrid<Custom: View>: View {
    let target: ColorTarget
    let hex: String
    var isCompact = true
    let select: (String) -> Void
    let openCustom: () -> Void
    @ViewBuilder let custom: (AnyView) -> Custom
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var diameter: CGFloat { isCompact ? 24 : 28 }
    private var rowHeight: CGFloat { isCompact ? 36 : 44 }
    private var selectionAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    static func isSwatch(_ hex: String) -> Bool {
        AvatarCatalog.colorOptions.contains { $0.id.caseInsensitiveCompare(hex) == .orderedSame }
    }

    var body: some View {
        ColumnGrid(columns: 7) {
            ForEach(AvatarCatalog.colorOptions) { option in
                swatch(option)
            }
            custom(AnyView(customCircle))
        }
    }

    private func swatch(_ option: AvatarOption) -> some View {
        let isCurrent = hex.caseInsensitiveCompare(option.id) == .orderedSame
        let label = language.text("editor.swatch_help", language.text(option.nameKey), language.text(target.titleKey))
        return Button { select(option.id) } label: {
            Circle()
                .fill(Color(avatarHex: option.id))
                .frame(width: diameter, height: diameter)
                .overlay { Circle().strokeBorder(.primary.opacity(isCurrent ? 0.95 : 0.22), lineWidth: isCurrent ? 2 : 1) }
                .hoverRing(Circle(), isSuppressed: isCurrent)
                .animation(selectionAnimation, value: isCurrent)
                .frame(maxWidth: .infinity)
                .frame(height: rowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        #if os(macOS)
        .help(label)
        #endif
    }

    private var customCircle: some View {
        let isCurrent = !Self.isSwatch(hex)
        let label = language.text("editor.custom_color")
        return Button(action: openCustom) {
            Circle()
                .fill(AngularGradient(colors: (0...12).map { Color(hue: Double($0 % 12) / 12, saturation: 0.85, brightness: 1) },
                                      center: .center))
                .frame(width: diameter, height: diameter)
                .overlay {
                    if isCurrent {
                        Circle()
                            .fill(Color(avatarHex: hex))
                            .frame(width: diameter * 0.6, height: diameter * 0.6)
                    }
                }
                .hoverRing(Circle(), isSuppressed: isCurrent)
                .padding(3)
                .overlay { Circle().strokeBorder(.primary.opacity(isCurrent ? 0.95 : 0), lineWidth: 2) }
                .animation(selectionAnimation, value: isCurrent)
                .frame(maxWidth: .infinity)
                .frame(height: rowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isCurrent ? hex.uppercased() : "")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        #if os(macOS)
        .help(label)
        #endif
    }
}

extension ColorSwatchGrid where Custom == AnyView {
    init(target: ColorTarget, hex: String, isCompact: Bool = true,
         select: @escaping (String) -> Void, openCustom: @escaping () -> Void) {
        self.init(target: target, hex: hex, isCompact: isCompact, select: select, openCustom: openCustom) { $0 }
    }
}
