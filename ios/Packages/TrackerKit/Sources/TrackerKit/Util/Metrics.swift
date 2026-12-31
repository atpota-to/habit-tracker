// `src/utils/metrics.js` (docs/ios/port/04-utils-core.md §1.9, §2.7, §3.4;
// vectors §5.9): the habit and goal numbers read off a tracker's entries,
// `{ date, value }` per entry (`DayValue`; `EntryRef.dayValue` reads one).
//
// PERIODS. A period name is the goal cadence's raw `frequency` (`daily`,
// `weekly`, `monthly`, `yearly`); any other name, `""` included, reads as
// daily (`periodStart` falls through), while the words tables give it
// nothing (C-179: own keys only). A period's key is its first local day:
// weeks start on Monday (D-18), a month on the 1st, a year on 1 January.
// Every step is JS local time through `JSCalendar` (`setDate`, `setMonth`,
// `setFullYear` on local midnights), so DST days are whole days (04 §0
// fact 1). An entry's day reads as V8 reads `${date}T00:00:00` (`Dates`'
// `parseDayKey`); one V8 can't read is an Invalid Date, whose key is
// `"NaN-NaN-NaN"`, so every such entry logs that one period (it counts in
// `loggedPeriodCount` and `successCount`, and never in a streak).
//
// THE CLOCK. The JS reads `new Date()` in `forgivingStreak`, `lastNPeriods`,
// `lastNDays`, `heatmapDays`, `todayState` and `todayValueScaled`; here
// each takes `now:` with no default, as every reader of the clock does
// (04 §0 fact 15, C-31).
//
// NUMBERS. The JS works in doubles: counts, sums and means are `Double`;
// `Number(v) || 0` reads an absent, null or non-number value as 0 (a
// `DayValue` holds nil for all three). A target is a whole number
// (`habitTarget` floors it), so it is an `Int`.

import Foundation

/// One period of `periodData`: the completions logged in it (positive day
/// values summed) and whether any entry falls in it, a 0 included.
public struct PeriodTally: Sendable, Hashable {
    public var count: Double
    public var logged: Bool

    public init(count: Double, logged: Bool) {
        self.count = count
        self.logged = logged
    }
}

/// A period against its target: met, short of it, logged with nothing, or not
/// logged at all. Its `none` is not `Optional.none`: name it `PeriodState.none`.
public enum PeriodState: String, Sendable {
    case hit, partial, miss, none
}

/// `periodProgress`: the current period's count against the target.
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

/// `forgivingStreak`'s result. `rate` is met periods over logged ones (0…1),
/// `target` the rate asked for (0…1), `hits` and `total` the two counts.
public struct ForgivingStreak: Sendable, Hashable {
    public var streak: Int
    public var rate: Double
    public var target: Double
    public var met: Bool
    public var hits: Int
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

/// `metrics.js` in one zone (`cal`).
public struct Metrics: Sendable {
    public let cal: JSCalendar
    /// Reads an entry's day as V8 reads `${date}T00:00:00`. `parseDayKey`
    /// prints no words, so the locale is never read.
    private let dates: Dates

    public init(cal: JSCalendar) {
        self.cal = cal
        self.dates = Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_US_POSIX"), cal: cal))
    }

    /// `PERIOD_LABEL`: the noun for one period.
    public static let periodLabel: [String: String] = [
        "daily": "day", "weekly": "week", "monthly": "month", "yearly": "year",
    ]
    /// `PERIOD_THIS`: the current period in words.
    public static let periodThis: [String: String] = [
        "daily": "today", "weekly": "this week", "monthly": "this month", "yearly": "this year",
    ]
    /// `STREAK_MILESTONES`: the streak lengths worth a celebration.
    public static let streakMilestones = [3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000]

    /// `localKey` of an Invalid Date.
    static let invalidKey = "NaN-NaN-NaN"

    // MARK: Days

