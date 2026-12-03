import AppKit
import SwiftUI

@MainActor
struct AppearanceConfigurationView: View {
    @ObservedObject private var model: CompanionModel
    @ObservedObject private var avatars: AvatarLibrary
    @ObservedObject private var camera: CameraTracker
    private let display: ScreenSaverDisplay?
    @Environment(\.appLanguage) private var language
    @State private var timeBase: AvatarComposition?
    @State private var colorTarget = ColorTarget.body
    @AppStorage("watchu.editor.collapsed.character") private var characterCollapsed = false
    @AppStorage("watchu.editor.collapsed.scene") private var sceneCollapsed = false
    @AppStorage("watchu.editor.collapsed.interaction") private var interactionCollapsed = false

    private static let interactionID = "interaction"
    private var avatar: Avatar { avatars.selectedAvatar }
    private var colorTargets: [ColorTarget] { ColorTarget.available(for: avatar.manifest) }
    private var effectiveColorTarget: ColorTarget {
        colorTargets.contains(colorTarget) ? colorTarget : colorTargets.first ?? .background
    }
    private var currentHex: String { effectiveColorTarget.hex(in: avatar.manifest) }

    init(model: CompanionModel, display: ScreenSaverDisplay?) {
        _model = ObservedObject(wrappedValue: model)
        _avatars = ObservedObject(wrappedValue: model.avatars)
        _camera = ObservedObject(wrappedValue: model.camera)
        self.display = display
    }

