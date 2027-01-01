// New area (docs/ios/port/12-screens-trackers.md §3.2; `NewArea.jsx`): start
// empty or from a template, then its name and, from a template, its trackers.
// Making one opens its page, which is the confirmation. A health tracker in it
// has no default, so who can see it is asked here (D-35).

import SwiftUI
import TrackerKit

struct NewAreaSheet: View {
    @State private var model = NewAreaViewModel()
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNaming: Bool
    @AccessibilityFocusState private var heard: NewAreaDraft.Focus?

    var body: some View {
        SheetScaffold(title: NewAreaDraft.title, closeDisabled: model.draft.isMaking, onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: Space.s5) {
                switch model.draft.step {
                case .from: choices
                case .area: area
                }
            }
        } footer: {
            foot
        }
        .onAppear { model.bind(store: store) { folder in
            dismiss()
            router.openArea(folder)
        } }
        .onChange(of: model.focus) { _, focus in move(to: focus) }
    }

    // MARK: What it starts from

    private var choices: some View {
        ChoiceGroup(legend: NewAreaDraft.startFrom, selection: $model.draft.from) {
            ForEach(NewAreaDraft.choices) { choice in
                ChoiceCard(
                    value: choice.id, title: choice.title, description: choice.description, align: choice.description == nil ? .center : .start)
                    .accessibilityFocused($heard, equals: model.draft.from == choice.id ? .choice : nil)
            }
        }
    }

    // MARK: The area

    @ViewBuilder private var area: some View {
        ConceptField(
            label: "Name", text: $model.draft.name, prompt: model.hasAreas ? nil : NewAreaDraft.example, error: model.draft.error,
            maxLength: 100, focus: $isNaming)
            .submitLabel(.done)
            .onSubmit(model.press)
        if !model.draft.rows.isEmpty {
            CheckboxList(legend: NewAreaDraft.itsTrackers) {
                ForEach(model.draft.rows, id: \.presetId) { row in
                    Toggle(isOn: Binding(get: { row.checked }, set: { model.draft.tick(row.presetId, $0) })) {
                        CheckboxLabel(row.name, description: row.description)
                    }
                    .toggleStyle(.conceptCheckbox(row: true))
                    .disabled(model.draft.isMaking)
                }
            }
            // More of them than the free limit leaves room for (D-43).
            if !model.draft.isMaking, let over = model.draft.over(store.room) {
                FormNote(over).saysOnAppear(over).accessibilityFocused($heard, equals: .trackers)
            }
        }
        if !model.draft.picks.isEmpty { who }
    }

    /// Who can see each ticked health tracker, with nothing chosen.
    private var who: some View {
        let note = model.draft.pickNote
        return VStack(alignment: .leading, spacing: Space.s2) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: NewAreaDraft.whoTitle).type(.buttonSm, line: 24).heading(3)
                Text(verbatim: TrackerVisibilityWords.means).type(.caption).foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.draft.picks) { pick in
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s3) { row(pick, note) }
                    VStack(alignment: .leading, spacing: Space.s2) { row(pick, note) }
                }
                .frame(minHeight: 44)
            }
            if !note.isEmpty { FormNote(note).saysOnAppear(note) }
        }
        .disabled(model.draft.isMaking)
    }

    @ViewBuilder private func row(_ pick: TemplatePick, _ note: String) -> some View {
        Text(verbatim: pick.name).type(.row).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
        // A private space isn't one of its choices.
        let visibility = Binding { pick.value.map(IdeaVisibility.init) } set: { to in
            if let to { model.draft.pick(pick, to == .public ? .public : .unlisted) }
        }
        WhoSelect(name: pick.name, visibility: visibility, missing: note)
            .accessibilityFocused($heard, equals: .pick(pick.id))
    }

    // MARK: The buttons

    @ViewBuilder private var foot: some View {
        switch model.draft.step {
        case .from:
            Button("Cancel") { dismiss() }.buttonStyle(.concept(.secondary))
            Button(NewAreaDraft.next, action: model.press).buttonStyle(.concept(.primary, full: true)).keyboardShortcut(.defaultAction)
        case .area:
            Button("Back", action: model.back).buttonStyle(.concept(.secondary)).disabled(model.draft.isMaking)
                .accessibilityFocused($heard, equals: .back)
            Button(NewAreaDraft.make, action: model.press)
                .buttonStyle(.concept(.primary, full: true, busy: model.draft.isMaking, busyLabel: NewAreaDraft.making))
                .keyboardShortcut(.defaultAction)
        }
    }

    /// A step's first control, once it is drawn.
    private func move(to focus: NewAreaViewModel.Focus?) {
        guard let focus else { return }
        isNaming = focus.on == .name
        if focus.on != .name { heard = focus.on }
    }
}
