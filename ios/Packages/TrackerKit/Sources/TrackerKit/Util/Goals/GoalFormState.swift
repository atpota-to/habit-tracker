// The goal editor's state (docs/ios/port/12-screens-trackers.md §10.6, §13;
// `src/hooks/useGoalForm.js`, and the helpers
// `src/screens/tracker/settings/GoalFields.jsx` and `GoalPlanFields.jsx` keep
// to themselves). `GoalFormModel` turns a stored goal into the form and back;
// this holds the form between edits.
//
// - Every edit gives a WHOLE goal back, for the draft.
// - The form starts over when the kind, what it is on, its scale or a
//   measured one's unit changes, never when the goal itself does, which would
//   write the draft's own echo over what is being typed.
// - The first goal a kind reads back is a normalisation (a default scope, an
//   explicit direction), not an edit: settings take it as the baseline.
//
// The plan (D-30) is the end of a reach that builds over time: what it
// counts, By when and the checkpoints. The plan starts the first time a goal
// with none gets a date or a checkpoint.

import Foundation

public struct GoalFormState: Sendable, Hashable {
    /// A goal the form gives back.
    public enum Emission: Sendable, Hashable {
        /// The kind just shown, read into the form and out again: not an edit.
        case normalised(Goal)
        case edited(Goal)

        public var goal: Goal {
            switch self {
            case .normalised(let goal), .edited(let goal): goal
            }
        }
    }

    public private(set) var form: GoalFormDraft
    public private(set) var context: GoalContext
    /// The goal as last read or given back.
    public private(set) var goal: Goal?
    /// The target picker's scaled ends, fixed when the kind loads so the
    /// scale never moves under the finger.
    public private(set) var spanMin: Int
    public private(set) var spanMax: Int
    /// The checkpoint cards' ids.
    public private(set) var rowIDs: StableRowIDs
    /// The one "Removed Halfway · Undo", which goes with the form, or with the
    /// plan when the goal stops taking one (its view model drops it).
    public var undo = HeldUndo()
    private var addedOnOpen = false

    /// A kind shown: `goal` afterwards is the normalised one (`onNormalize`).
    public init(_ context: GoalContext, goal: Goal?, model: GoalFormModel) {
        let form = model.formFrom(goal, context)
        let span = GoalFormModel.targetSpan(form, context)
        self.form = form
        self.context = context
        self.goal = model.goalFrom(form, context, prev: goal)
        (spanMin, spanMax) = (span.min, span.max)
        rowIDs = StableRowIDs(count: form.checkpoints.count)
    }

    /// The draft as it stands now. Another kind starts a form of its own;
    /// another column, scale or unit reads the goal again, as an edit; a
    /// change in the goal alone (the echo of an edit) changes nothing.
    public mutating func show(_ context: GoalContext, goal: Goal?, model: GoalFormModel) -> Emission? {
        let changed = GoalFormModel.signature(context) != GoalFormModel.signature(self.context)
        guard changed else {
            self.context = context
            self.goal = goal
            return nil
        }
        let sameKind = context.type == self.context.type
        var next = GoalFormState(context, goal: goal, model: model)
        if sameKind {
            next.undo = undo
            next.addedOnOpen = addedOnOpen
        }
        self = next
        return next.goal.map { sameKind ? .edited($0) : .normalised($0) }
    }

    /// `set(partial)`: edit the form; the whole goal it makes.
    @discardableResult
    public mutating func set(_ model: GoalFormModel, _ edit: (inout GoalFormDraft) -> Void) -> Goal {
        edit(&form)
        rowIDs.fit(form.checkpoints.count)
        let next = model.goalFrom(form, context, prev: goal)
        goal = next
        return next
    }

    /// `setQuiet(partial)`: a picker mid-drag; `set` on release gives the
    /// goal back.
    public mutating func setQuiet(_ edit: (inout GoalFormDraft) -> Void) {
        edit(&form)
        rowIDs.fit(form.checkpoints.count)
    }

    /// The checkpoint cards follow a row put in or taken out.
    mutating func editRowIDs(_ edit: (inout StableRowIDs) -> Void) { edit(&rowIDs) }

