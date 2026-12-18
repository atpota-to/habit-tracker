// The analytics of `src/utils/analytics.js` (docs/ios/port/04-utils-core.md
// §1.10, §2.8.1, §3.4; vectors §5.10): a tracker's entries turned into what
// the charts, the time page and the goal engine read. Series and bars by
// day, week, month or year, the calendar grid, counts and seconds per day,
// the split by choice or category, a day's sessions, the double stops of a
// running clock, and a form column's or total's figures per row. The rollup
// engine is `Rollup.swift`; the games part is `GameAnalytics.swift`.
//
// DAYS. Every day is a JS local day in `cal`'s zone, built as the JS builds
// it: an entry's day reads as V8 reads `${date}T00:00:00` (`Dates`'
// `parseDayKey`), and a step is `setDate`, `setMonth` or `setFullYear` on
// local midnights, so a DST day is one day (04 §0 fact 1). A month's or a
// year's first day is `new Date(y, m, 1)`, with the constructor's two-digit
// year. A day JS can't hold is an Invalid Date, here `nil` (a `Date?`): its
// key is "NaN-NaN-NaN", every comparison with it is false, and a walk that
// meets one ends, as each JS loop does. That covers a key no parse takes
// (`junk`), and a window reaching past JS's ±8.64e15 ms (`rangeDays` of a
// billion), where `JSCalendar` would clamp.
//
// NUMBERS. `Number(x) || 0` reads an absent, null or non-number value as 0,
// and -0 as +0. A record number becomes a real one through `fromStored` at
// the scale given. The JS works in doubles, so every figure is a `Double`.
//
// ORDER. Each JS `localeCompare` is `jsLocaleCompare` (a day key's bytes
// sort the same, so two keys of digits and hyphens compare as bytes), every
// sort is stable (`stableSorted`), and a JS `Map` keeps its first-seen
// order, with strings told apart by code units, as the JS does. A day
// compared with `<` or `>=` compares UTF-16 code units, as JS strings do.
//
// RECORDS. A function over records reads the raw JSON, as the JS does, so a
// value of another type reads as JS reads it. Where the JS would throw a
// TypeError on a record no writer makes (a date that isn't a string reaching
// a `localeCompare`, `fields` that isn't an array), the record is skipped.
//
// THE CLOCK. The JS defaults `now = new Date()`; here `now:` has no default
// (04 §0 fact 15, C-31).

import Foundation

/// A point of `series` or `fillDays`: a day's key, its local midnight (nil
/// for a key no date parse takes, an Invalid Date), its real value, and
/// whether a fill made it up for a day with nothing logged (`value` is then
/// the fill's `empty`, nil for a gap).
public struct SeriesPoint: Sendable, Hashable {
    public var key: String
    public var date: Date?
    public var value: Double?
    public var empty: Bool

    public init(key: String, date: Date?, value: Double?, empty: Bool = false) {
        self.key = key
        self.date = date
        self.value = value
        self.empty = empty
    }
}

/// A bar of `buckets` or `fillBuckets`: its period's first day as a key and a
/// date (nil, with the key "NaN-NaN-NaN", for entries whose day doesn't
/// read), the reduced value (a fill's `empty` on a made-up bar), the label,
/// and whether a fill made it up.
public struct Bucket: Sendable, Hashable {
    public var key: String
    public var date: Date?
    public var value: Double?
    public var label: String
    public var empty: Bool

    public init(key: String, date: Date?, value: Double?, label: String, empty: Bool = false) {
        self.key = key
        self.date = date
        self.value = value
        self.label = label
        self.empty = empty
    }
}

/// A day of `calendarCells`: its value (nil when nothing was logged), whether
/// it is today or after it, and its column, 0 Monday to 6 Sunday.
public struct CalendarCell: Sendable, Hashable {
    public var key: String
    public var date: Date
    public var value: Double?
    public var today: Bool
    public var future: Bool
    public var weekday: Int

    public init(key: String, date: Date, value: Double?, today: Bool, future: Bool, weekday: Int) {
        self.key = key
        self.date = date
        self.value = value
        self.today = today
        self.future = future
        self.weekday = weekday
    }
}

/// A choice's share of `distributionByChoice`: `pct` is 0…1 of every entry
/// with a choice.
public struct ChoiceShare: Sendable, Hashable {
    public var label: String
    public var count: Int
    public var pct: Double

    public init(label: String, count: Int, pct: Double) {
        self.label = label
        self.count = count
        self.pct = pct
    }
}

/// A category's time in `durationByCategory`: `label` nil for sessions with
/// no category; `pct` is 0…1 of all the seconds (0 when there are none).
public struct CategoryTime: Sendable, Hashable {
    public var label: String?
    public var seconds: Double
    public var count: Int
    public var pct: Double

