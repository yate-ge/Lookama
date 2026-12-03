import SwiftUI
import AppKit

struct OnboardingView: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var systemScreenSaver: SystemScreenSaverController
    @ObservedObject var backgroundSettings: BackgroundSettings
    let display: ScreenSaverDisplay?
    let windowSize: CGSize
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isTitleFocused: Bool

    static let width: CGFloat = 560

    private var step: OnboardingStep { model.onboardingStep ?? .welcome }
    private var pageHeight: CGFloat { min(420, max(340, windowSize.height - 220)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ZStack(alignment: .topLeading) {
                ViewThatFits(in: .vertical) {
                    page(step, scrollable: false)
                    ScrollView { page(step, scrollable: true) }
                        .scrollIndicators(.automatic)
                }
                .id(step)
                .transition(.opacity)
            }
            .frame(height: pageHeight, alignment: .top)
            .clipped()
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: step)

            footer
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(width: Self.width)
        .foregroundStyle(.primary)
        .panelSurface(cornerRadius: 26)
        .accessibilityElement(children: .contain)
        .background {
            Group {
                Button("") { go(to: step.previous) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { go(to: step.next) }.keyboardShortcut(.rightArrow, modifiers: [])
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
        .onAppear {
            isTitleFocused = true
            systemScreenSaver.refresh()
            backgroundSettings.refreshLoginStatus()
        }
        .onChange(of: step) { _, _ in
            isTitleFocused = true
            if step == .place { systemScreenSaver.refresh() }
        }
    }

    @ViewBuilder private func page(_ step: OnboardingStep, scrollable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            switch step {
            case .welcome:
                hero(scrollable: scrollable) { character }
                heading("onboarding.welcome.title", "onboarding.welcome.detail")
            case .interaction:
                hero(scrollable: scrollable) {
                    character
                        .overlay(alignment: .bottomLeading) {
                            InteractionStatusLabel(model: model, camera: model.camera, allowsOpeningEditor: false)
                                .padding(CompanionWindowLayout.frameButtonInset)
                        }
                }
                heading("onboarding.interaction.title", "onboarding.interaction.detail")
                VStack(alignment: .leading, spacing: 8) {
                    CameraInteractionControl(avatars: avatars, includesNewPresets: true,
                                             isFirstRun: model.isFirstRunOnboarding)
                    Label(language.text("camera.privacy_note"), systemImage: "lock")
                        .font(.system(size: 11))
                        .foregroundStyle(.primary.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    OnboardingCameraIssueCard(model: model, camera: model.camera)
                }
            case .place:
                hero(live: false, scrollable: scrollable) { screenSaverPicture }
                heading("onboarding.saver.title", "onboarding.saver.detail")
                VStack(alignment: .leading, spacing: 8) {
                    SystemScreenSaverSteps(systemScreenSaver: systemScreenSaver, avatars: avatars)
                    if systemScreenSaver.installed, systemScreenSaver.selection == .unknown {
                        Label(language.text("stage.saver.unconfirmed"), systemImage: "info.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            case .finish:
                hero(live: false, scrollable: scrollable, scrollableHeight: 168) { menuBarPicture }
                heading("onboarding.menu.title", "onboarding.menu.detail")
                StageCard {
                    StageRow(title: language.text("background.starts_at_login"), subtitle: loginDetail,
                             showsDivider: backgroundSettings.loginError != nil) {
                        HStack(spacing: 8) {
                            if backgroundSettings.canRegisterLoginItem, backgroundSettings.loginStatus == .requiresApproval {
                                Button(language.text("background.open_login_items"), action: backgroundSettings.openLoginSettings)
                                    .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
                            }
                            StageSwitch(title: language.text("background.starts_at_login"), isOn: Binding(
                                get: { backgroundSettings.startsAtLogin },
                                set: backgroundSettings.setStartsAtLogin
                            ))
                            .disabled(!backgroundSettings.canRegisterLoginItem)
                            .fixedSize()
                        }
                    }
                    if let error = backgroundSettings.loginError {
                        Text(error.text(in: language))
                            .font(.system(size: 11))
                            .foregroundStyle(StageStyle.danger)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                }
            }
        }
    }

    private func hero<Content: View>(live: Bool = true, scrollable: Bool = false,
                                     scrollableHeight: CGFloat = 148,
                                     @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let dark = avatars.selectedAvatar.backgroundColorScheme == .dark
        return content()
            .frame(maxWidth: .infinity,
                   minHeight: scrollable ? scrollableHeight : 72,
                   maxHeight: scrollable ? scrollableHeight : .infinity)
            .background(avatars.selectedAvatar.backgroundColor)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(.primary.opacity(live ? (dark ? 0.6 : 0.12) : 0.08), lineWidth: 1)
            }
    }

    private var character: some View {
        let selected = avatars.selectedAvatar
        var manifest = selected.manifest
        manifest.time = nil
        let previewAvatar = Avatar(id: selected.id, name: selected.name, manifest: manifest, directory: selected.directory)
        let scale = min(0.95, max(0.55, avatars.placement(for: selected, on: display).scale * 0.6))
        return OnboardingCharacter(model: model, motion: model.motion, avatar: previewAvatar, scale: scale)
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(language.text(title))
                .font(StageStyle.title(22))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
            Text(language.text(detail))
                .font(.system(size: 13))
                .foregroundStyle(.primary.opacity(0.62))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var screenSaverPicture: some View {
        GeometryReader { geometry in
            let active = avatars.selectedAvatar
            let ratio = max(0.25, CGFloat(display?.aspectRatio ?? 16 / 9))
            let maxByHeight = max(40, min(150, geometry.size.height - 50))
            let maxByWidth = max(40, (geometry.size.width - 32) / ratio)
            let screenHeight = min(maxByHeight, maxByWidth)
            let screenWidth = screenHeight * ratio
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    SchemeThumbnail(avatar: active, placement: avatars.placement(for: active, on: display),
                                    cornerRadius: 8, display: display)
                        .frame(width: screenWidth, height: screenHeight)
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(.primary.opacity(0.3), lineWidth: 1.5)
                        }
                    Rectangle().fill(.primary.opacity(0.18)).frame(width: 34, height: 14)
                    Capsule().fill(.primary.opacity(0.22)).frame(width: 92, height: 5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if systemScreenSaver.selection == .chosen {
                    Label(language.text("saver.badge.chosen"), systemImage: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(StageStyle.ok)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(StageStyle.ok.opacity(0.16), in: Capsule())
                        .padding(12)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: systemScreenSaver.selection)
        }
        .accessibilityHidden(true)
    }

    private var menuBarPicture: some View {
        GeometryReader { geometry in
            let active = avatars.selectedAvatar
            let barHeight: CGFloat = 26
            let bodyHeight = max(80, geometry.size.height - barHeight)
            let previewHeight = min(46, max(28, bodyHeight * 0.30))
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    Rectangle().fill(.primary.opacity(0.08)).frame(height: barHeight)
                    HStack(alignment: .center) {
                        SchemeThumbnail(avatar: active,
                                        placement: AvatarPlacement(scale: min(0.95, max(0.55, avatars.placement(for: active, on: display).scale * 0.75)),
                                                                   position: .center),
                                        cornerRadius: 0, showsTime: false)
                            .frame(width: min(200, geometry.size.width * 0.42), height: min(140, bodyHeight - 8))
                            .padding(.leading, 20)
                        Spacer()
                    }
                    .frame(maxHeight: .infinity)
                }

                HStack(spacing: 10) {
                    Spacer()
                    Image(nsImage: AppIconArtwork.menuBarImage())
                        .renderingMode(.template)
                        .padding(.horizontal, 6)
                        .frame(height: 22)
                        .background(.primary.opacity(0.2), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(alignment: .top) {
                            VStack(alignment: .leading, spacing: bodyHeight < 130 ? 2 : 4) {
                                SchemeThumbnail(avatar: active, placement: avatars.placement(for: active, on: display),
                                                cornerRadius: 7, showsTime: false, display: display)
                                    .frame(width: 160, height: previewHeight)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.primary.opacity(0.22), lineWidth: 1)
                                    }
                                ForEach(["panel.start_saver", "panel.open", "menu.settings", "menu.quit"], id: \.self) { key in
                                    Text(language.text(key))
                                        .font(.system(size: bodyHeight < 130 ? 10 : 11))
                                        .foregroundStyle(.primary.opacity(0.85))
                                        .lineLimit(1)
                                        .padding(.horizontal, 6)
                                }
                            }
                            .padding(bodyHeight < 130 ? 6 : 8)
                            .fixedSize()
                            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.14), lineWidth: 1)
                            }
                            .offset(y: barHeight + 4)
                        }
                    Text(Date.now, format: .dateTime.weekday(.abbreviated).hour().minute().locale(language.locale))
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.trailing, 14)
                .frame(height: barHeight)
            }
        }
        .accessibilityHidden(true)
    }

    private var loginDetail: String {
        if !backgroundSettings.canRegisterLoginItem { return language.text("background.login_bundle_required") }
        if backgroundSettings.loginStatus == .requiresApproval { return language.text("background.login_approval") }
        return language.text("onboarding.login_detail")
    }

    private var footer: some View {
        HStack(spacing: 8) {
            OnboardingPageDots(step: step)
            Spacer()
            if !step.isLast {
                Button(language.text("onboarding.skip")) { model.finishOnboarding() }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.6))
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .hoverWash(Capsule())
                    .contentShape(Capsule())
            }
            if let previous = step.previous {
                Button(language.text("onboarding.back")) { go(to: previous) }
                    .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
            }
            Button(language.text(step.isLast ? "onboarding.start" : "onboarding.continue"), action: advance)
                .buttonStyle(StageButtonStyle(kind: .primary, height: 28))
                .keyboardShortcut(.defaultAction)
        }
    }

    private func advance() {
        if let next = step.next { go(to: next) } else { model.finishOnboarding() }
    }

    private func go(to next: OnboardingStep?) {
        guard let next else { return }
        model.setOnboardingStep(next)
    }
}

private struct OnboardingCameraIssueCard: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var camera: CameraTracker
    @Environment(\.appLanguage) private var language

    var body: some View {
        if model.cameraEnabled, model.cameraIssue != nil {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(StageStyle.caution).frame(width: 7, height: 7)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                        .accessibilityHidden(true)
                    Text(model.cameraStatus.text(in: language))
                        .font(.system(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !camera.isRunning && !model.cameraAsleep {
                    HStack(spacing: 8) {
                        Button(language.text("camera.retry")) { model.retryCamera() }
                            .buttonStyle(StageButtonStyle(kind: .secondary, height: 26))
                        Button(language.text("camera.privacy_settings")) { camera.openPrivacySettings() }
                            .buttonStyle(StageButtonStyle(kind: .secondary, height: 26))
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct OnboardingCharacter: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var motion: CompanionMotion
    let avatar: Avatar
    let scale: Double

    var body: some View {
        EyeView(avatar: avatar, gaze: motion.gaze, expression: motion.expression, blink: 0, detail: motion.detail,
                isActive: model.isActive, presentation: .windowed, sizeMultiplier: scale, position: .center,
                onMakeView: { [weak model] view in
                    view.collectsCharacterHitPath = true
                    model?.onboardingView = view
                })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
