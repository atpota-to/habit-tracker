// The goal editor's model (docs/ios/port/04-utils-core.md §1.7, §2.9, §3.5;
// vectors §5.14; `src/utils/goalForm.js`): a stored `#goal` ⇄ the editable
// form, the options each kind offers, and which number a dataset goal binds
// to. Pure.
//
// THE FORM holds text, as the web's does: every figure a REAL-valued
// string, stored as a scaled integer at the BOUND scale (the tracker's, or
// a dataset column's; a total's is 0). A time target is hours and minutes,
// stored as whole seconds; a list's, a game's or a row count's reach counts
// entries (`basis: 'count'`). An empty string is the JS's absent key: every
// rule below reads `''` and `undefined` the same way (`f.x || default`,
// `Number(f.x) || 0`), so `GoalFormDraft()` is the JS's `{}`.
//
// MEASURED FIGURES (P8.1, D-24, 04 §0 fact 16) are typed in their owner's
// unit (km or mi, a pin) and stored in the base unit at the goal's own
// scale. A figure left as it was read keeps its stored number (`prev`, and
// a checkpoint row's `read` and `stored`), so opening and saving never
// rewrites a target. A free-text figure takes its old path.
//
// A PLAN (P9.2, P9.3, D-30): By when, checkpoints, Counts and the plan's
// start are written only on a reach that builds over time
// (`GoalPace.buildsOverTime` on the goal the form builds). Days are typed
// as `YYYY-MM-DD` and stored as the day's noon UTC (`Dates.dayStamp`); a
// day left as read keeps its stored string.
//
// RAW READS. A stored goal is read as the JS reads it: a key names a word
// only when it is that string, a figure goes through `Number(x)`
// (`jsNumber`), and a value the form shows as text is its `String()`
// (`jsString`). The form's own fields are strings (04 §3.5), so a stored
// word that isn't a string (a foreign record's `direction: true`) reads as
// its text, where the JS would carry the value itself.
//
// NOT HERE: GoalFields.jsx's `fmt`, `nudges`, `measuredStepper`,
// `startGoal`, `startOn`, `readsAs`, `TIME_HOURS` and `MOVING_HOURS` are
// 12's `Util/Goals/GoalFormState.swift` (04 §2.9), and so is the form's
// reducer.

import Foundation

// MARK: - Types

/// A dataset goal's binding (`resolveBinding`): what it measures, the bound
/// column's scale and unit. A measured column or total (P8.1) carries its
/// `figure`, and `unit` is then its owner's ("kg", "lb").
public struct GoalBinding: Sendable, Hashable {
    public var basis: GoalBasis
    public var key: String?
    public var scale: Int
    public var unit: String
    public var figure: FigureOpts?

    public init(basis: GoalBasis, key: String? = nil, scale: Int = 0, unit: String = "", figure: FigureOpts? = nil) {
        self.basis = basis
        self.key = key
        self.scale = scale
        self.unit = unit
        self.figure = figure
    }
}

/// One choice of "Goal on" (`bindingOptions`): the row count, a column or a
/// total. A workout's count is "Runs" / "runs" (09).
public struct GoalBindingOption: Sendable, Hashable {
    public var id: String
    public var basis: GoalBasis
    public var key: String?
    public var label: String
    public var scale: Int
    public var unit: String
    public var figure: FigureOpts?

    public init(id: String, basis: GoalBasis, key: String? = nil, label: String, scale: Int = 0, unit: String = "",
                figure: FigureOpts? = nil) {
        self.id = id
        self.basis = basis
        self.key = key
        self.label = label
        self.scale = scale
        self.unit = unit
        self.figure = figure
    }

    /// The option as a binding (the JS passes either where a binding goes).
    public var binding: GoalBinding {
        GoalBinding(basis: basis, key: key, scale: scale, unit: unit, figure: figure)
    }
}

/// A rating's bounds (a tuple would break Hashable).
public struct RatingBounds: Sendable, Hashable {
    public var min: Double
    public var max: Double

    public init(min: Double, max: Double) {
        self.min = min
        self.max = max
    }
}

/// What a goal form works in (`goalContext`). `scale` is the goal's stored
/// scale; `unit`, `step` and `decimals` are display (a measured one's in its
/// owner's unit). The init's defaults are the JS's absent keys, so a test
/// can build a bare context as the benches do.
public struct GoalContext: Sendable, Hashable {
    public var type: GoalChoice
    public var substrate: Substrate
    public var inputMethod: InputMethod?
    public var scale: Int
    public var unit: String
    public var bounds: RatingBounds?
    public var basis: GoalBasis?
    public var bindKey: String?
    public var needsBinding: Bool
    /// P8.1: what the figures belong to (the draft's shape, or `{ fields, rollups }`).
    public var spec: FigureHolder?
    public var figure: FigureOpts?
    public var measured: Bool
    public var step: Double?
    public var decimals: Int?

    public init(type: GoalChoice, substrate: Substrate, inputMethod: InputMethod? = nil, scale: Int = 0,
                unit: String = "", bounds: RatingBounds? = nil, basis: GoalBasis? = nil, bindKey: String? = nil,
                needsBinding: Bool = false, spec: FigureHolder? = nil, figure: FigureOpts? = nil,
                measured: Bool = false, step: Double? = nil, decimals: Int? = nil) {
        self.type = type
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.scale = scale
        self.unit = unit
        self.bounds = bounds
        self.basis = basis
        self.bindKey = bindKey
        self.needsBinding = needsBinding
        self.spec = spec
        self.figure = figure
        self.measured = measured
        self.step = step
        self.decimals = decimals
    }
}

/// The editable form (`goalFormFrom`'s object): every figure a REAL-valued
/// string. `""` is an absent key, so the defaults are the JS's `{}`.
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
    public var deadline: String
    public var scope: String
    public var period: String
    public var sumPeriod: String
    public var rollingWindowDays: String
    // P9.2, P9.3 (2.9): each date as read and as stored, whether the goal as
    // read had a plan, Counts, the checkpoint rows, and what the form
    // doesn't edit (keptShape).
    public var deadlineRead: String
    public var deadlineStored: String
    public var startDate: String
    public var startRead: String
    public var startStored: String
    public var planned: Bool
    public var countFrom: String
    public var checkpoints: [CheckpointRow]
    public var reachKept: ReachKept?

    public init(targetHours: String = "", targetMinutes: String = "", frequency: String = "",
                timesPerPeriod: String = "", rate: String = "", aggregation: String = "", direction: String = "",
                targetValue: String = "", startValue: String = "", min: String = "", max: String = "",
                deadline: String = "", scope: String = "", period: String = "", sumPeriod: String = "",
                rollingWindowDays: String = "", deadlineRead: String = "", deadlineStored: String = "",
                startDate: String = "", startRead: String = "", startStored: String = "", planned: Bool = false,
                countFrom: String = "", checkpoints: [CheckpointRow] = [], reachKept: ReachKept? = nil) {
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
        self.deadlineRead = deadlineRead
        self.deadlineStored = deadlineStored
        self.startDate = startDate
        self.startRead = startRead
        self.startStored = startStored
        self.planned = planned
        self.countFrom = countFrom
        self.checkpoints = checkpoints
        self.reachKept = reachKept
    }
}