    public init(label: String?, seconds: Double, count: Int, pct: Double) {
        self.label = label
        self.seconds = seconds
        self.count = count
        self.pct = pct
    }
}

/// A session of `sessionsForDay`. `startedAt` falls back to `createdAt`;
/// `endedAt` to the start plus the seconds.
public struct DaySession: Sendable, Hashable {
    public var rkey: String
    public var startedAt: String?
    public var endedAt: String?
    public var seconds: Double
    public var category: String?
    public var note: String?
    public var entry: EntryRef

    public init(rkey: String, startedAt: String?, endedAt: String?, seconds: Double, category: String?,
                note: String?, entry: EntryRef) {
        self.rkey = rkey
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.seconds = seconds
        self.category = category
        self.note = note
        self.entry = entry
    }
}

/// A double stop (`findSessionConflicts`): two or more time sessions of one
/// tracker sharing a running clock's exact `startedAt`, oldest stop first.
/// The store recomputes them and never stores them (C-20).
public struct SessionConflict: Sendable, Hashable, Codable {
    public var trackerUri: String
    public var startedAt: String
    public var sessions: [Stop]

    /// One device's stop: its session's rkey, end and whole seconds.
    public struct Stop: Sendable, Hashable, Codable {
        public var rkey: String
        public var endedAt: String
        public var seconds: Double

        public init(rkey: String, endedAt: String, seconds: Double) {
            self.rkey = rkey
            self.endedAt = endedAt
            self.seconds = seconds
        }
    }

    public init(trackerUri: String, startedAt: String, sessions: [Stop]) {
        self.trackerUri = trackerUri
        self.startedAt = startedAt
        self.sessions = sessions
    }
}

/// A bar's period. The JS reads any other period name as a day.
public enum BucketPeriod: String, Sendable {
    case day, week, month, year
}

/// How a bar reduces its values. The JS reads any other name as `sum`.
public enum BucketAggregation: String, Sendable {
    case sum, mean, max, min, last, count
}

/// `analytics.js` in one zone (`cal`) and, for the bar labels, one locale
/// (`words`).
public struct Analytics: Sendable {
    public let cal: JSCalendar
    public let words: DateWords

    /// Public, as 05 and 07 build it per call (00 review notes).
    public init(cal: JSCalendar, words: DateWords) {
        self.cal = cal
        self.words = words
    }

    /// `localKey` of an Invalid Date.
    static let invalidKey = "NaN-NaN-NaN"
    /// `MAX_DENSE_DAYS`: about five years of days.
    static let maxDenseDays = 1830
    /// `MAX_DENSE_BUCKETS`: about ten years of weeks.
    static let maxDenseBuckets = 520

    // MARK: Days

    /// `localKey(d)`: `"2026-10-18"`, the local day (year unpadded, C-71).
    public func localKey(_ d: Date) -> String {
        cal.dayKey(d)
    }

    /// `parseDay(key)`: `` new Date(`${key}T00:00:00`) ``, the key's local
    /// midnight, or nil for an Invalid Date (`Dates.parseDayKey`).
    public func parseDay(_ key: String) -> Date? {
        Dates(cal: cal, words: words).parseDayKey(key)
    }

    /// `dailyItemCounts(entries)` (alias `dailyCountEntries`): how many
    /// entries each day has, oldest day first, so a list or a form reads as
    /// items per day. An entry with no date, or `""`, is skipped (and one
    /// whose date isn't a string, which the JS's sort would throw on).
    public static func dailyItemCounts(_ e: [EntryRef]) -> [DayValue] {
        var days = OrderedTally<Double>()
        for entry in e {
            guard case .string(let date)? = entry.value["date"], !date.isEmpty else { continue }
            days.update(date) { ($0 ?? 0) + 1 }
        }
        return days.sortedByKey().map { DayValue(date: $0.key, value: $0.value) }
    }

    /// `dailyDurationTotals(entries)`: each day's seconds summed, oldest day
    /// first, so a time tracker reads as seconds per day. An entry with no
    /// date (or `""`) or no value (absent or null) is skipped; a value that
    /// isn't a number reads 0.
    public static func dailyDurationTotals(_ e: [EntryRef]) -> [DayValue] {
        var days = OrderedTally<Double>()
        for entry in e {
            guard case .string(let date)? = entry.value["date"], !date.isEmpty,
                  !Units.isNullish(entry.value["value"]) else { continue }
            let seconds = numberOr0(entry.value["value"])
            days.update(date) { numberOr0($0) + seconds }
        }
        return days.sortedByKey().map { DayValue(date: $0.key, value: $0.value) }
    }