    /// True once: the page's Add a checkpoint is used up.
    mutating func takeAddOnOpen() -> Bool {
        defer { addedOnOpen = true }
        return !addedOnOpen
    }

    // MARK: What the form is about

    /// The row count, a list's or a game's entries.
    public var isCount: Bool { context.basis == .count || context.substrate == .list || context.substrate == .game }
    public var isTime: Bool { context.substrate == .time }
    /// A workout's goal on its moving time (D-28), a time in whole seconds.
    public var isMoving: Bool {
        guard context.basis == .field, let key = context.bindKey else { return false }
        return Self.isMoving(key, in: context.spec)
    }

    /// `storedTarget`: the target a picker shows, scaled.
    public var storedTarget: Int {
        let target = Self.number(form.targetValue)
        return isCount ? Int(exactly: target.rounded(.down)) ?? 0 : toStored(target, scale: context.scale) ?? 0
    }

    /// `fromPicker(value)`: a picker's scaled figure as the form holds it.
    public func typed(fromPicker value: Int) -> String {
        jsNumberString(fromStored(value, scale: isCount ? 0 : context.scale))
    }

    // MARK: The amount

    /// The steppers "The amount to reach" and "The most" draw.
    public enum Amount: Sendable, Hashable {
        /// A time: hours, up to `most`, and minutes (0 to 55, by 5).
        case time(hours: Double, minutes: Double, most: Double)
        case figure(Double, GoalStepper)
    }

    public var amount: Amount {
        if isMoving {
            let seconds = max(0, Self.number(form.targetValue).rounded(.down))
            return .time(hours: (seconds / 3600).rounded(.down),
                         minutes: (seconds.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down),
                         most: Self.movingHours)
        }
        if isTime {
            return .time(hours: Self.number(form.targetHours), minutes: Self.number(form.targetMinutes), most: mostHours)
        }
        let measured = isCount ? nil : Self.measuredStepper(context)
        let step = measured?.step ?? (isCount || context.scale == 0 ? 1 : 0.5)
        return .figure(Self.number(form.targetValue), GoalStepper(
            step: step, decimals: measured?.decimals, min: context.bounds?.min ?? step, max: context.bounds?.max,
            unit: GoalFormModel.goalUnit(context, 2), one: GoalFormModel.goalUnit(context, 1), format: measured?.format ?? .plain))
    }

    /// The stepper's new figure.
    public mutating func setAmount(_ value: Double, model: GoalFormModel) -> Goal {
        set(model) { $0.targetValue = jsNumberString(value) }
    }

    /// The Hours and Minutes steppers.
    public mutating func setTime(hours: Double, minutes: Double, model: GoalFormModel) -> Goal {
        let moving = isMoving
        return set(model) { form in
            if moving {
                form.targetValue = jsNumberString(Double(DurationText.hmsToSeconds(hours: jsNumberString(hours),
                                                                                         minutes: jsNumberString(minutes))))
            } else {
                form.targetHours = jsNumberString(hours)
                form.targetMinutes = jsNumberString(minutes)
            }
        }
    }

    // MARK: A range

    /// "From" and "To". A workout's moving time is typed in minutes.
    public struct RangeSteppers: Sendable, Hashable {
        public let low: Double
        public let high: Double
        public let lowStepper: GoalStepper
        public let highStepper: GoalStepper

        public init(low: Double, high: Double, lowStepper: GoalStepper, highStepper: GoalStepper) {
            self.low = low
            self.high = high
            self.lowStepper = lowStepper
            self.highStepper = highStepper
        }
    }

    public var range: RangeSteppers {
        if isMoving {
            func minutes(_ s: String) -> Double { max(0, jsRound(Self.number(s) / 60)) }
            let low = minutes(form.min), high = minutes(form.max)
            func stepper(_ min: Double) -> GoalStepper {
                GoalStepper(step: 5, min: min, max: Self.movingHours * 60, unit: "min")
            }
            return RangeSteppers(low: low, high: high, lowStepper: stepper(0), highStepper: stepper(low))
        }
        let measured = Self.measuredStepper(context)
        func stepper(_ min: Double) -> GoalStepper {
            GoalStepper(step: measured?.step ?? (context.scale == 0 ? 1 : 0.5), decimals: measured?.decimals, min: min,
                        max: context.bounds?.max, unit: context.unit, one: GoalFormModel.goalUnit(context, 1), format: measured?.format ?? .plain)
        }
        let low = Self.number(form.min)
        return RangeSteppers(low: low, high: Self.number(form.max), lowStepper: stepper(context.bounds?.min ?? 0),
                             highStepper: stepper(low))
    }

