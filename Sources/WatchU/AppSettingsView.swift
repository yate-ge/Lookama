import SwiftUI

struct AppSettingsView: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var screenSaver: ScreenSaverController
    @ObservedObject var backgroundSettings: BackgroundSettings
    @ObservedObject var systemScreenSaver: SystemScreenSaverController
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var updater: AppUpdater
    let startScreenSaver: () -> Void
    @Environment(\.appLanguage) private var language
    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(language.text(model.settingsPage.titleKey))
                        .font(StageStyle.title(18))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        model.isShowingAppSettings = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.7))
                            .frame(width: 28, height: 28)
                            .hoverWash(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.text("settings.close"))
                    .help(language.text("settings.close_help"))
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch model.settingsPage {
                        case .general: generalPage
                        case .screenSaver: screenSaverPage
                        case .about: aboutPage
                        }
                    }
                    .padding(.bottom, 18)
                }
            }
            .padding(.top, 18)
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: CompanionWindowLayout.settingsSize.width, height: CompanionWindowLayout.settingsSize.height)
        .foregroundStyle(.primary)
        .panelSurface(cornerRadius: 26)
        .accessibilityElement(children: .contain)
        .onAppear {
            isTitleFocused = true
            backgroundSettings.refreshLoginStatus()
            systemScreenSaver.refresh()
        }
        .onChange(of: model.settingsPage) { _, _ in updater.clearResult() }
        .onDisappear { updater.clearResult() }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(language.text("settings.heading"))
                .font(StageStyle.title(18))
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)

            ForEach(SettingsPage.allCases, id: \.self) { page in
                let isSelected = model.settingsPage == page
                Button {
                    model.settingsPage = page
                } label: {
                    Label(language.text(page.titleKey), systemImage: page.symbol)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(.primary.opacity(isSelected ? 1 : 0.75))
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 34)
                        .background(.primary.opacity(isSelected ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .hoverWash(RoundedRectangle(cornerRadius: 10, style: .continuous), isSuppressed: isSelected)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 18)
        .frame(width: 196)
        .frame(maxHeight: .infinity)
        .background(.primary.opacity(0.04))
    }

    @ViewBuilder private var generalPage: some View {
        StageCard {
            StageRow(title: language.text("settings.language")) {
                StageSegmented(options: AppLanguage.allCases.map { ($0, $0.nativeName) },
                               selection: $model.language, fillsWidth: false)
            }

            StageRow(title: language.text("background.starts_at_login"), subtitle: loginDetail) {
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
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }

            StageRow(title: language.text("background.close.title"), subtitle: language.text("background.close.detail")) {
                StageSegmented(options: WindowCloseBehavior.allCases.map { ($0, language.text($0.titleKey)) },
                               selection: $backgroundSettings.closeBehavior, fillsWidth: false)
            }
            StageRow(title: language.text("settings.exit_on_mouse"), showsDivider: false) {
                StageSwitch(title: language.text("settings.exit_on_mouse"), isOn: $screenSaver.exitsOnMouseMove)
                    .fixedSize()
            }
        }

        CameraSettingsCard(cameraSleep: model.cameraSleep, avatars: avatars)

        StageCard {
            StageRow(title: language.text("onboarding.settings.title"), showsDivider: false) {
                Button(language.text("onboarding.settings.show")) { model.showOnboarding() }
                    .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
            }
        }

        StageCard {
            StageRow(title: language.text("settings.erase.title"),
                     subtitle: language.text("settings.erase.detail"), showsDivider: false) {
                Button(language.text("settings.erase.action")) { model.eraseAllData?() }
                    .buttonStyle(StageButtonStyle(kind: .secondaryDestructive, height: 28))
                    .disabled(model.eraseAllData == nil)
            }
        }
    }

    private var loginDetail: String? {
        if !backgroundSettings.canRegisterLoginItem { return language.text("background.login_bundle_required") }
        if backgroundSettings.loginStatus == .requiresApproval { return language.text("background.login_approval") }
        return nil
    }

    @ViewBuilder private var screenSaverPage: some View {
        let avatar = avatars.selectedAvatar
        HStack(spacing: 14) {
            ZStack {
                if avatars.hasScheme {
                    SchemeThumbnail(avatar: avatar, placement: avatars.placement(for: avatar, on: screenSaver.display), cornerRadius: 9)
                } else {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(avatar.backgroundColor)
                }
            }
                .frame(width: 108, height: 61)
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.14)) }
            VStack(alignment: .leading, spacing: 3) {
                Text(language.text("saver.system.title"))
                    .font(.system(size: 14, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if avatars.hasScheme {
                    Text(language.text("saver.active_scheme", avatar.displayName(in: language)))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 8)
            SystemScreenSaverBadge(state: systemScreenSaver.setupState)
        }
        .padding(12)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

        SystemScreenSaverSteps(systemScreenSaver: systemScreenSaver, avatars: avatars)

        StageCard {
            StageRow(title: language.text("screensaver.start")) {
                Button(language.text("saver.start_action"), action: startScreenSaver)
                    .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
                    .disabled(!systemScreenSaver.installed || !avatars.hasScheme)
            }
            ScreenSaverShortcutRow(controller: model.screenSaverShortcut)
        }
        lockScreenCard
        note(language.text("system_saver.help"))
    }

    private var lockScreenCard: some View {
        let times = systemScreenSaver.lockScreenTimes
        let warning = times.warning(in: language)
        return StageCard {
            lockScreenRow(title: "saver.idle.title", subtitle: nil, delay: times.screenSaverDelay,
                          changeLabel: "saver.idle.change_label")
            lockScreenRow(title: "display_off.title", subtitle: "display_off.detail", delay: times.displaySleepDelay,
                          changeLabel: "display_off.change_label", showsDivider: warning != nil)
            if let warning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(StageStyle.caution)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
        }
    }

    private func lockScreenRow(title: String, subtitle: String?, delay: TimeInterval?, changeLabel: String,
                               showsDivider: Bool = true) -> some View {
        StageRow(title: language.text(title), subtitle: subtitle.map { language.text($0) }, showsDivider: showsDivider) {
            HStack(spacing: 10) {
                Text(SystemLockScreenTimes.idleValue(delay, in: language))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Button(language.text("display_off.change"), action: systemScreenSaver.openLockScreenSettings)
                    .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
                    .help(language.text("display_off.change_help"))
                    .accessibilityLabel(language.text(changeLabel))
                    .accessibilityHint(language.text("display_off.change_help"))
            }
        }
    }

    @ViewBuilder private var aboutPage: some View {
        HStack(spacing: 14) {
            AppIconTile()
            Text(verbatim: "Lookama").font(StageStyle.title(17))
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

        StageCard {
            StageRow(title: language.text("settings.version"), subtitle: updateDetail,
                     subtitleColor: updateFailure == nil ? nil : StageStyle.danger,
                     showsDivider: updater.isAvailable) {
                HStack(spacing: 10) {
                    Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
                         ?? language.text("about.development_build"))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    if updater.isAvailable { updateControl }
                }
                .frame(minHeight: 28)
            }
            if updater.isAvailable {
                StageRow(title: language.text("update.automatic"), subtitle: language.text("update.automatic_detail"),
                         showsDivider: false) {
                    StageSwitch(title: language.text("update.automatic"), isOn: $updater.downloadsAutomatically)
                        .fixedSize()
                }
            }
        }
    }

    private var updateFailure: UpdateFailure? {
        if case .failed(let failure) = updater.status { return failure }
        return nil
    }

    private var updateDetail: String? {
        if let updateFailure { return language.text(updateFailure.messageKey) }
        if case .downloading = updater.status { return language.text("update.downloading") }
        return nil
    }

    @ViewBuilder private var updateControl: some View {
        switch updater.status {
        case .idle, .failed:
            Button(language.text("update.check"), action: updater.check)
                .buttonStyle(StageButtonStyle(kind: .secondary, height: 28))
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(language.text("update.checking"))
            }
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
        case .upToDate:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(StageStyle.ok)
                Text(language.text("update.up_to_date")).foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .accessibilityElement(children: .combine)
        case .available, .ready:
            Button(language.text("update.action"), action: updater.update)
                .buttonStyle(StageButtonStyle(kind: .primary, height: 28))
        case .downloading(let fraction):
            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .frame(width: 96)
                .accessibilityLabel(language.text("update.downloading"))
        case .installing:
            ProgressView().controlSize(.small)
        }
    }

    private func note(_ text: String, symbol: String = "info.circle") -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11))
            .foregroundStyle(.primary.opacity(0.5))
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension SettingsPage {
    var titleKey: String {
        switch self {
        case .general: return "settings.general"
        case .screenSaver: return "settings.page.screen_saver"
        case .about: return "settings.page.about"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .screenSaver: return "moon"
        case .about: return "info.circle"
        }
    }
}