    /// `withinRange(entries, rangeDays, now)`: the entries from the day
    /// `rangeDays - 1` days before `now`'s on, all of them for 0. There is no
    /// upper bound. Days compare as strings (`String(date) >= cutoffKey`), so
    /// an entry with no date stays (`"undefined"` sorts after every key), and
    /// a window reaching past JS's dates keeps only the undated entries and
    /// days spelled from a late letter.
    public func withinRange(_ e: [EntryRef], rangeDays: Int, now: Date) -> [EntryRef] {
        guard rangeDays != 0 else { return e }
        let cutoffKey = key(cutoff(rangeDays, now: now))
        return e.filter { !Self.precedes(jsString($0.value["date"]), cutoffKey) }
    }

    /// `withinRange` over day values: a value with no date stays (`series`
    /// drops it).
    func withinRange(_ e: [DayValue], rangeDays: Int, now: Date) -> [DayValue] {
        guard rangeDays != 0 else { return e }
        let cutoffKey = key(cutoff(rangeDays, now: now))
        return e.filter { entry in
            guard let date = entry.date else { return true }
            return !Self.precedes(date, cutoffKey)
        }
    }

    // MARK: Series

    /// `series(entries, { rangeDays, scale, fill, empty, now })`: a point per
    /// dated entry in the window, its real value (`fromStored` at `scale`),
    /// in key order (stable: two entries on one day stay two points); with
    /// `fill`, one point per day across the window (`fillDays`).
    public func series(_ e: [DayValue], rangeDays: Int = 0, scale: Int = 0, fill: Bool = false,
                       empty: Double? = 0, now: Date) -> [SeriesPoint] {
        let points = withinRange(e, rangeDays: rangeDays, now: now).compactMap { entry -> SeriesPoint? in
            guard let date = entry.date else { return nil }
            return SeriesPoint(key: date, date: parseDay(date),
                               value: fromStored(Self.numberOr0(entry.value), scale: scale))
        }.stableSorted { Self.keyOrder($0.key, $1.key) < 0 }
        return fill ? fillDays(points, rangeDays: rangeDays, empty: empty, now: now) : points
    }

    /// `fillDays(points, { rangeDays, empty, now })`: one point per day from
    /// the first point's day to the last's (today with none). A window
    /// (`rangeDays > 0`) runs to today and starts no later than its first
    /// day. Past `maxDenseDays` days it keeps the newest end. A day with a
    /// point keeps it (the last of a day's points); any other day is
    /// `{ value: empty, empty: true }`. A key no date parse takes ends it
    /// empty, as the JS's walk never starts.
    public func fillDays(_ p: [SeriesPoint], rangeDays: Int = 0, empty: Double? = 0, now: Date) -> [SeriesPoint] {
        let points = p.stableSorted { Self.keyOrder($0.key, $1.key) < 0 }
        let todayKey = localKey(now)
        let firstKey = points.first?.key ?? todayKey
        let lastKey = points.last?.key ?? todayKey
        // A bounded window runs to today even when the last log is older, and
        // never clips a point past it.
        guard let end = parseDay(rangeDays > 0 && Self.precedes(lastKey, todayKey) ? todayKey : lastKey),
              var start = parseDay(firstKey) else { return [] }
        if rangeDays > 0, let cutoff = cutoff(rangeDays, now: now), cutoff < start {
            start = cutoff
        }
        // DST makes a day 23 or 25 hours long, so the span is rounded.
        let span = jsRound(Double(JSEpoch.ms(end) - JSEpoch.ms(start)) / 864e5) + 1
        if span > Double(Self.maxDenseDays) {
            guard let capped = addingDays(-(Self.maxDenseDays - 1), end) else { return [] }
            start = capped
        }
        var known: [String: SeriesPoint] = [:]
        for point in points { known[point.key] = point }
        var out: [SeriesPoint] = []
        var day: Date? = start
        while let d = day, d <= end {
            let key = localKey(d)
            out.append(known[key] ?? SeriesPoint(key: key, date: d, value: empty, empty: true))
            day = addingDays(1, d)
        }
        return out
    }

    // MARK: Bars

    /// `bucketLabel(d, period)`: the year (`"2026"`); a month in the locale's
    /// short words (`{ month: 'short', year: '2-digit' }`, en-US `"Oct 26"`);
    /// a week's or a day's first day (`{ month: 'short', day: 'numeric' }`,
    /// en-US `"Oct 12"`).
    public func bucketLabel(_ d: Date, _ period: BucketPeriod) -> String {
        switch period {
        case .year: String(cal.parts(of: d).year)
        case .month: words.string(d, .monthYear2)
        case .week, .day: words.string(d, .monthDayShort)
        }
    }

    /// `bucketLabel` of a JS date: an Invalid Date prints `"NaN"` as a year
    /// and `"Invalid Date"` otherwise.
    private func label(_ d: Date?, _ period: BucketPeriod) -> String {
        guard let d else { return period == .year ? "NaN" : JSFormat.invalidDate }
        return bucketLabel(d, period)
    }

