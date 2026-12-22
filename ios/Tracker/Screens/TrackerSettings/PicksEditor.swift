// Quick picks: the amounts a check-in card and the log sheet offer with one tap
// (docs/ios/port/12-screens-trackers.md §10.5; the web's `PicksEditor.jsx`).
// Chips with a Remove, and "Add", which opens a field for the figure. A measured
// amount's are typed and read in its owner's unit.

import SwiftUI
import TrackerKit

struct PicksEditor: View {
    let form: DraftForm
    @State private var state = QuickPicksState()
    @FocusState private var isTyping: Bool
    @AccessibilityFocusState private var focused: Spot?
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock
    @Environment(\.layoutMode) private var layout

    private enum Spot: Hashable {
        case pick(String)
        case add
    }

    var body: some View {
        let system = store.unitsViewer.system, picks = QuickPicksState.picks(form.draft, system: system, locale: clock.locale)
        FormGroup(label: QuickPicksState.title) {
            FlowLayout {
                ForEach(Array(picks.enumerated()), id: \.element.id) { index, pick in
                    RemovableChip(pick.words, removeLabel: pick.removeLabel, outline: layout == .desktop) { remove(index) }
                        .accessibilityFocused($focused, equals: .pick(pick.id))
                }
                if state.offersAdd(form.draft) {
                    Button("Add") {
                        state.open()
                        isTyping = true
                    }
                    .buttonStyle(.concept(.outline, size: .sm, icon: .plus))
                    .accessibilityLabel(Text(verbatim: QuickPicksState.addLabel))
                    .accessibilityFocused($focused, equals: .add)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: QuickPicksState.title))
            if state.adding {
                let unit = QuickPicksState.unit(form.draft, system: system)
                ConceptField(
                    label: QuickPicksState.fieldLabel, text: Binding { state.text } set: { state.type($0) },
                    error: state.error.isEmpty ? nil : state.error, unit: unit.isEmpty ? nil : unit, kind: .number,
                    trailing: {
                        HStack(spacing: 0) {
                            InFieldButton(label: "Done", action: close)
                            InFieldButton(label: "Add", icon: .plus, action: add)
                        }
                    },
                    focus: $isTyping
                )
                .onSubmit {
                    add()
                    isTyping = state.adding
                }
                .submitScope()
                .onKeyPress(.escape) {
                    close()
                    return .handled
                }
                .onAppear { isTyping = true }
            }
        }
    }

    private func add() {
        if let next = state.add(to: form.draft, makeId: generateRkey, system: store.unitsViewer.system, locale: clock.locale) {
            form.edit { _ in next }
        }
        if !state.adding { focused = .add }
    }

    private func close() {
        state.close()
        isTyping = false
        focused = .add
    }

    private func remove(_ index: Int) {
        let (next, focus) = QuickPicksState.remove(index, from: form.draft)
        form.edit { _ in next }
        let left = QuickPicksState.picks(next, system: store.unitsViewer.system, locale: clock.locale)
        focused = focus.map { .pick(left[$0].id) } ?? .add
    }
}