    var body: some View {
        VStack(spacing: 14) {
            header
                .padding(.horizontal, 16)

            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    section(language.text("editor.tab.character"), summary: characterSummary,
                            isCollapsed: $characterCollapsed) { characterSection }
                    partDivider
                    section(language.text("editor.section.scene"), summary: sceneSummary,
                            isCollapsed: $sceneCollapsed) { sceneSection }
                    partDivider
                    section(language.text("appearance.interaction"), summary: interactionSummary,
                            isCollapsed: $interactionCollapsed) { interactionSection }
                        .id(Self.interactionID)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.automatic)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(language.text("appearance.properties"))
            .task(id: model.editorScrollsToInteraction) {
                guard model.editorScrollsToInteraction else { return }
                model.editorScrollsToInteraction = false
                interactionCollapsed = false
                proxy.scrollTo(Self.interactionID, anchor: .top)
            }
            }
        }
        .padding(.top, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.primary)
        .panelSurface(cornerRadius: 24)
        .onChange(of: avatar.manifest) { _, _ in model.previewAppearance() }
        .onChange(of: [effectiveColorTarget.titleKey, currentHex]) { _, _ in ColorPanelPicker.shared.show(currentHex) }
        .onDisappear { ColorPanelPicker.shared.close() }
    }

    private func section<Content: View>(_ title: String, summary: String, isCollapsed: Binding<Bool>,
                                        @ViewBuilder content: () -> Content) -> some View {
        let folded = isCollapsed.wrappedValue
        return VStack(alignment: .leading, spacing: 16) {
            Button {
                isCollapsed.wrappedValue.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(title)
                        .font(StageStyle.title(16))
                        .fixedSize()
                    Spacer(minLength: 8)
                    if folded {
                        Text(summary)
                            .font(.system(size: 11))
                            .foregroundStyle(.primary.opacity(0.55))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Image(systemName: folded ? "chevron.right" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.6))
                        .frame(width: 16, height: 16)
                }
                .frame(height: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(language.text(folded ? "editor.section.expand" : "editor.section.collapse", title))
            .accessibilityValue(folded ? summary : "")

            if !folded {
                VStack(alignment: .leading, spacing: 22) { content() }
            }
        }
    }

    private var partDivider: some View {
        Rectangle().fill(.primary.opacity(0.10)).frame(height: 1)
    }

    private func pair(_ first: String, _ second: String?) -> String {
        second.map { language.text("editor.summary.pair", first, $0) } ?? first
    }

    private var characterSummary: String {
        let manifest = avatar.manifest
        let form: String
        switch manifest.avatarType {
        case .sprite:
            form = language.text(AvatarLibrary.shapeOptions.first { $0.id == manifest.shownBodyShape }?.nameKey ?? "appearance.shape")
        case .twoEyes:
            form = language.text(manifest.eyeShape.nameKey)
        case .bust:
            form = language.text(manifest.bustCharacter.nameKey)
        }
        let worn = [AvatarAccessory.Slot.eyewear, .head, .neck].compactMap { manifest.worn($0) }.first
        return pair(language.text(manifest.avatarType.nameKey), pair(form, worn.map { language.text($0.nameKey) }))
    }

    private var paletteName: String { language.text(avatar.manifest.palette?.nameKey ?? "palette.custom") }

    private var sceneSummary: String {
        let showsTime = avatar.manifest.time?.isEnabled == true
        return pair(paletteName, language.text(showsTime ? "editor.summary.time_on" : "editor.summary.time_off"))
    }

    private var interactionSummary: String {
        language.text(model.cameraEnabled ? "editor.summary.camera_on" : "editor.summary.camera_off")
    }

    private var header: some View {
        let name = avatar.displayName(in: language)
        return HStack(spacing: 8) {
            Text(name)
                .font(StageStyle.title(16))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(name)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            Menu {
                Button(language.text("appearance.duplicate")) { avatars.duplicateScheme(id: avatar.id, in: language) }
                Button(language.text("appearance.rename")) { model.dialog = .rename(avatar.id) }
                Divider()
                Button(language.text("appearance.delete"), role: .destructive) { model.dialog = .delete(avatar.id) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.7))
                    .frame(width: 28, height: 28)
                    .hoverWash(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(language.text("appearance.preset_actions"))
            .help(language.text("appearance.preset_actions"))

            Button {
                model.isShowingAppearanceConfiguration = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.7))
                    .frame(width: 28, height: 28)
                    .hoverWash(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("preview.collapse_appearance"))
            .help(language.text("editor.close_help"))
        }
    }

    @ViewBuilder private var characterSection: some View {
        let manifest = avatar.manifest
        group(language.text("editor.group.type"), value: language.text(manifest.avatarType.nameKey)) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(AvatarType.allCases) { type in
                    AvatarTypeCard(type: type, isSelected: manifest.avatarType == type,
                                   imageHeight: 58, nameSize: 12, isCompact: true) {
                        avatars.switchType(to: type)
                    }
                }
            }
        }

        group(language.text("editor.group.form")) {
            switch manifest.avatarType {
            case .sprite:
                choiceHeader(language.text("editor.outline"),
                             chosen: language.text(AvatarLibrary.shapeOptions.first { $0.id == manifest.shownBodyShape }?.nameKey ?? "appearance.shape"))
                shapeGrid
            case .bust:
                choiceHeader(language.text("appearance.figure"), chosen: language.text(manifest.bustCharacter.nameKey))
                figureRow
                choiceHeader(language.text("appearance.facing"), chosen: language.text(AvatarManifest.facingNameKey(manifest.bustFacing)))
                facingRow
            case .twoEyes:
                eyeSliders
            }
        }

        if manifest.avatarType != .twoEyes {
            group(language.text("appearance.style"), value: language.text(manifest.bodyStyle.nameKey)) {
                AvatarStyleRow(avatars: avatars, showsHeader: false)
            }
        }

        group(language.text("editor.group.face")) {
            EyesEditor(avatars: avatars, parts: [.face],
                       afterPupils: manifest.avatarType == .twoEyes ? AnyView(pupilSlider) : nil)
        }

        group(language.text("editor.group.accessories")) {
            EyesEditor(avatars: avatars, parts: [.accessories])
        }
    }

    @ViewBuilder private var eyeSliders: some View {
        let manifest = avatar.manifest
        VStack(alignment: .leading, spacing: 8) {
            labeledSlider(language.text("appearance.eye_size"), value: Binding(
                get: { avatar.manifest.eyeSize ?? 1 },
                set: { size in avatars.customize { $0.eyeSize = size } }
            ), range: AvatarManifest.eyeSizeRange)
            if !manifest.eyeShape.isSingle {
                let spacing = TwoEyesEngine.defaultSpacing
                labeledSlider(language.text("appearance.eye_distance"), value: Binding(
                    get: { (avatar.manifest.eyeSpacing ?? spacing) / spacing },
                    set: { value in avatars.customize { $0.eyeSpacing = value * spacing } }
                ), range: AvatarManifest.eyeSpacingRange.lowerBound / spacing...AvatarManifest.eyeSpacingRange.upperBound / spacing)
            }
        }
    }

    private var pupilSlider: some View {
        labeledSlider(language.text("appearance.pupil_size"), value: Binding(
            get: { avatar.manifest.pupilSize ?? TwoEyesEngine.defaultPupil },
            set: { size in avatars.customize { $0.pupilSize = size } }
        ), range: AvatarManifest.pupilSizeRange)
    }

    private func choiceHeader(_ title: String, chosen: String) -> some View {
        HStack(spacing: 8) {
            StageSectionLabel(text: title)
            Text(chosen)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.8))
                .accessibilityHidden(true)
        }
    }

    private var figureRow: some View {
        HStack(spacing: 6) {
            ForEach(BustCharacter.all, id: \.id) { character in
                let isSelected = avatar.manifest.bustCharacter.id == character.id
                let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
                let sample = AvatarManifest.figureSample(character)
                Button {
                    avatars.switchType(to: .bust, figure: character)
                } label: {
                    SchemeSnapshot(manifest: sample, placement: character.tilePlacement, showsTime: false)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color(avatarHex: sample.backgroundColor))
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.14), lineWidth: isSelected ? 1.5 : 1) }
                        .hoverRing(shape, isSuppressed: isSelected)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text(character.nameKey))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .help(language.text(character.nameKey))
            }
            ForEach(BustCharacter.all.count..<BustCharacter.facings.count, id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1).accessibilityHidden(true)
            }
        }
    }

    private var facingRow: some View {
        let sample = AvatarManifest.sample(like: avatar.manifest)
        return HStack(spacing: 6) {
            ForEach(BustCharacter.facings, id: \.self) { facing in
                let isSelected = avatar.manifest.bustFacing == facing
                let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
                Button {
                    avatars.customize { $0.facing = facing }
                } label: {
                    SchemeSnapshot(manifest: sample.facingPreview(facing),
                                   placement: avatar.manifest.bustCharacter.tilePlacement, showsTime: false)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color(avatarHex: sample.backgroundColor))
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.14), lineWidth: isSelected ? 1.5 : 1) }
                        .hoverRing(shape, isSuppressed: isSelected)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text(AvatarManifest.facingNameKey(facing)))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .help(language.text(AvatarManifest.facingNameKey(facing)))
            }
        }
    }


    private var shapeGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 6) {
            ForEach(AvatarLibrary.shapeOptions) { option in
                let isSelected = avatar.manifest.shownBodyShape == option.id
                Button {
                    avatars.customize { $0.bodyShape = option.id }
                } label: {
                    VStack(spacing: 5) {
                        BodyShapeGlyph(shape: option.id)
                            .frame(width: 22, height: 20)
                            .foregroundStyle(.primary.opacity(isSelected ? 1 : 0.62))
                        Text(language.text(option.nameKey))
                            .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(.primary.opacity(isSelected ? 1 : 0.6))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(.primary.opacity(isSelected ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .hoverWash(RoundedRectangle(cornerRadius: 12, style: .continuous), isSuppressed: isSelected)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(.primary.opacity(isSelected ? 0.9 : 0), lineWidth: 1.5)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text(option.nameKey))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var sceneSection: some View {
        group(language.text("editor.group.palette"), value: paletteName) {
            paletteGrid
            customColors
            if avatar.manifest.pupilsHardToSee {
                Label(language.text("appearance.pupils_hard_to_see"), systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(StageStyle.caution)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        glowGroup

        group(language.text("editor.tab.time")) { timeSection }

        if let display {
            group(language.text("appearance.composition")) { compositionSection(on: display) }
        }
    }

    private var paletteGrid: some View {
        let type = avatar.manifest.avatarType
        let placement = AvatarPlacement(scale: 0.86, position: type == .bust ? AvatarManifest.bustPosition : .center)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 10) {
            ForEach(AvatarCatalog.palettes) { palette in
                let isSelected = palette.matches(avatar.manifest)
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                Button {
                    avatars.customize { palette.apply(to: &$0) }
                } label: {
                    VStack(spacing: 0) {
                        SchemeSnapshot(manifest: Self.sample(like: avatar.manifest, in: palette), placement: placement, showsTime: false)
                            .background(Color(avatarHex: palette.background))
                            .aspectRatio(16.0 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .padding(3)
                        optionCaption(language.text(palette.nameKey), isSelected: isSelected)
                    }
                    .overlay { shape.strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.14), lineWidth: isSelected ? 1.5 : 1) }
                    .hoverRing(shape, isSuppressed: isSelected)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text(palette.nameKey))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private static func sample(like manifest: AvatarManifest, in palette: AvatarPalette) -> AvatarManifest {
        var sample = AvatarManifest.sample(like: manifest)
        palette.apply(to: &sample)
        sample.glow = nil
        return sample
    }

    private func optionCaption(_ name: String, isSelected: Bool) -> some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.primary.opacity(isSelected ? 1 : 0.75))
                .lineLimit(1)
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 26)
    }

    private var customColors: some View {
        let isSelected = avatar.manifest.palette == nil
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(colorTargets, id: \.self) { colorWell($0) }
            }
            .padding(4)
            ColorSwatchGrid(target: effectiveColorTarget, hex: currentHex,
                            select: setCurrentColor, openCustom: openColorPanel)
                .padding(.horizontal, 4)
            optionCaption(language.text("palette.custom"), isSelected: isSelected)
        }
        .overlay { shape.strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.14), lineWidth: isSelected ? 1.5 : 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("palette.custom"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func colorWell(_ target: ColorTarget) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let isSelected = target == effectiveColorTarget
        let hex = target.hex(in: avatar.manifest)
        return Button { colorTarget = target } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(avatarHex: hex))
                    .overlay { Circle().strokeBorder(.primary.opacity(0.35)) }
                    .frame(width: 20, height: 20)

                VStack(alignment: .leading, spacing: 1) {
                    Text(language.text(target.titleKey))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(verbatim: hex.uppercased())
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.5))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(.primary.opacity(isSelected ? 0.18 : 0.06), in: shape)
            .hoverWash(shape, isSuppressed: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.text(target.titleKey))
        .accessibilityValue(hex.uppercased())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func setCurrentColor(_ hex: String) {
        let target = effectiveColorTarget
        avatars.customize { target.set(hex, in: &$0) }
    }

    private func openColorPanel() {
        ColorPanelPicker.shared.open(currentHex) { setCurrentColor($0) }
    }

    private var glowGroup: some View {
        let glow = avatar.manifest.glow ?? AvatarGlow(isEnabled: false)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                groupTitle(language.text("editor.glow"))
                Spacer(minLength: 8)
                StageSwitch(title: language.text("editor.glow"), isOn: Binding(
                    get: { glow.isEnabled },
                    set: { isOn in editGlow { $0.isEnabled = isOn } }
                ))
            }

            if glow.isEnabled {
                labeledSlider(language.text("editor.glow_size"), value: Binding(
                    get: { glow.size }, set: { size in editGlow { $0.size = size } }
                ), range: AvatarGlow.sizeRange)
                labeledSlider(language.text("editor.glow_brightness"), value: Binding(
                    get: { glow.brightness }, set: { brightness in editGlow { $0.brightness = brightness } }
                ), range: AvatarGlow.brightnessRange)
            }
        }
    }

    private func editGlow(_ edit: (inout AvatarGlow) -> Void) {
        avatars.customize { manifest in
            var glow = manifest.glow ?? AvatarGlow(isEnabled: false)
            edit(&glow)
            manifest.glow = glow
        }
    }

    @ViewBuilder private var timeSection: some View {
        let time = avatar.manifest.time ?? AvatarTimeDisplay()
        settingRow(language.text("time.show")) {
            StageSwitch(title: language.text("time.show"), isOn: Binding(
                get: { time.isEnabled },
                set: { isOn in avatars.setShowsTime(isOn, on: display) }
            ))
            .fixedSize()
        }
        if time.isEnabled {
            settingRow(language.text("time.show_date")) {
                StageSwitch(title: language.text("time.show_date"), isOn: Binding(
                    get: { time.showsDate },
                    set: { isOn in avatars.setShowsDate(isOn, on: display) }
                ))
                .fixedSize()
            }
            TimeStylePicker(manifest: avatar.manifest, selection: time.style) { style in editTime { $0.style = style } }
            Text(language.text("time.auto_note"))
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func settingRow<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
    }

    private func editTime(_ edit: (inout AvatarTimeDisplay) -> Void) {
        avatars.customize { manifest in
            var time = manifest.time ?? AvatarTimeDisplay()
            edit(&time)
            manifest.time = time
        }
    }

    @ViewBuilder private func compositionSection(on display: ScreenSaverDisplay) -> some View {
        let scale = placementValue(\.scale, on: display)
        let x = placementValue(\.position.x, on: display)
        let y = placementValue(\.position.y, on: display)
        let jump = placementValue(\.position, on: display, shrinksToFit: true)

        HStack(spacing: 8) {
            Label(language.text("editor.this_display"), systemImage: "display")
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: display.resolution).monospacedDigit().foregroundStyle(.primary.opacity(0.55)).fixedSize()
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.primary.opacity(0.85))
        .help(display.name)

        labeledSlider(language.text("appearance.character_size"), value: scale, range: AvatarManifest.scaleRange) { editing in
            model.isAdjustingLayout = editing
        }
        if let size = avatars.timeSize(on: display) {
            labeledSlider(language.text("time.size"), value: Binding(get: { size }, set: { size in
                guard model.screenSaver.display == display else { return }
                avatars.resizeTime(to: size, from: timeBase ?? avatars.composition(on: display), on: display)
            }), range: TimeLayout.sizeRange) { editing in
                timeBase = editing ? avatars.composition(on: display) : nil
                model.isAdjustingLayout = editing
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            StageSectionLabel(text: language.text("appearance.character_position"))
            HStack(spacing: 8) {
                if centersHorizontally {
                    centeredPositionField("X", title: language.text("appearance.horizontal_position"))
                } else {
                    positionField("X", title: language.text("appearance.horizontal_position"), value: x)
                }
                positionField("Y", title: language.text("appearance.vertical_position"), value: y)
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            StageSectionLabel(text: language.text("editor.quick"))
            HStack(spacing: 8) {
                ForEach(QuickComposition.options(for: avatar.manifest.avatarType), id: \.self) { preset in
                    quickCell(preset, position: jump, display: display)
                }
            }
        }

        Text(language.text(centersHorizontally ? "editor.drag_note.vertical" : "editor.drag_note"))
            .font(.system(size: 11))
            .foregroundStyle(.primary.opacity(0.5))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func positionField(_ axis: String, title: String, value: Binding<Double>) -> some View {
        let percent = Int((value.wrappedValue * 100).rounded())
        return HStack(spacing: 2) {
            Text(verbatim: axis)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.45))
                .frame(width: 14)
            Text(verbatim: percent == 0 ? "0%" : String(format: "%+d%%", percent))
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
            Stepper(title, value: value, in: AvatarPosition.range, step: 0.05)
                .labelsHidden()
                .controlSize(.mini)
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private var centersHorizontally: Bool { avatar.manifest.avatarType.centersHorizontally }

    private func centeredPositionField(_ axis: String, title: String) -> some View {
        let center = language.text("appearance.center")
        return HStack(spacing: 2) {
            Text(verbatim: axis)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.3))
                .frame(width: 14)
            Text(center)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.4))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(center)
    }

    private func quickCell(_ preset: QuickComposition, position: Binding<AvatarPosition>,
                           display: ScreenSaverDisplay) -> some View {
        let current = position.wrappedValue
        let isSelected = abs(current.x - preset.position.x) < 0.02 && abs(current.y - preset.position.y) < 0.02
        return Button {
            position.wrappedValue = preset.position
        } label: {
            VStack(spacing: 5) {
                SchemeThumbnail(avatar: avatar, placement: AvatarPlacement(scale: 0.5, position: preset.position),
                                cornerRadius: 6, showsTime: false)
                    .aspectRatio(max(0.6, min(2.4, display.aspectRatio)), contentMode: .fit)
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(.primary.opacity(isSelected ? 0.95 : 0.16), lineWidth: isSelected ? 1.5 : 1)
                    }
                    .hoverRing(RoundedRectangle(cornerRadius: 7, style: .continuous), isSuppressed: isSelected)
                    .frame(height: 36)
                    .frame(maxWidth: .infinity)
                Text(language.text(preset.titleKey))
                    .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary.opacity(isSelected ? 1 : 0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.text(preset.titleKey))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func placementValue<Value>(_ keyPath: WritableKeyPath<AvatarPlacement, Value>,
                                       on display: ScreenSaverDisplay, shrinksToFit: Bool = false) -> Binding<Value> {
        let avatarID = avatar.id
        return Binding(get: {
            avatars.placement(for: avatars.selectedAvatar, on: display)[keyPath: keyPath]
        }, set: { value in
            guard model.screenSaver.display == display, avatars.selectedAvatar.id == avatarID else { return }
            avatars.editPlacement(on: display, shrinksToFit: shrinksToFit) { $0[keyPath: keyPath] = value }
        })
    }

    @ViewBuilder private var interactionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            CameraInteractionControl(avatars: avatars)
            if model.cameraEnabled {
                Label(language.text("camera.privacy_note"), systemImage: "lock")
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if model.cameraEnabled, model.cameraIssue != nil {
            cameraStatusCard
        }
    }

    private var cameraStatusCard: some View {
        let issue = model.cameraIssue
        let dot = issue != nil ? StageStyle.caution : camera.isRunning ? StageStyle.ok : Color.primary.opacity(0.35)
        let message = issue == nil && model.cameraStatus == AppMessage("camera.off")
            ? AppMessage("camera.paused") : model.cameraStatus
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(dot).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                Text(model.cameraAsleep ? language.text("camera.sleep.asleep") : message.text(in: language))
                    .font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let summary = camera.captureSummary {
                Text(summary.text(in: language))
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !camera.isRunning && !model.cameraAsleep {
                HStack(spacing: 8) {
                    Button(language.text(issue == nil ? "camera.preview" : "camera.retry")) { model.retryCamera() }
                        .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
                    if issue != nil {
                        Button(language.text("camera.privacy_settings")) { camera.openPrivacySettings() }
                            .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private func group<Content: View>(_ title: String, value: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                groupTitle(title)
                Spacer(minLength: 8)
                if let value {
                    Text(value)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.8))
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
            }
            content()
        }
    }

    private func percentSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                               onEditingChanged: @escaping (Bool) -> Void = { _ in }) -> some View {
        HStack(spacing: 10) {
            Slider(value: value, in: range, onEditingChanged: onEditingChanged) { Text(title) }
                .labelsHidden()
                .tint(.primary)
                .controlSize(.small)
                .accessibilityLabel(title)
            Text(value.wrappedValue, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
    }

    private func labeledSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                               onEditingChanged: @escaping (Bool) -> Void = { _ in }) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.8))
                .frame(width: 76, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            percentSlider(title, value: value, range: range, onEditingChanged: onEditingChanged)
        }
    }
}

@MainActor
private final class ColorPanelPicker: NSObject {
    static let shared = ColorPanelPicker()
    private var onChange: ((String) -> Void)?

    func open(_ hex: String, onChange: @escaping (String) -> Void) {
        let panel = NSColorPanel.shared
        self.onChange = onChange
        panel.showsAlpha = false
        panel.isContinuous = true
        load(hex)
        panel.orderFront(nil)
    }

    func show(_ hex: String) {
        guard onChange != nil, NSColorPanel.sharedColorPanelExists, NSColorPanel.shared.isVisible else { return }
        load(hex)
    }

    func close() {
        guard onChange != nil else { return }
        onChange = nil
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.close()
    }

    private func load(_ hex: String) {
        let panel = NSColorPanel.shared
        if panel.color.cgColor.avatarHex?.caseInsensitiveCompare(hex) != .orderedSame {
            panel.setTarget(nil)
            panel.color = NSColor(Color(avatarHex: hex))
        }
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
    }

    @objc private func colorChanged(_ panel: NSColorPanel) {
        guard let hex = panel.color.cgColor.avatarHex else { return }
        onChange?(hex)
    }
}