    /// The lowest; the highest rises with it.
    public mutating func setLow(_ value: Double, model: GoalFormModel) -> Goal {
        let v = isMoving ? value * 60 : value
        return set(model) { form in
            form.min = jsNumberString(v)
            form.max = jsNumberString(max(v, Self.number(form.max)))
        }
    }

    public mutating func setHigh(_ value: Double, model: GoalFormModel) -> Goal {
        let v = isMoving ? value * 60 : value
        return set(model) { $0.max = jsNumberString(v) }
    }

    // MARK: Choices

    /// How many times, for a streak: 1 to 99.
    public var times: Double { max(1, Self.number(form.timesPerPeriod, or: 1)) }

    /// The Counting segments; one alone isn't offered.
    public var aggregations: [ReachAggChoice] {
        let offered = GoalFormModel.reachAggs(context.substrate, context.inputMethod)
        return Self.aggregationOrder.filter(offered.contains)
    }

    public var defaultAggregation: ReachAggChoice {
        GoalFormModel.defaultAgg(context.substrate, context.inputMethod, bounds: context.bounds != nil)
    }

    /// The Counting segment chosen.
    public var aggregation: String { form.aggregation.isEmpty ? defaultAggregation.rawValue : form.aggregation }

    /// Which segments a reach shows beside its amount.
    public var asksOver: Bool { !isCount && aggregation == "sum" }
    public var asksAveragedOver: Bool { !isCount && aggregation == "mean" }
    public var asksCounting: Bool { !isCount && aggregations.count > 1 }

    /// The Over segment chosen.
    public var over: String { form.sumPeriod.isEmpty ? "all" : form.sumPeriod }
    /// The Averaged over segment chosen.
    public var averagedOver: String { form.period == "month" || form.period == "all" ? form.period : "week" }

    /// "That is 2.9 km a day.", `""` for none (a moving time says none).
    public func pace(_ model: GoalFormModel) -> String { isMoving ? "" : model.pace(form, context) }
    /// "That is 2h 15m."
    public var durationWords: String { GoalFormModel.durationWords(form) }

    private static let aggregationOrder: [ReachAggChoice] = [.sum, .mean, .latest]
    public static let aggregationWords: [ReachAggChoice: String] = [
        .sum: "in total", .mean: "on average", .latest: "latest one",
    ]
    /// Every, and a limit's Each.
    public static let frequencies = [("daily", "a day"), ("weekly", "a week"), ("monthly", "a month")]
        .map { ChartOption(id: $0.0, label: $0.1) }
    /// Over: what a total adds up.
    public static let sumPeriods = [("day", "a day"), ("week", "a week"), ("month", "a month"), ("all", "in all")]
        .map { ChartOption(id: $0.0, label: $0.1) }
    /// Averaged over.
    public static let meanPeriods = [("week", "each week"), ("month", "each month"), ("all", "in all")]
        .map { ChartOption(id: $0.0, label: $0.1) }
    /// Counts, in the plan.
    public static let counts = [("all", "Everything"), ("start", "From a date")]
        .map { ChartOption(id: $0.0, label: $0.1) }

    /// A kind that needs a number a form has none of.
    public static let nothingToMeasure = "Add a number column to measure"
    /// A project takes no goal of its own.
    public static let projectNote = "A project's goal is to finish its steps, so it needs no other."

    // MARK: Steppers

    /// `TIME_HOURS`: the most hours a time tracker's target takes over each
    /// period.
    public static let timeHours: [String: Double] = ["day": 24, "week": 168, "month": 744, "all": 9999]
    /// `MOVING_HOURS`: the most a workout's moving time takes (a month's or an
    /// all-time total runs past a week's 168).
    public static let movingHours: Double = 999

