// The goal engine (docs/ios/port/04-utils-core.md §1.6, §2.6, §3.5; vectors
// §5.8; `src/utils/goals.js`): whether a tracker's goal is met, worked out
// from its records every time and never stored (R12). The same tracker and
// entries give the same status on any device, offline. Tracker badges, the
// board's goal lines, linked project steps and the pace (`GoalPace`) read it.
//
// THE SHAPE. `GoalStatus` is the JS `{ type, met, progress, current, target,
// min, max, unit, direction, label, indeterminate }`. `met` is nil for "no
// goal" and for anything unresolvable (no tracker, entries not loaded, a
// form's bound column gone, a form goal with no basis, an unknown type): never
// true for a tracker with no goal (04 §0 fact 4). `progress` and `met` can
// disagree (fact 5). The numbers are real (unscaled) and, for a measured
// tracker, in its base unit; only `label` reads in the viewer's units (fact
// 16, P8.1).
//
// THE SERIES. A number (or project, or unknown) tracker's entries are its
// series as given (the store's order). A time tracker reads seconds per
// local day, a list or a game its entries per day, a form a count of rows,
// one column's values or one total's (`Analytics`). Streaks read entries per
// day for everything but a number tracker. `Metrics` does the counting.
//
// RAW READS. The JS reads the goal's keys as they are, so this file reads
// `Goal.raw`: a key compares as a string only when it is one (`['sum'] !==
// 'sum'`), a figure goes through `Number(x) || 0` (`jsNumber`), and a value
// the shape echoes (`type`, `direction`, the series' `agg`) that isn't a
// string echoes as its `String()` (the Swift fields are strings). An entry's
// day and number are its `DayValue` (a string date, a JSON number), except
// `latestReading`, which reads `Number(value)` off the record as the JS does
// (`null` is 0, absent is no reading). Where the JS would throw a TypeError
// on a record no writer makes (`fields` that isn't an array, a null column),
// the column is simply not found.
//
// THE CLOCK. The JS defaults `now = new Date()`; here `now:` has no default
// (fact 15, C-31). Streaks, limits and a reach's current period read it.

import Foundation

/// A goal's derived status (R12). `type` is `"none"` or the goal's own
/// `type` (an unknown one echoed).
public struct GoalStatus: Sendable, Hashable {
    /// `"none"` or the goal's raw `type`.
    public var type: String
    /// nil: no goal, or unresolvable. Never true for `"none"`.
    public var met: Bool?
    /// 0…1, nil where there is none (a range with no reading, a limit of 0).
    public var progress: Double?
    /// Real numbers: the record's, base units for a measured tracker.
    public var current: Double?
    public var target: Double?
    public var min: Double?
    public var max: Double?
    public var unit: String
    /// The raw `direction` (a reach's or a limit's), its default filled in.
    public var direction: String?
    /// The figures in words; a measured goal's in the viewer's units.
    public var label: String?
    public var indeterminate: Bool
    /// Why a challenge stopped counting this tracker (C-153): only 06's
    /// `Challenge.progress` sets it, never this engine.
    public var stopped: ChallengeCountProblem?

    public init(type: String = "none", met: Bool? = nil, progress: Double? = nil, current: Double? = nil,
                target: Double? = nil, min: Double? = nil, max: Double? = nil, unit: String = "",
                direction: String? = nil, label: String? = nil, indeterminate: Bool = false,
                stopped: ChallengeCountProblem? = nil) {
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
        self.stopped = stopped
    }

    /// `shape({ type, indeterminate })`: the defaults with those two set.
    public static func shape(type: String = "none", indeterminate: Bool = false) -> GoalStatus {
        GoalStatus(type: type, indeterminate: indeterminate)
    }
}

/// A reach goal's figure day by day, as the engine reads it (P9.2, 04
/// §2.6.9), for `GoalPace.goalPlan`.
public struct GoalSeries: Sendable, Hashable {
    /// A day's total (`sum`) or its last reading (any other `agg`), real.
    public struct Day: Sendable, Hashable {
        public var date: String
        public var value: Double

