// An area's three sheets (docs/ios/port/12-screens-trackers.md §3.6;
// `src/screens/area/AreaSheets.jsx`): what to add to it, its name and
// description, and whether to delete it. Each opens afresh, writes through
// `AreaViewModel` at once, and works offline. What they say and decide is
// TrackerKit's `AreaAddState`, `AreaDetailsState` and `AreaEdit`.

import SwiftUI
import TrackerKit

/// The one that is up.
enum AreaSheet: Identifiable {
    case add, details, delete
    var id: Self { self }
}

/// Your trackers and challenges that aren't in it, to tick.
struct AddToAreaSheet: View {
    let model: AreaViewModel
    let area: String
    /// What was added, in words.
    let onAdded: (String) -> Void
    @State private var state = AreaAddState()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let all = model.candidates(), picked = state.picked(all)
        SheetScaffold(title: AreaAddState.title(area), closeDisabled: state.isAdding, onClose: { dismiss() }) {
            if all.isEmpty { note(AreaAddState.nothingLeft) } else { choices(all) }
        } footer: {
            Button("Cancel") { dismiss() }.buttonStyle(.concept(.secondary)).disabled(state.isAdding)
            Button(state.button(all)) { add(all) }
                .buttonStyle(.concept(.primary, full: true, busy: state.isAdding, busyLabel: AreaAddState.adding))
                .disabled(picked.isEmpty)
        }
    }

    private func choices(_ all: [AreaMember]) -> some View {
        let shown = JSText.trim(state.query).isEmpty ? all : model.candidates(state.query)
        return VStack(alignment: .leading, spacing: Space.s5) {
            ConceptSearchField(label: AreaAddState.searchLabel, text: $state.query, prompt: AreaAddState.searchLabel, size: .sm, onClear: {})
            if shown.isEmpty {
                note(state.noMatch).saysOnAppear(state.noMatch)
            } else {
                CheckboxList(legend: AreaAddState.legend(area), hideLegend: true) {
                    ForEach(shown, id: \.uri) { member in
                        let words = AreaAddState.words(member)
                        Toggle(isOn: Binding { state.ticked.contains(member.uri) } set: { state.tick(member.uri, $0) }) {
                            CheckboxLabel(words.name, description: words.note)
                        }
                        .toggleStyle(.conceptCheckbox(row: true))
                    }
                }
            }
        }
    }

    private func note(_ words: String) -> some View {
        Text(verbatim: words).type(.secondary).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }

    /// It closes after a refused write too, the store having said why.
    private func add(_ all: [AreaMember]) {
        guard let uris = state.add(all) else { return }
        if let words = model.add(uris) { onAdded(words) }
        dismiss()
    }
}

/// Its name, and a description if it has one.
struct AreaDetailsSheet: View {
    let model: AreaViewModel
    @State private var state: AreaDetailsState
    @FocusState private var isNaming: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: AreaViewModel, folder: FolderRef) {
        self.model = model
        _state = State(initialValue: AreaDetailsState(folder))
    }

    var body: some View {
        SheetScaffold(title: "Edit details", closeDisabled: state.isSaving, onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: Space.s5) {
                ConceptField(label: "Name", text: $state.name, error: state.error, maxLength: AreaEdit.nameMax, focus: $isNaming)
                    .submitLabel(.done)
                    .onSubmit(save)
                ConceptTextArea(label: "Description", note: "optional", text: $state.description, minLines: 3, maxLength: AreaEdit.descriptionMax)
            }
        } footer: {
            Button("Cancel") { dismiss() }.buttonStyle(.concept(.secondary)).disabled(state.isSaving)
            Button("Save", action: save)
                .buttonStyle(.concept(.primary, full: true, busy: state.isSaving, busyLabel: "Saving"))
                .keyboardShortcut(.defaultAction)
        }
    }

    private func save() {
        switch state.save() {
        case .busy: break
        case .stopped: isNaming = true
        case .write(let name, let description):
            let isSaved = model.save(name: name, description: description)
            state.finished()
            if isSaved { dismiss() }
        }
    }
}

/// The question before it goes.
struct DeleteAreaSheet: View {
    let question: SettingsWords.Question
    let delete: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ConfirmSheet(
            title: question.title, message: question.detail, keep: ConfirmAnswer(question.keep) { dismiss() },
            confirm: ConfirmAnswer(question.go) { delete() }, busyLabel: AreaEdit.deleting)
    }
}
