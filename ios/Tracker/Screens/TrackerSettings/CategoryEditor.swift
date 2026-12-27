// A time tracker's categories, edited in place (docs/ios/port/
// 12-screens-trackers.md §10.5.1; the web's `CategoryEditor.jsx`): one field
// each, in order, with Move up, Move down and Remove. New tracker and a
// tracker's settings share it.

import SwiftUI
import TrackerKit

struct CategoryEditor: View {
    /// The line over them: where the last seven days went.
    let hint: String?
    /// The sessions already logged; 0 in New tracker.
    var sessions = 0
    @Binding var words: [String]
    @State private var editor: CategoryListEditor
    @FocusState private var focused: Int?
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(hint: String?, sessions: Int = 0, words: Binding<[String]>) {
        self.hint = hint
        self.sessions = sessions
        _words = words
        _editor = State(initialValue: CategoryListEditor(words: words.wrappedValue))
    }

    var body: some View {
        FormGroup(label: "Categories") {
            let note = CategoryListEditor.note(hint: hint, sessions: sessions)
            if !note.isEmpty { FormNote(note) }
            let rows = editor.rows(words)
            if !rows.isEmpty {
                VStack(spacing: 10) {
                    ForEach(rows) { row in
                        OrderedRow(
                            name: row.name, isFirst: row.index == 0, isLast: row.index == rows.count - 1,
                            move: { move(row.index, by: $0) }, remove: { remove(row.index) }
                        ) {
                            ConceptField(
                                label: row.label, text: word(row.index), prompt: CategoryListEditor.placeholder(words),
                                error: row.issue.isEmpty ? nil : row.issue, maxLength: CategoryListEditor.fieldMax
                            )
                            .focused($focused, equals: row.id)
                            .submitLabel(row.index == rows.count - 1 ? .next : .done)
                            .onSubmit { focus(editor.submit(row.index, in: &words)) }
                            .submitScope()
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Categories"))
            }
            if TimeTracking.canAddCategory(words) {
                AddRowButton(label: "Add a category") { focus(editor.add(to: &words)) }
            } else {
                FormNote(CategoryListEditor.fullNote)
            }
        }
        .onChange(of: words.count) { editor.fit(words) }
        .announces(editor.said)
    }

    private func word(_ index: Int) -> Binding<String> {
        Binding { words.indices.contains(index) ? words[index] : "" } set: { word in
            guard words.indices.contains(index) else { return }
            words = TimeTracking.renameCategory(words, at: index, to: word)
        }
    }

    private func focus(_ index: Int?) {
        guard let index else { return }
        let rows = editor.rows(words)
        if rows.indices.contains(index) { focused = rows[index].id }
    }

    private func move(_ index: Int, by dir: Int) {
        withAnimation(Motion.quick.unless(reduceMotion)) { editor.move(index, by: dir, in: &words) }
    }

    private func remove(_ index: Int) {
        let wasTyping = focused != nil
        guard let removed = editor.remove(index, from: &words) else { return }
        if wasTyping { focus(CategoryListEditor.focus(after: index, in: words)) }
        guard let toast = removed.toast else { return }
        toasts.push(toast, ttl: .seconds(6), action: ToastAction(label: "Undo") { editor.restore(removed, into: &words) })
    }
}

extension View {
    /// Says a line aloud when it changes: where a moved row went.
    func announces(_ words: String) -> some View {
        onChange(of: words) { if !words.isEmpty { AccessibilityNotification.Announcement(words).post() } }
    }
}