        public init(date: String, value: Double) {
            self.date = date
            self.value = value
        }
    }

    /// `"sum"` (a count too), or the goal's raw aggregation, read as a
    /// latest reading (`"latest"` when absent).
    public var agg: String
    /// In date order, one per day.
    public var days: [Day]
    /// The scale the goal's own figures (`targetValue`, checkpoints) are
    /// stored at.
    public var targetScale: Int

    public init(agg: String, days: [Day], targetScale: Int) {
        self.agg = agg
        self.days = days
        self.targetScale = targetScale
    }
}

/// `goals.js` in one zone (`cal`), printing a measured goal's label for one
/// reader (`viewer`, C-138).
public struct GoalEngine: Sendable {
    public let cal: JSCalendar
    /// P8.1: only a measured goal's `label` reads it.
    public let viewer: UnitsViewer
    private let metrics: Metrics
    /// Reads a day key as V8 reads `${key}T00:00:00`, and a stored date's
    /// day (`stampDay`). It prints no words, so the locale is never read.
    private let dates: Dates

    public init(cal: JSCalendar, viewer: UnitsViewer) {
        self.cal = cal
        self.viewer = viewer
        self.metrics = Metrics(cal: cal)
        self.dates = Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_US_POSIX"), cal: cal))
    }

    // MARK: The entry point (2.6.2)

    /// `deriveGoalStatus(tracker, entries, { now })`. `entries == nil` means
    /// not loaded yet: indeterminate, never a false 100 %.
    public func deriveGoalStatus(_ tracker: TrackerRef?, entries: [EntryRef]?, now: Date) -> GoalStatus {
        guard let tracker else { return .shape(indeterminate: true) }
        let v = tracker.value
        // No goal, or one with no `type`: open. The latest reading is still
        // handy, but nothing is met.
        guard let goal = v["goal"]?.objectValue, !Units.isNullish(goal["type"]) else {
            let current = tracker.substrate == .number
                ? Self.latestReading(entries?.last.map { jsNumber($0.value["value"]) }, Scale.clamp(v["scale"]))
                : nil
            return GoalStatus(type: "none", current: current, unit: Self.orEmpty(v["unit"]))
        }
        let type = Self.text(goal["type"])
        guard let entries else { return .shape(type: type, indeterminate: true) }
        if Units.isString(goal["type"], "streak") { return deriveStreak(tracker, entries, goal, now: now) }

        // A reach, a range and a limit read one figure per item of a series.
        guard case .series(let series) = resolveSeries(tracker, entries, goal) else {
            return .shape(type: type, indeterminate: true)
        }
        // A measured goal's label reads in the viewer's units ("14.10 / 20
        // km"); every number in the shape and `unit` stay the record's.
        let holder = FigureHolder(tracker)
        let figure = FigureHelpers.goalFigureOpts(holder, goal: goal).map {
            Figure(holder: holder, opts: $0, viewer: viewer)
        }
        if Units.isString(goal["type"], "reach") {
            return deriveReach(goal, series, figure: figure, now: now, tracker: tracker)
        }
        if Units.isString(goal["type"], "range") { return deriveRange(goal, series, figure: figure) }
        if Units.isString(goal["type"], "limit") { return deriveLimit(goal, series, figure: figure, now: now) }
        // An unknown type is unresolvable, never complete.
        return .shape(type: type, indeterminate: true)
    }

    // MARK: Counting from the start (2.6.5, P9.3)

    /// `countFromDay(goal, agg, tracker)`: the day a total or a count counts
    /// from, a day key, or `""` when it counts everything (no goal, not a
    /// reach, `countFrom` not `'start'`, a latest reading, an average, or a
    /// total over a period, which its period windows). A nil `agg` reads the
    /// goal's own (`goal.aggregation || 'latest'`); a count's caller passes
    /// `"sum"`. The day is `startDate`'s, else the tracker's `createdAt` day.
    public func countFromDay(_ g: Goal?, agg: String? = nil, tracker: TrackerRef? = nil) -> String {
        guard let g else { return "" }
        let sums = agg.map { JSText.utf8Equal($0, "sum") } ?? Units.isString(g.raw["aggregation"], "sum")
        return countFrom(g.raw, sums: sums, tracker: tracker)
    }

