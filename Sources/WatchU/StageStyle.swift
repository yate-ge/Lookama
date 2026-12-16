import SwiftUI

enum StageStyle {
    static let ok = Color(.sRGB, red: 0.204, green: 0.827, blue: 0.6, opacity: 1)
    static let caution = Color(.sRGB, red: 0.984, green: 0.749, blue: 0.141, opacity: 1)
    static let danger = Color(.sRGB, red: 0.973, green: 0.443, blue: 0.443, opacity: 1)
    static let panel = Color(.sRGB, red: 0.086, green: 0.086, blue: 0.106, opacity: 1)

    static func controlFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white.opacity(0.08) : .white.opacity(0.6)
    }

    static func controlStroke(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white.opacity(0.14) : .black.opacity(0.08)
    }

    #if os(macOS)
    static let inverse = Color(nsColor: .textBackgroundColor)
    #else
    static let inverse = Color(uiColor: .systemBackground)
    #endif

    static let hoverWash = 0.08
    static let hoverRing = 0.35
    static let hoverAnimation = Animation.easeOut(duration: 0.12)
    static let schemeSwitch = Animation.easeInOut(duration: 0.3)

    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .rounded)
    }
}

struct GlassSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let shape: S

    func body(content: Content) -> some View {
        content
            .background {
                shape.fill(.ultraThinMaterial)
                shape.fill(StageStyle.controlFill(colorScheme))
            }
            .overlay { shape.strokeBorder(StageStyle.controlStroke(colorScheme)).allowsHitTesting(false) }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.10), radius: 10, y: 3)
    }
}

struct PanelSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.stageTint) private var tint
    var cornerRadius: CGFloat = 24

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let dark = colorScheme == .dark
        content
            .background {
                shape.fill(.regularMaterial)
                shape.fill((tint ?? StageStyle.panel).opacity(0.82))
                shape.fill(Color.primary.opacity(dark ? 0.06 : 0.035))
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(dark ? 0.16 : 0.10)).allowsHitTesting(false) }
            .shadow(color: .black.opacity(dark ? 0.45 : 0.18), radius: 28, y: 14)
    }
}

private struct StageTintKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    var stageTint: Color? {
        get { self[StageTintKey.self] }
        set { self[StageTintKey.self] = newValue }
    }
}

extension View {
    func glassSurface<S: InsettableShape>(_ shape: S) -> some View { modifier(GlassSurface(shape: shape)) }
    func panelSurface(cornerRadius: CGFloat = 24) -> some View { modifier(PanelSurface(cornerRadius: cornerRadius)) }
}

struct StageButtonStyle: ButtonStyle {
    enum Kind { case glass, primary, secondary, secondaryDestructive, destructive }

    var kind: Kind = .glass
    var height: CGFloat = 36
    var isIcon = false

    func makeBody(configuration: Configuration) -> some View {
        StageButtonBody(configuration: configuration, kind: kind, height: height, isIcon: isIcon)
    }
}

private struct StageButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: StageButtonStyle.Kind
    let height: CGFloat
    let isIcon: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        let dark = colorScheme == .dark
        let hover = isHovering && isEnabled
        let label = configuration.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, isIcon ? 0 : 14)
            .frame(width: isIcon ? height : nil, height: height)
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)

        Group {
            switch kind {
            case .glass:
                label.foregroundStyle(.primary)
                    .background(Capsule().fill(Color.primary.opacity(hover ? StageStyle.hoverWash : 0)))
                    .glassSurface(Capsule())
            case .primary:
                label.foregroundStyle(dark ? Color.black : Color.white)
                    .background(dark ? Color(white: hover ? 0.86 : 1) : Color(white: hover ? 0.2 : 0.09), in: Capsule())
            case .secondary:
                label.foregroundStyle(.primary)
                    .background(dark ? Color.white.opacity(hover ? 0.16 : 0.10) : Color.black.opacity(hover ? 0.12 : 0.07),
                                in: Capsule())
            case .secondaryDestructive:
                label.foregroundStyle(StageStyle.danger)
                    .background(dark ? Color.white.opacity(hover ? 0.16 : 0.10) : Color.black.opacity(hover ? 0.12 : 0.07),
                                in: Capsule())
            case .destructive:
                label.foregroundStyle(Color.black)
                    .background(StageStyle.danger.opacity(hover ? 0.85 : 1), in: Capsule())
            }
        }
        .onHover { isHovering = $0 }
        .animation(reduceMotion ? nil : StageStyle.hoverAnimation, value: isHovering)
    }
}

struct HoverWash<S: Shape>: ViewModifier {
    let shape: S
    var isSuppressed = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .background {
                shape.fill(Color.primary.opacity(isHovering && isEnabled && !isSuppressed ? StageStyle.hoverWash : 0))
                    .allowsHitTesting(false)
            }
            .onHover { isHovering = $0 }
            .animation(reduceMotion ? nil : StageStyle.hoverAnimation, value: isHovering)
    }
}

struct HoverRing<S: InsettableShape>: ViewModifier {
    let shape: S
    var isSuppressed = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .overlay {
                shape.strokeBorder(Color.primary.opacity(StageStyle.hoverRing), lineWidth: 1)
                    .opacity(isHovering && isEnabled && !isSuppressed ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .onHover { isHovering = $0 }
            .animation(reduceMotion ? nil : StageStyle.hoverAnimation, value: isHovering)
    }
}

extension View {
    func hoverWash<S: Shape>(_ shape: S, isSuppressed: Bool = false) -> some View {
        modifier(HoverWash(shape: shape, isSuppressed: isSuppressed))
    }

