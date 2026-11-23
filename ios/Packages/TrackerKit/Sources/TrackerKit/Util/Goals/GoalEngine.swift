import Foundation

// utils/goals.js (04 §1.6, §2.6): whether a tracker's goal is met. The
// status is DERIVED from the tracker and its entries and never stored, so
// the same records give the same answer on any device, offline.
//
// The engine composes `Metrics` and the projections of `Analytics`, as the
// JS composes metrics.js and analytics.js: a number tracker's entries are
// read as they are, and every other substrate's are first made one number
// a day (a count of items, summed seconds, a field's value, a rollup's).
//
// A goal is read from the record's raw object, as the JS reads it: `type`,
// `direction`, `aggregation` and a cadence's `frequency` are compared as
// the strings they are, so one this app does not know behaves as it does on
// the web (an unknown `direction` is a decrease, an unknown `frequency`
// counts by the day) and is echoed back. Numbers are read as `Number(x)`.
//
// Where this is narrower than the JS, on purpose (none is met in a record
// this app writes):
// - a number entry's `value` that is not a number counts as none in the
//   sums, streaks and windows, as everywhere in the metric pipeline
//   (`EntryRef.dayValue`, 04 §6 question 6). The latest reading and "days
//   since" read it as `Number(x)`, as the JS does;
// - an entry's `date` that is not a string is no date, and a day key is
//   exactly `YYYY-MM-DD` (`JSCalendar.parseLocal(day:)`, 01 §3.6);
// - a dataset goal's `key` and the keys of the tracker's fields and rollups
//   are strings: anything else binds nothing (the JS compares with `===`,
//   so two missing keys match there);
// - a cadence `frequency` that names a member of `Object.prototype`
//   (`constructor`, `toString`) prints `day` in a label, where the JS prints
//   that member;
// - a `timesPerPeriod` past `Int` counts as `Int.max` in the streak walk, as
//   `Metrics.habitTarget` does;
// - `status.type`, `unit` and `direction` are the text of what the record
//   holds (`String(x)`), where the JS hands the value itself on.
// And where the JS throws (a `null` among a dataset's `fields`), the item is
// passed over.

/// A goal's status, as `deriveGoalStatus` answers it (R12).
///
/// `met` is nil for a tracker with no goal and for anything that cannot be
/// worked out: it is never true for an open tracker. `met` and `progress`
/// can disagree, and screens rely on the numbers as they are: a latest
/// reading of 71.8 kg against a target of 70 kg going down, with no start,
/// reads `progress: 1, met: false` (04 fact 5).
///
/// The figures are the JS's own, so `current`, `min` and `max` can be NaN
/// or an infinity (each says when). Two things follow for a reader. A
/// status is still equal to itself: `==` and `hash(into:)` call NaN equal
/// to NaN (`FigureEquality`), so a view that watches a status sees no
/// change where there is none. And `Int(_:)` of such a figure traps: read
/// it through `jsInt(saturating:)`, or test `isFinite` first (the web
/// writes `Number(status?.current) || 0`).
public struct GoalStatus: Sendable, Hashable {
    /// `none`, or the goal's `type` as the record holds it (a type this app
    /// does not know is echoed back).
    public var type: String
    /// nil: no goal, or one that cannot be worked out.
    public var met: Bool?
    /// 0...1, and never NaN: nil where it cannot be worked out.
    public var progress: Double?
    /// The real (unscaled) reading; for a streak the run of periods, for a
    /// cap of 0 the days since the last time.
    ///
    /// NaN in two cases, as in the JS: a cap of 0 whose latest entry above
    /// zero has a date that is no day (the label reads `NaN days clean`),
    /// and a sum or a mean in which an infinity meets its opposite. An
    /// infinity where the entries add up past what a number holds.
    public var current: Double?
    /// Never NaN: a target that is no number reads 0.
    public var target: Double?
    /// A range's bounds. NaN for a bound the record holds that is no
    /// number (`min: "low"`); nil for one it does not hold.
    public var min: Double?
    public var max: Double?
    public var unit: String
    /// The goal's `direction` as the record holds it.
    public var direction: String?
    public var label: String?
    /// True when the answer is not known: the entries are not loaded, the
    /// tracker is missing, a dataset's bound key is gone, the goal's type is
    /// unknown, or a range has no reading yet.
    public var indeterminate: Bool