private struct ScreenSaverShortcutRow: View {
    @ObservedObject var controller: ScreenSaverShortcutController
    @Environment(\.appLanguage) private var language

    var body: some View {
        VStack(spacing: 0) {
            StageRow(title: language.text("saver.shortcut.title"),
                     subtitle: language.text(controller.isRecording ? "saver.shortcut.recording_detail" : "saver.shortcut.detail"),
                     showsDivider: false) {
                field
            }
            if let error = controller.error {
                Text(error.text(in: language))
                    .font(.system(size: 11))
                    .foregroundStyle(StageStyle.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }
        }
        .onDisappear(perform: controller.cancelRecording)
    }

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 6) {
            Button {
                controller.isRecording ? controller.cancelRecording() : controller.startRecording()
            } label: {
                Group {
                    if controller.isRecording {
                        Text(language.text("saver.shortcut.recording")).foregroundStyle(.secondary)
                    } else if let shortcut = controller.shortcut {
                        Text(verbatim: shortcut.symbols.joined()).font(.system(size: 13, weight: .medium))
                    } else {
                        Text(language.text("saver.shortcut.record")).foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("saver.shortcut.title"))
            .accessibilityValue(controller.shortcut.map { $0.symbols.joined() } ?? language.text("saver.shortcut.record"))
            .help(language.text(controller.isRecording ? "saver.shortcut.cancel_help" : "saver.shortcut.change_help"))

            if controller.shortcut != nil, !controller.isRecording {
                Button(action: controller.clear) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.primary.opacity(0.45))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text("saver.shortcut.clear"))
                .help(language.text("saver.shortcut.clear"))
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(width: 150, height: 30)
        .background(Color.primary.opacity(0.07), in: shape)
        .overlay { shape.strokeBorder(.primary.opacity(controller.isRecording ? 0.5 : 0.16), lineWidth: controller.isRecording ? 1.5 : 1) }
        .hoverWash(shape, isSuppressed: controller.isRecording)
    }
}

private struct CameraSettingsCard: View {
    @ObservedObject var cameraSleep: CameraSleepSettings
    @ObservedObject var avatars: AvatarLibrary
    @Environment(\.appLanguage) private var language