    func hoverRing<S: InsettableShape>(_ shape: S, isSuppressed: Bool = false) -> some View {
        modifier(HoverRing(shape: shape, isSuppressed: isSuppressed))
    }
}

struct StageToggleStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Capsule()
                .fill(configuration.isOn ? StageStyle.ok : Color.primary.opacity(0.16))
                .frame(width: 36, height: 22)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isOn)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .contentShape(Rectangle())
        .onTapGesture { if isEnabled { configuration.isOn.toggle() } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(Text(verbatim: configuration.isOn ? "1" : "0"))
        .accessibilityAction { if isEnabled { configuration.isOn.toggle() } }
    }
}

struct StageSwitch: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { EmptyView() }
            .toggleStyle(StageToggleStyle())
            .accessibilityLabel(title)
    }
}

struct CameraInteractionControl: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var avatars: AvatarLibrary
    var includesNewPresets = false
    var isFirstRun = false
    var touchSized = false

    var body: some View {
        let title = language.text(includesNewPresets ? "onboarding.camera.current" : "camera.interaction")
        let detail = language.text(includesNewPresets ? "onboarding.camera.current.detail" : "camera.interaction.detail")
        StageCard(cornerRadius: touchSized ? 18 : 14) {
            if avatars.hasScheme {
                let current = Binding(
                    get: { avatars.cameraEnabled(for: avatars.selectedAvatar) },
                    set: { avatars.setCameraEnabled($0) }
                )
                row(title: title, subtitle: detail, isOn: current, showsDivider: includesNewPresets)
            }
            if includesNewPresets {
                let newPresets = language.text("camera.interaction.new_presets")
                let newDetail = isFirstRun ? language.text("onboarding.camera.new_presets.detail") : nil
                row(title: newPresets, subtitle: newDetail, isOn: $avatars.newSchemesUseCamera, showsDivider: false)
            }
        }
    }

    @ViewBuilder private func row(title: String, subtitle: String?, isOn: Binding<Bool>, showsDivider: Bool) -> some View {
        if touchSized {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: title)
                            .font(.system(size: 15, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                        if let subtitle {
                            Text(verbatim: subtitle)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    StageSwitch(title: title, isOn: isOn).fixedSize()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { isOn.wrappedValue.toggle() }
                if showsDivider {
                    Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
                }
            }
        } else {
            StageRow(title: title, subtitle: subtitle, showsDivider: showsDivider) {
                StageSwitch(title: title, isOn: isOn).fixedSize()
            }
        }
    }
}

struct NewPresetButton: View {
    var action: () -> Void
    @Environment(\.appLanguage) private var language

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                Text(language.text("appearance.create_scheme"))
            }
        }
        .buttonStyle(StageButtonStyle(height: 40))
    }
}

struct StageSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var height: CGFloat = 30
    var fillsWidth = true
    var horizontalPadding: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionSpace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(horizontalPadding < 12 ? 0.85 : 1)
                        .padding(.horizontal, horizontalPadding)
                        .frame(maxWidth: fillsWidth ? .infinity : nil)
                        .frame(height: height - 6)
                        .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.62))
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.18))
                                    .matchedGeometryEffect(id: "selection", in: selectionSpace)
                            }
                        }
                        .hoverWash(RoundedRectangle(cornerRadius: 8, style: .continuous), isSuppressed: isSelected)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: selection)
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct StageSectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.primary.opacity(0.46))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct StageCard<Content: View>: View {
    var cornerRadius: CGFloat = 14
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct StageRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    var subtitleColor: Color?
    var showsDivider = true
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .medium))
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(subtitleColor.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            if showsDivider {
                Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
            }
        }
    }
}

struct Keycap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .frame(minWidth: 14)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(Color.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.primary.opacity(0.16)) }
    }
}

struct StageFieldStyle: ViewModifier {
    var isFocused = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Color.primary.opacity(0.07), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(isFocused ? 0.5 : 0.16)) }
    }
}

struct StageModal<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var dim: Double = 0.5
    let dismiss: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(colorScheme == .dark ? dim : dim * 0.5)
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
                .accessibilityHidden(true)
            content
        }
        .transition(.opacity)
    }
}

struct StageNotice: View {
    let text: String
    var symbol = "clock"

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
            Text(verbatim: text)
                .font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.primary.opacity(0.7))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

struct StageAreaOutline: View {
    let frame: CGRect
    let isShown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func timeFrame(_ time: CGRect, clearOf character: CGRect) -> CGRect {
        let apart = max(character.minX - time.maxX, time.minX - character.maxX,
                        character.minY - time.maxY, time.minY - character.maxY)
        let outset = max(0, min(6, apart - 4))
        return time.insetBy(dx: -outset, dy: -outset)
    }

    static func fade(in isShown: Bool, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: isShown ? 0.2 : 0.3)
    }

    var body: some View {
        Rectangle()
            .strokeBorder(.primary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(width: max(0, frame.width), height: max(0, frame.height))
            .offset(x: frame.minX, y: frame.minY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(Self.fade(in: isShown, reduceMotion: reduceMotion)) { $0.opacity(isShown ? 1 : 0) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

final class TimeSideHold {
    var side: TimeLayout.Side?
}
