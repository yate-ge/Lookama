import SwiftUI

struct SchemeMoveActions: ViewModifier {
    let avatar: Avatar
    @ObservedObject var avatars: AvatarLibrary
    @Environment(\.appLanguage) private var language

    func body(content: Content) -> some View {
        content.accessibilityActions {
            if avatars.availableAvatars.first?.id != avatar.id {
                Button(language.text("library.move_earlier")) { avatars.moveScheme(id: avatar.id, by: -1) }
            }
            if avatars.availableAvatars.last?.id != avatar.id {
                Button(language.text("library.move_later")) { avatars.moveScheme(id: avatar.id, by: 1) }
            }
        }
    }
}

struct SizeReader: View {
    let action: (CGSize) -> Void

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .onAppear { action(proxy.size) }
                .onChange(of: proxy.size) { _, size in action(size) }
        }
    }
}