    public init(type: String = "none", met: Bool? = nil, progress: Double? = nil, current: Double? = nil,
                target: Double? = nil, min: Double? = nil, max: Double? = nil, unit: String = "",
                direction: String? = nil, label: String? = nil, indeterminate: Bool = false) {
        self.type = type
        self.met = met
        self.progress = progress
        self.current = current
        self.target = target
        self.min = min
        self.max = max
        self.unit = unit
        self.direction = direction
        self.label = label
        self.indeterminate = indeterminate
    }

    /// goals.js#shape: the status with its defaults, everything else nil.
    public static func shape(type: String = "none", indeterminate: Bool = false) -> GoalStatus {
        GoalStatus(type: type, indeterminate: indeterminate)
    }

    /// Field by field, with a figure that is NaN equal to one that is NaN,
    /// so that a status is equal to itself.
    public static func == (a: GoalStatus, b: GoalStatus) -> Bool {
        a.type == b.type && a.met == b.met && a.unit == b.unit && a.direction == b.direction && a.label == b.label
            && a.indeterminate == b.indeterminate
            && FigureEquality.same(a.progress, b.progress) && FigureEquality.same(a.current, b.current)
            && FigureEquality.same(a.target, b.target) && FigureEquality.same(a.min, b.min)
            && FigureEquality.same(a.max, b.max)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(type)
        hasher.combine(met)
        hasher.combine(unit)
        hasher.combine(direction)
        hasher.combine(label)
        hasher.combine(indeterminate)
        for figure in [progress, current, target, min, max] { FigureEquality.hash(figure, into: &hasher) }
    }
}