    /// `buckets(entries, { period, aggregation, rangeDays, scale, fill, empty, now })`:
    /// the window's dated entries grouped by their period's first day, each
    /// group's real values reduced (sum, mean, max, min, the last, or how
    /// many), in key order; with `fill`, one bar per period across the window
    /// (`fillBuckets`).
    public func buckets(_ e: [DayValue], period: BucketPeriod = .week, aggregation: BucketAggregation = .sum,
                        rangeDays: Int = 0, scale: Int = 0, fill: Bool = false, empty: Double? = 0,
                        now: Date) -> [Bucket] {
        var order: [String] = []
        var groups: [String: (date: Date?, values: [Double])] = [:]
        for entry in withinRange(e, rangeDays: rangeDays, now: now) {
            guard let date = entry.date else { continue }
            let start = bucketStart(parseDay(date), period)
            let key = key(start)
            if groups[key] == nil {
                groups[key] = (start, [])
                order.append(key)
            }
            groups[key]?.values.append(fromStored(Self.numberOr0(entry.value), scale: scale))
        }
        let bars = order.map { key -> Bucket in
            let group = groups[key]!
            return Bucket(key: key, date: group.date, value: Self.reduce(group.values, aggregation),
                          label: label(group.date, period))
        }.stableSorted { Self.keyOrder($0.key, $1.key) < 0 }
        return fill ? fillBuckets(bars, period: period, rangeDays: rangeDays, empty: empty, now: now) : bars
    }

    /// `fillBuckets(list, { period, rangeDays, empty, now })`: one bar per
    /// period from the first bar's to the last's (this period's with none),
    /// a window running to today and starting no later than its first
    /// period. Walked back from the newest, at most `maxDenseBuckets` bars,
    /// so an over-long window keeps its newest end. A missing period is
    /// `{ value: empty, empty: true }`.
    public func fillBuckets(_ b: [Bucket], period: BucketPeriod = .week, rangeDays: Int = 0, empty: Double? = 0,
                            now: Date) -> [Bucket] {
        let bars = b.stableSorted { Self.keyOrder($0.key, $1.key) < 0 }
        let today = startOfDay(now)
        let last = bars.isEmpty ? today : bars[bars.count - 1].date
        let todayAfterLast: Bool = {
            guard let today, let last else { return false }
            return today > last
        }()
        let end = bucketStart(rangeDays > 0 && todayAfterLast ? today : last, period)
        var start = bucketStart(bars.isEmpty ? end : bars[0].date, period)
        if rangeDays > 0, let cutoffStart = bucketStart(cutoff(rangeDays, now: now), period), let s = start,
           cutoffStart < s {
            start = cutoffStart
        }
        var known: [String: Bucket] = [:]
        for bar in bars { known[bar.key] = bar }
        var out: [Bucket] = []
        var at = end
        while let d = at, let start, d >= start, out.count < Self.maxDenseBuckets {
            let key = localKey(d)
            out.append(known[key] ?? Bucket(key: key, date: d, value: empty, label: bucketLabel(d, period), empty: true))
            at = stepBucket(d, period, -1)
        }
        return out.reversed()
    }

    /// `reduce(vals, aggregation)`: 0 with no values.
    static func reduce(_ values: [Double], _ aggregation: BucketAggregation) -> Double {
        guard let last = values.last else { return 0 }
        switch aggregation {
        case .mean: return values.reduce(0, +) / Double(values.count)
        // `Math.max(...vals)`: NaN when any is, +0 over -0.
        case .max: return values.reduce(-.infinity, WorkoutRoute.jsMax)
        case .min: return values.reduce(.infinity, WorkoutRoute.jsMin)
        case .last: return last
        case .count: return Double(values.count)
        case .sum: return values.reduce(0, +)
        }
    }

    // MARK: Calendar

    /// `calendarCells(entries, { weeks, scale, now })`: one cell per day of
    /// the last `weeks` weeks, Monday to Sunday, ending on this week's Sunday;
    /// a day's value is its entry's real value (the last entry of a day),
    /// nil when nothing was logged.
    public func calendarCells(_ e: [DayValue], weeks: Int = 26, scale: Int = 0, now: Date) -> [CalendarCell] {
        var values: [String: Double] = [:]
        for entry in e {
            if let date = entry.date { values[date] = fromStored(Self.numberOr0(entry.value), scale: scale) }
        }
        let end = addingDays(6, startOfWeek(startOfDay(now)))
        // `weeks * 7 - 1` days back. A count past `maxDayStep` days leaves JS's
        // dates (an Invalid Date, no cells), and is kept from `1 - days`, which
        // would overflow near `Int.min`.
        let (days, overflow) = weeks.multipliedReportingOverflow(by: 7)
        let start = overflow || days.magnitude > UInt(Self.maxDayStep) ? nil : addingDays(1 - days, end)
        let todayKey = localKey(now)
        var cells: [CalendarCell] = []
        var day = start
        while let d = day, let end, d <= end {
            let key = localKey(d)
            cells.append(CalendarCell(key: key, date: d, value: values[key], today: key == todayKey,
                                      future: Self.precedes(todayKey, key),
                                      weekday: (cal.parts(of: d).weekday0 + 6) % 7))
            day = addingDays(1, d)
        }
        return cells
    }