    /// `countFromDay` with how the goal adds up already decided.
    private func countFrom(_ goal: JSONObject, sums: Bool, tracker: TrackerRef?) -> String {
        guard Units.isString(goal["type"], "reach"), Units.isString(goal["countFrom"], "start") else { return "" }
        guard sums, !Units.isString(goal["scope"], "current") else { return "" }
        // A goal saved with it carries its start; else the tracker's own day.
        let start = dates.stampDay(raw: goal["startDate"])
        return start.isEmpty ? dates.stampDay(raw: tracker?.value["createdAt"]) : start
    }

    // MARK: The series by day (2.6.9, P9.2)

    /// `goalSeriesDays(tracker, entries)`: the tracker's own goal.
    public func goalSeriesDays(_ tracker: TrackerRef?, entries: [EntryRef]?) -> GoalSeries? {
        goalSeriesDays(tracker, entries: entries, goal: tracker?.goal)
    }

    /// `goalSeriesDays(tracker, entries, goal)`: a reach's figure day by day,
    /// from the day it counts from; nil for another goal, entries not loaded,
    /// a form's column or total that is gone, or an average (which has no
    /// line). Within a day the series' own order decides the last reading.
    public func goalSeriesDays(_ tracker: TrackerRef?, entries: [EntryRef]?, goal: Goal?) -> GoalSeries? {
        guard let tracker, let goal = goal?.raw, Units.isString(goal["type"], "reach"), let entries else { return nil }
        guard case .series(let s) = resolveSeries(tracker, entries, goal) else { return nil }
        let agg = Aggregation(goal["aggregation"], counts: s.basisCount)
        if agg.isMean { return nil }
        let from = countFrom(goal, sums: agg.isSum, tracker: tracker)
        let kept = s.list.filter { e in
            guard let date = e.date, !date.isEmpty else { return false }
            return from.isEmpty || !Analytics.precedes(date, from)
        }
        var byDay = OrderedTally<Double>()
        for e in kept.stableSorted(by: { Analytics.keyOrder($0.date!, $1.date!) < 0 }) {
            let v = fromStored(Analytics.numberOr0(e.value), scale: s.outputScale)
            // `(byDay.get(d) || 0) + v`: a NaN total starts again from 0.
            byDay.update(e.date!) { agg.isSum ? Analytics.numberOr0($0) + v : v }
        }
        return GoalSeries(agg: agg.text, days: byDay.items.map { GoalSeries.Day(date: $0.key, value: $0.value) },
                          targetScale: s.targetScale)
    }

    // MARK: Resolving the series (2.6.3)

    /// A series and the scales that make its figures real.
    private struct Series {
        var list: [DayValue]
        /// `Number(last.value.value)` of the series' last item, as
        /// `latestReading` reads it; nil with no items.
        var last: Double?
        var outputScale: Int
        var targetScale: Int
        var unit: String
        /// `fmt: formatDuration`: seconds print as a duration.
        var durations = false
        /// Every goal on it counts (a list, a game, a form's rows).
        var basisCount = false

        /// `disp = series.fmt || round`: a figure in a plain label.
        func disp(_ n: Double) -> String {
            durations ? DurationText.formatDuration(n) : GoalEngine.round(n)
        }
    }

    private enum Resolved {
        case series(Series)
        /// A form's bound column or total is gone.
        case missing
        /// A form goal with no basis it can read (`value`, or none).
        case invalid
    }

