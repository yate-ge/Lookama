import AppKit
import SwiftUI

@MainActor
final class StatusMenuController: NSObject, NSPopoverDelegate {
    private var item: NSStatusItem?
    private var popover: NSPopover?
    private let model: CompanionModel
    private let systemScreenSaver: SystemScreenSaverController
    private let showWindow: () -> Void
    private let startScreenSaver: () -> Void
    private let showSettings: () -> Void

    init(model: CompanionModel, systemScreenSaver: SystemScreenSaverController,
         showWindow: @escaping () -> Void, startScreenSaver: @escaping () -> Void,
         showSettings: @escaping () -> Void) {
        self.model = model
        self.systemScreenSaver = systemScreenSaver
        self.showWindow = showWindow
        self.startScreenSaver = startScreenSaver
        self.showSettings = showSettings
    }

    func update(language: AppLanguage) {
        if item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.target = self
            item.button?.action = #selector(togglePanel)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            self.item = item
        }
        let label = language.text("background.status_item")
        item?.button?.image = AppIconArtwork.menuBarImage(accessibilityDescription: label)
        item?.button?.setAccessibilityLabel(label)
        item?.button?.toolTip = language.text("background.status_item_help")
    }

    @objc private func togglePanel() {
        if let popover, popover.isShown {
            popover.close()
            return
        }
        guard let button = item?.button else { return }
        systemScreenSaver.refresh()
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let current = model.avatars.selectedAvatar
        popover.appearance = NSAppearance(named: current.backgroundColorScheme == .dark ? .darkAqua : .aqua)
        let panel = StatusPanelView(
            model: model, avatars: model.avatars, systemScreenSaver: systemScreenSaver,
            shortcut: model.screenSaverShortcut, updater: model.updater,
            perform: { [weak self] action in self?.perform(action) },
            setColorScheme: { [weak popover] scheme in
                popover?.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            })
        let host = NSHostingController(rootView: panel)
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        self.popover = popover
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) { popover = nil }

    func showHint(_ text: String) {
        guard let button = item?.button else { return }
        popover?.close()
        let hint = NSPopover()
        hint.behavior = .transient
        hint.delegate = self
        let host = NSHostingController(rootView: Text(text)
            .font(.system(size: 12))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 216, alignment: .leading)
            .padding(12))
        host.sizingOptions = .preferredContentSize
        hint.contentViewController = host
        popover = hint
        hint.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak hint] in hint?.close() }
    }

    private func perform(_ action: StatusPanelAction) {
        popover?.close()
        switch action {
        case .startScreenSaver: startScreenSaver()
        case .openWindow: showWindow()
        case .openSettings: showSettings()
        case .setUpScreenSaver:
            showWindow()
            model.showSettings(.screenSaver)
        case .update: model.updater.update()
        case .quit: NSApp.terminate(nil)
        }
    }
}

enum StatusPanelAction {
    case startScreenSaver, openWindow, openSettings, setUpScreenSaver, update, quit
}

