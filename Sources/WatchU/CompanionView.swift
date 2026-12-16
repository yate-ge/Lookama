import SwiftUI

struct CompanionView: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var screenSaver: ScreenSaverController
    @ObservedObject var avatars: AvatarLibrary
    let backgroundSettings: BackgroundSettings
    let systemScreenSaver: SystemScreenSaverController
    let startScreenSaver: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragPosition: AvatarPosition?
    @State private var isHoveringFrame = false
    @State private var zoomCount = 0
    @State private var isZooming = false
    @State private var scrollTarget: ScrollTarget?
    @State private var timeResize: TimeResize?
    @State private var characterResize: CharacterResize?
    @State private var areaHold = StageAreaHold()
    @State private var framePointer: CGPoint?
    @State private var timeSide = TimeSideHold()
    @State private var statusWidth: CGFloat = 0
    @State private var startButtonWidth: CGFloat = 28
    @State private var outgoing: Avatar?

    private var language: AppLanguage { model.language }
    private var selected: Avatar { avatars.selectedAvatar }
    private var isEditing: Bool { model.isShowingAppearanceConfiguration }
    private var transition: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.22) }
    private var schemeSwitch: Animation? { reduceMotion ? nil : StageStyle.schemeSwitch }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Group {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.stopLivePreview() }
                        .accessibilityHidden(true)
                    stage(in: size)
                    chrome(in: size)
                }
                .allowsHitTesting(!model.hasModal)
                .accessibilityHidden(model.hasModal)

                floatingLayers(in: size)
                modalLayers(in: size)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .background {
            Rectangle().fill(selected.backgroundColor)
                .animation(schemeSwitch, value: selected.id)
                .ignoresSafeArea()
        }
        .animation(transition, value: isEditing)
        .animation(transition, value: model.isShowingAppSettings)
        .animation(transition, value: model.onboardingStep == nil)
        .animation(transition, value: model.isShowingLibrary)
        .animation(transition, value: model.dialog)
        .animation(transition, value: avatars.feedback)
        .animation(transition, value: model.isLivePreview)
        .environment(\.colorScheme, selected.backgroundColorScheme)
        .environment(\.stageTint, selected.backgroundColor)
        .environment(\.appLanguage, language)
        .environment(\.locale, language.locale)
        .environment(\.stageReferenceShortSide, screenSaver.display.map { min($0.size.width, $0.size.height) })
        .task(id: zoomCount) {
            guard zoomCount > 0 else { return }
            isZooming = true
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled {
                isZooming = false
                scrollTarget = nil
            }
        }
        .onChange(of: selected.id) { oldID, _ in
            let adjusting = dragPosition != nil || timeResize != nil || characterResize != nil || isZooming
            cancelEdits()
            model.previewAppearance()
            crossfade(from: oldID, skip: adjusting)
        }
        .onChange(of: screenSaver.display) { _, _ in cancelEdits() }
        .onChange(of: model.hasModal) { _, isShowing in
            if isShowing { cancelEdits() }
        }
    }

    private enum ScrollTarget {
        case character
        case time(AvatarComposition)
    }

    private struct TimeResize {
        let base: AvatarComposition
        let size: Double
        let side: TimeLayout.Side
        var placement: AvatarPlacement
    }

    private struct CharacterResize {
        let base: AvatarPlacement
        var placement: AvatarPlacement
    }

    private func cancelEdits() {
        dragPosition = nil
        timeResize = nil
        characterResize = nil
        scrollTarget = nil
    }

    private func crossfade(from oldID: String, skip: Bool) {
        guard let schemeSwitch, !skip, screenSaver.display != nil,
              let old = avatars.availableAvatars.first(where: { $0.id == oldID }) else {
            outgoing = nil
            return
        }
        outgoing = old
        DispatchQueue.main.async {
            withAnimation(schemeSwitch) { if outgoing?.id == old.id { outgoing = nil } }
        }
    }

    @ViewBuilder private func stage(in size: CGSize) -> some View {
        if let display = screenSaver.display {
            let rect = CompanionWindowLayout.frameRect(in: size, aspectRatio: display.aspectRatio, editing: isEditing)
            Group {
                if avatars.hasScheme {
                    screenFrame(display: display, size: rect.size)
                } else {
                    emptyFrame
                }
            }
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)

            let displayRowCenter = isEditing ? rect.minY - 16 : CompanionWindowLayout.displayLabelCenter
            displayLabel(display)
                .frame(maxWidth: isEditing ? max(120, rect.width - 2 * (startButtonWidth + CompanionWindowLayout.titleGap))
                                           : max(120, size.width - 560))
                .position(x: isEditing ? rect.midX : size.width / 2, y: displayRowCenter)

            startButton
                .position(x: rect.maxX - startButtonWidth / 2, y: displayRowCenter)
        } else {
            startButton
                .position(x: size.width - CompanionWindowLayout.controlInset - startButtonWidth / 2,
                          y: CompanionWindowLayout.displayLabelCenter)
        }
        titleRow(in: size)
    }

    private var startButton: some View {
        StartScreenSaverButton(avatars: avatars, systemScreenSaver: systemScreenSaver, action: startScreenSaver)
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { startButtonWidth = $0 }
    }

    @ViewBuilder private func titleRow(in size: CGSize) -> some View {
        let rect = screenSaver.display.map {
            CompanionWindowLayout.frameRect(in: size, aspectRatio: $0.aspectRatio, editing: isEditing)
        }
        let center = isEditing ? rect?.midX ?? size.width / 2 : size.width / 2
        let trailing = rect?.maxX ?? size.width - CompanionWindowLayout.controlInset
        let nameWidth = CompanionWindowLayout.titleMaxWidth(center: center, statusMinX: trailing - statusWidth,
                                                            editing: isEditing)

        ZStack {
            if avatars.hasScheme {
                SchemeTitleField(avatar: selected, avatars: avatars, maxWidth: nameWidth)
                    .fixedSize()
                    .id(selected.id)
                    .transition(.opacity)
            }
        }
        .animation(schemeSwitch, value: selected.id)
        .position(x: center, y: CompanionWindowLayout.topRowCenter)

        ScreenSaverStatusButton(model: model, avatars: avatars, systemScreenSaver: systemScreenSaver)
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { statusWidth = $0 }
            .position(x: trailing - statusWidth / 2, y: CompanionWindowLayout.topRowCenter)
    }

    private func displayLabel(_ display: ScreenSaverDisplay) -> some View {
        HStack(spacing: 10) {
            Label {
                Text(verbatim: display.name).lineLimit(1).truncationMode(.middle)
            } icon: {
                Image(systemName: "display")
            }
            Text(verbatim: display.resolution).monospacedDigit().fixedSize()
            Text(verbatim: display.ratioLabel).monospacedDigit().fixedSize()
        }
        .font(.system(size: 11))
        .foregroundStyle(.primary.opacity(0.5))
        .help(display.name)
        .accessibilityElement(children: .combine)
    }

    private var emptyFrame: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return shape.fill(selected.backgroundColor)
            .overlay {
                shape.strokeBorder(.primary.opacity(0.42), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .allowsHitTesting(false)
            }
            .overlay { NewPresetButton { model.dialog = .create } }
    }

    private func screenFrame(display: ScreenSaverDisplay, size: CGSize) -> some View {
        let avatar = selected
        let placement = avatars.placement(for: avatar, on: display)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let live = model.isLivePreview
        let dark = avatar.backgroundColorScheme == .dark
        let editsLayout = !live
        let shown = timeResize?.placement ?? characterResize?.placement
            ?? placement.at(scale: placement.scale, position: dragPosition ?? placement.position)
        let shortSide = min(display.size.width, display.size.height)
        let bounds = CGRect(origin: .zero, size: size)
        let isResizing = timeResize != nil || characterResize != nil
        let isAdjusting = dragPosition != nil || isResizing || isZooming
        let composition = AvatarComposition.resolve(
            manifest: avatar.manifest, placement: shown, in: bounds,
            referenceShortSide: shortSide, currentSide: timeResize?.side ?? (isAdjusting ? timeSide.side : nil))
        let _ = (timeSide.side = composition.time?.side)
        let timeFrame = composition.time?.frame
        let characterArea = Self.grabArea(composition.safeArea, in: bounds)
        let characterOutline = composition.safeArea.intersection(bounds)
        let timeOutline = timeFrame.map { StageAreaOutline.timeFrame($0, clearOf: composition.safeArea) }
        let pointed = StageArea.pointed(at: framePointer, character: characterArea, characterOutline: characterOutline,
                                        time: timeFrame, timeOutline: timeOutline, shown: areaHold.area)
        let _ = (areaHold.area = pointed)
        let pointsAtTime = pointed == .time
        let pointsAtCharacter = pointed == .character
        let marksAreas = editsLayout && !model.hasModal && screenSaver.window == nil
        let marksBoth = marksAreas && (isAdjusting || model.isAdjustingLayout)
        let showsTimeHandles = marksAreas && dragPosition == nil && (timeResize != nil || (pointsAtTime && !isResizing))
        let showsCharacterHandles = marksAreas && dragPosition == nil
            && (characterResize != nil || (pointsAtCharacter && !isResizing))
        let showsStopButton = live && !isEditing
        return AvatarStage(model: model, avatars: avatars, motion: model.motion,
                           presentation: .windowed,
                           placement: shown,
                           isAnimating: screenSaver.window == nil && (live || model.isRehearsing),
                           referenceShortSide: shortSide,
                           isAdjusting: isAdjusting)
            .background(avatar.backgroundColor)
            .overlay {
                if let outgoing {
                    SchemeThumbnail(avatar: outgoing, placement: avatars.placement(for: outgoing, on: display),
                                    cornerRadius: 0, display: display)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            .clipShape(shape)
            .contentShape(Rectangle())
            .gesture(positionDrag(in: size, on: display, avatarID: avatar.id, composition: placement, grabArea: characterArea),
                     including: editsLayout ? .all : .subviews)
            .overlay {
                StageAreaOutline(frame: characterOutline, isShown: marksBoth || (marksAreas && pointsAtCharacter))
                if !characterOutline.isNull {
                    ResizeHandles(pivot: AvatarComposition.resizePivot(of: composition.placement, manifest: avatar.manifest, in: bounds),
                                  extent: composition.safeArea, outline: characterOutline, isShown: showsCharacterHandles,
                                  onDrag: { resizeCharacter(by: $0, on: display, avatarID: avatar.id) },
                                  onEnd: { finishResizingCharacter(on: display) })
                }
                if let timeFrame, let timeOutline {
                    StageAreaOutline(frame: timeOutline, isShown: marksBoth || (marksAreas && pointsAtTime))
                    ResizeHandles(pivot: CGPoint(x: timeFrame.midX, y: timeFrame.midY), extent: timeOutline,
                                  outline: timeOutline, isShown: showsTimeHandles,
                                  onDrag: { resizeTime(by: $0, on: display, avatarID: avatar.id) },
                                  onEnd: { finishResizingTime(on: display) })
                }
            }
            .onContinuousHover { phase in
                if case .active(let point) = phase { framePointer = point } else { framePointer = nil }
            }
            .background {
                PreviewScrollZoom(shape: shape, isEnabled: editsLayout && !model.hasModal) { delta, pointer in
                    guard !model.hasModal, !model.isLivePreview, screenSaver.window == nil, dragPosition == nil, !isResizing,
                          screenSaver.display == display, avatars.selectedAvatar.id == avatar.id else { return }
                    let range = AvatarManifest.scaleRange
                    zoomCount += 1
                    let target = scrollTarget
                        ?? (timeFrame?.contains(pointer) == true ? .time(avatars.composition(on: display)) : .character)
                    scrollTarget = target
                    if case .time(let base) = target {
                        guard let now = avatars.timeSize(on: display) else { return }
                        avatars.resizeTime(to: now * (1 + delta), from: base, on: display)
                        return
                    }
                    avatars.editPlacement(on: display) { placement in
                        placement.scale = min(range.upperBound, max(range.lowerBound, placement.scale + delta))
                    }
                }
            }
            .help(language.text(live ? "accessibility.react" : "preview.live_help"))
            .onHover { isHoveringFrame = $0 }
            .overlay(alignment: .bottom) {
                let notice = avatars.timeNotice.flatMap { $0.avatarID == avatar.id ? $0 : nil }
                let showsHint = notice == nil && !live && isHoveringFrame && !pointsAtTime && !marksBoth && !model.hasModal
                    && screenSaver.window == nil
                ZStack {
                    if let notice {
                        StageNotice(text: language.text(notice.textKey))
                            .frame(minHeight: 30)
                            .padding(.horizontal, CompanionWindowLayout.noticeSideInset)
                            .padding(.bottom, CompanionWindowLayout.frameButtonInset
                                     + (showsStopButton ? CompanionWindowLayout.frameControlHeight + 8 : 0))
                            .allowsHitTesting(false)
                            .transition(.opacity)
                            .task(id: notice.id) {
                                try? await Task.sleep(for: TimeRoomNotice.duration)
                                if !Task.isCancelled, avatars.timeNotice == notice { avatars.timeNotice = nil }
                            }
                    } else if showsHint {
                        LivePreviewHint()
                            .padding(.bottom, 16)
                            .allowsHitTesting(false)
                            .transition(.opacity.combined(with: .offset(y: 4)))
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: showsHint)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: notice?.id)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: showsStopButton)
            }
            .overlay(alignment: .bottom) {
                ZStack {
                    if showsStopButton {
                        StopLivePreviewButton(model: model)
                            .padding(.horizontal, CompanionWindowLayout.noticeSideInset)
                            .padding(.bottom, CompanionWindowLayout.frameButtonInset)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: showsStopButton)
            }
            .overlay(alignment: .bottomLeading) {
                InteractionStatusLabel(model: model, camera: model.camera)
                    .padding(CompanionWindowLayout.frameButtonInset)
            }
            .overlay(alignment: .topTrailing) {
                ZStack {
                    if live && !isEditing {
                        FullScreenPreviewButton(model: model, screenSaver: screenSaver)
                            .padding(CompanionWindowLayout.frameButtonInset)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: live)
            }
            .overlay {
                ZStack {
                    shape.strokeBorder(.primary.opacity(0.42), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .opacity(live ? 0 : 1)
                    shape.strokeBorder(.primary.opacity(dark ? 0.6 : 0.10), lineWidth: 1)
                        .opacity(live ? 1 : 0)
                }
                .allowsHitTesting(false)
            }
            .background {
                ZStack {
                    shape.fill(avatar.backgroundColor)
                        .shadow(color: .black.opacity(dark ? 0.5 : 0.16), radius: 16, y: 12)
                    shape.fill(avatar.backgroundColor)
                        .shadow(color: dark ? .white.opacity(0.30) : .black.opacity(0.08),
                                radius: dark ? 13 : 3, y: dark ? 0 : 2)
                }
                .opacity(live ? 1 : 0)
                .allowsHitTesting(false)
            }
            .offset(y: live ? -2 : 0)
    }

    private static func grabArea(_ area: CGRect, in bounds: CGRect) -> CGRect {
        let shown = area.intersection(bounds)
        return shown.insetBy(dx: min(0, (shown.width - 32) / 2), dy: min(0, (shown.height - 32) / 2))
    }

    private func positionDrag(in size: CGSize, on display: ScreenSaverDisplay,
                              avatarID: String, composition: AvatarPlacement, grabArea: CGRect) -> some Gesture {
        let bounds = CGRect(origin: .zero, size: size)
        let manifest = avatars.selectedAvatar.manifest
        let placement = NativeAvatarLayout.placement(in: bounds, sizeMultiplier: composition.scale, type: manifest.avatarType)
        return DragGesture(minimumDistance: 5)
            .onChanged { value in
                guard !model.hasModal, !model.isLivePreview, screenSaver.display == display,
                      avatars.selectedAvatar.id == avatarID,
                      dragPosition != nil || grabArea.contains(value.startLocation) else { return }
                let moved = placement.moving(composition.position, by: value.translation)
                let result = AvatarComposition.constrain(
                    composition.at(scale: composition.scale, position: moved),
                    from: composition.at(scale: composition.scale, position: dragPosition ?? composition.position),
                    manifest: manifest, in: bounds,
                    referenceShortSide: min(display.size.width, display.size.height))
                dragPosition = result.placement.position
                if let limit = result.limit { avatars.reportLayoutLimit(limit) }
            }
            .onEnded { _ in
                guard let position = dragPosition else { return }
                dragPosition = nil
                guard !model.hasModal, screenSaver.display == display,
                      avatars.selectedAvatar.id == avatarID else { return }
                avatars.editPlacement(on: display) { $0.position = position }
            }
    }

    private func resizeTime(by factor: Double, on display: ScreenSaverDisplay, avatarID: String) {
        guard !model.hasModal, !model.isLivePreview, screenSaver.display == display,
              avatars.selectedAvatar.id == avatarID else { return }
        if timeResize == nil {
            let base = avatars.composition(on: display)
            guard let time = base.time, let size = avatars.timeSize(on: display) else { return }
            timeResize = TimeResize(base: base, size: size, side: time.side, placement: base.placement)
        }
        guard let resize = timeResize else { return }
        let result = AvatarComposition.resizeTime(
            to: resize.size * factor, from: resize.base.placement, manifest: avatars.selectedAvatar.manifest,
            in: CGRect(origin: .zero, size: display.size), timeInsets: display.timeInsets,
            side: resize.side)
        timeResize?.placement = result.placement
        avatars.reportTimeResize(result)
    }

    private func finishResizingTime(on display: ScreenSaverDisplay) {
        guard let resize = timeResize else { return }
        timeResize = nil
        guard !model.hasModal, screenSaver.display == display else { return }
        avatars.editPlacement(on: display) { $0 = resize.placement }
    }

    private func resizeCharacter(by factor: Double, on display: ScreenSaverDisplay, avatarID: String) {
        guard !model.hasModal, !model.isLivePreview, screenSaver.display == display,
              avatars.selectedAvatar.id == avatarID else { return }
        let base = characterResize?.base ?? avatars.placement(for: avatars.selectedAvatar, on: display)
        let result = AvatarComposition.resizeCharacter(
            to: base.scale * factor, from: base, manifest: avatars.selectedAvatar.manifest,
            in: CGRect(origin: .zero, size: display.size), timeInsets: display.timeInsets)
        characterResize = CharacterResize(base: base, placement: result.placement)
        if let limit = result.limit { avatars.reportLayoutLimit(limit) }
    }

    private func finishResizingCharacter(on display: ScreenSaverDisplay) {
        guard let resize = characterResize else { return }
        characterResize = nil
        guard !model.hasModal, screenSaver.display == display else { return }
        avatars.editPlacement(on: display) { $0 = resize.placement }
    }

    private func chrome(in size: CGSize) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if !isEditing {
                bottomBar(width: size.width)
                    .transition(.opacity)
            }
        }
    }

    private func bottomBar(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            Button {
                model.showSettings()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(StageButtonStyle(height: 40, isIcon: true))
            .accessibilityLabel(language.text("settings.title"))
            .help(language.text("preview.settings_help"))
            Color.clear.frame(width: CompanionWindowLayout.adjustGap, height: 40)

            switcher(capacity: CompanionWindowLayout.switcherCapacity(forWidth: width))
                .overlay(alignment: .trailing) {
                    ZStack {
                        if avatars.hasScheme { adjustButton }
                    }
                    .alignmentGuide(.trailing) { $0[.leading] - CompanionWindowLayout.adjustGap }
                }
                .frame(maxWidth: .infinity)

            Color.clear.frame(width: 40 + CompanionWindowLayout.adjustGap, height: 40)
        }
        .padding(.horizontal, CompanionWindowLayout.controlInset)
        .frame(height: 64)
        .padding(.bottom, 16)
    }

    private var adjustButton: some View {
        Button {
            model.showAppearanceConfiguration()
        } label: {
            AdjustLookGlyph()
        }
        .buttonStyle(StageButtonStyle(height: 40, isIcon: true))
        .accessibilityLabel(language.text("stage.adjust"))
        .help(language.text("stage.adjust_help"))
    }

    private func switcher(capacity: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            if capacity >= 5 { switcherStrip(count: 5) }
            if capacity >= 4 { switcherStrip(count: 4) }
            switcherStrip(count: 3)
            switcherStrip(count: 2)
            switcherStrip(count: 1)
        }
    }

    private func switcherStrip(count: Int) -> some View {
        HStack(spacing: 6) {
            if !avatars.availableAvatars.isEmpty {
                SchemeSwitcherStrip(model: model, avatars: avatars, screenSaver: screenSaver,
                                    systemScreenSaver: systemScreenSaver, count: count)
            }

            Button {
                model.dialog = .create
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .hoverWash(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("appearance.create_scheme"))
            .help(language.text("appearance.create_scheme"))

            Rectangle().fill(.primary.opacity(0.14)).frame(width: 1, height: 22).padding(.horizontal, 2)

            Button {
                model.showLibrary()
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 40, height: 40)
                    .hoverWash(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("library.title"))
            .help(language.text("library.help"))
        }
        .padding(.horizontal, 10)
        .frame(height: 60)
        .glassSurface(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("appearance.presets"))
    }

    @ViewBuilder private func floatingLayers(in size: CGSize) -> some View {
        if isEditing {
            AppearanceConfigurationView(model: model, display: screenSaver.display)
                .frame(width: CompanionWindowLayout.editorWidth)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(CompanionWindowLayout.editorMargin)
                .allowsHitTesting(!model.hasModal)
                .accessibilityHidden(model.hasModal)
                .transition(.move(edge: .trailing).combined(with: .opacity))
        }

        if let feedback = avatars.feedback, let display = screenSaver.display {
            let rect = CompanionWindowLayout.frameRect(in: size, aspectRatio: display.aspectRatio, editing: isEditing)
            FeedbackToast(feedback: feedback, dismiss: avatars.dismissFeedback)
                .frame(maxWidth: max(240, rect.width - 24))
                .fixedSize(horizontal: false, vertical: true)
                .position(x: rect.midX, y: rect.minY + 36)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: feedback) {
                    guard !feedback.isFailure else { return }
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled, avatars.feedback == feedback { avatars.dismissFeedback() }
                }
        }
    }

    @ViewBuilder private func modalLayers(in size: CGSize) -> some View {
        if model.isShowingLibrary {
            StageModal(dismiss: { model.isShowingLibrary = false }) {
                SchemeLibraryView(model: model, avatars: avatars, systemScreenSaver: systemScreenSaver,
                                  display: screenSaver.display, windowSize: size)
            }
            .allowsHitTesting(model.dialog == nil)
        }

        if model.isShowingAppSettings {
            StageModal(dismiss: { model.isShowingAppSettings = false }) {
                AppSettingsView(model: model, screenSaver: screenSaver, backgroundSettings: backgroundSettings,
                                systemScreenSaver: systemScreenSaver,
                                avatars: avatars, updater: model.updater, startScreenSaver: startScreenSaver)
            }
        }

        if let dialog = model.dialog {
            StageModal(dim: model.isShowingLibrary ? 0.4 : 0.5, dismiss: { model.dialog = nil }) {
                SchemeDialogView(dialog: dialog, model: model, avatars: avatars, display: screenSaver.display)
            }
        }

        if model.onboardingStep != nil {
            StageModal(dismiss: {}) {
                OnboardingView(model: model, avatars: avatars, systemScreenSaver: systemScreenSaver,
                               backgroundSettings: backgroundSettings, display: screenSaver.display, windowSize: size)
            }
        }
    }
}

