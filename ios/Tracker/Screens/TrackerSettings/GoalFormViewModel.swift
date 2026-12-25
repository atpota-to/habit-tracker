// The goal card that is open: its form between edits, and the one "Removed
// Halfway · Undo" (docs/ios/port/12-screens-trackers.md §10.6). TrackerKit's
// `GoalFormState` is the form; this gives each whole goal it makes to the draft
// and holds the toast.

import SwiftUI
import TrackerKit

@Observable final class GoalFormViewModel {
    private(set) var state: GoalFormState
    /// The checkpoint a press asked to be shown: one added, or put back.
    private(set) var shown: Shown?
    @ObservationIgnored private let onChange: (Goal) -> Void
    @ObservationIgnored private var isRead = false

    struct Shown: Hashable {
        let row: Int
        private let id = UUID()
    }

    /// `onChange` writes to the draft as it is when it is called.
    init(_ context: GoalContext, goal: Goal?, model: GoalFormModel, onChange: @escaping (Goal) -> Void) {
        state = GoalFormState(context, goal: goal, model: model)
        self.onChange = onChange
    }

    /// The goal as the form reads it, once: a default scope, an explicit
    /// direction. It isn't an edit.
    func read() -> Goal? {
        guard !isRead else { return nil }
        isRead = true
        return state.goal
    }

    /// The draft moved on: another column, scale or unit reads the goal again.
    func follow(_ context: GoalContext, goal: Goal?, model: GoalFormModel) {
        if let emitted = state.show(context, goal: goal, model: model) { onChange(emitted.goal) }
    }

    /// An edit, whose whole goal goes to the draft.
    func edit(_ change: (inout GoalFormState) -> Goal?) {
        if let goal = change(&state) { onChange(goal) }
    }

    func set(_ model: GoalFormModel, _ change: (inout GoalFormDraft) -> Void) { edit { $0.set(model, change) } }

    // MARK: - Checkpoints

    /// A checkpoint as it is now, by its row.
    func checkpoint(_ row: Int) -> CheckpointRow? {
        state.rowIDs.ids.firstIndex(of: row).flatMap { state.form.checkpoints.indices.contains($0) ? state.form.checkpoints[$0] : nil }
    }

    func add(_ look: GoalFormState.PlanLook, current: Double?, onOpen: Bool = false, model: GoalFormModel, now: Date) {
        let count = state.form.checkpoints.count
        edit {
            onOpen ? $0.addCheckpointOnOpen(look, current: current, model: model, now: now)
                : $0.addCheckpoint(look, current: current, model: model, now: now)
        }
        if state.form.checkpoints.count > count, let row = state.rowIDs.ids.last { shown = Shown(row: row) }
    }

    /// Takes one out, and offers it back; the last Undo goes. Returns the row
    /// whose Remove takes focus, `nil` for Add.
    func remove(_ index: Int, model: GoalFormModel, toasts: ToastCenter) -> Int? {
        guard let (removed, goal) = state.removeCheckpoint(index, model: model) else { return nil }
        onChange(goal)
        let id = toasts.push(removed.toast, ttl: HeldUndo.ttl, action: ToastAction(label: "Undo") { [weak self] in
            self?.restore(removed, model: model)
        })
        if let last = state.undo.hold(id) { toasts.dismiss(last) }
        return state.focus(after: index).map { state.rowIDs.ids[$0] }
    }

    private func restore(_ removed: GoalFormState.RemovedCheckpoint, model: GoalFormModel) {
        _ = state.undo.drop()
        guard let (index, goal) = state.restore(removed, model: model) else { return }
        onChange(goal)
        shown = Shown(row: state.rowIDs.ids[index])
    }

    /// The form is gone, or no longer takes a plan: its Undo goes with it.
    func dropUndo(_ toasts: ToastCenter) {
        if let id = state.undo.drop() { toasts.dismiss(id) }
    }
}