    /// `valuesByDate(entries)`: each dated entry's value by its day, a later
    /// entry overwriting an earlier one. An entry with no value stores
    /// `.some(nil)` (JS `undefined`), so a lookup tells "no entry" (nil) from
    /// "an entry without a value".
    public func valuesByDate(_ e: [DayValue]) -> [String: Double?] {
        var map: [String: Double?] = [:]
        for entry in e {
            if let date = entry.date { map[date] = .some(entry.value) }
        }
        return map
    }

    // MARK: The cadence (read straight off `value.goal.cadence`)

    /// `value.goal.cadence` when both are objects.
    private static func cadence(_ t: TrackerRef) -> JSONObject? {
        t.value["goal"]?.objectValue?["cadence"]?.objectValue
    }

    /// `habitPeriod(tracker)`: the cadence's `frequency`, else `"daily"`. A
    /// truthy value that isn't a string comes back as JS `String(x)` would
    /// key it (no screen writes one). The JS hands such a value on unchanged,
    /// so `["weekly"]` reads "week" in the words but daily in `periodStart`;
    /// a `String` can't be both, so here it is weekly in both.
    public static func habitPeriod(_ t: TrackerRef) -> String {
        let frequency = cadence(t)?["frequency"]
        return jsTruthy(frequency) ? jsString(frequency) : "daily"
    }

    /// `habitTarget(tracker)`: `Math.floor(Number(timesPerPeriod))` when it is
    /// at least 1, else 1 (absent, NaN, 0 or negative). Past `Int.max` (JS
    /// `Infinity` from the string `"Infinity"`) it is `Int.max`, which no count
    /// meets, as no count meets Infinity.
    public static func habitTarget(_ t: TrackerRef) -> Int {
        let floored = jsNumber(cadence(t)?["timesPerPeriod"]).rounded(.down)
        guard floored >= 1 else { return 1 }
        return floored >= 0x1p63 ? Int.max : Int(floored)
    }

    /// `habitRate(tracker)`: the forgiving rate, a percent clamped into
    /// 0…100; 0 when absent or not finite.
    public static func habitRate(_ t: TrackerRef) -> Double {
        let r = jsNumber(cadence(t)?["rate"])
        guard r.isFinite else { return 0 }
        // `Math.max(0, …)` gives +0 for -0; Swift's `max` would keep -0.
        return r <= 0 ? 0 : Swift.min(100, r)
    }

    /// `habitPeriod(tracker) === 'daily'`: no frequency, or the string
    /// `daily`. A truthy value that isn't a string never equals it in JS, so
    /// `["daily"]` is not daily here, though `habitPeriod` keys it `"daily"`.
    private static func isDaily(_ t: TrackerRef) -> Bool {
        let frequency = cadence(t)?["frequency"]
        return !jsTruthy(frequency) || frequency == .string("daily")
    }

    /// `habitMultiPerDay(tracker)`: a daily cadence asking more than once a day.
    public static func habitMultiPerDay(_ t: TrackerRef) -> Bool {
        isDaily(t) && habitTarget(t) > 1
    }

    /// `habitPerDayMax(tracker)`: a daily cadence's target; 0 (no cap) for
    /// any other period, an unknown one included.
    public static func habitPerDayMax(_ t: TrackerRef) -> Int {
        isDaily(t) ? habitTarget(t) : 0
    }

    // MARK: Periods

    /// `periodStart(d, period)`: the period's first local day. The month and
    /// year go through `new Date(y, m, 1)` (`make`, with its two-digit-year rule).
    func periodStart(_ d: Date, _ period: String) -> Date {
        let x = cal.startOfDay(d)
        switch period {
        case "weekly":
            return cal.startOfWeek(x)
        case "monthly":
            let p = cal.parts(of: x)
            return cal.make(p.year, p.month0, 1)
        case "yearly":
            return cal.make(cal.parts(of: x).year, 0, 1)
        default:
            return x
        }
    }

    /// `periodKey(d, period)`: the period's first day as a day key.
    public func periodKey(_ d: Date, _ period: String) -> String {
        cal.dayKey(periodStart(d, period))
    }

