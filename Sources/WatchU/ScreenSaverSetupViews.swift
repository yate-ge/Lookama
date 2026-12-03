import SwiftUI

struct SystemScreenSaverSteps: View {
    @ObservedObject var systemScreenSaver: SystemScreenSaverController
    @ObservedObject var avatars: AvatarLibrary
    @Environment(\.appLanguage) private var language

    var body: some View {
        let installed = systemScreenSaver.installed
        let chosen = systemScreenSaver.selection == .chosen
        let times = systemScreenSaver.lockScreenTimes
        VStack(alignment: .leading, spacing: 10) {
            StageCard {
                step(1, done: installed,
                     title: language.text("saver.step.install"),
                     detail: installed || systemScreenSaver.hasBundledModule
                        ? nil : language.text("system_saver.missing_bundle")) {
                    if !installed {
                        Button(language.text("saver.step.install_action")) {
                            systemScreenSaver.installModule(snapshot: avatars.systemScreenSaverSnapshot())
                        }
                        .buttonStyle(StageButtonStyle(kind: .primary, height: 30))
                        .disabled(!systemScreenSaver.hasBundledModule)
                    }
                }
                step(2, done: chosen, title: language.text("saver.step.choose"), detail: language.text(choosePath)) {
                    Button(language.text("saver.step.choose_action"), action: systemScreenSaver.openSettings)
                        .buttonStyle(StageButtonStyle(kind: installed && !chosen ? .primary : .secondary, height: 30))
                        .disabled(!installed)
                }
                step(3, done: times.passwordDelay == .immediately, title: language.text("saver.step.password"),
                     detail: passwordDetail(times), showsDivider: false) {
                    Button(language.text("saver.step.password_action"), action: systemScreenSaver.openLockScreenSettings)
                        .buttonStyle(StageButtonStyle(kind: .secondary, height: 30))
                }
            }

            if let error = systemScreenSaver.error {
                Text(error.text(in: language))
                    .font(.system(size: 11))
                    .foregroundStyle(StageStyle.danger)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func passwordDetail(_ times: SystemLockScreenTimes) -> String {
        let path = language.text("saver.step.password_detail")
        guard let note = times.passwordDelayNote(in: language) else { return path }
        return note + "\n" + path
    }

    private var choosePath: String {
        if #available(macOS 26, *) { return "saver.step.choose_detail" }
        return "saver.step.choose_detail_legacy"
    }

    private func step<Trailing: View>(_ number: Int, done: Bool, title: String, detail: String?,
                                      showsDivider: Bool = true, @ViewBuilder trailing: () -> Trailing) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(done ? StageStyle.ok : Color.primary.opacity(0.12))
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                    } else {
                        Text(verbatim: "\(number)").font(.system(size: 11, weight: .semibold))
                    }
                }
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            if showsDivider { Rectangle().fill(.primary.opacity(0.07)).frame(height: 1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(done ? language.text("saver.step.done") : "")
    }
}

struct SystemScreenSaverBadge: View {
    let state: SystemScreenSaverSetupState
    @Environment(\.appLanguage) private var language

    var body: some View {
        let (key, tint): (String, Color) = switch state {
        case .notInstalled: ("saver.badge.not_installed", StageStyle.caution)
        case .notChosen: ("saver.badge.not_chosen", StageStyle.caution)
        case .ready(confirmed: true): ("saver.badge.chosen", StageStyle.ok)
        case .ready(confirmed: false): ("saver.badge.installed", StageStyle.ok)
        }
        Text(language.text(key))
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(tint.opacity(0.16), in: Capsule())
            .fixedSize()
    }
}

struct SchemeTitleField: View {
    let avatar: Avatar
    @ObservedObject var avatars: AvatarLibrary
    var maxWidth: CGFloat = 240
    @Environment(\.appLanguage) private var language
    @State private var isEditing = false
    @State private var draft = ""
    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    static let nameLimit = 80

    var body: some View {
        let name = avatar.displayName(in: language)
        Group {
            if isEditing {
                TextField(language.text("appearance.scheme_name"), text: $draft)
                    .textFieldStyle(.plain)
                    .font(StageStyle.title(15))
                    .multilineTextAlignment(.center)
                    .focused($isFocused)
                    .padding(.horizontal, 10)
                    .frame(width: maxWidth, height: 30)
                    .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(.primary.opacity(0.45), lineWidth: 1)
                    }
                    .onSubmit(commit)
                    .onExitCommand(perform: cancel)
                    .onChange(of: isFocused) { _, focused in if !focused { commit() } }
                    .onChange(of: draft) { _, text in
                        if text.count > Self.nameLimit { draft = String(text.prefix(Self.nameLimit)) }
                    }
                    .accessibilityLabel(language.text("stage.rename_title"))
            } else {
                Button(action: begin) {
                    HStack(spacing: 6) {
                        Text(name)
                            .font(StageStyle.title(15))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: maxWidth - 32)
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "pencil")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .opacity(isHovering ? 1 : 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .background(.primary.opacity(isHovering ? 0.08 : 0),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHovering = $0 }
                .help(language.text("stage.title_help"))
                .accessibilityLabel(language.text("appearance.current_preset", name))
                .accessibilityHint(language.text("stage.title_help"))
            }
        }
        .onChange(of: avatar.id) { _, _ in isEditing = false }
    }

    private func begin() {
        draft = avatar.displayName(in: language)
        isEditing = true
        DispatchQueue.main.async { isFocused = true }
    }

    private func commit() {
        guard isEditing else { return }
        isEditing = false
        let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != avatar.displayName(in: language) else { return }
        avatars.renameScheme(id: avatar.id, to: name)
    }

    private func cancel() {
        isEditing = false
    }
}

struct ScreenSaverStatusButton: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var systemScreenSaver: SystemScreenSaverController
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShowingPopover = false

    private enum Status { case setup, choose, unconfirmed, ready }

    private var status: Status {
        switch systemScreenSaver.setupState {
        case .notInstalled: return .setup
        case .notChosen: return .choose
        case .ready(confirmed: false): return .unconfirmed
        case .ready(confirmed: true): return .ready
        }
    }

    var body: some View {
        let status = status
        ZStack {
            switch status {
            case .setup, .choose: setupButton(status).transition(.opacity)
            case .unconfirmed: unconfirmedLabel.transition(.opacity)
            case .ready: EmptyView()
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: status)
    }

    private func setupButton(_ status: Status) -> some View {
        let title = language.text(status == .setup ? "stage.saver.setup" : "stage.saver.choose")
        let help = language.text(status == .setup ? "stage.saver.setup_help" : "stage.saver.choose_help")
        return Button { isShowingPopover.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.circle").font(.system(size: 10, weight: .bold))
                Text(title).fixedSize()
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(StageStyle.caution)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(StageStyle.caution.opacity(0.16), in: Capsule())
            .hoverWash(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(title)
        .accessibilityHint(help)
        .popover(isPresented: $isShowingPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(language.text("stage.saver.popover_setup_title"))
                        .font(StageStyle.title(15))
                        .accessibilityAddTraits(.isHeader)
                    Text(language.text("stage.saver.popover_setup_detail"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SystemScreenSaverSteps(systemScreenSaver: systemScreenSaver, avatars: avatars)
            }
            .padding(16)
            .frame(width: 440)
            .environment(\.appLanguage, language)
            .environment(\.locale, language.locale)
        }
        .onChange(of: isShowingPopover) { _, showing in if showing { systemScreenSaver.refresh() } }
    }

    private var unconfirmedLabel: some View {
        HStack(spacing: 5) {
            Image(systemName: "info.circle").font(.system(size: 11, weight: .medium))
            Text(language.text("stage.saver.unconfirmed_short")).fixedSize()
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.primary.opacity(0.62))
        .frame(height: 26)
        .contentShape(Rectangle())
        .help(language.text("stage.saver.unconfirmed"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("stage.saver.unconfirmed"))
    }
}

struct StartScreenSaverButton: View {
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var systemScreenSaver: SystemScreenSaverController
    let action: () -> Void
    @Environment(\.appLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme

    private var isEnabled: Bool { systemScreenSaver.setupState.isReady && avatars.hasScheme }

    var body: some View {
        let enabled = isEnabled
        let help = language.text(!avatars.hasScheme ? "panel.start_saver" : enabled ? "stage.start_saver_help" : "stage.start_saver_setup_help")
        Button(action: action) {
            StartScreenSaverGlyph(size: 16)
                .foregroundStyle(.primary)
                .frame(width: 26, height: 26)
                .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07), in: Circle())
                .hoverWash(Circle())
                .contentShape(Circle())
                .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(language.text("panel.start_saver"))
        .accessibilityHint(help)
        .padding(1)
        .contentShape(Circle())
        .help(help)
    }
}

struct SchemeActions: View {
    let avatar: Avatar
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var systemScreenSaver: SystemScreenSaverController
    @Environment(\.appLanguage) private var language

    var body: some View {
        Button {
            avatars.duplicateScheme(id: avatar.id, in: language)
        } label: {
            Label(language.text("appearance.duplicate"), systemImage: "doc.on.doc")
        }
        Button {
            model.dialog = .rename(avatar.id)
        } label: {
            Label(language.text("appearance.rename"), systemImage: "pencil")
        }
        Divider()
        Button(role: .destructive) {
            model.dialog = .delete(avatar.id)
        } label: {
            Label(language.text("appearance.delete"), systemImage: "trash")
        }
    }
}
