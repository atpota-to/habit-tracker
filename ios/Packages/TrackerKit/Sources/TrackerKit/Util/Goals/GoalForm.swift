import Foundation

// utils/goalForm.js (04 §1.7, §2.9): the goal editor's model. A stored
// `#goal` to and from the editable form, the options each kind offers, and
// which number a dataset goal binds to.
//
// The conversion rules:
// - figures are edited as REAL values and stored as scaled integers at the
//   BOUND scale (the tracker's, or a dataset field's);
// - a time target is hours and minutes, stored as whole seconds;
// - a list or game reach counts entries (`basis: count`);
// - a sum reach with a period reads "this period" (`scope: current`);
//   "All time" leaves period and scope off;
// - a mean reach always has a period (default week) and a scope, and a
//   rolling period a window of 1 or more days (default 7);
// - a deadline is typed as year-month-day and stored as LOCAL midnight;
// - a streak's times per period (1 or more) and forgiving rate (0...100)
//   are only written when they say something.
//
// The form's context is the app's own, so it is typed (`GoalChoice`,
// `Substrate`, `InputMethod`); a stored goal is a record's, and is read
// from its raw object as the JS reads it. A form field that the JS leaves
// `undefined` is `""` here: every reader of the form treats the two alike.
//
// A figure the form makes is a JS number. One that is whole and fits an
// `Int` is stored as one; any other is held as the double the JS holds
// (`1e30` typed as a target), which the JSON writer puts as the JS does
// (`null` for an infinity).

/// What a dataset goal measures: the row count, a field or a rollup, with
/// the bound field's own decimals and unit.
public struct GoalBinding: Sendable, Hashable {
    public var basis: GoalBasis
    /// The field's or rollup's key; nil for a count.
    public var key: String?
    public var scale: Int
    public var unit: String

    public init(basis: GoalBasis, key: String? = nil, scale: Int = 0, unit: String = "") {
        self.basis = basis
        self.key = key
        self.scale = scale
        self.unit = unit
    }
}

/// One thing a dataset goal can bind to, as a picker lists it.
public struct GoalBindingOption: Sendable, Hashable {
    /// `count::`, `field:<key>` or `rollup:<key>`.
    public var id: String
    public var basis: GoalBasis
    public var key: String?
    public var label: String
    public var scale: Int
    public var unit: String

    public init(id: String, basis: GoalBasis, key: String? = nil, label: String, scale: Int = 0, unit: String = "") {
        self.id = id
        self.basis = basis
        self.key = key
        self.label = label
        self.scale = scale
        self.unit = unit
    }
}

/// A rating's bounds, as real numbers.
public struct RatingBounds: Sendable, Hashable {
    public var min: Double
    public var max: Double

    public init(min: Double, max: Double) {
        self.min = min
        self.max = max
    }
}

/// What a goal form works in: the kind being edited, the tracker's
/// substrate and input, the scale and unit its figures use, a rating's
/// bounds, and the basis it writes.
public struct GoalContext: Sendable, Hashable {
    public var type: GoalChoice
    public var substrate: Substrate
    public var inputMethod: InputMethod?
    public var scale: Int
    public var unit: String
    public var bounds: RatingBounds?
    public var basis: GoalBasis?
    public var bindKey: String?
    /// A dataset goal other than a streak needs a binding first.
    public var needsBinding: Bool

    public init(type: GoalChoice, substrate: Substrate, inputMethod: InputMethod?, scale: Int = 0, unit: String = "",
                bounds: RatingBounds? = nil, basis: GoalBasis? = nil, bindKey: String? = nil, needsBinding: Bool = false) {
        self.type = type
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.scale = scale
        self.unit = unit
        self.bounds = bounds
        self.basis = basis
        self.bindKey = bindKey
        self.needsBinding = needsBinding
    }
}

/// The editable form: every figure a REAL-valued string, as the JS form.
/// A field left `""` is one the JS leaves out.
public struct GoalFormDraft: Sendable, Hashable {
    public var targetHours: String
    public var targetMinutes: String
    public var frequency: String
    public var timesPerPeriod: String
    public var rate: String
    public var aggregation: String
    public var direction: String
    public var targetValue: String
    public var startValue: String
    public var min: String
    public var max: String
    /// `YYYY-MM-DD`, a local day.
    public var deadline: String
    public var scope: String
    public var period: String
    /// `all`, or the period a sum is read in.
    public var sumPeriod: String
    public var rollingWindowDays: String