    /// `prevPeriodStart(d, period)`: the first day of the period before `d`'s.
    func prevPeriodStart(_ d: Date, _ period: String) -> Date {
        let s = periodStart(d, period)
        switch period {
        case "weekly": return cal.addingDays(-7, to: s)
        case "monthly": return cal.addingMonths(-1, to: s)
        case "yearly": return cal.addingYears(-1, to: s)
        default: return cal.dayBefore(s)
        }
    }

    /// `periodData(entries, period)`: per period key, the completions logged
    /// (only values above 0 add; a 2 counts 2) and whether any entry falls in
    /// it (a 0 or a negative logs the period without completing it). Entries
    /// with no date are skipped; one whose day doesn't read keys `"NaN-NaN-NaN"`.
    public func periodData(_ e: [DayValue], period: String = "daily") -> [String: PeriodTally] {
        var map: [String: PeriodTally] = [:]
        for entry in e {
            guard let date = entry.date else { continue }
            let key = dates.parseDayKey(date).map { periodKey($0, period) } ?? Self.invalidKey
            var tally = map[key] ?? PeriodTally(count: 0, logged: false)
            tally.logged = true
            let v = entry.value ?? 0
            if v > 0 { tally.count += v }
            map[key] = tally
        }
        return map
    }

    /// `periodStateOf(d, target)`.
    static func periodState(_ tally: PeriodTally?, _ target: Int) -> PeriodState {
        guard let tally, tally.logged else { return PeriodState.none }
        if tally.count >= Double(target) { return .hit }
        if tally.count > 0 { return .partial }
        return .miss
    }

