// The journal composer in the log sheet (docs/ios/port/
// 11-screens-home-checkin.md §8.3; `src/screens/log/JournalBody.jsx`): a list
// tracker's entry. A pick-a-word list asks for its word first, None letting a
// note stand alone; then an optional title, the words and up to four photos.

import SwiftUI
import TrackerKit

struct JournalBody: View {
    @Bindable var model: LogSheetViewModel
    let focus: FocusState<LogField?>.Binding

    var body: some View {
        let state = model.state, error = state.wordsError.isEmpty ? nil : state.wordsError
        if state.kind == .choice { pick(state.vocabulary) }
        ConceptField(label: "Title", note: "optional", text: $model.state.entryTitle, maxLength: Journal.limits.title)
        if state.kind == .choice {
            // Beside a pick a note is one line, as on every other log.
            ConceptField(
                label: "Note", note: "optional", text: $model.state.text, prompt: "Anything to add?", error: error,
                maxLength: Journal.limits.text
            )
            .focused(focus, equals: .words)
        } else {
            ConceptTextArea(
                label: "Entry", text: $model.state.text, prompt: "What happened?", error: error,
                minLines: state.kind == .composer ? 6 : 4, maxLength: Journal.limits.text
            )
            .focused(focus, equals: .words)
        }
        JournalPhotos(model: model)
    }

    @ViewBuilder private func pick(_ words: [String]) -> some View {
        if words.count > DatasetSchema.selectAt {
            SelectMenu(
                label: "Pick one", lead: "Pick one",
                options: [SelectItem(value: "", title: "None")] + words.map { SelectItem(value: $0, title: $0) },
                selection: $model.state.choice)
        } else if words.isEmpty {
            LogHint("No words to pick from yet. Add them in its settings, or write a note.")
        } else {
            VStack(alignment: .leading, spacing: Space.s2) {
                FieldLabel("Pick one").accessibilityHidden(true)
                PickGroup(
                    label: "Pick one",
                    options: words.map { PickOption(value: $0, title: $0) } + [PickOption(value: "", title: "None")],
                    selection: model.state.choice, onChange: { model.state.choice = $0 }, columns: min(3, words.count + 1)
                )
                .trackerLabel(model.color)
            }
        }
    }
}