/// utils/goals.js in one time zone.
public struct GoalEngine: Sendable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// goals.js#deriveGoalStatus: the status of `tracker`'s goal over its
    /// entries, read at `now`.
    ///
    /// A nil `tracker` (a linked tracker that is missing) and nil `entries`
    /// (not loaded yet) are indeterminate, never met. The entries of a
    /// number tracker are read in the order given (the store's: by date,
    /// then by `createdAt`).
    public func deriveGoalStatus(_ tracker: TrackerRef?, entries: [EntryRef]?, now: Date) -> GoalStatus {
        guard let tracker else { return .shape(indeterminate: true) }
        let v = tracker.value

        // No goal, or a goal object with no type: an open tracker. Its
        // latest reading is still handed on.
        guard let goal = v["goal"]?.objectValue, let typeValue = goal["type"], !typeValue.isNull else {
            var status = GoalStatus.shape()
            if tracker.substrate == .number {
                status.current = Self.latestReading(Series(entries: entries ?? []), scale: Scale.clamp(v["scale"]))
            }
            status.unit = jsTruthyText(v["unit"]) ?? ""
            return status
        }
        let type = jsString(typeValue)
        let kind = typeValue.stringValue

        guard let entries else { return .shape(type: type, indeterminate: true) }

        if kind == "streak" { return deriveStreak(tracker, entries, goal, now) }

        // Reach, range and limit all read one number a day (or an entry).
        guard let resolved = Self.resolveSeries(tracker, entries, goal) else {
            // A dataset whose bound field or rollup is gone, or that binds nothing.
            return .shape(type: type, indeterminate: true)
        }
        switch kind {
        case "reach": return deriveReach(goal, resolved, now)
        case "range": return Self.deriveRange(goal, resolved)
        case "limit": return deriveLimit(goal, resolved, now)
        // A type this app does not know cannot be worked out: never met.
        default: return .shape(type: type, indeterminate: true)
        }
    }

    // MARK: - The series

    /// A tracker's entries as the goal reads them.
    private struct Series {
        /// What `Metrics` reads: `{ value: { date, value } }`.
        var days: [DayValue]
        /// `Number(e.value?.value)` of each, in the same order: NaN for none.
        var numbers: [Double]

        /// A number tracker's entries, as they are.
        init(entries: [EntryRef]) {
            days = entries.map(\.dayValue)
            numbers = entries.map { jsNumber($0.value["value"]) }
        }

        /// A projection: one number a day.
        init(days: [DayValue]) {
            self.days = days
            numbers = days.map { $0.value ?? .nan }
        }
    }

    /// What `resolveSeries` answers: the series, the scales its numbers and
    /// the goal's targets are stored at, and how a label writes a figure.
    private struct Resolved {
        var series: Series
        var outputScale = 0
        var targetScale = 0
        var unit = ""
        /// The series counts entries, so a reach adds it up whatever its
        /// `aggregation` says.
        var basisCount = false
        /// The figures are seconds, written as durations.
        var durations = false

        /// `disp`: a figure of a label.
        func figure(_ n: Double) -> String {
            durations ? DurationText.formatDuration(n) : GoalEngine.round(n)
        }
    }

    /// goals.js#resolveSeries. nil where the JS answers `{ missing }` or
    /// `{ invalid }`.
    private static func resolveSeries(_ tracker: TrackerRef, _ entries: [EntryRef], _ goal: JSONObject) -> Resolved? {
        let v = tracker.value
        switch tracker.substrate {
        case .time?:
            // Summed seconds a local day, and targets in seconds too.
            return Resolved(series: Series(days: Analytics.dailyDurationTotals(entries)), durations: true)
        case .list?:
            return Resolved(series: Series(days: Analytics.dailyItemCounts(entries)), unit: "items", basisCount: true)
        case .game?:
            // Matches played a day. Score goals are not in v1.
            return Resolved(series: Series(days: Analytics.dailyItemCounts(entries)), unit: "games", basisCount: true)
        case .dataset?:
            switch goal["basis"]?.stringValue {
            case "count":
                return Resolved(series: Series(days: Analytics.dailyItemCounts(entries)), unit: "rows", basisCount: true)
            case "field":
                guard let key = goal["key"]?.stringValue, let field = definition(v["fields"], key: key) else { return nil }
                // The series is real already; the target is stored at the field's scale.
                let scale = Scale.clamp(field["scale"])
                return Resolved(series: Series(days: Analytics.fieldSeries(entries, fieldKey: key, scale: scale)),
                                targetScale: scale, unit: jsTruthyText(field["unit"]) ?? "")
            case "rollup":
                guard let key = goal["key"]?.stringValue, let rollup = definition(v["rollups"], key: key) else { return nil }
                var fieldScales: [String: Int] = [:]
                for item in v["fields"]?.arrayValue ?? [] {
                    // fieldScales[f.key] = f.scale || 0. The JS throws on a null here.
                    if item.isNull { continue }
                    let field = item.objectValue ?? [:]
                    let name = jsString(field["key"])
                    // A JS object takes no number under this name.
                    if name == "__proto__" { continue }
                    fieldScales[name] = Scale.clamp(field["scale"])
                }
                // A rollup is worked on real values, so its output is real.
                return Resolved(series: Series(days: Analytics.rollupSeries(entries, rollup: RollupDef(raw: rollup),
                                                                            fieldScales: fieldScales)))
            default:
                // A dataset has no one value a row: a goal on `value`, or on nothing, cannot be read.
                return nil
            }
        case .number?, .project?, nil:
            // Stored numbers at the tracker's scale, and targets at the same.
            // A project, or a record that is no tracker, is read the same way.
            let scale = Scale.clamp(v["scale"])
            return Resolved(series: Series(entries: entries), outputScale: scale, targetScale: scale,
                            unit: jsTruthyText(v["unit"]) ?? "")
        }
    }

    /// `(list || []).find((x) => x.key === key)`: the first definition of
    /// that key among a dataset's `fields` or `rollups`. `GoalText` reads a
    /// bound field's scale and unit through it too.
    static func definition(_ list: JSONValue?, key: String) -> JSONObject? {
        for item in list?.arrayValue ?? [] {
            if let object = item.objectValue, let name = object["key"]?.stringValue, JSText.utf8Equal(name, key) {
                return object
            }
        }
        return nil
    }

    // MARK: - Streak

    private func deriveStreak(_ tracker: TrackerRef, _ entries: [EntryRef], _ goal: JSONObject, _ now: Date) -> GoalStatus {
        // A number tracker's own values count; any other tracker's rows a day
        // do (a time streak counts sessions, not seconds).
        let series = tracker.substrate == .number ? entries.map(\.dayValue) : Analytics.dailyItemCounts(entries)
        let cadence = goal["cadence"]?.objectValue ?? [:]
        let frequency = cadence["frequency"]
        let period = Self.period(frequency)
        // Math.max(1, Math.floor(Number(cadence.timesPerPeriod)) || 1)
        let times = jsMathMax(1, jsNumberOrOne(jsNumber(cadence["timesPerPeriod"]).rounded(.down)))
        let target = jsInt(saturating: times)
        let unitWord = Self.periodWord(frequency)
        let metrics = Metrics(cal: cal)
        // Math.floor(Number(cadence.rate)) || 0
        let rate = jsNumberOrZero(jsNumber(cadence["rate"]).rounded(.down))

        if rate > 0 {
            // A forgiving streak: the share of logged periods that were met.
            let done = metrics.successCount(series, period: period, target: target)
            let total = metrics.loggedPeriodCount(series, period: period)
            let pct = total > 0 ? jsRound(Double(done) / Double(total) * 100) : 0
            return GoalStatus(type: "streak", met: pct >= rate, progress: Self.clamp01(pct / rate), current: pct, target: rate,
                              unit: "%",
                              label: "\(jsNumberString(pct))% of \(unitWord)s (goal \(jsNumberString(rate))%)")
        }

        let streak = metrics.habitStreak(series, period: period, target: target, now: now)
        let count = metrics.periodProgress(series, period: period, target: target, now: now).count
        return GoalStatus(type: "streak", met: count >= times, progress: Self.clamp01(count / times), current: Double(streak),
                          label: "\(streak) \(unitWord) streak")
    }

    // MARK: - Reach

    private func deriveReach(_ goal: JSONObject, _ r: Resolved, _ now: Date) -> GoalStatus {
        // series.basisCount ? 'sum' : goal.aggregation || 'latest'. nil: one that is no string, so no name of ours.
        let aggregation: String? = r.basisCount ? "sum" : jsTruthy(goal["aggregation"]) ? goal["aggregation"]?.stringValue : "latest"
        let startScaled = jsNumberOrZero(goal["startValue"])
        // `scope` and `period` narrow a sum or a mean to the period `now` is
        // in. A latest reading is one reading: a window changes nothing.
        var scoped = r.series.days
        if jsTruthy(goal["scope"]), aggregation != "latest" {
            scoped = Metrics(cal: cal).entriesInScope(scoped, period: goal["period"]?.stringValue, scope: goal["scope"]?.stringValue,
                                                      rollingWindowDays: jsNumber(goal["rollingWindowDays"]), now: now)
        }
        let raw = aggregation == "mean"
            ? Metrics.meanScaled(scoped)
            : Metrics.targetCurrentScaled(scoped, aggregation: aggregation, startValueScaled: startScaled)
        let current = fromStored(raw, scale: r.outputScale)
        let target = fromStored(jsNumberOrZero(goal["targetValue"]), scale: r.targetScale)
        let start = fromStored(startScaled, scale: r.targetScale)
        let (direction, increase) = Self.direction(goal, default: "increase")
        return GoalStatus(type: "reach", met: increase ? current >= target : current <= target,
                          progress: Self.clamp01(Self.targetFraction(current, start, target, increase: increase)),
                          current: current, target: target, unit: r.unit, direction: direction,
                          label: JSText.trim("\(r.figure(current)) / \(r.figure(target)) \(r.unit)"))
    }

    /// goals.js#targetFraction: how far `current` is from `start` to
    /// `target`, 0 to any size (the caller clamps). With no way to go (a
    /// span of 0, or NaN) it is 1 at the target and 0 anywhere else.
    private static func targetFraction(_ current: Double, _ start: Double, _ target: Double, increase: Bool) -> Double {
        let denom = increase ? target - start : start - target
        let numer = increase ? current - start : start - current
        if denom == 0 || denom.isNaN { return current == target ? 1 : 0 }
        return numer / denom
    }

    // MARK: - Range

    private static func deriveRange(_ goal: JSONObject, _ r: Resolved) -> GoalStatus {
        let current = latestReading(r.series, scale: r.outputScale)
        // goal.min != null ? fromStored(Number(goal.min), targetScale) : null
        func bound(_ value: JSONValue?) -> Double? {
            guard let value, !value.isNull else { return nil }
            return fromStored(jsNumber(value), scale: r.targetScale)
        }
        let low = bound(goal["min"])
        let high = bound(goal["max"])
        var met: Bool?
        if let current {
            met = (low.map { current >= $0 } ?? true) && (high.map { current <= $0 } ?? true)
        }
        return GoalStatus(type: "range", met: met, progress: met.map { $0 ? 1 : 0 }, current: current, min: low, max: high,
                          unit: r.unit,
                          // An en dash between the bounds.
                          label: JSText.trim("\(Self.round(current)) \(r.unit) (\(Self.round(low))\u{2013}\(Self.round(high)))"),
                          indeterminate: current == nil)
    }

    // MARK: - Limit

    private func deriveLimit(_ goal: JSONObject, _ r: Resolved, _ now: Date) -> GoalStatus {
        let window = Self.period((goal["cadence"]?.objectValue ?? [:])["frequency"])
        let target = fromStored(jsNumberOrZero(goal["targetValue"]), scale: r.targetScale)
        let (direction, _) = Self.direction(goal, default: "decrease")
        // What the window `now` is in holds so far: every value above zero, added up.
        let current = fromStored(Metrics(cal: cal).periodProgress(r.series.days, period: window, target: 1, now: now).count,
                                 scale: r.outputScale)

        // A cap of 0 is quitting: the days since the last time count.
        if target == 0 {
            let since = daysSinceLastPositive(r.series, now)
            return GoalStatus(type: "limit", met: current <= 0, current: since, target: 0, unit: "days", direction: direction,
                              label: since.map { "\(jsNumberString($0)) days clean" } ?? "no logs yet")
        }

        let progress: Double? = target > 0 ? Self.clamp01(current / target) : current <= 0 ? 1 : 0
        return GoalStatus(type: "limit", met: current <= target, progress: progress, current: current, target: target,
                          unit: r.unit, direction: direction,
                          label: JSText.trim("\(r.figure(current)) / \(r.figure(target)) \(r.unit)"))
    }

    /// goals.js#daysSinceLastPositive: the days from the latest date that
    /// holds a value above zero to today, never below 0. nil when nothing
    /// above zero was ever logged; NaN when that date is no day (the JS
    /// subtracts an Invalid Date).
    ///
    /// Raw milliseconds over 86 400 000, rounded, as in the JS (04 §2.0.1).
    private func daysSinceLastPositive(_ series: Series, _ now: Date) -> Double? {
        var latest: String?
        for (day, number) in zip(series.days, series.numbers) where number > 0 {
            guard let date = day.date else { continue }
            if latest.map({ jsTextAfter(date, $0) }) ?? true { latest = date }
        }
        guard let latest else { return nil }
        guard let last = cal.parseLocal(day: latest) else { return .nan }
        let days = jsRound((JSTime.ms(cal.startOfDay(now)) - JSTime.ms(cal.startOfDay(last))) / JSTime.msPerDay)
        return jsMathMax(0, days)
    }

    // MARK: - The small readers

    /// goals.js#latestReading: the LAST entry's value as a real number (no
    /// search for an earlier one that has a value), or nil when there is no
    /// entry or its value is no finite number.
    private static func latestReading(_ series: Series, scale: Int) -> Double? {
        guard let last = series.numbers.last, last.isFinite else { return nil }
        return fromStored(last, scale: scale)
    }

    /// goals.js#clamp01: held to 0...1, nil for what is not finite.
    private static func clamp01(_ n: Double) -> Double? {
        // + 0: Math.max(0, -0) is 0, never -0.
        n.isFinite ? Swift.max(0, Swift.min(1, n)) + 0 : nil
    }

    /// goals.js#round as a label writes it: two decimals at most, `""` for
    /// none and for what is not finite.
    private static func round(_ n: Double?) -> String {
        guard let n, n.isFinite else { return "" }
        return jsNumberString(jsRound(n * 100) / 100)
    }

    /// `cadence.frequency || 'daily'` as `Metrics` takes a period. The JS
    /// compares it with `===`, so a frequency that is not a string is no
    /// period and counts by the day, as any unknown word does.
    private static func period(_ frequency: JSONValue?) -> String {
        guard jsTruthy(frequency) else { return "daily" }
        return frequency?.stringValue ?? ""
    }

    /// `PERIOD_LABEL[freq] || 'day'`. The JS looks the frequency up as a
    /// property key, so one that is not a string is read as its text.
    private static func periodWord(_ frequency: JSONValue?) -> String {
        guard jsTruthy(frequency) else { return "day" }
        return Metrics.periodLabel[jsString(frequency)] ?? "day"
    }

    /// `goal.direction || fallback`: the text to echo, and whether it is
    /// the exact string `increase`. Anything else behaves as a decrease.
    private static func direction(_ goal: JSONObject, default fallback: String) -> (text: String, increase: Bool) {
        let value = goal["direction"]
        guard jsTruthy(value) else { return (fallback, fallback == "increase") }
        return (jsString(value), value?.stringValue == "increase")
    }
}
