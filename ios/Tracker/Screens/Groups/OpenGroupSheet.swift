// Join a group (docs/ios/port/13-screens-social-you.md §6.10;
// `AtGroupsSection.jsx#JoinByHandleSheet`): opens a group's page by its handle,
// its address or a link to it, and joining is asked for there. Nothing is read
// here, so it needs no connection.

import SwiftUI
import TrackerKit

struct OpenGroupSheet: View {
    @Bindable var model: AtGroupsListModel
    @FocusState private var isTyping: Bool
    @Environment(\.hardwareKeyboard) private var hasKeyboard
    @Environment(AppRouter.self) private var router

    var body: some View {
        let words = AtGroupsList.join
        SheetScaffold(title: words.title, description: words.line) {
            ConceptField(label: AtGroupsList.handleLabel, text: $model.typed, prompt: "", error: model.problem, kind: .url, focus: $isTyping)
                .submitLabel(.go)
                .onSubmit(open)
        } footer: {
            Button("Cancel") { model.isJoining = false }.buttonStyle(.concept(.secondary))
            Button(words.go, action: open).buttonStyle(.concept(.primary, full: true))
        }
        .onAppear { if hasKeyboard { isTyping = true } }
    }

    private func open() {
        if let ref = model.openTyped() { router.openGroup(ref) } else { isTyping = true }
    }
}
