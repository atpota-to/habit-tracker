// New board, and Rename the board (docs/ios/port/12-screens-trackers.md §5.2;
// `BoardSheets.jsx`): one field.

import SwiftUI
import TrackerKit

struct BoardNameSheet: View {
    private let controls: BoardControlsViewModel
    private let isNew: Bool
    @State private var state: BoardNameState
    /// Written: the name is taken now, by this very board, and the sheet says
    /// nothing of it on its way out.
    @State private var isDone = false
    @Environment(TrackerStore.self) private var store
    @FocusState private var isNaming: Bool

    /// - Parameter board: The one to rename; nil makes one.
    init(board: DashboardRef? = nil, controls: BoardControlsViewModel) {
        self.controls = controls
        isNew = board == nil
        _state = State(initialValue: BoardNameState(renaming: board))
    }

    var body: some View {
        // Said in place of the form (D-43).
        if isNew, !isDone, store.room.hasNoBoard { full } else { form }
    }

    private var full: some View {
        SheetScaffold(title: state.title, onClose: close) {
            LimitNote(LimitsWords.boardsFull(store.room.limits?.boards ?? 0))
        } footer: {
            Button("Close", action: close).buttonStyle(.concept(.secondary, full: true))
        }
    }

    private var form: some View {
        let error = isDone ? "" : state.error(store.dashboards)
        return SheetScaffold(title: state.title, onClose: close) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ConceptField(
                    label: "Name", text: $state.name, prompt: "Weekly review", error: error.isEmpty ? nil : error,
                    maxLength: Dashboard.boardNameMax, focus: $isNaming)
                    .submitLabel(.done)
                    .onSubmit(save)
                if let note = state.privacyNote { PrivacyNote(kind: .offProfile) { Text(verbatim: note) } }
            }
        } footer: {
            Button("Cancel", action: close).buttonStyle(.concept(.secondary))
            Button(state.saveLabel, action: save)
                .buttonStyle(.concept(.primary, full: true, busy: state.busy, busyLabel: "Saving"))
        }
        .onAppear { isNaming = true }
    }

    private func close() { controls.isSheetUp = false }

    private func save() {
        guard !isDone else { return }
        guard let write = state.save(store.dashboards) else {
            // The field says what is wrong, so focus is there.
            isNaming = true
            return
        }
        isDone = true
        controls.write(write)
        state.finish()
    }
}