private struct SchemeSwitcherStrip: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var screenSaver: ScreenSaverController
    let systemScreenSaver: SystemScreenSaverController
    let count: Int
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var scroll = StripScrollState()
    @State private var menuTarget: String?

    var body: some View {
        let all = avatars.availableAvatars
        let selectedID = avatars.selectedAvatar.id
        let ratio = screenSaver.display?.aspectRatio ?? 16.0 / 9
        let thumbnail = CompanionWindowLayout.thumbnailSize(aspectRatio: ratio)
        let visible = max(1, min(count, all.count))
        let cell = thumbnail.width + 6
        let width = CGFloat(visible) * cell + CGFloat(visible - 1) * 6 + (all.count > visible ? cell / 2 + 6 : 0)
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(all) { avatar in
                        item(avatar, isSelected: avatar.id == selectedID, size: thumbnail)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
                .animation(markerAnimation, value: all.map(\.id))
                .horizontalStripScrolling(state: scroll)
            }
            .frame(width: width)
            .stripEdgeControls(scroll)
            .onAppear { proxy.scrollTo(selectedID, anchor: .center) }
            .onChange(of: selectedID) { _, id in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) }
            }
            .onChange(of: all.count) { _, _ in proxy.scrollTo(selectedID, anchor: .center) }
        }
    }

    private var markerAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    private func item(_ avatar: Avatar, isSelected: Bool, size: CGSize) -> some View {
        let name = avatar.displayName(in: language)
        let isMenuTarget = menuTarget == avatar.id
        return Button {
            avatars.select(id: avatar.id)
        } label: {
            SchemeThumbnail(avatar: avatar, placement: avatars.placement(for: avatar, on: screenSaver.display),
                            cornerRadius: 8)
                .frame(width: size.width, height: size.height)
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.primary.opacity(isSelected ? 0 : 0.16))
                }
                .hoverRing(RoundedRectangle(cornerRadius: 8, style: .continuous), isSuppressed: isSelected || isMenuTarget)
                .padding(3)
                .overlay {
                    let ring = RoundedRectangle(cornerRadius: 11, style: .continuous)
                    ZStack {
                        ring.strokeBorder(Color.primary, lineWidth: 2)
                            .opacity(isSelected && !isMenuTarget ? 1 : 0)
                        ring.strokeBorder(Color.accentColor, lineWidth: 2)
                            .opacity(isMenuTarget ? 1 : 0)
                    }
                }
                .animation(markerAnimation, value: isSelected)
                .animation(markerAnimation, value: isMenuTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .contextMenu {
            SchemeActions(avatar: avatar, model: model, avatars: avatars, systemScreenSaver: systemScreenSaver)
        }
        .contextMenuTarget(menuTargetBinding(avatar.id), isEnabled: !model.hasModal)
        .id(avatar.id)
    }

    private func menuTargetBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { menuTarget == id },
                set: { isTarget in
                    if isTarget { menuTarget = id } else if menuTarget == id { menuTarget = nil }
                })
    }

}

