import SwiftUI

struct SchemeLibraryView: View {
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    let systemScreenSaver: SystemScreenSaverController
    let display: ScreenSaverDisplay?
    let windowSize: CGSize
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var menuTarget: String?
    @StateObject private var reorder = SchemeReorderState()
    @State private var cardSize = CGSize.zero
    @State private var thumbnailHeight: CGFloat = 0
    @State private var gridWidth: CGFloat = 0

    private var shownAvatars: [Avatar] {
        let all = avatars.availableAvatars
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return reorder.order(of: all.map(\.id)).compactMap { byID[$0] }
    }

    var body: some View {
        let columns = CompanionWindowLayout.libraryColumns(forWidth: windowSize.width)
        let shown = shownAvatars
        let width = min(CompanionWindowLayout.libraryMaximumWidth, windowSize.width - 96)
        VStack(alignment: .leading, spacing: 14) {
            header

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: SchemeGrid.columnSpacing, alignment: .top),
                                         count: columns),
                          spacing: SchemeGrid.rowSpacing) {
                    createCard
                    ForEach(shown) { avatar in
                        card(avatar).transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
                .background { SizeReader { gridWidth = $0.width } }
                .schemeReordering(reorder, ids: avatars.availableAvatars.map(\.id),
                                  grid: SchemeGrid(columns: columns, width: gridWidth, cardHeight: cardSize.height,
                                                   thumbnailHeight: thumbnailHeight, count: avatars.availableAvatars.count),
                                  isEnabled: model.dialog == nil, animated: !reduceMotion) { id, index in
                    avatars.moveScheme(id: id, to: index)
                }
                .padding(2)
                .animation(markerAnimation, value: shown.map(\.id))
            }
            .overlay(alignment: .topLeading) { draggedCard }
        }
        .padding(22)
        .frame(width: width)
        .frame(maxHeight: min(560, windowSize.height - 110))
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.primary)
        .panelSurface(cornerRadius: 26)
        .background {
            Button("") { avatars.duplicateScheme(id: avatars.selectedAvatar.id, in: language) }
                .keyboardShortcut("d", modifiers: .command)
                .disabled(reorder.drag != nil)
                .opacity(0)
                .accessibilityHidden(true)
            Button("") { model.dialog = .delete(avatars.selectedAvatar.id) }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!avatars.hasScheme || reorder.drag != nil)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .onAppear {
            let reorder = reorder
            model.cancelSchemeReorder = { reorder.cancel() }
        }
        .onDisappear { model.cancelSchemeReorder = nil }
    }

    @ViewBuilder private var draggedCard: some View {
        if let drag = reorder.drag, let avatar = avatars.availableAvatars.first(where: { $0.id == drag.id }) {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            let isSelected = avatar.id == avatars.selectedAvatar.id
            SchemeThumbnail(avatar: avatar, placement: avatars.placement(for: avatar, on: display), cornerRadius: 12)
                .frame(width: drag.frame.width, height: drag.frame.height)
                .overlay {
                    shape.strokeBorder(.primary.opacity(isSelected ? 1 : 0.14), lineWidth: isSelected ? 2 : 1)
                }
                .scaleEffect(drag.isSettling || reduceMotion ? 1 : 1.05)
                .shadow(color: .black.opacity(drag.isSettling ? 0 : 0.45), radius: 12, y: 8)
                .offset(x: drag.frame.minX, y: drag.frame.minY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(language.text("library.title"))
                .font(StageStyle.title(20))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)

            Button {
                model.isShowingLibrary = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.7))
                    .frame(width: 28, height: 28)
                    .hoverWash(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("common.close"))
        }
    }

    private var markerAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    private func card(_ avatar: Avatar) -> some View {
        let isSelected = avatar.id == avatars.selectedAvatar.id
        let isMenuTarget = menuTarget == avatar.id
        let isDragged = reorder.drag?.id == avatar.id
        let name = avatar.displayName(in: language)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                avatars.select(id: avatar.id)
            } label: {
                SchemeThumbnail(avatar: avatar, placement: avatars.placement(for: avatar, on: display), cornerRadius: 12)
                    .aspectRatio(max(0.6, min(2.6, display?.aspectRatio ?? 16.0 / 9)), contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .hoverRing(shape, isSuppressed: isSelected || isMenuTarget)
                    .overlay {
                        ZStack {
                            shape.strokeBorder(.primary.opacity(0.14), lineWidth: 1)
                                .opacity(isSelected || isMenuTarget ? 0 : 1)
                            shape.strokeBorder(Color.primary, lineWidth: 2)
                                .opacity(isSelected && !isMenuTarget ? 1 : 0)
                            shape.strokeBorder(Color.accentColor, lineWidth: 2)
                                .opacity(isMenuTarget ? 1 : 0)
                        }
                        .animation(markerAnimation, value: isSelected)
                        .animation(markerAnimation, value: isMenuTarget)
                    }
                    .overlay(alignment: .topTrailing) {
                        ZStack {
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 17))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(StageStyle.inverse, Color.primary)
                                    .padding(7)
                                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                            }
                        }
                        .animation(markerAnimation, value: isSelected)
                    }
                    .contentShape(Rectangle())
                    .background { SizeReader { thumbnailHeight = $0.height } }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .modifier(SchemeMoveActions(avatar: avatar, avatars: avatars))

            HStack(alignment: .top, spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(language.text(avatar.manifest.avatarType.nameKey))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Menu {
                    actions(for: avatar)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.6))
                        .frame(width: 24, height: 22)
                        .hoverWash(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(language.text("appearance.preset_actions"))
            }
        }
        .opacity(isDragged ? 0 : 1)
        .background(alignment: .top) {
            shape.fill(.primary.opacity(0.06))
                .frame(height: thumbnailHeight)
                .opacity(isDragged ? 1 : 0)
        }
        .background { SizeReader { cardSize = $0 } }
        .help(name)
        .contextMenu { actions(for: avatar) }
        .contextMenuTarget(Binding(get: { menuTarget == avatar.id },
                                   set: { isTarget in
                                       if isTarget { menuTarget = avatar.id }
                                       else if menuTarget == avatar.id { menuTarget = nil }
                                   }),
                           isEnabled: model.dialog == nil)
    }

    private func actions(for avatar: Avatar) -> some View {
        SchemeActions(avatar: avatar, model: model, avatars: avatars, systemScreenSaver: systemScreenSaver)
    }

    private var createCard: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            model.dialog = .create
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                shape
                    .fill(.primary.opacity(0.05))
                    .aspectRatio(max(0.6, min(2.6, display?.aspectRatio ?? 16.0 / 9)), contentMode: .fit)
                    .hoverWash(shape)
                    .overlay { shape.strokeBorder(.primary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
                    .overlay { Image(systemName: "plus").font(.system(size: 20, weight: .light)) }
                Text(language.text("appearance.create_scheme")).font(.system(size: 13, weight: .semibold))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SchemeDialogView: View {
    let dialog: SchemeDialog
    @ObservedObject var model: CompanionModel
    @ObservedObject var avatars: AvatarLibrary
    let display: ScreenSaverDisplay?
    @Environment(\.appLanguage) private var language
    @State private var name = ""
    @State private var type = AvatarType.sprite
    @FocusState private var isNameFocused: Bool

    private var isNameValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 80
    }

    private func avatar(_ id: String) -> Avatar? { avatars.availableAvatars.first { $0.id == id } }

    var body: some View {
        Group {
            switch dialog {
            case .create: createDialog
            case .rename(let id): if let avatar = avatar(id) { renameDialog(avatar) }
            case .delete(let id): if let avatar = avatar(id) { deleteDialog(avatar) }
            }
        }
        .foregroundStyle(.primary)
        .panelSurface(cornerRadius: 24)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .onAppear(perform: prepare)
        .onChange(of: dialog) { _, _ in prepare() }
    }

    private func prepare() {
        switch dialog {
        case .create:
            type = avatars.selectedAvatar.manifest.avatarType
            name = avatars.defaultSchemeName(for: type, in: language)
        case .rename(let id):
            name = avatar(id)?.displayName(in: language) ?? ""
        case .delete:
            break
        }
        DispatchQueue.main.async { isNameFocused = true }
    }

    private var createDialog: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(language.text("appearance.create_scheme"))
                .font(StageStyle.title(20))
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .top, spacing: 12) {
                typeCard(.sprite)
                typeCard(.twoEyes)
                typeCard(.bust)
            }

            VStack(alignment: .leading, spacing: 6) {
                StageSectionLabel(text: language.text("dialog.name"))
                TextField(text: $name) { EmptyView() }
                    .accessibilityLabel(language.text("appearance.scheme_name"))
                    .focused($isNameFocused)
                    .modifier(StageFieldStyle(isFocused: isNameFocused))
                    .onSubmit(create)
            }

            HStack(spacing: 8) {
                Spacer(minLength: 8)
                Button(language.text("common.cancel")) { model.dialog = nil }
                    .buttonStyle(StageButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
                Button(language.text("common.create"), action: create)
                    .buttonStyle(StageButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isNameValid)
            }
        }
        .padding(24)
        .frame(width: CompanionWindowLayout.newSchemeWidth)
    }

    private func create() {
        guard isNameValid else { return }
        avatars.createScheme(named: name, type: type)
        model.dialog = nil
        model.isShowingLibrary = false
    }

    private func select(_ option: AvatarType) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == avatars.defaultSchemeName(for: type, in: language) {
            name = avatars.defaultSchemeName(for: option, in: language)
        }
        type = option
    }

    private func typeCard(_ option: AvatarType) -> some View {
        AvatarTypeCard(type: option, isSelected: type == option, performs: true) { select(option) }
    }

    private func renameDialog(_ avatar: Avatar) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(language.text("appearance.rename_scheme"))
                .font(StageStyle.title(16))
                .accessibilityAddTraits(.isHeader)
            TextField(language.text("appearance.scheme_name"), text: $name)
                .focused($isNameFocused)
                .modifier(StageFieldStyle(isFocused: isNameFocused))
                .onSubmit { rename(avatar) }
            HStack(spacing: 8) {
                if name.count > 80 {
                    Text(language.text("dialog.rename.limit"))
                        .font(.system(size: 11))
                        .foregroundStyle(StageStyle.danger)
                }
                Spacer(minLength: 8)
                Button(language.text("common.cancel")) { model.dialog = nil }
                    .buttonStyle(StageButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
                Button(language.text("common.save")) { rename(avatar) }
                    .buttonStyle(StageButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isNameValid)
            }
        }
        .padding(22)
        .frame(width: 380)
    }

    private func rename(_ avatar: Avatar) {
        guard isNameValid else { return }
        avatars.renameScheme(id: avatar.id, to: name)
        model.dialog = nil
    }

    private func deleteDialog(_ avatar: Avatar) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                SchemeThumbnail(avatar: avatar, placement: avatars.placement(for: avatar, on: display), cornerRadius: 8)
                    .frame(width: 96, height: 54)
                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(0.16)) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(language.text("appearance.delete_confirmation", avatar.displayName(in: language)))
                        .font(StageStyle.title(16))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(language.text("dialog.delete.detail"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 8)
                Button(language.text("common.cancel")) { model.dialog = nil }
                    .buttonStyle(StageButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
                Button(language.text("appearance.delete_scheme")) {
                    avatars.deleteScheme(id: avatar.id)
                    model.dialog = nil
                }
                .buttonStyle(StageButtonStyle(kind: .destructive))
            }
        }
        .padding(22)
        .frame(width: 420)
    }
}