    /// `maxValue(items)`: the largest finite value, 0 at least (a chart's
    /// scale). A nil value reads as JS `Number(null)`, 0.
    public static func maxValue(_ values: [Double?]) -> Double {
        var m: Double = 0
        for v in values {
            let n = v ?? 0
            if n.isFinite && n > m { m = n }
        }
        return m
    }

    // MARK: Choices and time

    /// `distributionByChoice(entries)`: how many entries name each choice,
    /// most first, then by name; `pct` is the share of every entry with a
    /// choice. An entry with no choice, or `""`, is left out (and one whose
    /// choice isn't a string, which the JS's sort would throw on).
    public static func distributionByChoice(_ e: [EntryRef]) -> [ChoiceShare] {
        var counts = OrderedTally<Int>()
        var total = 0
        for entry in e {
            guard case .string(let choice)? = entry.value["choice"], !choice.isEmpty else { continue }
            counts.update(choice) { ($0 ?? 0) + 1 }
            total += 1
        }
        return counts.items.map { label, count in
            ChoiceShare(label: label, count: count, pct: total > 0 ? Double(count) / Double(total) : 0)
        }.stableSorted { a, b in
            b.count != a.count ? b.count < a.count : jsLocaleCompare(a.label, b.label) < 0
        }
    }

    /// `durationByCategory(entries, { rangeDays, now })`: the window's
    /// seconds by category, most first, then by name (the uncategorized
    /// group, `label` nil, sorts as `"null"`); `pct` is the share of all the
    /// seconds. Undated entries count (`withinRange` keeps them). A choice
    /// that isn't a string is its own group, named as JS `String()` prints it.
    public func durationByCategory(_ e: [EntryRef], rangeDays: Int = 0, now: Date) -> [CategoryTime] {
        var order: [JSMapKey] = []
        var groups: [JSMapKey: CategoryTime] = [:]
        var objects = 0
        var total: Double = 0
        for entry in withinRange(e, rangeDays: rangeDays, now: now) {
            let choice = entry.value["choice"]
            let uncategorized = Units.isNullish(choice) || Units.isString(choice, "")
            let mapKey = uncategorized ? JSMapKey.null : JSMapKey(choice!, objects: &objects)
            let seconds = Self.numberOr0(entry.value["value"])
            if groups[mapKey] == nil {
                groups[mapKey] = CategoryTime(label: uncategorized ? nil : jsString(choice), seconds: 0, count: 0,
                                              pct: 0)
                order.append(mapKey)
            }
            groups[mapKey]!.seconds += seconds
            groups[mapKey]!.count += 1
            total += seconds
        }
        let totalTruthy = total != 0 && !total.isNaN
        return order.map { key -> CategoryTime in
            var group = groups[key]!
            group.pct = totalTruthy ? group.seconds / total : 0
            return group
        }.stableSorted { a, b in
            // `b.seconds - a.seconds || String(a.label).localeCompare(String(b.label))`.
            let d = b.seconds - a.seconds
            if d != 0 && !d.isNaN { return d < 0 }
            return jsLocaleCompare(a.label ?? "null", b.label ?? "null") < 0
        }
    }

    /// `sessionsForDay(entries, dateKey)`: the sessions dated `dateKey`, by
    /// start. `startedAt` falls back to `createdAt`; with no `endedAt`, the
    /// start plus the seconds (`toISOString`), so a session crossing midnight
    /// stays on its start's day. A start `JSDate` doesn't read (V8's legacy
    /// forms read as no time here, C-180) leaves `endedAt` nil, and so does
    /// an end past JS's dates, where the JS throws. An instance method, not
    /// the spec's static one: a start with no offset is local time in `cal`.
    public func sessionsForDay(_ e: [EntryRef], _ dateKey: String) -> [DaySession] {
        var out: [DaySession] = []
        for entry in e {
            let v = entry.value
            guard case .string(let date)? = v["date"], JSText.utf8Equal(date, dateKey) else { continue }
            let seconds = Self.numberOr0(v["value"])
            let startedAt = Self.truthyString(v["startedAt"]) ?? Self.truthyString(v["createdAt"])
            var endedAt = Self.truthyString(v["endedAt"])
            if endedAt == nil, let startedAt, let t = JSDate.parseMs(startedAt, cal: cal) {
                endedAt = ISOTime.string(ms: t + seconds * 1000)
            }
            let choice = v["choice"]
            let category = Units.isNullish(choice) || Units.isString(choice, "") ? nil : jsString(choice)
            out.append(DaySession(rkey: entry.rkey, startedAt: startedAt, endedAt: endedAt, seconds: seconds,
                                  category: category, note: Self.truthyString(v["note"]), entry: entry))
        }
        return out.stableSorted { jsLocaleCompare($0.startedAt ?? "", $1.startedAt ?? "") < 0 }
    }