    public init(targetHours: String = "", targetMinutes: String = "", frequency: String = "", timesPerPeriod: String = "",
                rate: String = "", aggregation: String = "", direction: String = "", targetValue: String = "",
                startValue: String = "", min: String = "", max: String = "", deadline: String = "", scope: String = "",
                period: String = "", sumPeriod: String = "", rollingWindowDays: String = "") {
        self.targetHours = targetHours
        self.targetMinutes = targetMinutes
        self.frequency = frequency
        self.timesPerPeriod = timesPerPeriod
        self.rate = rate
        self.aggregation = aggregation
        self.direction = direction
        self.targetValue = targetValue
        self.startValue = startValue
        self.min = min
        self.max = max
        self.deadline = deadline
        self.scope = scope
        self.period = period
        self.sumPeriod = sumPeriod
        self.rollingWindowDays = rollingWindowDays
    }
}

/// A goal kind in words: `short` for a compact picker, `long` and `blurb`
/// for option rows.
public struct GoalKindWords: Sendable, Hashable {
    public let short: String
    public let long: String
    public let blurb: String

    public init(short: String, long: String, blurb: String) {
        self.short = short
        self.long = long
        self.blurb = blurb
    }
}

/// utils/goalForm.js in one time zone and locale.
public struct GoalFormModel: Sendable {
    public let cal: JSCalendar
    public let locale: Locale

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.locale = locale
    }

    // MARK: - Constants (verbatim)

    /// `PER_DAY`: the days in each period, for the per-day pace a sum goal
    /// implies.
    public static let perDay: [String: Double] = ["day": 1, "week": 7, "month": 30.4, "year": 365]

    /// `GOAL_KIND_WORDS` (the new-tracker artboard, D9).
    public static let kindWords: [GoalChoice: GoalKindWords] = [
        .none: GoalKindWords(short: "No goal", long: "No goal", blurb: "Just keep a record"),
        .streak: GoalKindWords(short: "Streak", long: "Do it often", blurb: "A streak: every day, or 3 times a week"),
        .reach: GoalKindWords(short: "Reach", long: "Reach an amount", blurb: "Add it up to a target"),
        .range: GoalKindWords(short: "Range", long: "Stay in a range", blurb: "Like 7 to 9 hours of sleep"),
        .limit: GoalKindWords(short: "Limit", long: "Stay under a limit", blurb: "Like fewer than 2 coffees a day"),
    ]

    /// `GOAL_FORM_OPTIONS`: the choices each form field offers.
    public static let options: (
        frequency: [(id: String, label: String)], aggregation: [String: String], meanPeriod: [(id: String, label: String)],
        sumPeriod: [(id: String, label: String)], direction: [(id: String, label: String)], scope: [(id: String, label: String)]
    ) = (
        frequency: [("daily", "Day"), ("weekly", "Week"), ("monthly", "Month"), ("yearly", "Year")],
        aggregation: ["latest": "Latest", "sum": "Total", "mean": "Average"],
        meanPeriod: [("day", "Day"), ("week", "Week"), ("month", "Month"), ("rolling", "Rolling")],
        sumPeriod: [("all", "All time"), ("day", "Day"), ("week", "Week"), ("month", "Month")],
        direction: [("increase", "Up"), ("decrease", "Down")],
        scope: [("current", "This one"), ("overall", "All time")]
    )

    /// The field types a dataset goal can bind to.
    static let bindable = ["number", "rating", "duration", "toggle"]

    // MARK: - What a tracker offers

    /// goalForm.js#goalKindsFor: the goal kinds a substrate and input offer,
    /// `none` first; nothing for a project.
    public static func goalKinds(_ s: Substrate, _ im: InputMethod?) -> [GoalChoice] {
        s == .project ? [] : Kinds.goalsForInput(s, im)
    }

    /// goalForm.js#reachAggFor: the ways a reach can add up for an input
    /// (`REACH_AGG_FOR_INPUT`). A number tracker with an input the table
    /// does not have offers all three; any other substrate it does not
    /// have, the latest alone.
    public static func reachAggs(_ s: Substrate, _ im: InputMethod?) -> [ReachAggChoice] {
        if s == .number {
            return im.flatMap { Kinds.reachAggForInput["number:\($0.rawValue)"] } ?? [.latest, .sum, .mean]
        }
        return Kinds.reachAggForInput[s.rawValue] ?? [.latest]
    }

    /// goalForm.js#defaultAgg: what a fresh reach starts on: the average
    /// for a bounded input (a rating), else the first the input allows.
    /// A list or a game answers `count`, which is no `goal.aggregation`:
    /// their reach counts entries and writes none.
    public static func defaultAgg(_ s: Substrate, _ im: InputMethod?, bounds: Bool) -> ReachAggChoice {
        let aggs = reachAggs(s, im)
        return bounds && aggs.contains(.mean) ? .mean : aggs.first ?? .latest
    }

    // MARK: - A dataset goal's binding

    /// goalForm.js#resolveBinding: what a stored dataset goal binds to, or
    /// nil when it binds nothing (no basis, or `value`). A field binding
    /// stands even when the field is gone, with no scale and no unit.
    public static func resolveBinding(_ g: Goal?, fields: [FieldDef], rollups: [RollupDef]) -> GoalBinding? {
        guard let goal = g?.raw else { return nil }
        let key = goal["key"]?.stringValue
        switch goal["basis"]?.stringValue {
        case "count":
            return GoalBinding(basis: .count, key: nil, scale: 0, unit: "rows")
        case "field":
            let field = key.flatMap { key in fields.first { field in field.key.map { JSText.utf8Equal($0, key) } ?? false } }
            return GoalBinding(basis: .field, key: key, scale: field?.effectiveScale ?? 0, unit: text(field?.raw["unit"]) ?? "")
        case "rollup":
            return GoalBinding(basis: .rollup, key: key, scale: 0, unit: "")
        default:
            return nil
        }
    }

    /// goalForm.js#bindingOptions: what a dataset goal of `goalType` can
    /// measure: the row count (a reach only), each field of a number-like
    /// type, and each rollup. The first is the default.
    public static func bindingOptions(fields: [FieldDef], rollups: [RollupDef], goalType: GoalChoice) -> [GoalBindingOption] {
        var options: [GoalBindingOption] = []
        if goalType == .reach {
            options.append(GoalBindingOption(id: "count::", basis: .count, key: nil, label: "Row count", scale: 0, unit: "rows"))
        }
        // BINDABLE.includes(f.type): a field with no type is not bindable.
        for field in fields where field.raw["type"]?.stringValue.map(bindable.contains) ?? false {
            options.append(GoalBindingOption(
                id: "field:" + jsString(field.raw["key"]), basis: .field, key: field.key,
                label: text(field.raw["label"]) ?? text(field.raw["key"]) ?? "",
                scale: field.effectiveScale, unit: text(field.raw["unit"]) ?? ""))
        }
        for rollup in rollups {
            options.append(GoalBindingOption(
                id: "rollup:" + jsString(rollup.raw["key"]), basis: .rollup, key: rollup.key,
                label: text(rollup.raw["label"]) ?? text(rollup.raw["key"]) ?? "", scale: 0, unit: ""))
        }
        return options
    }

    /// goalForm.js#bindingId: the option id a binding selects: `count::`,
    /// `field:<key>`, `rollup:<key>`, or `""` for none. A binding with no
    /// key reads `undefined` there, as its option does.
    public static func bindingId(_ b: GoalBinding?) -> String {
        guard let b else { return "" }
        if b.basis == .count { return "count::" }
        return "\(b.basis.rawValue):\(b.key ?? "undefined")"
    }

    /// goalForm.js#goalContext: the context a goal form works in, from the
    /// tracker's settings and the chosen binding. A number tracker's
    /// figures use its own scale and unit; a dataset's, the binding's; any
    /// other tracker's, none. Bounds are a rating's, when both are finite
    /// numbers.
    public static func context(type: GoalChoice, substrate: Substrate, inputMethod: InputMethod?, scale: Int = 0,
                               unit: String = "", rating: RatingDef? = nil, binding: GoalBinding? = nil) -> GoalContext {
        let needsBinding = substrate == .dataset && type != GoalChoice.none && type != .streak
        var bounds: RatingBounds?
        if substrate == .number, inputMethod == .rating, let rating {
            let low = jsNumber(rating.raw["min"])
            let high = jsNumber(rating.raw["max"])
            if low.isFinite, high.isFinite { bounds = RatingBounds(min: low, max: high) }
        }
        return GoalContext(
            type: type, substrate: substrate, inputMethod: inputMethod,
            scale: substrate == .number ? scale : needsBinding ? binding?.scale ?? 0 : 0,
            unit: substrate == .number ? unit : needsBinding ? binding?.unit ?? "" : "",
            bounds: bounds, basis: needsBinding ? binding?.basis : nil, bindKey: needsBinding ? binding?.key : nil,
            needsBinding: needsBinding)
    }

    // MARK: - A goal to and from the form

    /// goalForm.js#goalFormFrom: a stored goal as the editable form. A goal
    /// of another kind than `ctx.type` (or none) starts the form fresh. A
    /// rating's reach starts at its top and its range at its bounds, so a
    /// fresh pick is in range.
    public func formFrom(_ g: Goal?, _ ctx: GoalContext) -> GoalFormDraft {
        let scale = ctx.scale
        let bounds = ctx.bounds
        // goal && goal.type === type ? goal : {}
        let goal = g?.raw["type"]?.stringValue == ctx.type.rawValue ? g?.raw ?? [:] : [:]
        let cadence = goal["cadence"]?.objectValue ?? [:]
        let target = goal["targetValue"]
        // numStr(scaled, scale): '' for none and for '', else the real value as JS writes a number.
        func numStr(_ value: JSONValue?) -> String {
            guard let value, !value.isNull, value != .string("") else { return "" }
            return jsNumberString(fromStored(jsNumber(value), scale: scale))
        }
        func orElse(_ text: String, _ fallback: @autoclosure () -> String) -> String {
            text.isEmpty ? fallback() : text
        }

        var form = GoalFormDraft()
        if ctx.substrate == .time, let target, !target.isNull {
            // Math.max(0, Math.floor(Number(g.targetValue)) || 0)
            let secs = jsMathMax(0, MetricMath.numberOrZero(jsNumber(target).rounded(.down)))
            form.targetHours = jsNumberString((secs / 3600).rounded(.down))
            form.targetMinutes = jsNumberString((secs.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down))
        }
        form.frequency = Self.text(cadence["frequency"]) ?? "daily"
        form.timesPerPeriod = Self.text(cadence["timesPerPeriod"]) ?? "1"
        form.rate = Self.text(cadence["rate"]) ?? ""
        form.aggregation = Self.text(goal["aggregation"])
            ?? Self.defaultAgg(ctx.substrate, ctx.inputMethod, bounds: bounds != nil).rawValue
        form.direction = Self.text(goal["direction"]) ?? (ctx.type == .limit ? "decrease" : "increase")
        if ctx.type == .reach, goal["basis"]?.stringValue == "count" {
            // A count is stored as it is typed.
            form.targetValue = target.map { $0.isNull ? "" : jsString($0) } ?? ""
        } else {
            form.targetValue = orElse(numStr(target), ctx.type == .reach ? bounds.map { jsNumberString($0.max) } ?? "" : "")
        }
        form.startValue = numStr(goal["startValue"])
        form.min = orElse(numStr(goal["min"]), ctx.type == .range ? bounds.map { jsNumberString($0.min) } ?? "" : "")
        form.max = orElse(numStr(goal["max"]), ctx.type == .range ? bounds.map { jsNumberString($0.max) } ?? "" : "")
        form.deadline = dates.isoToDate(goal["deadline"]?.stringValue)
        form.scope = Self.text(goal["scope"]) ?? "current"
        form.period = Self.text(goal["period"]) ?? "week"
        // A sum goal with no period stored means "all time": keep it that way.
        form.sumPeriod = goal["aggregation"]?.stringValue == "sum" ? Self.text(goal["period"]) ?? "all" : "all"
        form.rollingWindowDays = Self.text(goal["rollingWindowDays"]) ?? "7"
        return form
    }

    /// goalForm.js#goalFromForm: the form as a complete `#goal` of
    /// `ctx.type`, ready to store.
    ///
    /// A streak writes its cadence and no basis. A reach in a count context
    /// writes `basis: count` and a whole target; otherwise its aggregation,
    /// direction and target, a start value when one is typed (not for
    /// time), the scope and period its aggregation reads, and a deadline
    /// when the text is a day. A limit is always a decrease. `none` answers
    /// `{ type: none }`, as the JS does: the caller removes the goal.
    public func goalFrom(_ f: GoalFormDraft, _ ctx: GoalContext) -> Goal {
        let isCount = Self.isCount(ctx)
        let isTime = ctx.substrate == .time
        func orElse(_ text: String, _ fallback: String) -> JSONValue {
            .string(text.isEmpty ? fallback : text)
        }
        // toStored(Number(text) || 0, scale)
        func stored(_ text: String) -> JSONValue {
            Self.number(Self.scaled(Self.typed(text), ctx.scale))
        }
        let seconds = JSONValue.int(DurationText.hmsToSeconds(hours: f.targetHours, minutes: f.targetMinutes))

        var goal: JSONObject = ["type": .string(ctx.type.rawValue)]
        if ctx.type == .streak {
            var cadence: JSONObject = ["frequency": orElse(f.frequency, "daily")]
            // Math.max(1, Math.floor(Number(f.timesPerPeriod) || 1))
            let typedTimes = Self.typed(f.timesPerPeriod)
            let times = jsMathMax(1, (typedTimes == 0 ? 1 : typedTimes).rounded(.down))
            if times > 1 { cadence["timesPerPeriod"] = Self.number(times) }
            // Math.max(0, Math.min(100, Math.floor(Number(f.rate) || 0)))
            let rate = jsMathMax(0, jsMathMin(100, Self.typed(f.rate).rounded(.down)))
            if rate > 0 { cadence["rate"] = Self.number(rate) }
            goal["cadence"] = .object(cadence)
            return Goal(raw: goal)
        }

        // bind: the basis, and the key when there is one.
        if let basis = ctx.basis {
            goal["basis"] = .string(basis.rawValue)
            if let key = ctx.bindKey, !key.isEmpty { goal["key"] = .string(key) }
        }
        switch ctx.type {
        case .reach:
            if isCount {
                goal["basis"] = "count"
                goal["targetValue"] = Self.number(jsMathMax(0, Self.typed(f.targetValue).rounded(.down)))
            } else {
                let aggregation = f.aggregation.isEmpty
                    ? Self.defaultAgg(ctx.substrate, ctx.inputMethod, bounds: ctx.bounds != nil).rawValue : f.aggregation
                goal["aggregation"] = .string(aggregation)
                goal["direction"] = orElse(f.direction, "increase")
                goal["targetValue"] = isTime ? seconds : stored(f.targetValue)
                if !isTime, !JSText.trim(f.startValue).isEmpty { goal["startValue"] = stored(f.startValue) }
                if aggregation == "mean" {
                    goal["scope"] = orElse(f.scope, "current")
                    let period = f.period.isEmpty ? "week" : f.period
                    goal["period"] = .string(period)
                    if period == "rolling" {
                        // Math.max(1, Math.floor(Number(f.rollingWindowDays) || 7))
                        let typedDays = Self.typed(f.rollingWindowDays)
                        goal["rollingWindowDays"] = Self.number(jsMathMax(1, (typedDays == 0 ? 7 : typedDays).rounded(.down)))
                    }
                } else if aggregation == "sum", !f.sumPeriod.isEmpty, f.sumPeriod != "all" {
                    goal["period"] = .string(f.sumPeriod)
                    goal["scope"] = "current"
                }
            }
            if let deadline = dates.dateToIso(f.deadline) { goal["deadline"] = .string(deadline) }
        case .range:
            goal["min"] = stored(f.min)
            goal["max"] = stored(f.max)
        case .limit:
            goal["targetValue"] = isTime ? seconds : stored(f.targetValue)
            goal["direction"] = "decrease"
            goal["cadence"] = ["frequency": orElse(f.frequency, "daily")]
        case .none, .streak:
            // `{ type }` alone: the binding is not written.
            return Goal(raw: ["type": .string(ctx.type.rawValue)])
        }
        return Goal(raw: goal)
    }

    /// goalForm.js#goalFormSignature: the key whose change starts a goal
    /// form afresh: kind, binding and scale.
    public static func signature(_ ctx: GoalContext) -> String {
        "\(ctx.type.rawValue)|\(ctx.basis?.rawValue ?? "")|\(ctx.bindKey ?? "")|\(ctx.scale)"
    }

    /// goalForm.js#goalTargetSpan: the scaled span a target picker covers,
    /// fixed when the form loads: a rating's bounds, else 0 to twice the
    /// current target (or ten units, a hundred for a count), and never
    /// less than one unit (ten for a count).
    ///
    /// The JS answers doubles; a bound past `Int` is the nearest `Int`.
    public static func targetSpan(_ f: GoalFormDraft, _ ctx: GoalContext) -> (min: Int, max: Int) {
        let isCount = isCount(ctx)
        if let bounds = ctx.bounds {
            return (whole(scaled(bounds.min, ctx.scale)), whole(scaled(bounds.max, ctx.scale)))
        }
        let current = isCount ? typed(f.targetValue).rounded(.down) : scaled(typed(f.targetValue), ctx.scale)
        let ten = isCount ? 100 : scaled(10, ctx.scale)
        return (0, whole(jsMathMax(current > 0 ? current * 2 : ten, isCount ? 10 : scaled(1, ctx.scale))))
    }

    /// goalForm.js#goalFormPace: `That is 2.9 km a day.`: the per-day figure
    /// a periodic SUM reach works out to, or `""` when there is none
    /// (another aggregation, all time, a duration, a count).
    public func pace(_ f: GoalFormDraft, _ ctx: GoalContext) -> String {
        let aggregation = f.aggregation.isEmpty
            ? Self.defaultAgg(ctx.substrate, ctx.inputMethod, bounds: ctx.bounds != nil).rawValue : f.aggregation
        guard ctx.type == .reach, aggregation == "sum", !f.sumPeriod.isEmpty, f.sumPeriod != "all",
              ctx.substrate != .time, !Self.isCount(ctx)
        else { return "" }
        // Number(form.targetValue) / (PER_DAY[form.sumPeriod] || 1)
        let perDay = jsStringToNumber(f.targetValue) / (Self.perDay[f.sumPeriod] ?? 1)
        guard perDay.isFinite, perDay > 0 else { return "" }
        let unit = ctx.unit.isEmpty ? "" : " " + ctx.unit
        return "That is \(JSFormat.formatNum(jsRound(perDay * 10) / 10, locale: locale))\(unit) a day."
    }

    /// goalForm.js#goalFormDuration: `That is 2h 15m.`: the duration a time
    /// form's hours and minutes make, or `""` for none.
    public static func durationWords(_ f: GoalFormDraft) -> String {
        let secs = DurationText.hmsToSeconds(hours: f.targetHours, minutes: f.targetMinutes)
        return secs > 0 ? "That is \(DurationText.formatDurationPadded(Double(secs)))." : ""
    }

    // MARK: - Inside

    private var dates: Dates { Dates(cal: cal, locale: locale) }

    /// What a form counts: a list's and a game's reach count entries, as a
    /// dataset's bound to its rows does.
    private static func isCount(_ ctx: GoalContext) -> Bool {
        ctx.basis == .count || ctx.substrate == .list || ctx.substrate == .game
    }

    /// `Number(text) || 0` of a form field: `""` and text that is no number
    /// are 0, and `1,5` is no number.
    private static func typed(_ text: String) -> Double {
        MetricMath.numberOrZero(jsStringToNumber(text))
    }

    /// scale.js#toStored as the JS answers it, a double:
    /// `Math.round(value * 10 ** scale)`.
    private static func scaled(_ value: Double, _ scale: Int) -> Double {
        jsRound(value * Scale.pow10[Scale.clamp(scale)])
    }

    /// A JS number as a record's value: an `.int` when it is whole and an
    /// `Int` holds it, else the double.
    private static func number(_ x: Double) -> JSONValue {
        Int(exactly: x).map(JSONValue.int) ?? .double(x)
    }

    /// A JS number as an `Int`: the nearest one, and 0 for NaN.
    private static func whole(_ x: Double) -> Int {
        if x.isNaN { return 0 }
        if x >= MetricMath.intLimit { return .max }
        if x <= -MetricMath.intLimit { return .min }
        return Int(x.rounded(.towardZero))
    }

    /// The text of a value that is truthy (`String(x)`), nil for one that
    /// is not.
    private static func text(_ value: JSONValue?) -> String? {
        jsTruthy(value) ? jsString(value) : nil
    }
}