    /// A reach's hours run to its period's, a limit's to its Each's.
    public var mostHours: Double {
        let period = context.type == .reach
            ? (form.aggregation == "sum" ? (form.sumPeriod.isEmpty ? "all" : form.sumPeriod) : "week")
            : ["daily": "day", "weekly": "week", "monthly": "month"][form.frequency] ?? ""
        return Self.timeHours[period] ?? 168
    }

    /// `measuredStepper(ctx)`: a measured amount's step, places and format
    /// ("20 km", never "20.00 km"); nil for a free-text one. Its ends are the
    /// caller's.
    public static func measuredStepper(_ context: GoalContext) -> GoalStepper? {
        guard context.measured else { return nil }
        return GoalStepper(step: context.step ?? 1, decimals: context.decimals, min: 0, unit: context.unit,
                           format: .measured(unit: context.unit))
    }

    static func isMoving(_ key: String, in spec: FigureHolder?) -> Bool {
        guard !key.isEmpty, let holder = spec?.value else { return false }
        let subject = WorkoutSubject(substrate: Substrate.dataset.rawValue, holder: holder)
        let field = holder["fields"]?.arrayValue?.lazy.compactMap(\.objectValue).first { $0["key"] == .string(key) }
        return Workout.isMovingField(subject, field)
    }

    /// `Number(s) || fallback`.
    static func number(_ s: String, or fallback: Double = 0) -> Double {
        let n = jsNumber(string: s)
        return n.isNaN || n == 0 ? fallback : n
    }
}

/// One stepper of the goal editor: its step and ends, its unit, how it prints
/// a figure, and its buttons' words ("1 glass less").
public struct GoalStepper: Sendable, Hashable {
    public enum Format: Sendable, Hashable {
        /// `fmt`: up to three places, grouped ("1,250", "5.25").
        case plain
        /// A measured unit's places, trimmed.
        case measured(unit: String)
    }

    public var step: Double
    /// nil: as many as the figure has.
    public var decimals: Int?
    public var min: Double
    public var max: Double?
    public var unit: String
    /// Its unit beside a 1, where that is another word ("post").
    public var one: String?
    public var format: Format

    public init(step: Double, decimals: Int? = nil, min: Double = 0, max: Double? = nil, unit: String = "", one: String? = nil,
                format: Format = .plain) {
        self.step = step
        self.decimals = decimals
        self.min = min
        self.max = max
        self.unit = unit
        self.one = one == unit ? nil : one
        self.format = format
    }

    /// The unit beside a figure: "24 posts", "1 post".
    public func unit(for value: Double) -> String { value == 1 ? one ?? unit : unit }

    /// The figure as the stepper shows it, its unit beside it.
    public func text(_ value: Double, locale: Locale) -> String {
        switch format {
        case .plain: Self.fmt(value, locale: locale)
        case .measured(let unit): Units.formatNumberIn(value, unit, trim: true, locale: locale)
        }
    }

    /// `fmt(v)`: a stepper's figure at up to three places, grouped.
    public static func fmt(_ value: Double, locale: Locale) -> String {
        JSFormat.formatNum(jsRound(value * 1000) / 1000, locale: locale)
    }

    public func less(locale: Locale) -> String { Self.nudges(step: step, unit: unit, locale: locale).less }
    public func more(locale: Locale) -> String { Self.nudges(step: step, unit: unit, locale: locale).more }

    /// `nudges(step, unit)`: one step in its own number: "1 glass less", "0.5
    /// km more".
    public static func nudges(step: Double, unit: String, locale: Locale) -> (less: String, more: String) {
        let unit = step == 1 ? singular(unit) : unit
        let one = "\(fmt(step, locale: locale))\(unit.isEmpty ? "" : " \(unit)")"
        return ("\(one) less", "\(one) more")
    }

    /// One of a unit typed in the plural: `glasses`, `entries`, `books`.
    static func singular(_ unit: String) -> String {
        func drop(_ n: Int, _ add: String = "") -> String { String(unit.dropLast(n)) + add }
        if unit.hasSuffix("ies") { return drop(3, "y") }
        if ["sses", "shes", "ches", "xes"].contains(where: unit.hasSuffix) { return drop(2) }
        if unit.hasSuffix("s"), !unit.hasSuffix("ss"), unit.utf16.count > 2 { return drop(1) }
        return unit
    }
}
