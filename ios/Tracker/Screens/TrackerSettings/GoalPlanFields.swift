// A goal's plan, inside a reach that builds over time (docs/ios/port/
// 12-screens-trackers.md §10.6 "The plan"; the web's `GoalPlanFields.jsx`):
// what a total or a count counts, By when, then a card per checkpoint and Add,
// at most 12. A checkpoint at or past the goal, dated outside the plan, or not
// past the one dated before it, is marked here and holds Save.

import SwiftUI
import TrackerKit

struct GoalPlanFields: View {
    let form: GoalFormViewModel
    let look: GoalFormState.PlanLook
    /// Where the goal stands now, which a new checkpoint starts from.
    let current: Double?
    let model: GoalFormModel
    let now: Date
    var addOnOpen: (() -> Void)?
    @AccessibilityFocusState private var focused: Spot?
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.formScroll) private var scroll
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Spot: Hashable {
        case amount(Int)
        case remove(Int)
        case add
    }

    var body: some View {
        let state = form.state, first = date(model.startDay(state.form, now: now)), last = date(state.form.deadline)
        counts(state)
        OptionalDateField(
            label: "By when", note: "optional",
            day: Binding { state.form.deadline } set: { day in form.edit { $0.setDeadline(day, model: model, now: now) } },
            start: max(first ?? now, now), hint: words(state.deadlineHint(model, now: now)),
            range: (first ?? .distantPast) ... .distantFuture)
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel("Checkpoints", note: "optional").accessibilityHidden(true)
            if !state.form.checkpoints.isEmpty { cards(state, first: first, last: last) }
            if state.canAddCheckpoint {
                AddRowButton(label: "Add a checkpoint") { form.add(look, current: current, model: model, now: now) }
                    .accessibilityFocused($focused, equals: .add)
            } else {
                FormNote(GoalFormState.checkpointsFull)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: form.shown) { _, shown in
            guard let shown else { return }
            focused = .amount(shown.row)
            withAnimation(Motion.quick.unless(reduceMotion)) { scroll?.reveal(CheckpointID(row: shown.row)) }
        }
        .task {
            guard let addOnOpen else { return }
            // The form has read the goal by now, so this one is an edit.
            form.add(look, current: current, onOpen: true, model: model, now: now)
            addOnOpen()
        }
        .onDisappear { form.dropUndo(toasts) }
    }

    private struct CheckpointID: Hashable { let row: Int }

    private func date(_ day: String) -> Date? { Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)).parseDayKey(day) }
    private func words(_ text: String) -> String? { text.isEmpty ? nil : text }

    /// Everything, or from a date.
    @ViewBuilder private func counts(_ state: GoalFormState) -> some View {
        if state.offersCounts(model) {
            let fromDate = state.countsFromDate(model)
            FormGroup(label: "Counts") {
                Segmented(
                    kind: .radio, items: GoalFormState.counts.map { SegmentItem(value: $0.id, title: $0.label) },
                    selection: fromDate ? "start" : "all",
                    onChange: { picked in form.edit { $0.setCounts(fromDate: picked == "start", model: model, now: now) } },
                    label: "Counts", surface: .sunken)
                if fromDate {
                    OptionalDateField(
                        label: "From", day: Binding { state.form.startDate } set: { day in form.edit { $0.setStart(day, model: model) } },
                        start: now, range: .distantPast ... now, canClear: false)
                }
            }
        }
    }

    // MARK: - The checkpoints

    private func cards(_ state: GoalFormState, first: Date?, last: Date?) -> some View {
        let errors = state.checkpointErrors(look, model: model, now: now)
        return VStack(spacing: 10) {
            ForEach(Array(zip(state.rowIDs.ids, state.form.checkpoints).enumerated()), id: \.element.0) { index, pair in
                let (id, row) = pair, title = GoalFormState.checkpointTitle(row, at: index)
                let error = errors.indices.contains(index) ? errors[index] : .init()
                ItemCard(title: title, onCard: true) {
                    GoalStepperView(
                        label: "\(title), the amount", value: Double(row.value) ?? 0, look: look.stepper,
                        less: look.less(locale: clock.locale), more: look.more(locale: clock.locale)
                    ) { v in form.edit { $0.setCheckpoint(index, value: v, model: model) } }
                        .accessibilityFocused($focused, equals: .amount(id))
                    if !error.amount.isEmpty { FormError(error.amount) }
                    OptionalDateField(
                        label: "Date", note: "optional",
                        day: Binding { row.date } set: { day in form.edit { $0.setCheckpoint(index, date: day, model: model, now: now) } },
                        start: last.map { min(max(first ?? now, now), $0) } ?? max(first ?? now, now), error: words(error.date),
                        range: range(first, last), name: "\(title), the date")
                    ConceptField(
                        label: "Name", note: "optional",
                        text: Binding { form.checkpoint(id)?.name ?? "" } set: { name in
                            form.edit { $0.setCheckpoint(index, name: name, model: model) }
                        },
                        prompt: words(state.nameExample(index, look: look, current: current)), maxLength: GoalFormModel.checkpointNameMax
                    )
                    .autocorrectionDisabled()
                } actions: {
                    RemoveButton(name: title) {
                        focused = form.remove(index, model: model, toasts: toasts).map(Spot.remove) ?? .add
                    }
                    .accessibilityFocused($focused, equals: .remove(id))
                }
                .id(CheckpointID(row: id))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Checkpoints"))
    }

    private func range(_ first: Date?, _ last: Date?) -> ClosedRange<Date> {
        let from = first ?? .distantPast, to = last ?? .distantFuture
        return from ... max(from, to)
    }
}

/// The page a form is on, for a part of it to bring itself into view: a row
/// just added, what Save is waiting for.
@MainActor final class FormScroll {
    fileprivate(set) var page: ScrollViewProxy?

    func reveal(_ id: some Hashable, anchor: UnitPoint? = nil) { page?.scrollTo(id, anchor: anchor) }
}

extension EnvironmentValues {
    /// nil in a form that doesn't scroll.
    @Entry var formScroll: FormScroll?
}

/// A form's scrolling page, whose parts can ask to be brought into view.
struct FormPage<Page: View>: View {
    @ViewBuilder let page: Page
    @State private var scroll = FormScroll()

    var body: some View {
        ScrollViewReader { proxy in
            page.environment(\.formScroll, scroll)
                .onAppear { scroll.page = proxy }
        }
    }
}