    /// `findSessionConflicts(entriesByTracker)`: the double stops. A running
    /// clock stopped on two devices writes two sessions sharing its exact
    /// `startedAt`; per tracker, completed time sessions (both `startedAt`
    /// and `endedAt`) are grouped by it, and a group of two or more is a
    /// conflict, its stops by `endedAt`. A game match or a form row (an
    /// imported workout) carries both times too and is skipped: a
    /// `trackerKind` other than `time`, or `fields`; a session with no
    /// `trackerKind` counts. Trackers come in URI order (code units), as a
    /// Swift dictionary has no insertion order (C-19); within one, the
    /// groups come in the order their start was first seen.
    public static func findSessionConflicts(_ byTracker: [String: [EntryRef]]) -> [SessionConflict] {
        var conflicts: [SessionConflict] = []
        for uri in byTracker.keys.sorted(by: precedes) {
            var order: [JSMapKey] = []
            var groups: [JSMapKey: (startedAt: String, stops: [SessionConflict.Stop])] = [:]
            var objects = 0
            for entry in byTracker[uri] ?? [] {
                let v = entry.value
                let kind = v["trackerKind"]
                if jsTruthy(kind) && !Units.isString(kind, "time") { continue }
                if case .array? = v["fields"] { continue }
                guard jsTruthy(v["startedAt"]), jsTruthy(v["endedAt"]), let started = v["startedAt"] else { continue }
                let mapKey = JSMapKey(started, objects: &objects)
                if groups[mapKey] == nil {
                    groups[mapKey] = (jsString(started), [])
                    order.append(mapKey)
                }
                groups[mapKey]!.stops.append(SessionConflict.Stop(rkey: entry.rkey, endedAt: jsString(v["endedAt"]),
                                                                  seconds: numberOr0(v["value"])))
            }
            for key in order {
                let group = groups[key]!
                guard group.stops.count > 1 else { continue }
                conflicts.append(SessionConflict(
                    trackerUri: uri, startedAt: group.startedAt,
                    sessions: group.stops.stableSorted { jsLocaleCompare($0.endedAt, $1.endedAt) < 0 }))
            }
        }
        return conflicts
    }

    // MARK: Form columns and totals

    /// `fieldSeries(entries, fieldKey, scale)`: each dated row's value for one
    /// column (the first field with that key, skipped when it has no value),
    /// real at the column's `scale`, by date.
    public static func fieldSeries(_ e: [EntryRef], fieldKey: String, scale: Int = 0) -> [DayValue] {
        var out: [DayValue] = []
        for entry in e {
            guard case .string(let date)? = entry.value["date"], let fields = rowFields(entry.value["fields"])
            else { continue }
            let field = fields.first { Units.isString($0.objectValue?["key"], fieldKey) }?.objectValue
            guard let field, !Units.isNullish(field["value"]) else { continue }
            out.append(DayValue(date: date, value: fromStored(numberOr0(field["value"]), scale: scale)))
        }
        return out.stableSorted { keyOrder($0.date!, $1.date!) < 0 }
    }

    /// `rollupSeries(entries, rollupDef, fieldScales)`: a total evaluated on
    /// every dated row, by date. The expression is parsed once with the
    /// columns `fieldScales` names (any name when it names none); one that
    /// doesn't parse, or no expression, gives none. Each field's value is
    /// made real at its column's scale first, and a column the row lacks
    /// reads 0 (`Rollup.eval`), unlike `DatasetSchema.rowRollup` (04 §0 fact
    /// 7). A field keyed `__proto__` sets nothing, as the JS's assignment
    /// sets nothing; the expression's names are ASCII, so a field whose key
    /// isn't is never read and is left out of the values.
    public static func rollupSeries(_ e: [EntryRef], rollup: RollupDef, fieldScales: [String: Int] = [:]) -> [DayValue] {
        // `!rollupDef?.expr`, then `String(expr)` in the tokenizer: a number reads as its digits.
        let expr = rollup.raw["expr"]
        guard jsTruthy(expr) else { return [] }
        guard let ast = try? Rollup.parse(jsString(expr), fieldKeys: Array(fieldScales.keys)) else { return [] }
        var out: [DayValue] = []
        for entry in e {
            guard case .string(let date)? = entry.value["date"] else { continue }
            let fields: [JSONValue]
            switch entry.value["fields"] {
            case .array(let list)?: fields = list
            case .string?: fields = [] // a string iterates characters, none a field
            case let other: guard !jsTruthy(other) else { continue }; fields = []
            }
            var values: [String: Double] = [:]
            for item in fields {
                guard let field = item.objectValue, !Units.isNullish(field["key"]), !Units.isNullish(field["value"])
                else { continue }
                let name = jsString(field["key"])
                guard name.utf8.allSatisfy({ $0 < 0x80 }), name != "__proto__" else { continue }
                values[name] = fromStored(numberOr0(field["value"]), scale: codeUnitLookup(fieldScales, name) ?? 0)
            }
            out.append(DayValue(date: date, value: Rollup.eval(ast, values)))
        }
        return out.stableSorted { keyOrder($0.date!, $1.date!) < 0 }
    }