struct InteractionStatusLabel: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: CompanionModel
    @ObservedObject var camera: CameraTracker
    var allowsOpeningEditor = true

    private var issue: CameraIssue? { model.cameraEnabled && allowsOpeningEditor ? model.cameraIssue : nil }

    private var text: String {
        if let issue { return language.text(issue.titleKey) }
        if model.cameraAsleep { return language.text("camera.sleep.asleep") }
        return camera.status.text(in: language)
    }

    private var dot: Color? {
        guard model.cameraEnabled, issue == nil else { return nil }
        if model.cameraAsleep { return .primary.opacity(0.35) }
        if camera.status == AppMessage("camera.off") { return nil }
        return camera.status == AppMessage("camera.tracking") ? StageStyle.ok : .primary.opacity(0.35)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let issue {
                Button {
                    model.showAppearanceConfiguration(atInteraction: true)
                } label: {
                    content(symbolColor: StageStyle.caution, textOpacity: 0.92, showsChevron: true)
                        .padding(.leading, 11)
                        .padding(.trailing, 9)
                        .frame(height: 30)
                        .hoverWash(Capsule())
                        .glassSurface(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(language.text("preview.interaction_open"))
                .accessibilityLabel(language.text(issue.titleKey))
                .accessibilityHint(language.text("preview.interaction_open"))
                .transition(.opacity)
            } else if model.cameraEnabled, model.cameraIssue == nil, model.cameraAsleep || camera.status != AppMessage("camera.off") {
                content(symbolColor: .primary.opacity(0.62), textOpacity: 0.62, showsChevron: false)
                    .padding(.leading, 11)
                    .frame(height: 30)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(text)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: issue)
        .animation(reduceMotion ? nil : StageStyle.schemeSwitch, value: model.cameraEnabled)
    }

    private func content(symbolColor: Color, textOpacity: Double, showsChevron: Bool) -> some View {
        InteractionLabelContent(icon: "video", text: text, dot: dot, symbolColor: symbolColor,
                                textOpacity: textOpacity, showsChevron: showsChevron)
    }
}

private struct InteractionLabelContent: View {
    let icon: String
    let text: String
    var dot: Color? = nil
    var symbolColor: Color = .primary.opacity(0.62)
    var textOpacity: Double = 0.62
    var showsChevron = false
    private let textSize: CGFloat = 12

    var body: some View {
        HStack(spacing: textSize / 2) {
            Image(systemName: icon)
                .font(.system(size: textSize - 1, weight: .medium))
                .foregroundStyle(symbolColor)
                .frame(width: textSize + 2)
            if let dot {
                Circle().fill(dot).frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: textSize, weight: .medium))
                .foregroundStyle(.primary.opacity(textOpacity))
                .lineLimit(1)
                .contentTransition(.opacity)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.55))
            }
        }
    }
}

