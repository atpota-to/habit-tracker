import Foundation

// utils/metrics.js (04 §1.9, §2.7): what a tracker's entries add up to, by
// day and by period. Entries come in as `DayValue`s (`{ value: { date, value } }`
// in the JS), with stored numbers at the tracker's scale.
//
// Every sum, mean and comparison is made in `Double`, in the JS's order, so
// a count that outgrows an `Int` is a large number and never a trap.
//
// Where the JS reads the real clock (`forgivingStreak`, `lastNPeriods`,
// `lastNDays`, `heatmapDays`, `todayState`, `todayValueScaled`), the moment
// is a `now:` with no default (00 C-31).
//
// A date that is no day (`new Date('junk' + 'T00:00:00')` is an Invalid
// Date) has the period key `NaN-NaN-NaN` here, as it has in JS, so such
// entries still count as one logged period. What reads a day key reads it
// as `JSCalendar.parseLocal(day:)` does: exactly `YYYY-MM-DD` (01 §3.6).

/// One period's tally, as `periodData` keeps it.
public struct PeriodTally: Sendable, Hashable {
    /// The completions logged in the period: every value above zero, added
    /// up (a day of 2 counts 2).
    public var count: Double
    /// Whether the period holds any entry at all, a logged 0 included.
    public var logged: Bool

    public init(count: Double, logged: Bool) {
        self.count = count
        self.logged = logged
    }
}

/// How a period stands against its target: met, some progress, logged with
/// none, or not logged.
///
/// `PeriodState.none` is a case. Compared with an Optional, `.none` means
/// "no value": spell the type (00 §6.4 pitfall 2).
public enum PeriodState: String, Sendable, CaseIterable {
    case hit, partial, miss, none
}

/// The period `now` is in, against its target.
public struct PeriodProgress: Sendable, Hashable {
    public var count: Double
    public var target: Int
    public var met: Bool

    public init(count: Double, target: Int, met: Bool) {
        self.count = count
        self.target = target
        self.met = met
    }
}

/// What `forgivingStreak` answers.
public struct ForgivingStreak: Sendable, Hashable {
    /// The run of logged periods, newest first, over which the share of met
    /// ones never fell below `target`.
    public var streak: Int
    /// Met periods over logged periods, 0...1 (0 with nothing logged).
    public var rate: Double
    /// The rate asked for, 0...1.
    public var target: Double
    public var met: Bool
    /// Met periods.
    public var hits: Int
    /// Logged periods.
    public var total: Int

    public init(streak: Int, rate: Double, target: Double, met: Bool, hits: Int, total: Int) {
        self.streak = streak
        self.rate = rate
        self.target = target
        self.met = met
        self.hits = hits
        self.total = total
    }
}

