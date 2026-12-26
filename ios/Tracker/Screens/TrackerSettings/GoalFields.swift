// The goal (docs/ios/port/12-screens-trackers.md §10.6; the web's
// `GoalFields.jsx`): no goal, a streak, an amount to reach, a range or a limit,
// as cards, with the chosen one's settings inside its card. Every edit gives a
// whole goal. New tracker's goal step and a tracker's settings share it.
// TrackerKit's `GoalCards` and `GoalFormState` hold the rules.

import SwiftUI
import TrackerKit

struct GoalFields: View {
    let draft: TrackerDraft
    let goal: Goal?
    /// The goal the form first reads back, which isn't an edit; without it that
    /// goes to `onChange`.
    var onNormalize: ((Goal) -> Void)?
    var legend = "Goal"
    var hideLegend = true
    /// The tracker's own, which a new checkpoint starts from.
    var entries: [EntryRef]?
    /// When it was made; nil for one not made yet.
    var createdAt: String?
    /// The tracker page's Add a checkpoint: adds one as the form opens, then is
    /// called, so the request is used once.
    var addCheckpoint: (() -> Void)?
    /// Writes to the draft as it is when it is called.
    let onChange: (Goal?) -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        MinuteClock { now in
            let viewer = store.unitsViewer
            let cards = GoalCards(
                shape: TrackerForm.shapeOf(draft, system: viewer.system), goal: goal,
                model: GoalFormModel(cal: clock.cal, locale: clock.locale, viewer: viewer), createdAt: createdAt)
            if cards.kinds.isEmpty {
                FormNote(GoalFormState.projectNote)
            } else {
                ChoiceGroup(legend: legend, hideLegend: hideLegend) {
                    ForEach(cards.cards(now: now)) { card in
                        ChoiceCard(
                            type: .radio, title: card.title, description: card.description, isOn: card.chosen, disabled: card.disabled,
                            action: { if case .start(let goal) = cards.pick(card.id) { onChange(goal) } }
                        ) {
                            if let context = cards.context(card.id), card.id != GoalChoice.none {
                                GoalParams(
                                    kind: card.id, cards: cards, context: context, now: now,
                                    current: card.id == .reach ? cards.current(entries: entries, now: now) : nil,
                                    onNormalize: onNormalize ?? onChange, addCheckpoint: card.id == .reach ? addCheckpoint : nil,
                                    onChange: onChange)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - The chosen card's settings

private struct GoalParams: View {
    let kind: GoalChoice
    let cards: GoalCards
    let context: GoalContext
    let now: Date
    /// Where a reach stands now, in the form's figures.
    let current: Double?
    let onNormalize: (Goal) -> Void
    let addCheckpoint: (() -> Void)?
    let onChange: (Goal?) -> Void
    @State private var form: GoalFormViewModel
    @Environment(ToastCenter.self) private var toasts

    init(
        kind: GoalChoice, cards: GoalCards, context: GoalContext, now: Date, current: Double?, onNormalize: @escaping (Goal) -> Void,
        addCheckpoint: (() -> Void)?, onChange: @escaping (Goal?) -> Void
    ) {
        self.kind = kind
        self.cards = cards
        self.context = context
        self.now = now
        self.current = current
        self.onNormalize = onNormalize
        self.addCheckpoint = addCheckpoint
        self.onChange = onChange
        _form = State(initialValue: GoalFormViewModel(context, goal: cards.goal, model: cards.model, onChange: onChange))
    }

    private var model: GoalFormModel { cards.model }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            goalOn
            switch kind {
            case .streak: streak
            case .reach: reach
            case .range: range
            case .limit: limit
            default: EmptyView()
            }
        }
        .onAppear { if let goal = form.read() { onNormalize(goal) } }
        .onChange(of: context) { form.follow(context, goal: cards.goal, model: model) }
        .onChange(of: cards.goal) { form.follow(context, goal: cards.goal, model: model) }
        .onDisappear { form.dropUndo(toasts) }
    }

    /// What a form's goal is on: a column, a total or the count.
    @ViewBuilder private var goalOn: some View {
        if let binding = cards.goalOn(kind) {
            SelectMenu(
                label: "Goal on", lead: "Goal on", look: .outline, options: binding.options,
                selection: Binding { binding.value } set: { id in if let goal = cards.move(kind, to: id) { onChange(goal) } })
        }
    }

    // MARK: Each kind

    @ViewBuilder private var streak: some View {
        let times = form.state.times
        ConceptStepper(
            value: Binding { times } set: { v in form.set(model) { $0.timesPerPeriod = jsNumberString(v) } }, range: 1 ... 99,
            unit: times > 1 ? "times" : "time", label: "How many times", lessLabel: "1 time fewer", moreLabel: "1 time more")
        segments("Every", GoalFormState.frequencies, value: form.state.form.frequency) { $0.frequency = $1 }
    }

    @ViewBuilder private var reach: some View {
        let state = form.state
        amount("The amount to reach")
        if state.asksOver { segments("Over", GoalFormState.sumPeriods, value: state.over) { $0.sumPeriod = $1 } }
        if state.asksAveragedOver {
            segments("Averaged over", GoalFormState.meanPeriods, value: state.averagedOver) { $0.period = $1 }
        }
        if state.asksCounting {
            let words = state.aggregations.map { ChartOption(id: $0.rawValue, label: GoalFormState.aggregationWords[$0] ?? "") }
            segments("Counting", words, value: state.aggregation) { $0.aggregation = $1 }
        }
        let pace = state.pace(model)
        if !pace.isEmpty { FormNote(pace) }
        if state.offersPlan(model) {
            GoalPlanFields(
                form: form, look: state.planLook(countsIn: cards.countsIn), current: current, model: model, now: now,
                addOnOpen: addCheckpoint)
        }
    }

    private var range: some View {
        let range = form.state.range
        return FormPair {
            rangeStepper("From", "The lowest", range.low, range.lowStepper) { form, v in form.setLow(v, model: model) }
            rangeStepper("To", "The highest", range.high, range.highStepper) { form, v in form.setHigh(v, model: model) }
        }
    }

    private func rangeStepper(
        _ title: String, _ label: String, _ value: Double, _ look: GoalStepper, set: @escaping (inout GoalFormState, Double) -> Goal
    ) -> some View {
        VStack(spacing: Space.s1) {
            MiniLabel(title).namesItsControl()
            GoalStepperView(label: label, value: value, look: look) { v in form.edit { set(&$0, v) } }
        }
        .frame(maxWidth: .infinity)
        .formShare(least: 140)
    }

    @ViewBuilder private var limit: some View {
        amount("The most")
        FormGroup(label: "Each") {
            segments("Each", GoalFormState.frequencies, value: form.state.form.frequency) { $0.frequency = $1 }
        }
    }

    // MARK: Parts

    @ViewBuilder private func amount(_ label: String) -> some View {
        switch form.state.amount(countsIn: cards.countsIn) {
        case .time(let hours, let minutes, let most):
            HoursAndMinutes(label: label, hours: hours, minutes: minutes, most: most) { hours, minutes in
                form.edit { $0.setTime(hours: hours, minutes: minutes, model: model) }
            }
        case .figure(let value, let look):
            GoalStepperView(label: label, value: value, look: look) { v in form.edit { $0.setAmount(v, model: model) } }
        }
    }

    private func segments(
        _ label: String, _ options: [ChartOption<String>], value: String, set: @escaping (inout GoalFormDraft, String) -> Void
    ) -> some View {
        Segmented(
            kind: .radio, items: options.map { SegmentItem(value: $0.id, title: $0.label) }, selection: value,
            onChange: { picked in form.set(model) { set(&$0, picked) } }, label: label, surface: .sunken)
    }
}

/// One of the goal's steppers, over the words and places its figure has.
struct GoalStepperView: View {
    let label: String
    let value: Double
    let look: GoalStepper
    /// The nudges' own words, where the unit's aren't said ("1 hour less").
    var less: String?
    var more: String?
    let onChange: (Double) -> Void
    @Environment(\.storeClock) private var clock

    var body: some View {
        let locale = clock.locale
        ConceptStepper(
            value: Binding { value } set: { onChange($0) }, step: look.step, decimals: look.decimals,
            range: look.min ... max(look.max ?? .infinity, look.min), unit: look.unit.isEmpty ? nil : look.unit, label: label,
            lessLabel: less ?? look.less(locale: locale), moreLabel: more ?? look.more(locale: locale),
            format: { look.text($0, locale: locale) })
    }
}

/// A time as hours and minutes, by five.
struct HoursAndMinutes: View {
    let label: String
    let hours: Double
    let minutes: Double
    let most: Double
    /// A metric's target is never nothing: the least each takes.
    var leastHours: Double = 0
    var leastMinutes: Double = 0
    var surface: StepperSurface = .sunken
    let onChange: (Double, Double) -> Void

    var body: some View {
        FormPair {
            stepper("Hours", "hours", hours, step: 1, range: leastHours ... most, unit: "h", nudge: "1 hour") { onChange($0, minutes) }
            stepper("Minutes", "minutes", minutes, step: 5, range: leastMinutes ... 55, unit: "m", nudge: "5 minutes") { onChange(hours, $0) }
        }
    }

    private func stepper(
        _ title: String, _ name: String, _ value: Double, step: Double, range: ClosedRange<Double>, unit: String, nudge: String,
        set: @escaping (Double) -> Void
    ) -> some View {
        VStack(spacing: Space.s1) {
            MiniLabel(title).namesItsControl()
            ConceptStepper(
                value: Binding { value } set: { set($0) }, step: step, range: range, unit: unit, label: "\(label), \(name)",
                lessLabel: "\(nudge) less", moreLabel: "\(nudge) more", surface: surface)
        }
        .frame(maxWidth: .infinity)
        .formShare(least: 140)
    }
}
