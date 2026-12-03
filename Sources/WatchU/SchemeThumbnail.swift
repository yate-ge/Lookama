import SwiftUI

struct SchemeThumbnail: View {
    let avatar: Avatar
    let placement: AvatarPlacement
    var cornerRadius: CGFloat = 7
    var showsTime = true
    var display: ScreenSaverDisplay?

    var body: some View {
        SchemeSnapshot(manifest: avatar.manifest, placement: placement, showsTime: showsTime, display: display)
            .background(avatar.backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct SchemeSnapshot: View {
    let manifest: AvatarManifest
    var placement = AvatarPlacement(scale: 1, position: .center)
    var showsTime = true
    var display: ScreenSaverDisplay?
    var date: Date?
    @Environment(\.appLanguage) private var language
    @Environment(\.stageReferenceShortSide) private var referenceShortSide

    var body: some View {
        if showsTime, manifest.time?.isEnabled == true, let date {
            canvas(at: date)
        } else if showsTime, manifest.time?.isEnabled == true {
            TimelineView(.everyMinute) { timeline in canvas(at: timeline.date) }
        } else {
            canvas(at: nil)
        }
    }

    private func canvas(at date: Date?) -> some View {
        var manifest = manifest
        if date == nil { manifest.time = nil }
        let bodyColor = CGColor.avatar(hex: manifest.bodyColor)
        let eyeColor = CGColor.avatar(hex: manifest.eyeColor)
        let backgroundColor = CGColor.avatar(hex: manifest.backgroundColor)
        return Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let factor = display.map { size.width / max($0.size.width, 1) } ?? 1
            let composition = AvatarComposition.resolve(
                manifest: manifest, placement: placement, in: bounds,
                referenceShortSide: display.map { min($0.size.width, $0.size.height) } ?? referenceShortSide ?? 1000,
                timeInsets: display?.timeInsets.scaled(by: factor) ?? .zero)
            let gaze = NativeBloubFrame.restGaze(at: composition.placement.position, type: manifest.avatarType)
            let frame = NativeBloubFrame.atRest(manifest, gaze: gaze)
            let layout = NativeAvatarLayout.make(frame: frame, in: bounds,
                                                 presentation: .windowed, sizeMultiplier: composition.placement.scale,
                                                 position: composition.placement.position)
            context.withCGContext {
                frame.draw(in: $0, layout: layout, bodyColor: bodyColor, eyeColor: eyeColor,
                           accessories: manifest.accessories ?? [], glow: manifest.glow,
                           backgroundColor: backgroundColor)
                if let time = composition.time, let date {
                    TimeRenderer.draw(time, text: TimeRenderer.text(at: date, language: language),
                                      color: TimeRenderer.color(for: manifest), in: $0)
                }
            }
        }
    }
}

private struct StageReferenceShortSideKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var stageReferenceShortSide: CGFloat? {
        get { self[StageReferenceShortSideKey.self] }
        set { self[StageReferenceShortSideKey.self] = newValue }
    }
}

struct BodyShapeGlyph: View {
    let shape: String

    var body: some View {
        var manifest = AvatarManifest.default
        manifest.bodyShape = shape
        let path = NativeBloubFrame.atRest(manifest).bodyPath
        return Canvas { context, size in
            let box = path.boundingBoxOfPath
            guard box.width > 0, box.height > 0 else { return }
            let scale = min(size.width / box.width, size.height / box.height)
            var transform = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -box.midX, y: -box.midY)
            if let fitted = path.copy(using: &transform) {
                context.fill(Path(fitted), with: .foreground)
            }
        }
        .accessibilityHidden(true)
    }
}