private struct LivePreviewHint: View {
    @Environment(\.appLanguage) private var language

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
            Text(language.text("preview.live_hint")).font(.system(size: 12, weight: .medium))
        }
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .frame(height: 30)
        .glassSurface(Capsule())
        .accessibilityHidden(true)
    }
}

private struct FeedbackToast: View {
    @Environment(\.appLanguage) private var language
    let feedback: SchemeFeedback
    let dismiss: () -> Void

    var body: some View {
        let tint = feedback.isFailure ? StageStyle.danger : StageStyle.ok
        HStack(spacing: 10) {
            Image(systemName: feedback.isFailure ? "exclamationmark.triangle" : "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.18), in: Circle())

            Text(feedback.title.text(in: language))
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: 24, height: 24).hoverWash(RoundedRectangle(cornerRadius: 6, style: .continuous)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("common.close"))
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .panelSurface(cornerRadius: 22)
        .accessibilityElement(children: .contain)
    }
}

struct ScreenSaverView: View {
    @Environment(\.appLanguage) private var language
    let model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var controller: ScreenSaverController
    let display: ScreenSaverDisplay
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AvatarStage(model: model, avatars: avatars, motion: model.motion, presentation: .immersive,
                    placement: avatars.placement(for: avatars.selectedAvatar, on: display))
            .background(avatars.selectedAvatar.backgroundColor)
            .overlay(alignment: .bottom) {
                if controller.showsExitHint {
                    HStack(spacing: 8) {
                        Keycap(text: "esc")
                        Text(language.text("screensaver.exit_hint")).font(.system(size: 13, weight: .medium))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .panelSurface(cornerRadius: 19)
                    .padding(.bottom, 56)
                    .transition(.opacity)
                    .accessibilityElement(children: .combine)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: controller.showsExitHint)
            .environment(\.colorScheme, avatars.selectedAvatar.backgroundColorScheme)
            .environment(\.stageTint, avatars.selectedAvatar.backgroundColor)
            .ignoresSafeArea()
    }
}

private struct AvatarStage: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var motion: CompanionMotion
    let presentation: AvatarPresentation
    let placement: AvatarPlacement
    var isAnimating = true
    var referenceShortSide: CGFloat?
    var isAdjusting = false