/// utils/metrics.js in one time zone.
///
/// A period is named by the raw cadence frequency: `daily`, `weekly`,
/// `monthly`, `yearly`. Any other string counts by the day, as in the JS
/// (`periodStart` falls through).
public struct Metrics: Sendable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// `PERIOD_LABEL`.
    public static let periodLabel: [String: String] = ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"]
    /// `PERIOD_THIS`.
    public static let periodThis: [String: String] = [
        "daily": "today", "weekly": "this week", "monthly": "this month", "yearly": "this year",
    ]
    /// `STREAK_MILESTONES`.
    public static let streakMilestones = [3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000]

    // MARK: - A tracker's cadence

    /// `habitPeriod`: `goal.cadence.frequency`, or `daily`. The goal's type
    /// is not looked at. A frequency that is not a string and is truthy is
    /// given as JS writes it (`5`), which is no period, so it counts by the
    /// day.
    public static func habitPeriod(_ t: TrackerRef) -> String {
        let frequency = cadence(of: t)?["frequency"]
        return jsTruthy(frequency) ? jsString(frequency) : "daily"
    }

    /// `habitTarget`: `floor(Number(goal.cadence.timesPerPeriod))` when that
    /// is 1 or more, else 1. A number past `Int` (the JS can answer 1e30, or
    /// Infinity) is `Int.max`.
    public static func habitTarget(_ t: TrackerRef) -> Int {
        let times = jsNumber(cadence(of: t)?["timesPerPeriod"]).rounded(.down)
        guard times >= 1 else { return 1 }                      // NaN included
        return jsInt(saturating: times)
    }

    /// `habitRate`: `goal.cadence.rate` held to 0...100, and 0 when there is
    /// none or it is not a finite number.
    public static func habitRate(_ t: TrackerRef) -> Double {
        let rate = jsNumber(cadence(of: t)?["rate"])
        // + 0: Math.max(0, -0) is 0, never -0.
        return rate.isFinite ? max(0, min(100, rate)) + 0 : 0
    }

    /// `habitMultiPerDay`: a daily cadence that asks for more than one.
    public static func habitMultiPerDay(_ t: TrackerRef) -> Bool {
        habitPeriod(t) == "daily" && habitTarget(t) > 1
    }

    /// `habitPerDayMax`: the target for a daily cadence, else 0 (no cap).
    public static func habitPerDayMax(_ t: TrackerRef) -> Int {
        habitPeriod(t) == "daily" ? habitTarget(t) : 0
    }

    /// JS `tracker?.value?.goal?.cadence`, when both are objects.
    private static func cadence(of t: TrackerRef) -> JSONObject? {
        t.value["goal"]?.objectValue?["cadence"]?.objectValue
    }

    // MARK: - Periods

    /// `periodKey`: the local day key of the first day of the period `d` is
    /// in: the day itself, its Monday, the 1st of its month or 1 January.
    public func periodKey(_ d: Date, _ period: String) -> String {
        switch period {
        case "weekly", "monthly", "yearly": cal.dayKey(periodStart(d, period))
        // startOfDay never leaves the day, so its key is the day's own.
        default: cal.dayKey(d)
        }
    }

    /// `periodStart`. The 1st of a month and 1 January are built as
    /// `new Date(y, m, 1)`, so a year from 0 to 99 lands in 19xx, as in JS.
    private func periodStart(_ d: Date, _ period: String) -> Date {
        let start = cal.startOfDay(d)
        switch period {
        case "weekly":
            return cal.startOfWeek(start)
        case "monthly":
            let p = cal.parts(of: start)
            return cal.make(p.year, p.month0, 1)
        case "yearly":
            return cal.make(cal.parts(of: start).year, 0, 1)
        default:
            return start
        }
    }

    /// `prevPeriodStart`: the start of the period before the one `d` is in.
    private func prevPeriodStart(_ d: Date, _ period: String) -> Date {
        let start = periodStart(d, period)
        switch period {
        case "weekly": return cal.addingDays(-7, to: start)
        case "monthly": return cal.addingMonths(-1, to: start)
        case "yearly": return cal.addingYears(-1, to: start)
        default: return cal.addingDays(-1, to: start)
        }
    }

    /// One step of a streak's walk: the start of the period before the one
    /// `d` is in, with its key, or nil when that is the period `key` names
    /// again, so the walk cannot move (the zone skipped the day before, and
    /// the JS steps onto the same day for ever).
    ///
    /// The keys are compared and not the moments: a walk starts at `now`,
    /// which is no midnight, so its first step back onto the same day is a
    /// different moment.
    private func stepBack(from d: Date, key: String, _ period: String) -> (Date, String)? {
        let previous = prevPeriodStart(d, period)
        let previousKey = periodKey(previous, period)
        return previousKey == key ? nil : (previous, previousKey)
    }

    /// `` periodKey(new Date(`${date}T00:00:00`), period) ``: the period an
    /// entry's `date` falls in. `NaN-NaN-NaN` for a date that is no day.
    func periodKey(ofDay date: String, _ period: String) -> String {
        guard let day = cal.parseLocal(day: date) else { return JSCalendar.invalidDayKey }
        return periodKey(day, period)
    }

    /// `periodData`: each period's tally, by period key. An entry with no
    /// date is left out. Any entry makes its period logged; only a value
    /// above zero adds to the count.
    public func periodData(_ e: [DayValue], period: String = "daily") -> [String: PeriodTally] {
        var map: [String: PeriodTally] = [:]
        for entry in e {
            guard let date = entry.date else { continue }
            let value = jsNumberOrZero(entry.value)
            map[periodKey(ofDay: date, period), default: PeriodTally(count: 0, logged: false)].add(value)
        }
        return map
    }

    /// `periodStateOf`.
    private static func state(of tally: PeriodTally?, target: Int) -> PeriodState {
        guard let tally, tally.logged else { return .none }
        if tally.count >= Double(target) { return .hit }
        return tally.count > 0 ? .partial : .miss
    }

    // MARK: - Streaks

    /// `habitStreak`: the run of met periods ending now. The period `now` is
    /// in never breaks the run: when it is not met yet, the count starts at
    /// the one before.
    ///
    /// Two things the JS never returns for, and this does. A target below 1
    /// (every period, logged or not, then counts as met): every caller
    /// passes 1 or more, and here a smaller target counts as 1. And a walk
    /// that reaches a day whose yesterday the zone skipped (Pacific/Apia had
    /// no 30 December 2011, so the day before the 31st is the 31st again):
    /// here the run ends with that day, which is counted once whatever the
    /// hour `now` is.
    public func habitStreak(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> Int {
        let map = periodData(e, period: period)
        let need = Double(max(target, 1))
        func met(_ key: String) -> Bool { (map[key]?.count ?? 0) >= need }

        var d = now
        var key = periodKey(d, period)
        if !met(key) {
            d = prevPeriodStart(d, period)
            key = periodKey(d, period)
        }
        var streak = 0
        // The run cannot be longer than the periods there are.
        while met(key), streak < map.count {
            streak += 1
            guard let step = stepBack(from: d, key: key, period) else { break }
            (d, key) = step
        }
        return streak
    }

    /// `successCount`: the periods that met the target.
    public func successCount(_ e: [DayValue], period: String = "daily", target: Int = 1) -> Int {
        let need = Double(target)
        return periodData(e, period: period).values.count { $0.count >= need }
    }

    /// `loggedPeriodCount`: the periods that hold any entry.
    public func loggedPeriodCount(_ e: [DayValue], period: String = "daily") -> Int {
        periodData(e, period: period).count
    }

    /// `forgivingStreak`: a streak that holds while the share of met periods
    /// stays at or above `ratePct` percent. With 100 it is the strict one.
    /// The goal engine has its own rate branch and does not call this; it is
    /// kept for parity. As `habitStreak`, the walk ends at a day whose
    /// yesterday the zone skipped, where the JS never returns.
    public func forgivingStreak(_ e: [DayValue], period: String = "daily", target: Int = 1, ratePct: Double = 100,
                                now: Date) -> ForgivingStreak {
        let map = periodData(e, period: period)
        let need = Double(target)
        let total = map.count
        let hits = map.values.count { $0.count >= need }
        let rate = total > 0 ? Double(hits) / Double(total) : 0
        let threshold = max(0, min(100, jsNumberOrZero(ratePct))) / 100
        func met(_ key: String) -> Bool { (map[key]?.count ?? 0) >= need }

        var d = now
        var key = periodKey(d, period)
        if !met(key) {
            d = prevPeriodStart(d, period)
            key = periodKey(d, period)
        }
        var seen = 0
        var good = 0
        var streak = 0
        // Logged periods in a row; one with no entry at all ends the walk.
        while map[key] != nil, seen < total {
            seen += 1
            if met(key) { good += 1 }
            guard Double(good) / Double(seen) >= threshold else { break }
            streak = seen
            guard let step = stepBack(from: d, key: key, period) else { break }
            (d, key) = step
        }
        return ForgivingStreak(streak: streak, rate: rate, target: threshold, met: total > 0 && rate >= threshold,
                               hits: hits, total: total)
    }

    /// `periodProgress`: the period `now` is in, against `target`.
    public func periodProgress(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> PeriodProgress {
        let count = periodData(e, period: period)[periodKey(now, period)]?.count ?? 0
        return PeriodProgress(count: count, target: target, met: count >= Double(target))
    }

    /// `lastNPeriods`: the last `n` periods, oldest first; the last one is
    /// the period `now` is in.
    public func lastNPeriods(_ e: [DayValue], period: String = "daily", n: Int = 7, target: Int = 1, now: Date)
        -> [(key: String, state: PeriodState, count: Double, target: Int, current: Bool)] {
        guard n > 0 else { return [] }
        let map = periodData(e, period: period)
        var keys: [String] = []
        var d = periodStart(now, period)
        for _ in 0..<n {
            keys.append(cal.dayKey(d))
            d = prevPeriodStart(d, period)
        }
        keys.reverse()
        return keys.enumerated().map { index, key in
            (key: key, state: Self.state(of: map[key], target: target), count: map[key]?.count ?? 0, target: target,
             current: index == n - 1)
        }
    }

    /// `lastNDays`: the last `n` days, oldest first, today last. A value of
    /// 1 or more is a hit, a 0 a miss, and anything else (no entry, an entry
    /// with no value, a value between the two or below 0) is none.
    public func lastNDays(_ e: [DayValue], n: Int = 7, now: Date) -> [(date: String, state: PeriodState, today: Bool)] {
        guard n > 0 else { return [] }
        let map = valuesByDate(e)
        return (0..<n).reversed().map { back in
            let key = cal.dayKey(cal.addingDays(-back, to: now))
            let state: PeriodState
            if let value = map[key] ?? nil {
                state = value >= 1 ? .hit : value == 0 ? .miss : .none
            } else {
                state = .none
            }
            return (date: key, state: state, today: back == 0)
        }
    }

    /// `heatmapDays`: `lastNDays` over `weeks` weeks.
    public func heatmapDays(_ e: [DayValue], weeks: Int = 14, now: Date) -> [(date: String, state: PeriodState, today: Bool)] {
        let days = weeks.multipliedReportingOverflow(by: 7)
        return lastNDays(e, n: days.overflow ? (weeks < 0 ? 0 : .max) : days.partialValue, now: now)
    }

    /// `todayState`: the state of the period `now` is in. For a daily
    /// cadence that is today; for the others the whole week, month or year.
    public func todayState(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> PeriodState {
        Self.state(of: periodData(e, period: period)[periodKey(now, period)], target: target)
    }

    // MARK: - Values

    /// `valuesByDate`: each date's value, a later entry winning. An entry
    /// with no date is left out; one with a date and no value is there as
    /// nil.
    public func valuesByDate(_ e: [DayValue]) -> [String: Double?] {
        var map: [String: Double?] = [:]
        for entry in e {
            if let date = entry.date { map.updateValue(entry.value, forKey: date) }
        }
        return map
    }

    /// `targetCurrentScaled`: every value added up for `sum`; otherwise the
    /// last entry's value, or `startValueScaled` with no entries.
    public static func targetCurrentScaled(_ e: [DayValue], aggregation: String?, startValueScaled: Double = 0) -> Double {
        if aggregation == "sum" { return e.reduce(0) { $0 + jsNumberOrZero($1.value) } }
        return e.last.map { jsNumberOrZero($0.value) } ?? startValueScaled
    }

    /// `meanScaled`: the mean of every entry's value, 0 with no entries.
    public static func meanScaled(_ e: [DayValue]) -> Double {
        guard !e.isEmpty else { return 0 }
        return e.reduce(0) { $0 + jsNumberOrZero($1.value) } / Double(e.count)
    }

    /// `recentValues`: `entries.slice(-n)`, each entry's value or 0. As in
    /// JS, `n` of 0 gives every entry (`slice(-0)`), and a negative `n`
    /// drops that many from the front.
    public static func recentValues(_ e: [DayValue], n: Int = 14) -> [Double] {
        let from = n > 0 ? max(e.count - n, 0) : min(n == .min ? .max : -n, e.count)
        return e[from...].map { jsNumberOrZero($0.value) }
    }

    /// `todayValueScaled`: the value logged on the day `now` is in. `.none`
    /// when the day has no entry, `.some(nil)` when its entry has no value.
    public func todayValueScaled(_ e: [DayValue], now: Date) -> Double?? {
        valuesByDate(e)[cal.dayKey(now)]
    }

    /// `goalReached`: whether a reach goal with a target is met by all of
    /// the tracker's entries (no scope). Both sides are stored numbers at
    /// the tracker's scale. False for any other goal, and for none.
    public static func goalReached(_ t: TrackerRef, _ e: [DayValue]) -> Bool {
        guard let goal = t.value["goal"]?.objectValue, goal["type"]?.stringValue == "reach",
              let target = goal["targetValue"], !target.isNull
        else { return false }
        let aggregation = goal["aggregation"]?.stringValue
        let current: JSONValue
        if aggregation == "mean" {
            current = .double(meanScaled(e))
        } else if aggregation == "sum" || !e.isEmpty {
            current = .double(targetCurrentScaled(e, aggregation: aggregation))
        } else {
            // `goal.startValue || 0`, as the record holds it.
            current = jsTruthy(goal["startValue"]) ? goal["startValue"] ?? 0 : 0
        }
        let order = jsOrder(current, target)
        return goal["direction"]?.stringValue == "decrease" ? order.atMost : order.atLeast
    }

    /// `allTimeMaxScaled`: the largest value logged, and never below 0.
    public static func allTimeMaxScaled(_ e: [DayValue]) -> Double {
        var top = 0.0
        for entry in e {
            let value = jsNumberOrZero(entry.value)
            if value > top { top = value }
        }
        return top
    }

    /// `streakMilestone`: the streak when it is one of `streakMilestones`,
    /// else 0.
    public static func streakMilestone(_ streak: Int) -> Int {
        streakMilestones.contains(streak) ? streak : 0
    }

    // MARK: - Scope

    /// `entriesInScope`: the entries of the window `now` is in, for a goal
    /// with `scope: 'current'`: today (`day`), this week from Monday
    /// (`week`), this month (`month`), or the last `rollingWindowDays` days
    /// (`rolling`, 7 when there is none). Every entry for any other scope
    /// or period.
    ///
    /// The window has a start and no end: an entry dated after `now` still
    /// counts. Dates are compared as text, so an entry with no date reads
    /// `undefined` and is kept. A window too long to have a start (JS: an
    /// Invalid Date) keeps only entries whose date sorts after `NaN-NaN-NaN`.
    public func entriesInScope(_ e: [DayValue], period: String?, scope: String?, rollingWindowDays: Double?, now: Date)
        -> [DayValue] {
        guard scope == "current" else { return e }
        let start: Date?
        switch period {
        case "day":
            start = cal.startOfDay(now)
        case "week":
            start = cal.startOfWeek(now)
        case "month":
            let p = cal.parts(of: now)
            start = cal.make(p.year, p.month0, 1)
        case "rolling":
            // start.setDate(start.getDate() - (Number(rollingWindowDays) || 7) + 1)
            let window = jsNumberOrZero(rollingWindowDays)
            start = cal.settingDayOrInvalid(of: cal.startOfDay(now)) { $0 - (window == 0 ? 7 : window) + 1 }
        default:
            return e
        }
        let startKey = cal.dayKeyOrInvalid(start)
        return e.filter { jsTextAtLeast($0.date ?? "undefined", startKey) }
    }
}

private extension PeriodTally {
    /// One more entry of the period, worth `value`.
    mutating func add(_ value: Double) {
        logged = true
        if value > 0 { count += value }
    }
}
