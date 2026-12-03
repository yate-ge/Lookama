import SwiftUI

struct EyesEditor: View {
    enum Part { case face, accessories }

    @ObservedObject var avatars: AvatarLibrary
    var isCompact = true
    var parts: Set<Part> = [.face, .accessories]
    var afterEyeShape: AnyView?
    var afterPupils: AnyView?
    @Environment(\.appLanguage) private var language

    private var manifest: AvatarManifest { avatars.selectedAvatar.manifest }
    private var eyes: AvatarEyes { manifest.eyes ?? AvatarEyes() }
    private var labelSize: CGFloat { isCompact ? 12 : 13 }

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 12 : 16) {
            if parts.contains(.face) { face }
            if parts.contains(.accessories) { accessories }
        }
    }

    @ViewBuilder private var face: some View {
            choice("appearance.eye_shape", chosen: language.text(manifest.eyeShape.nameKey)) {
                ForEach(EyeShape.offered(for: manifest.avatarType)) { shape in
                    tile(name: language.text(shape.nameKey), isSelected: manifest.eyeShape == shape,
                         glyph: .eye(shape)) { edit { $0.shape = shape } }
                }
            }

            if let afterEyeShape { afterEyeShape }

            if manifest.eyeShape.holdsPupil {
                HStack(spacing: 12) {
                    Text(language.text("appearance.show_pupils"))
                        .font(.system(size: labelSize, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    StageSwitch(title: language.text("appearance.show_pupils"), isOn: Binding(
                        get: { manifest.showsPupils },
                        set: { isOn in edit { $0.pupils = isOn } }
                    ))
                    .fixedSize()
                }
                if manifest.showsPupils, let afterPupils { afterPupils }
            }

            if ShelvedFeatures.areOffered {
            choice("appearance.lashes", chosen: language.text(eyes.lashes?.nameKey ?? "appearance.none")) {
                tile(name: language.text("appearance.none"), isSelected: eyes.lashes == nil, glyph: nil) { edit { $0.lashes = nil } }
                ForEach(EyeLashes.allCases) { lashes in
                    tile(name: language.text(lashes.nameKey), isSelected: eyes.lashes == lashes,
                         glyph: .lashes(lashes)) { edit { $0.lashes = lashes } }
                }
            }
            }

            choice("appearance.brows", chosen: language.text(eyes.brows?.nameKey ?? "appearance.none")) {
                tile(name: language.text("appearance.none"), isSelected: eyes.brows == nil, glyph: nil) { edit { $0.brows = nil } }
                ForEach(EyeBrows.allCases) { brows in
                    tile(name: language.text(brows.nameKey), isSelected: eyes.brows == brows,
                         glyph: .brows(brows)) { edit { $0.brows = brows } }
                }
            }

            if ShelvedFeatures.areOffered {
            choice("appearance.nose", chosen: language.text(manifest.noseStyle.nameKey)) {
                tile(name: language.text("appearance.none"), isSelected: manifest.noseStyle == .none, glyph: nil) {
                    avatars.customize { $0.nose = NoseStyle.none }
                }
                ForEach(NoseStyle.choices) { nose in
                    tile(name: language.text(nose.nameKey), isSelected: manifest.noseStyle == nose,
                         glyph: .nose(nose)) { avatars.customize { $0.nose = nose } }
                }
            }
            }

            choice("appearance.mouth", chosen: language.text(manifest.mouthStyle.nameKey)) {
                tile(name: language.text("appearance.none"), isSelected: manifest.mouthStyle == .none, glyph: nil) {
                    avatars.customize { $0.mouth = MouthStyle.none }
                }
                ForEach(MouthStyle.choices) { mouth in
                    tile(name: language.text(mouth.nameKey), isSelected: manifest.mouthStyle == mouth,
                         glyph: .mouth(mouth)) { avatars.customize { $0.mouth = mouth } }
                }
            }
    }

    @ViewBuilder private var accessories: some View {
            let slots = manifest.avatarType == .twoEyes ? [AvatarAccessory.Slot.eyewear] : AvatarAccessory.Slot.offered
            do {
                ForEach(slots) { slot in
                    let worn = manifest.worn(slot)
                    choice(slot.titleKey, chosen: language.text(worn?.nameKey ?? "appearance.none")) {
                        tile(name: language.text("appearance.none"), isSelected: worn == nil, glyph: nil) {
                            avatars.customize { $0.wear(nil, in: slot) }
                        }
                        ForEach(slot.choices) { accessory in
                            tile(name: language.text(accessory.nameKey), isSelected: worn == accessory,
                                 glyph: .accessory(accessory)) {
                                avatars.customize { $0.wear(accessory, in: slot) }
                            }
                        }
                    }
                }
            }
    }

    private func edit(_ change: @escaping (inout AvatarEyes) -> Void) {
        avatars.customize { manifest in
            var eyes = manifest.eyes ?? AvatarEyes()
            change(&eyes)
            manifest.eyes = eyes
        }
    }

    static let columns = 6

    private func choice<Tiles: View>(_ titleKey: String, chosen: String, @ViewBuilder tiles: () -> Tiles) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                StageSectionLabel(text: language.text(titleKey))
                Text(chosen)
                    .font(.system(size: isCompact ? 11 : 12, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.8))
                    .accessibilityHidden(true)
            }
            let gap: CGFloat = isCompact ? 6 : 8
            ColumnGrid(columns: Self.columns, spacing: gap, rowSpacing: gap) { tiles() }
        }
        .accessibilityElement(children: .contain)
    }

    private func tile(name: String, isSelected: Bool, glyph: FacePartGlyph.Part?, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: isCompact ? 11 : 14, style: .continuous)
        return Button(action: action) {
            Group {
                if let glyph {
                    FacePartGlyph(part: glyph)
                        .padding(isCompact ? 5 : 7)
                } else {
                    Image(systemName: "circle.slash")
                        .font(.system(size: isCompact ? 15 : 18))
                        .foregroundStyle(.primary.opacity(0.5))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.primary.opacity(0.06))
            .frame(maxWidth: .infinity)
            .frame(height: isCompact ? 44 : 56)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.14), lineWidth: isSelected ? 1.5 : 1) }
            .hoverRing(shape, isSuppressed: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        #if os(macOS)
        .help(name)
        #endif
    }
}