    private var interactionHint: String {
        if presentation == .immersive { return language.text("accessibility.exit_screensaver") }
        return language.text(model.isLivePreview ? "accessibility.react" : "accessibility.start_live")
    }

    var body: some View {
        EyeView(avatar: avatars.selectedAvatar, gaze: motion.gaze, expression: motion.expression,
                blink: 0, detail: motion.detail, isActive: model.isActive && isAnimating, presentation: presentation, sizeMultiplier: placement.scale,
                position: placement.position, timeSize: placement.timeSize,
                referenceShortSide: referenceShortSide, isAdjusting: isAdjusting,
                onMakeView: { [weak model] view in
                    view.collectsCharacterHitPath = true
                    switch presentation {
                    case .windowed: model?.previewView = view
                    case .immersive: model?.screenSaverView = view
                    }
                })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.clear)
            .contentShape(Rectangle())
            .accessibilityLabel(language.text("accessibility.character"))
            .accessibilityHint(interactionHint)
            .accessibilityValue(presentation == .windowed
                                ? language.text(model.isLivePreview ? "accessibility.preview_live" : "accessibility.preview_still")
                                : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.react() }
    }
}

private struct StopLivePreviewButton: View {
    let model: CompanionModel
    @Environment(\.appLanguage) private var language

    var body: some View {
        ViewThatFits(in: .horizontal) {
            button(showsTitle: true)
            button(showsTitle: false)
        }
    }

    private func button(showsTitle: Bool) -> some View {
        Button {
            model.stopLivePreview()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "stop.fill").font(.system(size: 9, weight: .bold))
                if showsTitle { Text(language.text("preview.stop_live")) }
            }
        }
        .buttonStyle(StageButtonStyle(height: CompanionWindowLayout.frameControlHeight, isIcon: !showsTitle))
        .fixedSize()
        .accessibilityLabel(language.text("preview.stop_live"))
        .help(language.text("preview.stop_live_help"))
    }
}

private struct FullScreenPreviewButton: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var screenSaver: ScreenSaverController
    @Environment(\.appLanguage) private var language

    var body: some View {
        Button {
            model.toggleScreenSaver()
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .semibold))
        }
        .buttonStyle(StageButtonStyle(height: 32, isIcon: true))
        .accessibilityLabel(language.text("stage.full_screen"))
        .help(screenSaver.exitsOnMouseMove
              ? language.text("preview.screensaver_mouse_help")
              : language.text("preview.screensaver_help"))
    }
}