    private func resolveSeries(_ tracker: TrackerRef, _ entries: [EntryRef], _ goal: JSONObject) -> Resolved {
        let v = tracker.value
        func projected(_ list: [DayValue], outputScale: Int = 0, targetScale: Int = 0, unit: String = "",
                       durations: Bool = false, basisCount: Bool = false) -> Resolved {
            .series(Series(list: list, last: list.last.map { $0.value ?? .nan }, outputScale: outputScale,
                           targetScale: targetScale, unit: unit, durations: durations, basisCount: basisCount))
        }
        switch tracker.substrate {
        case .time?:
            // Summed seconds per local day, whole seconds; a target is seconds too.
            return projected(Analytics.dailyDurationTotals(entries), durations: true)
        case .list?:
            // A note has no figure but 1: a list goal counts.
            return projected(Analytics.dailyItemCounts(entries), unit: "items", basisCount: true)
        case .game?:
            // v1: matches played per day.
            return projected(Analytics.dailyItemCounts(entries), unit: "games", basisCount: true)
        case .dataset?:
            let basis = goal["basis"]
            if Units.isString(basis, "count") {
                return projected(Analytics.dailyItemCounts(entries), unit: "rows", basisCount: true)
            }
            if Units.isString(basis, "field") {
                // A key that isn't a string names no column (a JS `undefined`
                // key would match a column with none, which no writer makes).
                guard case .string(let key)? = goal["key"],
                      let f = Self.findByKey(v["fields"], goal["key"])?.objectValue else { return .missing }
                let scale = Scale.clamp(f["scale"])
                return projected(Analytics.fieldSeries(entries, fieldKey: key, scale: scale), targetScale: scale,
                                 unit: Self.orEmpty(f["unit"]))
            }
            if Units.isString(basis, "rollup") {
                guard let r = Self.findByKey(v["rollups"], goal["key"]) else { return .missing }
                var fieldScales: [String: Int] = [:]
                if case .array(let fields)? = v["fields"] {
                    for f in fields where f != .null {
                        // `fieldScales[f.key] = f.scale || 0`: the key as a property name.
                        fieldScales[jsString(f.objectValue?["key"])] = Scale.clamp(f.objectValue?["scale"])
                    }
                }
                // Over real column values: a real total (scale 0).
                let rollup = RollupDef(raw: r.objectValue ?? [:])
                return projected(Analytics.rollupSeries(entries, rollup: rollup, fieldScales: fieldScales))
            }
            return .invalid
        case .number?, .project?, nil:
            // The entries as given (the store's order), at the tracker's scale.
            let scale = Scale.clamp(v["scale"])
            return .series(Series(list: entries.map(\.dayValue), last: entries.last.map { jsNumber($0.value["value"]) },
                                  outputScale: scale, targetScale: scale, unit: Self.orEmpty(v["unit"])))
        }
    }

    /// `(list || []).find((x) => x.key === key)` over a record's columns or
    /// totals: an item that isn't an object has no `key`; a null one, where
    /// the JS throws, is skipped, as is a list that isn't an array.
    private static func findByKey(_ list: JSONValue?, _ key: JSONValue?) -> JSONValue? {
        guard case .array(let items)? = list else { return nil }
        return items.first { $0 != .null && Units.jsSame($0.objectValue?["key"], key) }
    }

    // MARK: Streak (2.6.4)

    private func deriveStreak(_ tracker: TrackerRef, _ entries: [EntryRef], _ goal: JSONObject,
                              now: Date) -> GoalStatus {
        // A number tracker's entries are its counts; everything else counts
        // entries per day ("logged one that day"), so a time streak counts
        // sessions, not seconds.
        let series = tracker.substrate == .number ? entries.map(\.dayValue) : Analytics.dailyItemCounts(entries)
        let cadence = goal["cadence"]?.objectValue ?? [:]
        let freq = Frequency(cadence["frequency"])
        let times = Self.timesPerPeriod(cadence["timesPerPeriod"])
        let target = times >= 0x1p63 ? Int.max : Int(times)
        let unitWord = freq.word
        let streak = metrics.habitStreak(series, period: freq.period, target: target, now: now)
        let rate = Self.orZero(jsNumber(cadence["rate"]).rounded(.down))

        if rate > 0 {
            // A forgiving streak: at least `rate` % of the logged periods met.
            let done = metrics.successCount(series, period: freq.period, target: target)
            let total = metrics.loggedPeriodCount(series, period: freq.period)
            let pct = total > 0 ? jsRound(Double(done) / Double(total) * 100) : 0
            return GoalStatus(type: "streak", met: pct >= rate, progress: Self.clamp01(pct / rate), current: pct,
                              target: rate, unit: "%",
                              label: "\(jsNumberString(pct))% of \(unitWord)s (goal \(jsNumberString(rate))%)")
        }
        let count = metrics.periodProgress(series, period: freq.period, target: target, now: now).count
        return GoalStatus(type: "streak", met: count >= times, progress: Self.clamp01(count / times),
                          current: Double(streak), label: "\(streak) \(unitWord) streak")
    }