/// A checkpoint row (P9.2): its figure as text, the text it was read as and
/// the stored number it came from (nil on a new row, `nextCheckpoint`), its
/// day the same way, and its name. `stored` is the JS's `Number(c.value)`,
/// so a foreign figure that isn't whole (12.5) is kept as read.
public struct CheckpointRow: Sendable, Hashable {
    public var value: String
    public var read: String
    public var stored: Double?
    public var date: String
    public var dateRead: String
    public var dateStored: String
    public var name: String

    public init(value: String = "", read: String = "", stored: Double? = nil, date: String = "",
                dateRead: String = "", dateStored: String = "", name: String = "") {
        self.value = value
        self.read = read
        self.stored = stored
        self.date = date
        self.dateRead = dateRead
        self.dateStored = dateStored
        self.name = name
    }
}

/// What a stored reach said that the form doesn't edit (P9.3): its cadence
/// and a latest reading's period, under the aggregation and period it was
/// read with (`keptShape`).
public struct ReachKept: Sendable, Hashable {
    public var aggregation: String
    public var sumPeriod: String
    public var period: String
    public var cadence: Cadence?
    public var latestPeriod: String

    public init(aggregation: String, sumPeriod: String, period: String, cadence: Cadence?, latestPeriod: String) {
        self.aggregation = aggregation
        self.sumPeriod = sumPeriod
        self.period = period
        self.cadence = cadence
        self.latestPeriod = latestPeriod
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

// MARK: - The model

/// `goalForm.js` for one zone (`cal`: today's day key), one locale (the
/// per-day pace's number) and one reader (`viewer`: a measured figure's
/// unit, C-138).
public struct GoalFormModel: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    public let viewer: UnitsViewer
    /// `stampDay` (prints no words).
    private let dates: Dates

    public init(cal: JSCalendar, locale: Locale, viewer: UnitsViewer) {
        self.cal = cal
        self.locale = locale
        self.viewer = viewer
        self.dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
    }

    // MARK: Constants (2.9, verbatim)

    /// `PER_DAY`: days in each period, for the per-day pace a sum goal implies.
    public static let perDay: [String: Double] = ["day": 1, "week": 7, "month": 30.4, "year": 365]

    /// `GOAL_KIND_WORDS` (the new-tracker artboard, D9).
    public static let kindWords: [GoalChoice: GoalKindWords] = [
        GoalChoice.none: GoalKindWords(short: "No goal", long: "No goal", blurb: "Just keep a record"),
        .streak: GoalKindWords(short: "Streak", long: "Do it often", blurb: "A streak: every day, or 3 times a week"),
        .reach: GoalKindWords(short: "Reach", long: "Reach an amount", blurb: "Add it up to a target"),
        .range: GoalKindWords(short: "Range", long: "Stay in a range", blurb: "Like 7 to 9 hours of sleep"),
        .limit: GoalKindWords(short: "Limit", long: "Stay under a limit", blurb: "Like fewer than 2 coffees a day"),
    ]

    /// `GOAL_FORM_OPTIONS`: the choices each form field offers, in order.
    public static let options: (
        frequency: [(id: String, label: String)],
        aggregation: [String: String],
        meanPeriod: [(id: String, label: String)],
        sumPeriod: [(id: String, label: String)],
        direction: [(id: String, label: String)],
        scope: [(id: String, label: String)]
    ) = (
        frequency: [(id: "daily", label: "Day"), (id: "weekly", label: "Week"), (id: "monthly", label: "Month"),
                    (id: "yearly", label: "Year")],
        aggregation: ["latest": "Latest", "sum": "Total", "mean": "Average"],
        meanPeriod: [(id: "day", label: "Day"), (id: "week", label: "Week"), (id: "month", label: "Month"),
                     (id: "rolling", label: "Rolling")],
        sumPeriod: [(id: "all", label: "All time"), (id: "day", label: "Day"), (id: "week", label: "Week"),
                    (id: "month", label: "Month")],
        direction: [(id: "increase", label: "Up"), (id: "decrease", label: "Down")],
        scope: [(id: "current", label: "This one"), (id: "overall", label: "All time")]
    )

    /// `CHECKPOINT_NAME_MAX`: a checkpoint's name, at most 60 graphemes (the
    /// lexicon's `#checkpoint.name`).
    public static let checkpointNameMax = 60
    /// And at most 300 UTF-8 bytes.
    static let checkpointNameBytes = 300

    /// The column types a goal binds to (`BINDABLE`).
    private static let bindable = ["number", "rating", "duration", "toggle"]

    // MARK: Kinds and aggregations

    /// `goalKindsFor(substrate, inputMethod)`: the kinds offered, none first;
    /// `[]` for a project.
    public static func goalKinds(_ s: Substrate, _ im: InputMethod?) -> [GoalChoice] {
        if s == .project { return [] }
        return Kinds.goalsForInput(s, im)
    }

    /// `reachAggFor(substrate, inputMethod)`: the reach aggregations an input
    /// allows (`REACH_AGG_FOR_INPUT`, own keys only, C-179).
    public static func reachAggs(_ s: Substrate, _ im: InputMethod?) -> [ReachAggChoice] {
        if s == .number {
            return Kinds.reachAggForInput["number:\(im?.rawValue ?? "undefined")"] ?? [.latest, .sum, .mean]
        }
        return Kinds.reachAggForInput[s.rawValue] ?? [.latest]
    }

    /// `defaultAgg(substrate, inputMethod, bounds)`: Average for a bounded
    /// input (a rating), else the first allowed. A list's or a game's is
    /// `count`, which the count path never reads.
    public static func defaultAgg(_ s: Substrate, _ im: InputMethod?, bounds: Bool = false) -> ReachAggChoice {
        let aggs = reachAggs(s, im)
        return bounds && aggs.contains(.mean) ? .mean : aggs.first ?? .latest
    }

    // MARK: Bindings

    /// workout.js through `workoutOf(tracker)` (D-28): a workout's stored
    /// sport and its count's plural ("runs"; "workouts" for one the app
    /// doesn't know).
    private struct WorkoutCount {
        var sport: String?
        var plural: String
    }

    private static func workoutOf(_ s: WorkoutSubject?) -> WorkoutCount? {
        guard Workout.isWorkout(s) else { return nil }
        return WorkoutCount(sport: Workout.storedSportOf(s), plural: Workout.sportEntry(of: s).plural)
    }

    /// `capFirst(s)`: the first code unit upper-cased ("Runs").
    private static func capFirst(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }

    /// `measuredBinding`'s test: a column or total that measures (D-24) reads
    /// in its owner's unit. The spec is a shape, `{ fields, rollups }`, with a
    /// workout's mode and sport, so a swim's distance reads m or yd.
    private func measuredUnit(_ figure: FigureOpts, fields: [FieldDef], rollups: [RollupDef],
                              workout: WorkoutCount?) -> String? {
        var spec: JSONObject = ["fields": .array(fields.map { .object($0.raw) }),
                                "rollups": .array(rollups.map { .object($0.raw) })]
        if let workout {
            spec["entryMode"] = .string(FormEntryMode.workout.rawValue)
            spec["sport"] = workout.sport.map(JSONValue.string) ?? .null
        }
        let holder = FigureHolder(uri: nil, value: spec)
        guard Figures.isMeasured(holder, figure) else { return nil }
        return Figures.figureUnit(holder, figure.merged(with: FigureOpts(owner: true)), viewer: viewer)
    }

    /// `resolveBinding(goal, fields, rollups, tracker)` over a store record.
    public func resolveBinding(_ g: Goal?, fields: [FieldDef] = [], rollups: [RollupDef] = [],
                               tracker: TrackerRef? = nil) -> GoalBinding? {
        resolveBinding(g, fields: fields, rollups: rollups, subject: tracker.map(WorkoutSubject.init))
    }

    /// `resolveBinding(goal, fields, rollups, tracker)`: a stored dataset
    /// goal's binding, nil when it binds nothing (no basis, or `value`). The
    /// bound column's scale and unit even when the column is gone; a total's
    /// scale is 0. `subject` (a record or a draft's shape, C-183) says when
    /// it is a workout's: its count in the sport's nouns, its distance in
    /// the sport's units.
    public func resolveBinding(_ g: Goal?, fields: [FieldDef] = [], rollups: [RollupDef] = [],
                               subject: WorkoutSubject?) -> GoalBinding? {
        guard let goal = g?.raw, jsTruthy(goal["basis"]) else { return nil }
        let w = Self.workoutOf(subject)
        if Units.isString(goal["basis"], "count") {
            return GoalBinding(basis: .count, key: nil, scale: 0, unit: w?.plural ?? "rows")
        }
        if Units.isString(goal["basis"], "field") {
            let f = fields.first { Units.jsSame($0.raw["key"], goal["key"]) }?.raw
            let key = Self.keyText(goal["key"])
            let figure = FigureOpts(field: key.map(FieldRef.column))
            var b = GoalBinding(basis: .field, key: key, scale: Self.scaleOf(f?["scale"]), unit: Self.unitOf(f?["unit"]))
            if let unit = measuredUnit(figure, fields: fields, rollups: rollups, workout: w) {
                b.unit = unit
                b.figure = figure
            }
            return b
        }
        if Units.isString(goal["basis"], "rollup") {
            let key = Self.keyText(goal["key"])
            let figure = FigureOpts(field: .rollup(key ?? ""))
            var b = GoalBinding(basis: .rollup, key: key, scale: 0, unit: "")
            if let unit = measuredUnit(figure, fields: fields, rollups: rollups, workout: w) {
                b.unit = unit
                b.figure = figure
            }
            return b
        }
        return nil
    }

    /// `bindingOptions(fields, rollups, goalType, tracker)` over a store record.
    public func bindingOptions(fields: [FieldDef], rollups: [RollupDef], goalType: GoalChoice,
                               tracker: TrackerRef? = nil) -> [GoalBindingOption] {
        bindingOptions(fields: fields, rollups: rollups, goalType: goalType, subject: tracker.map(WorkoutSubject.init))
    }

    /// `bindingOptions(fields, rollups, goalType, tracker)`: what a dataset
    /// goal can measure, the default first: the row count (a reach only),
    /// each column of a bindable type, each total. A workout's count is in
    /// its sport's nouns ("Runs"), and it has no totals.
    public func bindingOptions(fields: [FieldDef], rollups: [RollupDef], goalType: GoalChoice,
                               subject: WorkoutSubject?) -> [GoalBindingOption] {
        let w = Self.workoutOf(subject)
        var opts: [GoalBindingOption] = []
        if goalType == .reach {
            opts.append(GoalBindingOption(id: "count::", basis: .count, key: nil,
                                          label: w.map { Self.capFirst($0.plural) } ?? "Row count", scale: 0,
                                          unit: w?.plural ?? "rows"))
        }
        for f in fields {
            guard case .string(let type)? = f.raw["type"], Self.bindable.contains(type) else { continue }
            let key = Self.keyText(f.raw["key"])
            let figure = FigureOpts(field: key.map(FieldRef.column))
            var o = GoalBindingOption(id: "field:\(key ?? "undefined")", basis: .field, key: key,
                                      label: Self.labelOf(f.raw["label"], key: key), scale: Self.scaleOf(f.raw["scale"]),
                                      unit: Self.unitOf(f.raw["unit"]))
            if let unit = measuredUnit(figure, fields: fields, rollups: rollups, workout: w) {
                o.unit = unit
                o.figure = figure
            }
            opts.append(o)
        }
        if w != nil { return opts }
        for r in rollups {
            let key = Self.keyText(r.raw["key"])
            let figure = FigureOpts(field: .rollup(key ?? ""))
            var o = GoalBindingOption(id: "rollup:\(key ?? "undefined")", basis: .rollup, key: key,
                                      label: Self.labelOf(r.raw["label"], key: key), scale: 0, unit: "")
            if let unit = measuredUnit(figure, fields: fields, rollups: rollups, workout: nil) {
                o.unit = unit
                o.figure = figure
            }
            opts.append(o)
        }
        return opts
    }

    /// `bindingId(binding)`: `'count::'`, `'field:<key>'`, `'rollup:<key>'`,
    /// or `''`. A binding with no key prints `undefined`, as its option's id
    /// does, so the two still match.
    public static func bindingId(_ b: GoalBinding?) -> String {
        guard let b else { return "" }
        if b.basis == .count { return "count::" }
        return "\(b.basis.rawValue):\(b.key ?? "undefined")"
    }

    /// A raw key as a binding carries it: a string as it is, none for an
    /// absent or null one, another value as its `String()`.
    private static func keyText(_ v: JSONValue?) -> String? {
        switch v {
        case nil, .null?: nil
        case .string(let s)?: s
        default: jsString(v)
        }
    }

    /// `f.scale || 0` as an Int: a whole number as it is (a scale past 6
    /// clamps where it is used), a fraction truncated and held to 0…6, and
    /// anything else 0 (a string `"2"`, which `toStored` reads as 0 too).
    private static func scaleOf(_ v: JSONValue?) -> Int {
        switch v {
        case .int(let i)?: i
        case .double(let d)?: Scale.clamp(d)
        default: 0
        }
    }

    /// `f.unit || ''`.
    private static func unitOf(_ v: JSONValue?) -> String {
        jsTruthy(v) ? jsString(v) : ""
    }

    /// `f.label || f.key` (none: `''`).
    private static func labelOf(_ label: JSONValue?, key: String?) -> String {
        jsTruthy(label) ? jsString(label) : key ?? ""
    }

    // MARK: The context

    /// `goalContext({ type, substrate, inputMethod, scale, unit, rating,
    /// binding, spec })`: the scale and unit the figures use, a rating's
    /// bounds and the basis it writes. A dataset goal other than a streak
    /// binds first (`needsBinding`). When the amount or the bound column
    /// measures (`spec`, D-24), the form types in its owner's unit
    /// (`measured`, `unit`, `step`, `decimals`), while `scale` stays the
    /// goal's stored one.
    public func context(type: GoalChoice, substrate: Substrate, inputMethod: InputMethod?, scale: Int = 0,
                        unit: String = "", rating: RatingDef? = nil, binding: GoalBinding? = nil,
                        spec: FigureHolder? = nil) -> GoalContext {
        let active = type != GoalChoice.none
        let needsBinding = substrate == .dataset && active && type != .streak
        var bounds: RatingBounds?
        if substrate == .number, inputMethod == .rating, let rating {
            let lo = jsNumber(rating.raw["min"])
            let hi = jsNumber(rating.raw["max"])
            if lo.isFinite, hi.isFinite { bounds = RatingBounds(min: lo, max: hi) }
        }
        // What the goal's figures read through: the amount itself, or the
        // column or total it is bound to; never a streak's or a count's.
        var figure: FigureOpts?
        if active, type != .streak {
            if substrate == .number {
                figure = FigureOpts()
            } else if needsBinding, let binding, binding.basis == .field {
                figure = binding.figure ?? FigureOpts(field: binding.key.map(FieldRef.column))
            } else if needsBinding, let binding, binding.basis == .rollup {
                figure = binding.figure ?? FigureOpts(field: .rollup(binding.key ?? ""))
            }
        }
        var measured = false
        if let spec, let figure { measured = Figures.isMeasured(spec, figure) }
        let own = figure?.merged(with: FigureOpts(owner: true)) ?? FigureOpts(owner: true)
        var ctx = GoalContext(
            type: type,
            substrate: substrate,
            inputMethod: inputMethod,
            scale: substrate == .number ? scale : needsBinding ? binding?.scale ?? 0 : 0,
            unit: measured ? Figures.figureUnit(spec, own, viewer: viewer)
                : substrate == .number ? unit : needsBinding ? binding?.unit ?? "" : "",
            bounds: bounds,
            basis: needsBinding ? binding?.basis : nil,
            bindKey: needsBinding ? binding?.key : nil,
            needsBinding: needsBinding,
            spec: spec,
            figure: measured ? figure : nil,
            measured: measured
        )
        if measured {
            ctx.step = Figures.figureStep(spec, own, viewer: viewer)
            ctx.decimals = Figures.figureDecimals(spec, own, viewer: viewer)
        }
        return ctx
    }

    // MARK: Private readers

    /// A list's or a game's reach, or a row count, counts entries.
    private static func isCount(_ ctx: GoalContext) -> Bool {
        ctx.basis == .count || ctx.substrate == .list || ctx.substrate == .game
    }

    private static func isTime(_ ctx: GoalContext) -> Bool { ctx.substrate == .time }

    /// The opts a measured figure reads through, as its owner reads them.
    private static func ownOpts(_ ctx: GoalContext) -> FigureOpts {
        (ctx.figure ?? FigureOpts()).merged(with: FigureOpts(owner: true))
    }

    /// `x || d` for a number: NaN and 0 read `d`.
    private static func or(_ x: Double, _ d: Double) -> Double {
        x.isNaN || x == 0 ? d : x
    }

    /// `num(x)`: a blank text is NaN, else `Number(x)`.
    private static func num(_ s: String) -> Double {
        JSText.trim(s).isEmpty ? .nan : jsNumber(string: s)
    }

    /// A computed figure as the JSON holds it: a whole one up to 2^53 as an
    /// `.int`, anything else a `.double` (±∞ writes `null`, as
    /// `JSON.stringify` does).
    private static func number(_ d: Double) -> JSONValue {
        JSONValue.safeInt(d).map(JSONValue.int) ?? .double(d)
    }

    /// `toStored(value, scale)` as a JSON number: `Math.round(value ×
    /// 10^scale)`, kept as the JS's number where an `Int` can't hold it.
    private static func storedNumber(_ value: Double, scale: Int) -> JSONValue {
        if let i = toStored(value, scale: scale) { return number(Double(i)) }
        return .double(jsRound(value * Scale.pow10[Scale.clamp(scale)]))
    }

    /// `numStr(scaled, scale)`: `''` for null, absent or `''`, else
    /// `String(fromStored(Number(scaled), scale))` (`"NaN"` for text that
    /// isn't a number, as the JS prints it).
    private static func numStr(_ scaled: JSONValue?, _ scale: Int) -> String {
        if Units.isNullish(scaled) || scaled == .string("") { return "" }
        return jsNumberString(fromStored(jsNumber(scaled), scale: scale))
    }

    /// `figureText(scaled, ctx)`: a stored figure as the form's text, the
    /// record number for free text, the owner's display number at full
    /// precision for a measured one.
    private func figureText(_ scaled: JSONValue?, _ ctx: GoalContext) -> String {
        let scale = ctx.scale
        guard ctx.measured else { return Self.numStr(scaled, scale) }
        let n = jsNumber(scaled)
        if Units.isNullish(scaled) || scaled == .string("") || !n.isFinite { return "" }
        guard let d = Figures.recordToDisplay(ctx.spec, fromStored(n, scale: scale), Self.ownOpts(ctx),
                                              viewer: viewer) else { return "" }
        return jsNumberString(d)
    }

    /// `storedFigure(text, ctx)`: the form's text as the stored figure, at
    /// the goal's scale (a measured one through its owner's unit).
    private func storedFigure(_ text: String, _ ctx: GoalContext) -> JSONValue {
        let n = Self.or(jsNumber(string: text), 0)
        guard ctx.measured else { return Self.storedNumber(n, scale: ctx.scale) }
        let record = Figures.displayToRecord(ctx.spec, n, Self.ownOpts(ctx), viewer: viewer) ?? 0
        return Self.storedNumber(record, scale: ctx.scale)
    }

    /// `storedDay(day, read, raw)`: a typed day as the stored stamp, the
    /// stored string while it is the day it was read as (an older instant
    /// keeps its bytes), else the day's noon UTC; nil for none or a day that
    /// isn't one.
    private static func storedDay(_ day: String, read: String, raw: String) -> String? {
        let d = JSText.trim(day)
        if d.isEmpty { return nil }
        if !raw.isEmpty, JSText.utf8Equal(d, read) { return raw }
        return Dates.dayStamp(d)
    }

    /// `hoursText(secs)`: a time figure (whole seconds) as the form's hours,
    /// to two places.
    private static func hoursText(_ secs: JSONValue?) -> String {
        jsNumberString(jsRound(jsNumber(secs) / 3600 * 100) / 100)
    }

    /// `formHours(f)`: the hours and minutes typed, in hours.
    private static func formHours(_ f: GoalFormDraft) -> Double {
        or(jsNumber(string: f.targetHours), 0) + or(jsNumber(string: f.targetMinutes), 0) / 60
    }

    /// JS `{ ...v }`: an object's members; an array's or a string's items by
    /// index; nothing of a number or a boolean.
    private static func spread(_ v: JSONValue) -> JSONObject {
        switch v {
        case .object(let o):
            return o
        case .array(let a):
            return Dictionary(uniqueKeysWithValues: a.enumerated().map { (String($0.offset), $0.element) })
        case .string(let s):
            return Dictionary(uniqueKeysWithValues: s.utf16.enumerated().map {
                (String($0.offset), JSONValue.string(String(decoding: [$0.element], as: UTF16.self)))
            })
        default:
            return [:]
        }
    }

    // MARK: Checkpoint rows (P9.2)

    /// `checkpointForms(g, ctx)`: a stored goal's checkpoints as the form's
    /// rows, in stored order: each with a number (`Number(value)` finite: a
    /// `null` or `''` value reads 0 and stays; none drops), its figure as
    /// text (a count whole, a time tracker's in hours), the stored number and
    /// the text it was read as, its day the same way.
    private func checkpointForms(_ g: JSONObject, _ ctx: GoalContext) -> [CheckpointRow] {
        guard case .array(let list)? = g["checkpoints"] else { return [] }
        let count = Self.isCount(ctx)
        let time = Self.isTime(ctx)
        return list.compactMap { item -> CheckpointRow? in
            // `c && Number.isFinite(Number(c.value))`: only an object has a value.
            guard let c = item.objectValue else { return nil }
            let n = jsNumber(c["value"])
            guard n.isFinite else { return nil }
            let read = count ? jsNumberString(n.rounded(.down)) : time ? Self.hoursText(c["value"])
                : figureText(c["value"], ctx)
            let date = dates.stampDay(raw: c["date"])
            return CheckpointRow(value: read, read: read, stored: n, date: date, dateRead: date,
                                 dateStored: c["date"]?.stringValue ?? "", name: c["name"]?.stringValue ?? "")
        }
    }

    /// `checkpointsFromForm(rows, ctx, direction)`: the rows as the stored
    /// `#checkpoint`s. A blank or unreadable figure is no checkpoint; one
    /// left as read keeps its stored number; a count floors, a time
    /// tracker's hours become whole seconds. In order on the way to the
    /// target, at most 12; a name trimmed and held to 60 graphemes and 300
    /// bytes.
    private func checkpointsFromForm(_ rows: [CheckpointRow], _ ctx: GoalContext, direction: String) -> [JSONObject] {
        let count = Self.isCount(ctx)
        let time = Self.isTime(ctx)
        var out: [JSONObject] = []
        for c in rows {
            let text = JSText.trim(c.value)
            let n = jsNumber(string: text)
            if text.isEmpty || !n.isFinite { continue }
            let value: JSONValue
            if let stored = c.stored, stored.isFinite, JSText.utf8Equal(text, c.read) {
                value = Self.number(stored)
            } else if count {
                value = Self.number(Swift.max(0, n.rounded(.down)))
            } else if time {
                value = Self.number(Swift.max(0, jsRound(n * 3600)))
            } else {
                value = storedFigure(text, ctx)
            }
            var row: JSONObject = ["value": value]
            if let date = Self.storedDay(c.date, read: c.dateRead, raw: c.dateStored) { row["date"] = .string(date) }
            let name = JSText.trim(JSText.clampText(JSText.trim(c.name), graphemes: Self.checkpointNameMax,
                                                    bytes: Self.checkpointNameBytes))
            if !name.isEmpty { row["name"] = .string(name) }
            out.append(row)
        }
        return Array(GoalPace.orderCheckpoints(out, direction: direction).prefix(GoalPace.maxCheckpoints))
    }

    // MARK: A reach's shape

    /// `formTracker(ctx)`: the tracker a form's goal belongs to, as
    /// `buildsOverTime` reads one: its substrate, its input, its columns (a
    /// workout's moving time).
    private static func formTracker(_ ctx: GoalContext) -> TrackerRef {
        var value = ctx.spec?.value ?? [:]
        value["inputMethod"] = ctx.inputMethod.map { .string($0.rawValue) }
        return TrackerRef(uri: ctx.spec?.uri ?? "", rkey: "", collection: ctx.substrate.collection.nsid, value: value)
    }

    /// `keptShape(f)`: what the stored reach said that the form doesn't
    /// edit, while the form still reads it the same way (its aggregation,
    /// and a total's or an average's period).
    private static func keptShape(_ f: GoalFormDraft) -> ReachKept? {
        guard let k = f.reachKept, JSText.utf8Equal(f.aggregation, k.aggregation) else { return nil }
        if k.aggregation == "sum", !JSText.utf8Equal(f.sumPeriod.isEmpty ? "all" : f.sumPeriod, k.sumPeriod) {
            return nil
        }
        if k.aggregation == "mean", !JSText.utf8Equal(f.period.isEmpty ? "all" : f.period, k.period) { return nil }
        return k
    }

    /// The form's aggregation, else the input's default.
    private static func aggregation(_ f: GoalFormDraft, _ ctx: GoalContext) -> String {
        f.aggregation.isEmpty ? defaultAgg(ctx.substrate, ctx.inputMethod, bounds: ctx.bounds != nil).rawValue
            : f.aggregation
    }

    /// `reachShape(f, ctx)`: a reach as the form builds it, its figures left
    /// out: what it is on, how it adds up, over which period, and what it
    /// keeps of the stored one.
    private static func reachShape(_ f: GoalFormDraft, _ ctx: GoalContext) -> JSONObject {
        var g: JSONObject = ["type": "reach"]
        if let basis = ctx.basis {
            g["basis"] = .string(basis.rawValue)
            if let key = ctx.bindKey, !key.isEmpty { g["key"] = .string(key) }
        }
        if isCount(ctx) {
            g["basis"] = "count"
            return g
        }
        let agg = aggregation(f, ctx)
        g["aggregation"] = .string(agg)
        g["direction"] = .string(f.direction.isEmpty ? "increase" : f.direction)
        if agg == "mean" {
            // Averaged over everything (no period) reads every entry.
            if !f.period.isEmpty, f.period != "all" {
                g["scope"] = .string(f.scope.isEmpty ? "current" : f.scope)
                g["period"] = .string(f.period)
                if f.period == "rolling" {
                    g["rollingWindowDays"] = number(Swift.max(1, or(jsNumber(string: f.rollingWindowDays), 7)
                            .rounded(.down)))
                }
            }
        } else if agg == "sum", !f.sumPeriod.isEmpty, f.sumPeriod != "all" {
            g["period"] = .string(f.sumPeriod)
            g["scope"] = "current"
        }
        if let kept = keptShape(f) {
            if let cadence = kept.cadence { g["cadence"] = .object(cadence.raw) }
            if agg == "latest", !kept.latestPeriod.isEmpty { g["period"] = .string(kept.latestPeriod) }
        }
        return g
    }

    // MARK: A plan (P9.2, P9.3)

    /// `formBuilds(form, ctx)`: does the form's reach build over time (D-30),
    /// so it offers By when and Checkpoints? A count, a total in all (a time
    /// tracker's hours too), a latest reading that isn't the day's own; never
    /// an average, a total over a period or a workout's moving time.
    public func builds(_ f: GoalFormDraft, _ ctx: GoalContext) -> Bool {
        guard ctx.type == .reach else { return false }
        return GoalPace.buildsOverTime(Self.formTracker(ctx), Goal(raw: Self.reachShape(f, ctx)))
    }

    /// `formCanCountFrom(form, ctx)`: can Counts be From a date (a total in
    /// all or a count that builds)?
    public func canCountFrom(_ f: GoalFormDraft, _ ctx: GoalContext) -> Bool {
        guard builds(f, ctx) else { return false }
        return Self.isCount(ctx) || Self.aggregation(f, ctx) == "sum"
    }

    /// `formCountsFrom(form, ctx)`: does it count up from the date it names?
    public func countsFrom(_ f: GoalFormDraft, _ ctx: GoalContext) -> Bool {
        f.countFrom == "start" && canCountFrom(f, ctx)
    }

    /// `formStartDay(form, now)`: the plan's first day as the form knows it:
    /// its start, else today when the goal had no plan (the first date or
    /// checkpoint stamps today), else `''` (a plan from before starts were
    /// stamped: the tracker's own start).
    public func startDay(_ f: GoalFormDraft, now: Date) -> String {
        if !f.startDate.isEmpty { return f.startDate }
        return f.planned ? "" : cal.dayKey(now)
    }

    /// `checkpointIssues(form, ctx, { now, detail: true })`: what is wrong
    /// with each row, as the editor marks it: `past` (at or past the
    /// target), `late` (after By when), `early` (before the plan's start),
    /// `order` (not past one dated before it, `prior` the figure to pass),
    /// or `""`. The plain list is `.map(\.issue)`.
    public func checkpointIssues(_ f: GoalFormDraft, _ ctx: GoalContext, now: Date) -> [GoalPace.CheckpointIssue] {
        let down = !Self.isCount(ctx) && f.direction == "decrease"
        let target = Self.isTime(ctx) ? Self.formHours(f) : Self.num(f.targetValue)
        let list = f.checkpoints.map { c -> GoalPace.CheckpointProbe in
            let v = Self.num(c.value)
            return GoalPace.CheckpointProbe(value: v.isFinite ? v : nil, date: c.date)
        }
        return GoalPace.checkpointIssuesFor(list, target: target, down: down, deadline: f.deadline,
                                            startDay: startDay(f, now: now))
    }

    /// `markedCheckpoints(form, ctx, opts)`: how many rows are marked (Save's
    /// blocker counts them).
    public func markedCheckpoints(_ f: GoalFormDraft, _ ctx: GoalContext, now: Date) -> Int {
        checkpointIssues(f, ctx, now: now).filter { !$0.issue.isEmpty }.count
    }

    /// `nextCheckpoint(form, ctx, { decimals, current })`: a new row in the
    /// form's own figures (a time tracker's in hours): halfway from where the
    /// goal stands (the furthest of the rows, `current`, and the start value)
    /// to the target; coming down with nothing known, from a tenth above
    /// it. Never at or past the target: one step short when nothing fits. A
    /// count or hours whole, anything else at `decimals` places.
    public static func nextCheckpoint(_ f: GoalFormDraft, _ ctx: GoalContext, decimals: Int = 0,
                                      current: Double? = nil) -> CheckpointRow {
        let count = isCount(ctx)
        let time = isTime(ctx)
        let down = !count && f.direction == "decrease"
        let target = time ? formHours(f) : or(jsNumber(string: f.targetValue), 0)
        let places = count || time ? 0 : Swift.max(0, decimals)
        let step = v8TenToMinus(places)
        func short(_ n: Double) -> Bool { n.isFinite && (down ? n > target : n < target) }
        let known = (f.checkpoints.map { num($0.value) } + [current ?? .nan, num(f.startValue)]).filter(short)
        var from = known.isEmpty ? (down ? target * 1.1 : 0) : (down ? known.min()! : known.max()!)
        if down, !(from > target) { from = target + 10 * step }
        let k = places <= 22 ? exactTen(places) : pow(10, Double(places))
        var v = jsRound((from + (target - from) / 2) * k) / k
        if down ? v <= target : v >= target { v = jsRound((down ? target + step : target - step) * k) / k }
        if !down, v < 0 { v = 0 }
        return CheckpointRow(value: jsNumberString(v))
    }

    /// `10 ** p` for 0…22: exact.
    private static func exactTen(_ p: Int) -> Double {
        (0..<p).reduce(1.0) { a, _ in a * 10 }
    }

    /// V8's `10 ** -p` (its fdlibm `pow`): the nearest double, but one ulp
    /// off at 4, 5, 17, 20 and 21 (`10 ** -4` is 0.00009999999999999999),
    /// where Foundation's `pow` gives the nearest. Past 22, `pow`'s.
    private static func v8TenToMinus(_ p: Int) -> Double {
        switch p {
        case 4: 0.00009999999999999999
        case 5: 0.000009999999999999999
        case 17: 9.999999999999999e-18
        case 20: 1.0000000000000001e-20
        case 21: 1.0000000000000001e-21
        case 0...22: 1 / exactTen(p)
        default: pow(10, -Double(p))
        }
    }

    // MARK: Stored goal ⇄ form

    /// `goalFormFrom(goal, ctx)`: a stored goal as the editable form. A goal
    /// of another kind than `ctx.type` starts the form fresh; a rating's
    /// reach starts at its top and its range at its bounds.
    public func formFrom(_ goal: Goal?, _ ctx: GoalContext) -> GoalFormDraft {
        let type = ctx.type
        let bounds = ctx.bounds
        let isTime = Self.isTime(ctx)
        let agg0 = Self.defaultAgg(ctx.substrate, ctx.inputMethod, bounds: bounds != nil).rawValue
        let g: JSONObject = goal.flatMap { Units.isString($0.raw["type"], type.rawValue) ? $0.raw : nil } ?? [:]
        // `g.x || d` for a word the form shows as text.
        func word(_ v: JSONValue?, _ d: String) -> String { jsTruthy(v) ? jsString(v) : d }
        let cadence = g["cadence"]?.objectValue ?? [:]
        let reachDefault = bounds != nil && type == .reach ? jsNumberString(bounds!.max) : ""
        let secs: Double? = isTime && !Units.isNullish(g["targetValue"])
            ? Swift.max(0, Self.or(jsNumber(g["targetValue"]).rounded(.down), 0)) : nil
        let aggregation = word(g["aggregation"], agg0)
        let checkpoints = checkpointForms(g, ctx)
        let deadline = dates.stampDay(raw: g["deadline"])
        let startDate = dates.stampDay(raw: g["startDate"])
        let period = g["period"]
        // A total over a period reads it ("a week"); an average's period
        // carries over to a total, and a time tracker's total starts weekly.
        let sumPeriod: String
        if Units.isString(g["aggregation"], "sum") {
            sumPeriod = word(period, "all")
        } else if Units.isString(g["aggregation"], "mean"),
                  let p = period?.stringValue, ["day", "week", "month"].contains(where: { JSText.utf8Equal($0, p) }) {
            sumPeriod = p
        } else {
            sumPeriod = isTime ? "week" : "all"
        }
        let countBasis = Units.isString(g["basis"], "count")
        var reachKept: ReachKept?
        if type == .reach, !countBasis, jsTruthy(g["cadence"]) || (aggregation == "latest" && jsTruthy(period)) {
            reachKept = ReachKept(aggregation: aggregation, sumPeriod: word(period, "all"), period: word(period, "all"),
                                  cadence: g["cadence"].flatMap { jsTruthy($0) ? Cadence(raw: Self.spread($0)) : nil },
                                  latestPeriod: aggregation == "latest" ? word(period, "") : "")
        }
        let targetValue: String
        if type == .reach, countBasis {
            targetValue = Units.isNullish(g["targetValue"]) ? "" : jsString(g["targetValue"])
        } else {
            let text = figureText(g["targetValue"], ctx)
            targetValue = text.isEmpty ? reachDefault : text
        }
        let rangeBounds = bounds != nil && type == .range
        let minText = figureText(g["min"], ctx)
        let maxText = figureText(g["max"], ctx)
        return GoalFormDraft(
            targetHours: secs.map { jsNumberString(($0 / 3600).rounded(.down)) } ?? "",
            targetMinutes: secs.map { jsNumberString(($0.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down)) }
                ?? "",
            frequency: word(cadence["frequency"], "daily"),
            timesPerPeriod: word(cadence["timesPerPeriod"], "1"),
            rate: word(cadence["rate"], ""),
            aggregation: aggregation,
            direction: word(g["direction"], type == .limit ? "decrease" : "increase"),
            targetValue: targetValue,
            startValue: figureText(g["startValue"], ctx),
            min: minText.isEmpty && rangeBounds ? jsNumberString(bounds!.min) : minText,
            max: maxText.isEmpty && rangeBounds ? jsNumberString(bounds!.max) : maxText,
            deadline: deadline,
            scope: word(g["scope"], "current"),
            // An average with no period reads every entry ("in all").
            period: word(period, Units.isString(g["aggregation"], "mean") ? "all" : "week"),
            sumPeriod: sumPeriod,
            rollingWindowDays: word(g["rollingWindowDays"], "7"),
            deadlineRead: deadline,
            deadlineStored: g["deadline"]?.stringValue ?? "",
            startDate: startDate,
            startRead: startDate,
            startStored: g["startDate"]?.stringValue ?? "",
            // Whether the goal as read had a plan: its start is then what it
            // was (stamped, or the tracker's own), never re-stamped by an edit.
            planned: type == .reach && (!deadline.isEmpty || !checkpoints.isEmpty),
            countFrom: Units.isString(g["countFrom"], "start") ? "start" : "all",
            checkpoints: checkpoints,
            reachKept: reachKept
        )
    }

    /// `goalFromForm(form, ctx, prev)`: the form as a complete `#goal` of
    /// `ctx.type`, ready to store. `prev` is the goal the form was read from
    /// (or last emitted): a measured figure whose text is still what it was
    /// read as keeps `prev`'s stored number, never re-converted. The JS's
    /// key order is not kept (a `Goal` is unordered; compare by value).
    public func goalFrom(_ f: GoalFormDraft, _ ctx: GoalContext, prev: Goal? = nil) -> Goal {
        let type = ctx.type
        let isCount = Self.isCount(ctx)
        let isTime = Self.isTime(ctx)
        let seed: GoalFormDraft? = ctx.measured && Units.isString(prev?.raw["type"], type.rawValue)
            ? formFrom(prev, ctx) : nil
        func stored(_ path: KeyPath<GoalFormDraft, String>, _ key: String) -> JSONValue {
            if let seed, let p = prev?.raw[key], !Units.isNullish(p), jsNumber(p).isFinite,
               JSText.utf8Equal(f[keyPath: path], seed[keyPath: path]) {
                return Self.number(jsNumber(p))
            }
            return storedFigure(f[keyPath: path], ctx)
        }
        func hms() -> JSONValue { Self.number(Self.hmsSeconds(f)) }
        var bind: JSONObject = [:]
        if let basis = ctx.basis {
            bind["basis"] = .string(basis.rawValue)
            if let key = ctx.bindKey, !key.isEmpty { bind["key"] = .string(key) }
        }
        switch type {
        case .streak:
            var cadence: JSONObject = ["frequency": .string(f.frequency.isEmpty ? "daily" : f.frequency)]
            let times = Swift.max(1, Self.or(jsNumber(string: f.timesPerPeriod), 1).rounded(.down))
            if times > 1 { cadence["timesPerPeriod"] = Self.number(times) }
            let rate = Swift.max(0, Swift.min(100, Self.or(jsNumber(string: f.rate), 0).rounded(.down)))
            if rate > 0 { cadence["rate"] = Self.number(rate) }
            return Goal(raw: ["type": "streak", "cadence": .object(cadence)])
        case .reach:
            var g = Self.reachShape(f, ctx)
            if isCount {
                g["targetValue"] = Self.number(Swift.max(0, Self.or(jsNumber(string: f.targetValue), 0).rounded(.down)))
            } else {
                g["targetValue"] = isTime ? hms() : stored(\.targetValue, "targetValue")
                if !isTime, !JSText.trim(f.startValue).isEmpty { g["startValue"] = stored(\.startValue, "startValue") }
            }
            // A date, checkpoints and where it counts from only on a goal
            // that builds over time (D-30): a count, a latest reading, a
            // total in all.
            if builds(f, ctx) {
                let deadline = Self.storedDay(f.deadline, read: f.deadlineRead, raw: f.deadlineStored)
                if let deadline { g["deadline"] = .string(deadline) }
                let cps = checkpointsFromForm(f.checkpoints, ctx, direction: g["direction"]?.stringValue ?? "increase")
                if !cps.isEmpty { g["checkpoints"] = .array(cps.map(JSONValue.object)) }
                let counted = countsFrom(f, ctx)
                if counted { g["countFrom"] = "start" }
                if deadline != nil || !cps.isEmpty || counted,
                   let start = Self.storedDay(f.startDate, read: f.startRead, raw: f.startStored) {
                    g["startDate"] = .string(start)
                }
            }
            return Goal(raw: g)
        case .range:
            return Goal(raw: bind.merging(["type": "range", "min": stored(\.min, "min"), "max": stored(\.max, "max")]) {
                $1
            })
        case .limit:
            return Goal(raw: bind.merging([
                "type": "limit",
                "targetValue": isTime ? hms() : stored(\.targetValue, "targetValue"),
                "direction": "decrease",
                "cadence": ["frequency": .string(f.frequency.isEmpty ? "daily" : f.frequency)],
            ]) { $1 })
        case GoalChoice.none:
            return Goal(raw: ["type": .string(type.rawValue)])
        }
    }

    // MARK: Words and spans

    /// `goalFormSignature(ctx)`: the key whose change re-initialises a goal
    /// form: kind, binding and scale, and a measured one's unit (a new pin
    /// reads the same target in other numbers; a free-text unit changes no
    /// figure, so it never re-inits).
    public static func signature(_ ctx: GoalContext) -> String {
        let base = "\(ctx.type.rawValue)|\(ctx.basis?.rawValue ?? "")|\(ctx.bindKey ?? "")|\(ctx.scale)"
        return ctx.measured ? "\(base)|\(ctx.unit)" : base
    }

    /// `goalTargetSpan(form, ctx)`: the scaled span a target picker covers,
    /// fixed when the form loads: a rating's bounds, else 0 to twice the
    /// target (or ten units, a hundred for a count). A figure past `Int`
    /// holds at its end.
    public static func targetSpan(_ f: GoalFormDraft, _ ctx: GoalContext) -> (min: Int, max: Int) {
        let scale = ctx.scale
        let count = isCount(ctx)
        let pow10 = Scale.pow10[Scale.clamp(scale)]
        func stored(_ x: Double) -> Double { jsRound(x * pow10) }
        let target = or(jsNumber(string: f.targetValue), 0)
        let cur = count ? target.rounded(.down) : stored(target)
        if let b = ctx.bounds { return (min: whole(stored(b.min)), max: whole(stored(b.max))) }
        let ten = count ? 100 : stored(10)
        return (min: 0, max: whole(Swift.max(cur > 0 ? cur * 2 : ten, count ? 10 : stored(1))))
    }

    /// A whole figure as an `Int`, held at `Int`'s ends (NaN is 0).
    private static func whole(_ d: Double) -> Int {
        if d.isNaN { return 0 }
        if d >= 0x1p63 { return .max }
        if d < -0x1p63 { return .min }
        return Int(d)
    }

    /// `goalFormPace(form, ctx)`: "That is 2.9 km a day.", the per-day figure
    /// a periodic SUM reach works out to; `""` for anything else (another
    /// aggregation, all time, a duration, a count). A measured one at its
    /// unit's places ("That is 2.86 km a day.").
    public func pace(_ f: GoalFormDraft, _ ctx: GoalContext) -> String {
        guard ctx.type == .reach, Self.aggregation(f, ctx) == "sum", !f.sumPeriod.isEmpty, f.sumPeriod != "all",
              !Self.isTime(ctx), !Self.isCount(ctx) else { return "" }
        let perDay = jsNumber(string: f.targetValue) / Self.or(Self.perDay[f.sumPeriod] ?? 0, 1)
        guard perDay.isFinite, perDay > 0 else { return "" }
        if ctx.measured { return "That is \(Units.formatNumberIn(perDay, ctx.unit, locale: locale)) \(ctx.unit) a day." }
        let n = jsRound(perDay * 10) / 10
        // One of what a source counts reads singular ("1 post a day").
        let unit = Self.goalUnit(ctx, n)
        return "That is \(JSFormat.formatNum(n, locale: locale))\(unit.isEmpty ? "" : " \(unit)") a day."
    }

    /// `goalUnit(ctx, n)`: the unit beside the figure `n` in the goal's
    /// steppers. A count's noun and what a source counts go in one ("1 run",
    /// "1 post"); a unit someone typed stays as they typed it.
    public static func goalUnit(_ ctx: GoalContext, _ n: Double) -> String {
        let t = formTracker(ctx)
        if isCount(ctx) {
            let nouns = GoalText.countNouns(t)
            return n == 1 ? nouns.one : nouns.many
        }
        return Connections.hasConnection(t) ? Connections.unitFor(t, n) : ctx.unit
    }

    /// `goalFormDuration(form)`: "That is 2h 15m.", the duration a time
    /// form's hours and minutes make, or `""`.
    public static func durationWords(_ f: GoalFormDraft) -> String {
        let secs = hmsSeconds(f)
        return secs > 0 ? "That is \(DurationText.formatDurationPadded(secs))." : ""
    }

    /// duration.js `hmsToSeconds({ hours, minutes })` on doubles, as the JS
    /// computes it: `DurationText.hmsToSeconds` answers 0 past `Int`, where
    /// the stored goal keeps the JS's figure.
    private static func hmsSeconds(_ f: GoalFormDraft) -> Double {
        let h = or(jsNumber(string: f.targetHours).rounded(.down), 0)
        let m = or(jsNumber(string: f.targetMinutes).rounded(.down), 0)
        let total = h * 3600 + m * 60
        return total.isNaN ? .nan : Swift.max(0, total)
    }
}