    /// `dict[key]` with the key matched by code units, as a JS object's is:
    /// Swift's `==` would match `"K"` with a `"\u{212A}"` key.
    static func codeUnitLookup<V>(_ dict: [String: V], _ key: String) -> V? {
        guard let i = dict.index(forKey: key), JSText.utf8Equal(dict[i].key, key) else { return nil }
        return dict[i].value
    }

    /// A row's `fields || []` for `.find`: nil (the row skipped) for a value
    /// the JS can't call `.find` on, where it throws.
    static func rowFields(_ v: JSONValue?) -> [JSONValue]? {
        if case .array(let list)? = v { return list }
        return jsTruthy(v) ? nil : []
    }

    // MARK: JS dates (nil: an Invalid Date)

    /// `cutoff`: `startOfDay(now)`, then `setDate(getDate() - (rangeDays - 1))`.
    func cutoff(_ rangeDays: Int, now: Date) -> Date? {
        // `magnitude`, as `abs(Int.min)` traps.
        guard rangeDays.magnitude <= UInt(Self.maxDayStep) else { return nil }
        return addingDays(1 - rangeDays, startOfDay(now))
    }

    /// `localKey` of a JS date.
    func key(_ d: Date?) -> String {
        d.map(cal.dayKey) ?? Self.invalidKey
    }

    /// `bucketStart(d, period)`: the week's Monday, the month's or the year's
    /// first day (`new Date(y, m, 1)`), else the day's midnight.
    func bucketStart(_ d: Date?, _ period: BucketPeriod) -> Date? {
        guard let d else { return nil }
        switch period {
        case .week:
            return startOfWeek(d)
        case .month:
            let p = cal.parts(of: d)
            return constructed(p.year, p.month0, 1)
        case .year:
            return constructed(cal.parts(of: d).year, 0, 1)
        case .day:
            return startOfDay(d)
        }
    }

    /// `stepBucket(d, period, dir)`: one period on (`setDate`, `setMonth`,
    /// `setFullYear`).
    func stepBucket(_ d: Date, _ period: BucketPeriod, _ dir: Int) -> Date? {
        switch period {
        case .week: addingDays(7 * dir, d)
        case .month: addingMonths(dir, d)
        case .year: addingYears(dir, d)
        case .day: addingDays(dir, d)
        }
    }

    /// `setHours(0, 0, 0, 0)`.
    func startOfDay(_ d: Date?) -> Date? {
        guard let d else { return nil }
        let p = cal.parts(of: d)
        return local(days: Self.dayNumber(p.year, p.month0, p.day), msOfDay: 0)
    }

    /// `startOfWeek(d)`: midnight, then back to Monday (D-18).
    func startOfWeek(_ d: Date?) -> Date? {
        guard let x = startOfDay(d) else { return nil }
        return addingDays(-((cal.parts(of: x).weekday0 + 6) % 7), x)
    }

    /// `setDate(getDate() + n)`: the wall time kept.
    func addingDays(_ n: Int, _ d: Date?) -> Date? {
        guard let d, n.magnitude <= UInt(Self.maxDayStep) else { return nil }
        let p = cal.parts(of: d)
        return local(days: Self.dayNumber(p.year, p.month0, p.day) + n, msOfDay: Self.msOfDay(p))
    }

    /// `setMonth(getMonth() + n)`: the day of the month kept (it may roll on).
    func addingMonths(_ n: Int, _ d: Date) -> Date? {
        let p = cal.parts(of: d)
        return local(days: Self.dayNumber(p.year, p.month0 + n, p.day), msOfDay: Self.msOfDay(p))
    }

    /// `setFullYear(getFullYear() + n)`.
    func addingYears(_ n: Int, _ d: Date) -> Date? {
        let p = cal.parts(of: d)
        return local(days: Self.dayNumber(p.year + n, p.month0, p.day), msOfDay: Self.msOfDay(p))
    }