struct StatusPanelView: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    @ObservedObject var systemScreenSaver: SystemScreenSaverController
    @ObservedObject var shortcut: ScreenSaverShortcutController
    @ObservedObject var updater: AppUpdater
    let perform: (StatusPanelAction) -> Void
    var setColorScheme: (ColorScheme) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var strip = StripScrollState()

    private var schemeSwitch: Animation? { reduceMotion ? nil : StageStyle.schemeSwitch }
    private var markerAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    private var language: AppLanguage { model.language }

    private static let contentWidth: CGFloat = 272

    var body: some View {
        let state = systemScreenSaver.setupState
        let isReady = state.isReady
        let avatar = avatars.selectedAvatar
        let display = model.screenSaver.display
        let ratio = max(1, min(2.4, display?.aspectRatio ?? 16.0 / 9))
        VStack(alignment: .leading, spacing: 10) {
            if avatars.hasScheme {
                preview(avatar: avatar, display: display, ratio: ratio)

                Text(avatar.displayName(in: language))
                    .font(StageStyle.title(14))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .contentTransition(.opacity)
                    .padding(.horizontal, 4)
                    .animation(schemeSwitch, value: avatar.id)
            }

            if state == .ready(confirmed: false) {
                unconfirmedNotice
            }

            if avatars.hasScheme {
                thumbnails(current: avatar, display: display, ratio: ratio)

                Rectangle().fill(.primary.opacity(0.10)).frame(height: 1)
            }

            if !isReady {
                setupNotice(notInstalled: state == .notInstalled)
            }

            if updater.status == .ready {
                row("update.action", icon: symbol("arrow.down.circle"), isProminent: true) { perform(.update) }
            }

            VStack(spacing: 1) {
                row("panel.start_saver", icon: StartScreenSaverGlyph(size: 16), keys: shortcut.shortcut?.symbols.joined(),
                    isEnabled: isReady && avatars.hasScheme,
                    disabledHelp: isReady ? nil : "panel.start_saver_setup_help") { perform(.startScreenSaver) }
                row("panel.open", icon: symbol("macwindow.on.rectangle")) { perform(.openWindow) }
                row("menu.settings", icon: symbol("gearshape")) { perform(.openSettings) }
                row("menu.quit", icon: symbol("power")) { perform(.quit) }
            }
        }
        .padding(10)
        .frame(width: 292)
        .foregroundStyle(.primary)
        .background {
            Rectangle().fill(avatar.backgroundColor).animation(schemeSwitch, value: avatar.id)
        }
        .environment(\.colorScheme, avatar.backgroundColorScheme)
        .onChange(of: avatar.backgroundColorScheme) { _, scheme in setColorScheme(scheme) }
        .environment(\.appLanguage, language)
        .environment(\.locale, language.locale)
    }

    private func preview(avatar: Avatar, display: ScreenSaverDisplay?, ratio: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let height = min(180, (Self.contentWidth / ratio).rounded())
        return ZStack {
            SchemeThumbnail(avatar: avatar, placement: avatars.placement(for: avatar, on: display), cornerRadius: 12)
                .id(avatar.id)
                .transition(.opacity)
        }
        .animation(schemeSwitch, value: avatar.id)
        .frame(width: height * ratio, height: height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.22), lineWidth: 1) }
        .frame(maxWidth: .infinity)
    }

    private var unconfirmedNotice: some View {
        Button { perform(.setUpScreenSaver) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "info.circle").font(.system(size: 11))
                Text(language.text("stage.saver.unconfirmed"))
                    .font(.system(size: 11))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .hoverWash(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func thumbnails(current: Avatar, display: ScreenSaverDisplay?, ratio: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(avatars.availableAvatars) { option in
                        let isSelected = option.id == current.id
                        Button {
                            avatars.select(id: option.id)
                        } label: {
                            SchemeThumbnail(avatar: option, placement: avatars.placement(for: option, on: display),
                                            cornerRadius: 7)
                                .frame(width: (28 * ratio).rounded(), height: 28)
                                .overlay {
                                    shape.strokeBorder(.primary.opacity(isSelected ? 1 : 0.16), lineWidth: isSelected ? 2 : 1)
                                }
                                .animation(markerAnimation, value: isSelected)
                                .hoverRing(shape, isSuppressed: isSelected)
                        }
                        .buttonStyle(.plain)
                        .help(option.displayName(in: language))
                        .accessibilityLabel(option.displayName(in: language))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .id(option.id)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .horizontalStripScrolling(state: strip)
            }
            .stripEdgeControls(strip, fadeWidth: 28)
            .onAppear { proxy.scrollTo(current.id, anchor: .center) }
            .onChange(of: current.id) { _, id in
                withAnimation(schemeSwitch) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func setupNotice(notInstalled: Bool) -> some View {
        Button { perform(.setUpScreenSaver) } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle").font(.system(size: 12, weight: .semibold))
                Text(language.text(notInstalled ? "panel.saver_not_installed" : "panel.saver_not_chosen"))
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(StageStyle.caution)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(StageStyle.caution.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .hoverWash(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 13))
    }

    private func row(_ key: String, icon: some View, keys: String? = nil, isEnabled: Bool = true,
                     disabledHelp: String? = nil, isProminent: Bool = false, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let reason = isEnabled ? "" : disabledHelp.map { language.text($0) } ?? ""
        return Button(action: action) {
            HStack(spacing: 10) {
                icon.frame(width: 18)
                Text(language.text(key)).font(.system(size: 13, weight: .medium))
                Spacer(minLength: 8)
                if let keys {
                    Text(verbatim: keys).font(.system(size: 11)).foregroundStyle(.primary.opacity(0.4))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(.primary.opacity(isProminent ? 0.10 : 0), in: shape)
            .hoverWash(shape)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityHint(reason)
        .padding(0.5)
        .contentShape(Rectangle())
        .help(reason)
    }
}