    /// `Math.max(1, Math.floor(Number(t)) || 1)`: a whole count of at least
    /// 1, `Infinity` included (no count meets it). The metrics take it as an
    /// `Int`, `Int.max` past it.
    private static func timesPerPeriod(_ raw: JSONValue?) -> Double {
        Swift.max(1, orOne(jsNumber(raw).rounded(.down)))
    }

    // MARK: Reach (2.6.5)

    private func deriveReach(_ goal: JSONObject, _ s: Series, figure: Figure?, now: Date,
                             tracker: TrackerRef) -> GoalStatus {
        let agg = Aggregation(goal["aggregation"], counts: s.basisCount)
        let startScaled = Analytics.numberOr0(goal["startValue"])
        // A period narrows a total or an average to the current one; a
        // latest reading is one reading, so a window changes nothing. A total
        // or a count counting from its start counts from that day.
        let from = countFrom(goal, sums: agg.isSum, tracker: tracker)
        let windowed = from.isEmpty ? s.list : s.list.filter { !Analytics.precedes($0.date ?? "", from) }
        let scoped = jsTruthy(goal["scope"]) && !agg.isLatest
            ? metrics.entriesInScope(windowed, period: goal["period"]?.stringValue, scope: goal["scope"]?.stringValue,
                                     rollingWindowDays: jsNumber(goal["rollingWindowDays"]), now: now)
            : windowed
        let raw = agg.isMean
            ? Metrics.meanScaled(scoped)
            : Metrics.targetCurrentScaled(scoped, aggregation: agg.isSum ? "sum" : "latest", startValueScaled: startScaled)
        let current = fromStored(raw, scale: s.outputScale)
        let target = fromStored(Analytics.numberOr0(goal["targetValue"]), scale: s.targetScale)
        let start = fromStored(startScaled, scale: s.targetScale)
        let direction = Direction(goal["direction"], default: "increase")
        let met = direction.increases ? current >= target : current <= target
        let label: String
        if let figure {
            label = "\(figure(current, FigureOpts(bare: true))) / \(figure(target, FigureOpts(trim: true)))"
        } else {
            label = JSText.trim("\(s.disp(current)) / \(s.disp(target)) \(s.unit)")
        }
        return GoalStatus(type: "reach", met: met,
                          progress: Self.clamp01(Self.targetFraction(current, start, target, increases: direction.increases)),
                          current: current, target: target, unit: s.unit, direction: direction.text, label: label)
    }

    /// `targetFraction`: the way from `start` to `target`, 0…∞ (the caller
    /// clamps). Anything but `'increase'` comes down; with no start that is
    /// from 0, so 71.8 against 70 reads 1.0257 (fact 5).
    private static func targetFraction(_ current: Double, _ start: Double, _ target: Double,
                                       increases: Bool) -> Double {
        let denom = increases ? target - start : start - target
        let numer = increases ? current - start : start - current
        // `!denom`: 0 or NaN.
        if denom == 0 || denom.isNaN { return current == target ? 1 : 0 }
        return numer / denom
    }

    // MARK: Range (2.6.6)