    /// `new Date(y, m0, d)`: a year 0…99 is 1900 + y.
    private func constructed(_ y: Int, _ m0: Int, _ d: Int) -> Date? {
        local(days: Self.dayNumber((0 ... 99).contains(y) ? 1900 + y : y, m0, d), msOfDay: 0)
    }

    /// A local wall time read in `cal`'s zone (a skipped one moves on, a
    /// repeated one takes the earlier instant), held to V8's range: the wall
    /// time within ten days of ±8.64e15 ms, the instant within it.
    private func local(days: Int, msOfDay: Int) -> Date? {
        let local = days * JSEpoch.msPerDay + msOfDay
        guard abs(local) <= JSEpoch.maxMsInt + 10 * JSEpoch.msPerDay else { return nil }
        let ms = cal.utcMs(fromLocal: local)
        guard abs(ms) <= JSEpoch.maxMsInt else { return nil }
        return JSEpoch.date(ms: ms)
    }

    /// A day step this large leaves JS's ±10⁸ days from any date, and keeps
    /// the day arithmetic far from overflow.
    static let maxDayStep = 1_000_000_000

    /// MakeDay(y, m0, d) as days since 1970-01-01 (the month may overflow).
    static func dayNumber(_ y: Int, _ m0: Int, _ d: Int) -> Int {
        let year = y + JSEpoch.floorDiv(m0, 12)
        let month0 = m0 - JSEpoch.floorDiv(m0, 12) * 12
        return JSEpoch.daysFromCivil(year: year, month: month0 + 1, day: 1) + d - 1
    }

    static func msOfDay(_ p: JSDateParts) -> Int {
        ((p.hour * 60 + p.minute) * 60 + p.second) * 1000 + p.millisecond
    }

    // MARK: JS values

    /// `Number(x) || 0`: NaN and -0 read as +0.
    static func numberOr0(_ v: JSONValue?) -> Double {
        numberOr0(jsNumber(v))
    }

    /// `x || 0` on a number (nil: absent, null or not a number).
    static func numberOr0(_ v: Double?) -> Double {
        guard let v, !v.isNaN, v != 0 else { return 0 }
        return v
    }

    /// `x || null` as a string: a truthy value as JS `String()` prints it.
    static func truthyString(_ v: JSONValue?) -> String? {
        jsTruthy(v) ? jsString(v) : nil
    }

    /// JS `a < b` on strings: UTF-16 code units.
    static func precedes(_ a: String, _ b: String) -> Bool {
        a.utf16.lexicographicallyPrecedes(b.utf16)
    }

    /// `a.localeCompare(b)` on days: two keys of ASCII digits and hyphens
    /// compare as bytes (the root collation orders `-` before the digits and
    /// weighs each of them once), anything else through `jsLocaleCompare`.
    static func keyOrder(_ a: String, _ b: String) -> Int {
        func plain(_ s: String) -> Bool {
            s.utf8.allSatisfy { $0 == UInt8(ascii: "-") || ($0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9")) }
        }
        guard plain(a), plain(b) else { return jsLocaleCompare(a, b) }
        if a.utf8.elementsEqual(b.utf8) { return 0 }
        return a.utf8.lexicographicallyPrecedes(b.utf8) ? -1 : 1
    }
}

/// A JS `Map` key (SameValueZero): a string by its code units, a number by
/// its value (+0 and -0 one key, every NaN one key), and each array or
/// object a key of its own, as each decoded one is a distinct object in the
/// JS.
enum JSMapKey: Hashable {
    case null
    case bool(Bool)
    case number(Double)
    /// NaN is its own case: a `Double` NaN is never `==` itself, so as a
    /// `.number` each would be a key of its own.
    case nan
    case string([UInt8])
    case object(Int)

    init(_ v: JSONValue, objects: inout Int) {
        switch v {
        case .null: self = .null
        case .bool(let b): self = .bool(b)
        case .int(let i): self = .number(Double(i))
        case .double(let d): self = d.isNaN ? .nan : .number(d == 0 ? 0 : d)
        case .string(let s): self = .string(Array(s.utf8))
        case .array, .object:
            objects += 1
            self = .object(objects)
        }
    }
}

/// A JS `Map` from strings (told apart by code units) to a tally, in
/// first-seen order.
struct OrderedTally<Value> {
    private(set) var items: [(key: String, value: Value)] = []
    private var index: [[UInt8]: Int] = [:]

    mutating func update(_ key: String, _ body: (Value?) -> Value) {
        let units = Array(key.utf8)
        if let i = index[units] {
            items[i].value = body(items[i].value)
        } else {
            index[units] = items.count
            items.append((key, body(nil)))
        }
    }

    /// `[...map.entries()].sort((a, b) => a[0].localeCompare(b[0]))`.
    func sortedByKey() -> [(key: String, value: Value)] {
        items.stableSorted { Analytics.keyOrder($0.key, $1.key) < 0 }
    }
}