    /// `habitStreak(entries, period, target, now)`: consecutive met periods
    /// (`count >= target`) back from `now`'s. The current period never breaks
    /// the streak: unmet, the walk starts from the one before. A target under
    /// 1 reads as 1: the JS would find every period met and walk back forever
    /// (every caller passes `habitTarget` or `max(1, …)`).
    public func habitStreak(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> Int {
        let map = periodData(e, period: period)
        let need = Double(Swift.max(target, 1))
        func met(_ key: String) -> Bool { (map[key]?.count ?? 0) >= need }
        var d = now
        var key = periodKey(d, period)
        if !met(key) {
            d = prevPeriodStart(d, period)
            key = periodKey(d, period)
        }
        var streak = 0
        // A met period is a key of `map`, and the walk never meets one twice,
        // so `map.count` bounds it (it only stops a clamp at the end of time).
        while streak < map.count, met(key) {
            streak += 1
            d = prevPeriodStart(d, period)
            key = periodKey(d, period)
        }
        return streak
    }

    /// `longestStreak(entries, period, target, now)`: the longest run of met
    /// periods up to `now`'s, the one under way or any before it: what
    /// `habitStreak` has ever read. A target under 1 reads as 1, as there.
    public func longestStreak(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> Int {
        let map = periodData(e, period: period)
        let need = Double(Swift.max(target, 1)), today = periodKey(now, period)
        var longest = 0, run = 0
        var last: String?
        // Day keys in order are days in order; one that doesn't read ("NaN-…")
        // is past every day.
        for key in map.lazy.filter({ $0.key <= today && $0.value.count >= need }).map(\.key).sorted() {
            let before = cal.parseLocal(day: key).map { periodKey(prevPeriodStart($0, period), period) }
            run = last != nil && before == last ? run + 1 : 1
            longest = Swift.max(longest, run)
            last = key
        }
        return longest
    }

    /// `successCount(entries, period, target)`: periods whose count meets the target.
    public func successCount(_ e: [DayValue], period: String = "daily", target: Int = 1) -> Int {
        let need = Double(target)
        return periodData(e, period: period).values.reduce(0) { $0 + ($1.count >= need ? 1 : 0) }
    }

    /// `loggedPeriodCount(entries, period)`: periods with any entry (a success
    /// rate's denominator).
    public func loggedPeriodCount(_ e: [DayValue], period: String = "daily") -> Int {
        periodData(e, period: period).count
    }

    /// `forgivingStreak(entries, period, target, ratePct)`: the streak that
    /// holds while the running hit rate stays at `ratePct` percent or above,
    /// walking back over logged periods from `now`'s (an unmet current period
    /// is skipped; an unlogged one ends the walk). `ratePct` is clamped into
    /// 0…100 (NaN reads 0); at 100 it is the strict streak over logged periods.
    /// The JS reads the clock; `now` is the caller's. The goal engine has its
    /// own rate branch and doesn't call this.
    public func forgivingStreak(_ e: [DayValue], period: String = "daily", target: Int = 1,
                                ratePct: Double = 100, now: Date) -> ForgivingStreak {
        let map = periodData(e, period: period)
        let need = Double(target)
        let total = map.count
        let hits = map.values.reduce(0) { $0 + ($1.count >= need ? 1 : 0) }
        let rate = total > 0 ? Double(hits) / Double(total) : 0
        let pct = ratePct.isNaN || ratePct == 0 ? 0 : ratePct
        let threshold = (pct <= 0 ? 0 : Swift.min(100, pct)) / 100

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
        // Each step is a key of `map`, never met twice: `map.count` bounds it.
        while seen < map.count, map[key] != nil {
            seen += 1
            if met(key) { good += 1 }
            if Double(good) / Double(seen) >= threshold {
                streak = seen
            } else {
                break
            }
            d = prevPeriodStart(d, period)
            key = periodKey(d, period)
        }
        return ForgivingStreak(streak: streak, rate: rate, target: threshold,
                               met: total > 0 && rate >= threshold, hits: hits, total: total)
    }

    /// `periodProgress(entries, period, target, now)`: `now`'s period's count
    /// against the target.
    public func periodProgress(_ e: [DayValue], period: String = "daily", target: Int = 1,
                               now: Date) -> PeriodProgress {
        let count = periodData(e, period: period)[periodKey(now, period)]?.count ?? 0
        return PeriodProgress(count: count, target: target, met: count >= Double(target))
    }

    /// `lastNPeriods(entries, period, n, target)`: the last `n` periods to
    /// `now`'s, oldest first; the last one is `current`. The JS reads the clock.
    public func lastNPeriods(_ e: [DayValue], period: String = "daily", n: Int = 7, target: Int = 1,
                             now: Date) -> [(key: String, state: PeriodState, count: Double, target: Int,
                                             current: Bool)] {
        let map = periodData(e, period: period)
        var keys: [String] = []
        var d = periodStart(now, period)
        for _ in 0 ..< Swift.max(n, 0) {
            keys.append(cal.dayKey(d))
            d = prevPeriodStart(d, period)
        }
        keys.reverse()
        return keys.enumerated().map { i, key in
            (key: key, state: Self.periodState(map[key], target), count: map[key]?.count ?? 0,
             target: target, current: i == n - 1)
        }
    }

    /// `lastNDays(entries, n)`: the last `n` days to `now`'s, oldest first: a
    /// value of 1 or more is a hit, 0 a miss, anything else (no entry, no
    /// value) none; the last day is `today`. The JS reads the clock.
    public func lastNDays(_ e: [DayValue], n: Int = 7, now: Date) -> [(date: String, state: PeriodState,
                                                                      today: Bool)] {
        let map = valuesByDate(e)
        guard n > 0 else { return [] }
        return (0 ..< n).reversed().map { i in
            // `setDate(getDate() - i)` keeps `now`'s wall time.
            let key = cal.dayKey(cal.addingDays(-i, to: now))
            var state = PeriodState.none
            if case .some(.some(let v)) = map[key] {
                if v >= 1 { state = .hit } else if v == 0 { state = .miss }
            }
            return (date: key, state: state, today: i == 0)
        }
    }

    /// `heatmapDays(entries, weeks)`: `lastNDays` over `weeks × 7` days.
    public func heatmapDays(_ e: [DayValue], weeks: Int = 14, now: Date) -> [(date: String, state: PeriodState,
                                                                             today: Bool)] {
        let (days, overflow) = weeks.multipliedReportingOverflow(by: 7)
        return lastNDays(e, n: overflow ? Int.max : days, now: now)
    }

    /// `todayState(entries, period, target)`: the state of `now`'s period (a
    /// daily cadence's today, else the whole week, month or year). The JS
    /// reads the clock.
    public func todayState(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> PeriodState {
        Self.periodState(periodData(e, period: period)[periodKey(now, period)], target)
    }

    // MARK: Values

    /// `e.value?.value || 0`: nil, NaN and -0 read as 0.
    private static func valueOr0(_ entry: DayValue) -> Double {
        guard let v = entry.value, v == v, v != 0 else { return 0 }
        return v
    }

    /// `targetCurrentScaled(entries, aggregation, startValueScaled)`: the sum
    /// of the values for `"sum"`, else the last entry's value, else (no
    /// entries) `startValueScaled`.
    public static func targetCurrentScaled(_ e: [DayValue], aggregation: String?,
                                           startValueScaled: Double = 0) -> Double {
        let vals = e.map(valueOr0)
        if aggregation == "sum" { return vals.reduce(0, +) }
        return vals.last ?? startValueScaled
    }

    /// `meanScaled(entries)`: the mean value, 0 with no entries.
    public static func meanScaled(_ e: [DayValue]) -> Double {
        let vals = e.map(valueOr0)
        return vals.isEmpty ? 0 : vals.reduce(0, +) / Double(vals.count)
    }

    /// `recentValues(entries, n)`: `entries.slice(-n)`'s values, oldest first.
    /// As `slice` reads it, 0 keeps them all and a negative `n` drops the first `-n`.
    public static func recentValues(_ e: [DayValue], n: Int = 14) -> [Double] {
        let kept: ArraySlice<DayValue>
        if n > 0 {
            kept = e.suffix(n)
        } else {
            kept = e.dropFirst(Int(clamping: n.magnitude))
        }
        return kept.map(valueOr0)
    }

    /// `todayValueScaled(entries)`: the value logged on `now`'s day: nil with
    /// no entry, `.some(nil)` for an entry without a value. The JS reads the clock.
    public func todayValueScaled(_ e: [DayValue], now: Date) -> Double?? {
        valuesByDate(e)[cal.dayKey(now)]
    }

    /// `goalReached(tracker, entries)`: whether a reach goal with a target is
    /// met over all the entries (no scope): the mean for `aggregation: 'mean'`,
    /// else `targetCurrentScaled` from `startValue || 0`; at or below the
    /// target for `direction: 'decrease'`, else at or above it. Both sides are
    /// stored numbers (the tracker's scale). A goal that isn't an object, isn't
    /// a reach or has no `targetValue` never reaches. The comparison is JS's
    /// `<=`/`>=`, so a stored figure that isn't a number reads as JS reads it.
    public static func goalReached(_ t: TrackerRef, _ e: [DayValue]) -> Bool {
        guard let goal = t.value["goal"]?.objectValue, goal["type"] == .string("reach") else { return false }
        guard let target = goal["targetValue"], target != .null else { return false }
        let aggregation = goal["aggregation"]?.stringValue
        let current: JSONValue
        if aggregation == "mean" {
            current = .double(meanScaled(e))
        } else if aggregation != "sum", e.isEmpty {
            // `startValue || 0`, as the JS keeps it (a number in every record).
            let start = goal["startValue"]
            current = jsTruthy(start) ? start! : .int(0)
        } else {
            current = .double(targetCurrentScaled(e, aggregation: aggregation))
        }
        if goal["direction"] == .string("decrease") {
            return jsLessThan(target, current) == false
        }
        return jsLessThan(current, target) == false
    }

    /// JS IsLessThan(x, y): both sides to primitives (an array or object to its
    /// string), two strings by UTF-16 code units, else both to numbers; nil
    /// (undefined) when either is NaN. `a <= b` is `IsLessThan(b, a) == false`.
    private static func jsLessThan(_ x: JSONValue, _ y: JSONValue) -> Bool? {
        func primitive(_ v: JSONValue) -> JSONValue {
            switch v {
            case .array, .object: .string(jsString(v))
            default: v
            }
        }
        let px = primitive(x), py = primitive(y)
        if case .string(let a) = px, case .string(let b) = py {
            return a.utf16.lexicographicallyPrecedes(b.utf16)
        }
        let nx = jsNumber(px), ny = jsNumber(py)
        if nx.isNaN || ny.isNaN { return nil }
        return nx < ny
    }

    /// `allTimeMaxScaled(entries)`: the highest value ever logged, 0 at least.
    public static func allTimeMaxScaled(_ e: [DayValue]) -> Double {
        var m: Double = 0
        for entry in e {
            let x = valueOr0(entry)
            if x > m { m = x }
        }
        return m
    }

    /// `streakMilestone(streak)`: the streak when it is a milestone, else 0.
    public static func streakMilestone(_ streak: Int) -> Int {
        streakMilestones.contains(streak) ? streak : 0
    }

    // MARK: Scope

    /// `entriesInScope(entries, { period, scope, rollingWindowDays }, now)`:
    /// with `scope: 'current'`, the entries from the start of `now`'s day,
    /// week (Monday), month or rolling window (`rollingWindowDays` days to
    /// today, 7 when nil, 0 or NaN); otherwise, or for any other period, all
    /// of them. There is no upper bound: an entry dated after `now` stays.
    /// Days compare as strings (`String(date) >= startKey`), so an entry with
    /// no date stays (JS `"undefined"` sorts after every key) and a window
    /// reaching past JS's dates (`"NaN-NaN-NaN"`) keeps only the undated
    /// entries and days spelled from a late letter (`junk`). A caller holding
    /// a raw window passes `jsNumber` of it (absent is NaN, null 0, `"3"` 3),
    /// as the JS's `Number()` reads it.
    public func entriesInScope(_ e: [DayValue], period: String?, scope: String?, rollingWindowDays: Double?,
                               now: Date) -> [DayValue] {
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
            let window = rollingWindowDays.flatMap { $0.isNaN || $0 == 0 ? nil : $0 } ?? 7
            let midnight = cal.startOfDay(now)
            start = settingDate(Double(cal.parts(of: midnight).day) - window + 1, of: midnight)
        default:
            return e
        }
        let startKey = start.map(cal.dayKey) ?? Self.invalidKey
        return e.filter { entry in
            guard let date = entry.date else { return true }
            return !date.utf16.lexicographicallyPrecedes(startKey.utf16)
        }
    }

    /// `x.setDate(dt)` as V8 runs it: the day of the month set to `dt`
    /// truncated (the day rolling into other months), the wall time kept;
    /// nil (an Invalid Date) for a `dt` that isn't finite or a date past JS's
    /// range (the local time more than ten days past ±8.64e15 ms, or the
    /// instant past it), where `JSCalendar` would clamp.
    private func settingDate(_ dt: Double, of x: Date) -> Date? {
        // Past 10⁹ days from any date is past JS's ±10⁸ days, and the Int maths stays in range.
        guard dt.isFinite, abs(dt) < 1e9 else { return nil }
        let p = cal.parts(of: x)
        let days = JSEpoch.daysFromCivil(year: p.year, month: p.month0 + 1, day: 1) + Int(dt.rounded(.towardZero)) - 1
        let time = ((p.hour * 60 + p.minute) * 60 + p.second) * 1000 + p.millisecond
        let local = days * JSEpoch.msPerDay + time
        guard abs(local) <= JSEpoch.maxMsInt + 10 * JSEpoch.msPerDay else { return nil }
        let ms = cal.utcMs(fromLocal: local)
        guard abs(ms) <= JSEpoch.maxMsInt else { return nil }
        return JSEpoch.date(ms: ms)
    }
}