struct FacePartGlyph: View {
    enum Part: Equatable {
        case eye(EyeShape), lashes(EyeLashes), brows(EyeBrows), nose(NoseStyle), mouth(MouthStyle)
        case accessory(AvatarAccessory)
    }

    let part: Part
    @Environment(\.colorScheme) private var colorScheme

    private static let space = CGSize(width: 96, height: 78)
    private static let unit = 44.0

    var body: some View {
        if case .accessory(let accessory) = part {
            worn(accessory)
        } else {
            Canvas { context, size in
                let scale = min(size.width / Self.space.width, size.height / Self.space.height)
                context.translateBy(x: (size.width - Self.space.width * scale) / 2, y: (size.height - Self.space.height * scale) / 2)
                context.scaleBy(x: scale, y: scale)
                let ink = GraphicsContext.Shading.color(.primary.opacity(0.9))
                let centre = CGPoint(x: Self.space.width / 2, y: Self.space.height / 2)
                func eye(at y: Double, size: Double) -> CGRect {
                    CGRect(x: centre.x - size / 2, y: y - size / 2, width: size, height: size)
                }
                switch part {
                case .eye(let shape):
                    let size = 38.0
                    if shape.isSingle {
                        context.fill(Path(shape.path(in: eye(at: centre.y, size: size * AvatarEyes.singleScale))), with: ink)
                    } else {
                        for side in [-1.0, 1.0] {
                            let box = eye(at: centre.y, size: size).offsetBy(dx: side * size * 0.65, dy: 0)
                            context.fill(Path(shape.path(in: box)), with: ink)
                        }
                        if shape.linksEyes {
                            let ends = [-1.0, 1.0].map { CGPoint(x: centre.x + $0 * size * 0.65, y: centre.y) }
                            context.fill(Path(EyeShape.link(from: ends[0], to: ends[1], unit: size)), with: ink)
                        }
                    }
                case .lashes(let lashes):
                    let box = eye(at: centre.y + 9, size: 40)
                    context.fill(Path(ellipseIn: box), with: .color(.primary.opacity(0.2)))
                    context.fill(Path(EyeMarks.lashes(lashes, eye: box, side: 1, unit: Self.unit)), with: ink)
                case .brows(let brows):
                    let size = 30.0
                    for side in [-1.0, 1.0] {
                        let box = eye(at: centre.y + 14, size: size).offsetBy(dx: side * size * 0.72, dy: 0)
                        context.fill(Path(ellipseIn: box), with: .color(.primary.opacity(0.2)))
                        context.fill(Path(EyeMarks.brow(brows, eye: box, side: side, unit: size * 1.2)), with: ink)
                    }
                case .nose(let nose):
                    guard let marks = FaceMarks.nose(nose, at: centre, unit: 78) else { return }
                    context.drawLayer { layer in
                        layer.fill(Path(marks.nose), with: ink)
                        if let nostrils = marks.nostrils {
                            layer.blendMode = .destinationOut
                            layer.fill(Path(nostrils), with: .color(.black))
                        }
                    }
                case .mouth(let mouth):
                    guard let path = FaceMarks.mouth(mouth, at: centre, width: 46, weight: 6.5) else { return }
                    context.fill(Path(path), with: ink)
                case .accessory:
                    break
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func worn(_ accessory: AvatarAccessory) -> some View {
        let art = Self.art(for: accessory, onDark: colorScheme == .dark)
        return Canvas { context, size in
            guard let art else { return }
            let scale = min(size.width / CGFloat(art.width), size.height / CGFloat(art.height), 1)
            let fitted = CGSize(width: CGFloat(art.width) * scale, height: CGFloat(art.height) * scale)
            context.draw(Image(decorative: art, scale: 1),
                         in: CGRect(x: (size.width - fitted.width) / 2, y: (size.height - fitted.height) / 2,
                                    width: fitted.width, height: fitted.height))
        }
        .accessibilityHidden(true)
    }

    private static var artCache: [String: CGImage] = [:]

    private static func art(for accessory: AvatarAccessory, onDark: Bool) -> CGImage? {
        let key = "\(accessory.rawValue).\(onDark)"
        if let made = artCache[key] { return made }
        var sample = AvatarManifest.sample(for: .sprite)
        sample.bodyShape = "cercle"
        sample.wear(accessory, in: accessory.slot)
        let side = 360
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: 1, y: -1)
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let frame = NativeBloubFrame.atRest(sample, gaze: .zero)
        let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .windowed, sizeMultiplier: 0.72, position: .center)
        let ground = onDark ? CGColor(srgbRed: 0.05, green: 0.06, blue: 0.09, alpha: 1) : CGColor(srgbRed: 0.95, green: 0.94, blue: 0.92, alpha: 1)
        let body = accessory.slot == .eyewear ? (onDark ? "#2B3350" : "#A1A9D7") : sample.bodyColor
        frame.drawAccessories(sample.accessories ?? [], in: context, layout: layout,
                              bodyColor: .avatar(hex: body), eyeColor: .avatar(hex: sample.eyeColor),
                              backgroundColor: ground)
        guard let data = context.data, let image = context.makeImage() else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        var minX = side, minY = side, maxX = -1, maxY = -1
        for y in 0..<side {
            for x in 0..<side where pixels[(y * side + x) * 4 + 3] > 8 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let cut = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1).insetBy(dx: -2, dy: -2)
            .intersection(bounds)
        let cropped = image.cropping(to: cut)
        artCache[key] = cropped
        return cropped
    }
}

struct AvatarStyleRow: View {
    @ObservedObject var avatars: AvatarLibrary
    var isCompact = true
    var showsHeader = true
    @Environment(\.appLanguage) private var language

    var body: some View {
        let manifest = avatars.selectedAvatar.manifest
        let sample = AvatarManifest.sample(like: manifest)
        VStack(alignment: .leading, spacing: 8) {
            if showsHeader {
            HStack(spacing: 8) {
                StageSectionLabel(text: language.text("appearance.style"))
                Text(language.text(manifest.bodyStyle.nameKey))
                    .font(.system(size: isCompact ? 11 : 12, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.8))
                    .accessibilityHidden(true)
            }
            }
            HStack(spacing: isCompact ? 6 : 8) {
                ForEach(AvatarStyle.offered(for: manifest.avatarType)) { style in
                    let isSelected = manifest.bodyStyle == style
                    let shape = RoundedRectangle(cornerRadius: isCompact ? 11 : 14, style: .continuous)
                    Button {
                        avatars.customize { $0.choose(style) }
                    } label: {
                        SchemeSnapshot(manifest: preview(sample, style), placement: Self.placement(for: sample), showsTime: false)
                            .background(Color(avatarHex: sample.backgroundColor))
                            .frame(maxWidth: .infinity)
                            .frame(height: isCompact ? 56 : 68)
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

    private static func placement(for manifest: AvatarManifest) -> AvatarPlacement {
        manifest.avatarType == .bust ? manifest.facePlacement : AvatarPlacement(scale: 1.25, position: .center)
    }

    private func preview(_ manifest: AvatarManifest, _ style: AvatarStyle) -> AvatarManifest {
        var preview = manifest
        preview.style = style
        preview.accessories = nil
        preview.glow = nil
        preview.time = nil
        return preview
    }
}

struct AvatarTypeCard: View {
    let type: AvatarType
    let isSelected: Bool
    var imageHeight: CGFloat = 112
    var nameSize: CGFloat = 13
    var isCompact = false
    var performs = false
    let action: () -> Void
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picks = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isCompact ? 12 : 18, style: .continuous)
        let sample = performs ? TypeCardSample.newPreset(type) : .editor(type)
        let name = language.text(type.nameKey)
        Button {
            picks += 1
            action()
        } label: {
            VStack(alignment: .leading, spacing: isCompact ? 6 : 10) {
                Group {
                    if performs, !reduceMotion {
                        TypePreview(type: type, manifest: sample.manifest, placement: sample.placement, picks: picks)
                    } else {
                        SchemeSnapshot(manifest: sample.manifest, placement: sample.placement, showsTime: false)
                    }
                }
                    .frame(height: imageHeight)
                    .frame(maxWidth: .infinity)
                    .background(Color(avatarHex: sample.manifest.backgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: isCompact ? 8 : 12, style: .continuous))
                HStack(spacing: 4) {
                    Text(name)
                        .font(.system(size: nameSize, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    ZStack {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(StageStyle.inverse, Color.primary)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isSelected)
                }
                .frame(height: 18)
                .padding(.horizontal, isCompact ? 2 : 4)
            }
            .padding(isCompact ? 6 : 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(isSelected ? 0.10 : 0.05), in: shape)
            .hoverWash(shape, isSuppressed: isSelected)
            .overlay { shape.strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.12), lineWidth: isSelected ? 1.5 : 1) }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isSelected)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
