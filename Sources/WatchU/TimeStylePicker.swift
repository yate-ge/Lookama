import SwiftUI

struct TimeStylePicker: View {
    let manifest: AvatarManifest
    let selection: TimeStyle
    var isCompact = true
    let select: (TimeStyle) -> Void
    @Environment(\.appLanguage) private var language

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                StageSectionLabel(text: language.text("time.style"))
                Text(language.text(selection.nameKey))
                    .font(.system(size: isCompact ? 11 : 12, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.8))
                    .accessibilityHidden(true)
            }
            HStack(spacing: isCompact ? 6 : 8) {
                ForEach(TimeStyle.allCases) { style in
                    let isSelected = style == selection
                    let shape = RoundedRectangle(cornerRadius: isCompact ? 11 : 14, style: .continuous)
                    Button { select(style) } label: {
                        Canvas { context, size in
                            let block = style.block
                            let fontSize = min(size.width * 0.8 / block.width, size.height * 0.74 / block.height)
                            let frame = CGRect(x: size.width / 2 - block.width * fontSize / 2, y: size.height / 2 - block.height * fontSize / 2,
                                               width: block.width * fontSize, height: block.height * fontSize)
                            let placement = TimeLayout.Placement(side: .right, frame: frame, fontSize: fontSize, showsDate: false, style: style)
                            context.withCGContext {
                                TimeRenderer.draw(placement, text: TimeRenderer.Text(time: "10:24", date: ""),
                                                  color: TimeRenderer.color(for: manifest), in: $0)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: isCompact ? 44 : 56)
                        .background(Color(avatarHex: manifest.backgroundColor))
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.14), lineWidth: isSelected ? 1.5 : 1) }
                        .hoverRing(shape, isSuppressed: isSelected)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.text(style.nameKey))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    #if os(macOS)
                    .help(language.text(style.nameKey))
                    #endif
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}