    private func deriveRange(_ goal: JSONObject, _ s: Series, figure: Figure?) -> GoalStatus {
        let current = Self.latestReading(s.last, s.outputScale)
        let min = Units.isNullish(goal["min"]) ? nil : fromStored(jsNumber(goal["min"]), scale: s.targetScale)
        let max = Units.isNullish(goal["max"]) ? nil : fromStored(jsNumber(goal["max"]), scale: s.targetScale)
        var met = false
        if let current {
            met = (min.map { current >= $0 } ?? true) && (max.map { current <= $0 } ?? true)
        }
        let label: String
        if let figure {
            let bounds = FigureOpts(trim: true, bare: true)
            label = JSText.trim("\(figure(current)) (\(figure(min, bounds))\u{2013}\(figure(max, bounds)))")
        } else {
            label = JSText.trim("\(Self.round(current)) \(s.unit) (\(Self.round(min))\u{2013}\(Self.round(max)))")
        }
        return GoalStatus(type: "range", met: current == nil ? nil : met,
                          progress: current == nil ? nil : (met ? 1 : 0), current: current, min: min, max: max,
                          unit: s.unit, label: label, indeterminate: current == nil)
    }

    // MARK: Limit (2.6.7)

    private func deriveLimit(_ goal: JSONObject, _ s: Series, figure: Figure?, now: Date) -> GoalStatus {
        let cadence = goal["cadence"]?.objectValue ?? [:]
        let window = Frequency(cadence["frequency"]).period
        let target = fromStored(Analytics.numberOr0(goal["targetValue"]), scale: s.targetScale)
        let direction = Direction(goal["direction"], default: "decrease")
        // Only the positive values of the current period count.
        let count = metrics.periodProgress(s.list, period: window, target: 1, now: now).count
        let current = fromStored(count, scale: s.outputScale)

        // A cap of 0 is a quit: the days since the last positive value.
        if target == 0 {
            let since = daysSinceLastPositive(s.list, now: now)
            return GoalStatus(type: "limit", met: current <= 0, progress: nil, current: since, target: 0,
                              unit: "days", direction: direction.text,
                              label: since.map { "\(jsNumberString($0)) days clean" } ?? "no logs yet")
        }
        let met = current <= target
        let progress = target > 0 ? Self.clamp01(current / target) : (current <= 0 ? 1 : 0)
        let label: String
        if let figure {
            label = "\(figure(current, FigureOpts(bare: true))) / \(figure(target, FigureOpts(trim: true)))"
        } else {
            label = JSText.trim("\(s.disp(current)) / \(s.disp(target)) \(s.unit)")
        }
        return GoalStatus(type: "limit", met: met, progress: progress, current: current, target: target,
                          unit: s.unit, direction: direction.text, label: label)
    }

    /// `daysSinceLastPositive(series, now)`: whole days from the latest day
    /// with a positive value (the greatest key, compared as JS compares
    /// strings) to `now`'s, at least 0; nil when none was ever positive. A
    /// latest key no date parse takes gives NaN, as `Math.max(0, NaN)` does.
    private func daysSinceLastPositive(_ series: [DayValue], now: Date) -> Double? {
        var latest: String?
        for e in series where Analytics.numberOr0(e.value) > 0 {
            guard let d = e.date else { continue }
            if latest.map({ Analytics.precedes($0, d) }) ?? true { latest = d }
        }
        guard let latest else { return nil }
        guard let day = dates.parseDayKey(latest) else { return .nan }
        let ms = JSEpoch.ms(cal.startOfDay(now)) - JSEpoch.ms(cal.startOfDay(day))
        let days = jsRound(Double(ms) / Double(JSEpoch.msPerDay))
        // `Math.max(0, -0)` is +0.
        return days > 0 ? days : 0
    }

    // MARK: JS values

    /// `clamp01(n)`: 0…1, nil when not finite. `Math.max(0, -0)` is +0,
    /// where `Swift.max(0, -0)` keeps the -0: a decrease already at its
    /// target from a start of 0 (`0 / -3.6`) reads +0, as in the JS.
    private static func clamp01(_ n: Double) -> Double? {
        guard n.isFinite else { return nil }
        let c = Swift.max(0, Swift.min(1, n))
        return c == 0 ? 0 : c
    }