    private var choices: [Int] {
        let presets = CameraSleepSettings.presets
        return cameraSleep.isCustom || presets.contains(cameraSleep.minutes)
            ? presets : (presets + [cameraSleep.minutes]).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StageCard {
                StageRow(title: language.text("camera.interaction.new_presets")) {
                    StageSwitch(title: language.text("camera.interaction.new_presets"),
                                isOn: $avatars.newSchemesUseCamera)
                        .fixedSize()
                }
                StageRow(title: language.text("camera.sleep.enabled")) {
                    StageSwitch(title: language.text("camera.sleep.enabled"), isOn: $cameraSleep.isEnabled)
                        .fixedSize()
                }
                StageRow(title: language.text("camera.sleep.delay"), showsDivider: cameraSleep.isCustom) {
                    Picker(language.text("camera.sleep.delay"), selection: Binding<Int?>(
                        get: { cameraSleep.isCustom ? nil : cameraSleep.minutes },
                        set: { choice in
                            cameraSleep.isCustom = choice == nil
                            if let choice { cameraSleep.minutes = choice }
                        }
                    )) {
                        ForEach(choices, id: \.self) { minutes in
                            Text(CameraSleepSettings.title(minutes: minutes, in: language)).tag(Int?.some(minutes))
                        }
                        Text(language.text("camera.sleep.custom")).tag(Int?.none)
                    }
                    .labelsHidden()
                    .fixedSize()
                    .disabled(!cameraSleep.isEnabled)
                }
                if cameraSleep.isCustom {
                    StageRow(title: language.text("camera.sleep.custom_minutes"), showsDivider: false) {
                        HStack(spacing: 6) {
                            TextField(language.text("camera.sleep.custom_minutes"), value: $cameraSleep.minutes,
                                      format: .number.locale(language.locale))
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 56)
                            Stepper(language.text("camera.sleep.custom_minutes"), value: $cameraSleep.minutes,
                                    in: CameraSleepSettings.minutesRange)
                                .labelsHidden()
                        }
                        .disabled(!cameraSleep.isEnabled)
                    }
                }
            }
            Label(language.text("camera.sleep.help"), systemImage: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }
}
