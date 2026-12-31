// A list of words to add to and take from: a choice list's words, a form
// column's choices (docs/ios/port/12-screens-trackers.md §10.5.2; the web's
// `WordsEditor.jsx`): chips with a Remove, then a field and Add.

import SwiftUI
import TrackerKit
import UIKit

struct WordsEditor: View {
    let label: String
    let addLabel: String
    /// Examples to try in turn: the first the list hasn't got is shown.
    let examples: [String]
    var hint: String?
    @Binding var words: [String]
    @State private var state = WordsEditorState()
    @FocusState private var isTyping: Bool
    @AccessibilityFocusState private var chip: String?
    @Environment(\.layoutMode) private var layout

    var body: some View {
        FormGroup(label: label) {
            if !words.isEmpty {
                FlowLayout {
                    ForEach(Array(words.enumerated()), id: \.element) { index, word in
                        RemovableChip(
                            word, removeLabel: WordsEditorState.removeLabel(word), outline: layout == .desktop
                        ) { remove(index) }
                        .accessibilityFocused($chip, equals: word)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: label))
            }
            ConceptField(
                label: addLabel, text: Binding { state.text } set: { state.type($0) },
                prompt: WordsEditorState.example(examples, words: words), hint: hint,
                error: state.error.isEmpty ? nil : state.error,
                trailing: { InFieldButton(label: "Add", icon: .plus, waits: !state.canAdd, action: add) },
                maxLength: WordsEditorState.maxLength, focus: $isTyping
            )
            .submitLabel(.done)
            .onSubmit {
                add()
                isTyping = true
            }
            .submitScope()
        }
    }

    private func add() {
        if let next = state.add(to: words) { words = next }
    }

    private func remove(_ index: Int) {
        let (left, focus) = WordsEditorState.remove(index, from: words)
        words = left
        // The chip takes its button with it: VoiceOver goes to the next one's.
        if let focus { chip = left[focus] } else { isTyping = isTyping || UIAccessibility.isVoiceOverRunning }
    }
}