    /// `latestReading`: the series' last item read as a real number, nil
    /// when there is none or it isn't a finite number (no search back for
    /// an earlier one).
    private static func latestReading(_ last: Double?, _ scale: Int) -> Double? {
        guard let last, last.isFinite else { return nil }
        return fromStored(last, scale: scale)
    }

    /// `round(n)` as a template prints it: `""` for nil or not finite, else
    /// `Math.round(n * 100) / 100`.
    private static func round(_ n: Double?) -> String {
        guard let n, n.isFinite else { return "" }
        return jsNumberString(jsRound(n * 100) / 100)
    }

    /// `x || 0` on a number: NaN and -0 are 0.
    private static func orZero(_ x: Double) -> Double {
        x.isNaN || x == 0 ? 0 : x
    }

    /// `x || 1` on a number.
    private static func orOne(_ x: Double) -> Double {
        x.isNaN || x == 0 ? 1 : x
    }

    /// `x || ''` as a template prints it: a truthy value's `String()`.
    private static func orEmpty(_ v: JSONValue?) -> String {
        Analytics.truthyString(v) ?? ""
    }

    /// A raw value the shape echoes: a string as it is, anything else its
    /// `String()` (the JS echoes the value itself).
    private static func text(_ v: JSONValue?) -> String {
        v?.stringValue ?? jsString(v)
    }

    /// `goal.aggregation || 'latest'`, or `'sum'` for a count. Only a string
    /// names an aggregation: any other value reads as a latest reading.
    private struct Aggregation {
        var isSum: Bool
        var isMean: Bool
        /// Exactly `'latest'` (the default included): a window changes nothing.
        var isLatest: Bool
        /// What the series echoes.
        var text: String

        init(_ raw: JSONValue?, counts: Bool) {
            if counts {
                (isSum, isMean, isLatest, text) = (true, false, false, "sum")
            } else if !jsTruthy(raw) {
                (isSum, isMean, isLatest, text) = (false, false, true, "latest")
            } else {
                isSum = Units.isString(raw, "sum")
                isMean = Units.isString(raw, "mean")
                isLatest = Units.isString(raw, "latest")
                text = GoalEngine.text(raw)
            }
        }
    }

    /// `goal.direction || <default>`: anything but `'increase'` comes down.
    private struct Direction {
        var increases: Bool
        var text: String

        init(_ raw: JSONValue?, default fallback: String) {
            text = jsTruthy(raw) ? GoalEngine.text(raw) : fallback
            increases = jsTruthy(raw) ? Units.isString(raw, "increase") : fallback == "increase"
        }
    }

    /// `cadence.frequency || 'daily'`: the period the metrics walk, and the
    /// key `PERIOD_LABEL` reads. The JS compares the value with the period
    /// names, so one that isn't a string walks days; the table reads its
    /// `String()` (own keys only, C-179).
    private struct Frequency {
        var period: String
        var word: String

        init(_ raw: JSONValue?) {
            if !jsTruthy(raw) {
                period = "daily"
            } else {
                // `""` is no period: `Metrics` walks days.
                period = raw?.stringValue ?? ""
            }
            let key = jsTruthy(raw) ? jsString(raw) : "daily"
            word = Metrics.periodLabel.first { JSText.utf8Equal($0.key, key) }?.value ?? "day"
        }
    }

    /// The figures adapter over a measured goal: `(n, x) =>
    /// measuredFigure(tracker, n, { ...o, ...x })`. nil prints `""`.
    private struct Figure {
        let holder: FigureHolder
        let opts: FigureOpts
        let viewer: UnitsViewer

        func callAsFunction(_ n: Double?, _ x: FigureOpts = FigureOpts()) -> String {
            Figures.measuredFigure(holder, n.map(JSONValue.double), opts.merged(with: x), viewer: viewer) ?? ""
        }
    }
}
