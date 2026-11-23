import Foundation

// utils/analytics.js (04 §1.10, §2.8.1): a tracker's entries as the series
// the charts draw. Stored numbers come out real (`fromStored`), and every
// day is a LOCAL day, as in `Metrics`. The rollup engine is `Rollup.swift`
// and the game helpers are `GameAnalytics.swift`.
//
// `series`, `buckets` and `calendarCells` take `DayValue`s, so number
// entries and the projections below (a day's count of items, its seconds,
// a field's value, a rollup's) share one path.
//
// A record is read here as the JS reads it: its numbers through
// `Number(x) || 0` (`"5"` is 5, `true` is 1), with these exceptions, each
// narrower on purpose and none met in a record this app writes:
// - a `date`, `choice`, `startedAt`, `endedAt`, `createdAt` or `note` that
//   is not a string reads as absent (the typed lenses' rule; the JS keeps
//   such a value, and often throws on it later). `withinRange` alone
//   compares `String(date)`, as the JS does;
// - a day key is exactly `YYYY-MM-DD` (`JSCalendar.parseLocal(day:)`, 01
//   §3.6), and a timestamp is what `JSDate.parse` reads.
// Where the JS is left holding an Invalid Date, the Swift holds nil, and
// the key of such a date is `NaN-NaN-NaN`, as `localKey` writes it.
//
// `dailyCountEntries`, the JS's old name for `dailyItemCounts`, has no
// caller and is not ported.

/// One point of `series`: a logged day, or a day `fillDays` put in.
public struct SeriesPoint: Sendable, Hashable {
    /// The entry's `date` as written, or the local day key of a filled day.
    public var key: String
    /// The key's local midnight; nil where the key is no day (JS: an Invalid Date).
    public var date: Date?
    /// The real value. nil only on a filled day whose `empty` was nil (a gap).
    public var value: Double?
    /// True on a day `fillDays` put in: nothing was logged.
    public var empty: Bool

    public init(key: String, date: Date?, value: Double?, empty: Bool = false) {
        self.key = key
        self.date = date
        self.value = value
        self.empty = empty
    }
}

/// One bar of `buckets`: a day, week, month or year.
public struct Bucket: Sendable, Hashable {
    /// The local day key of the period's first day.
    public var key: String
    /// The period's start. nil for the bar that gathers entries whose date
    /// is no day (JS: an Invalid Date, with the key `NaN-NaN-NaN`).
    public var date: Date?
    /// nil only on a filled bar whose `empty` was nil.
    public var value: Double?
    public var label: String
    /// True on a bar `fillBuckets` put in.
    public var empty: Bool

    public init(key: String, date: Date?, value: Double?, label: String, empty: Bool = false) {
        self.key = key
        self.date = date
        self.value = value
        self.label = label
        self.empty = empty
    }
}

/// One day of the calendar grid.
public struct CalendarCell: Sendable, Hashable {
    public var key: String
    public var date: Date
    /// The day's real value, nil when nothing was logged.
    public var value: Double?
    public var today: Bool
    /// After today.
    public var future: Bool
    /// 0 = Monday ... 6 = Sunday.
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

/// One choice's share of the entries that carry a choice.
public struct ChoiceShare: Sendable, Hashable {
    public var label: String
    public var count: Int
    /// 0...1.
    public var pct: Double

    public init(label: String, count: Int, pct: Double) {
        self.label = label
        self.count = count
        self.pct = pct
    }
}

/// One category's share of the time tracked.
public struct CategoryTime: Sendable, Hashable {
    /// nil for the sessions with no category.
    public var label: String?
    public var seconds: Double
    /// How many sessions.
    public var count: Int
    /// 0...1 of all the seconds; 0 when there are none.
    public var pct: Double

    public init(label: String?, seconds: Double, count: Int, pct: Double) {
        self.label = label
        self.seconds = seconds
        self.count = count
        self.pct = pct
    }
}

/// One session of a day, as the day's list shows it.
public struct DaySession: Sendable, Hashable {
    public var rkey: String
    /// `startedAt`, else `createdAt`.
    public var startedAt: String?
    /// `endedAt`, else `startedAt` plus the seconds, as an ISO string.
    public var endedAt: String?
    public var seconds: Double
    public var category: String?
    public var note: String?
    public var entry: EntryRef

    public init(rkey: String, startedAt: String?, endedAt: String?, seconds: Double, category: String?, note: String?,
                entry: EntryRef) {
        self.rkey = rkey
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.seconds = seconds
        self.category = category
        self.note = note
        self.entry = entry
    }
}

/// A clock stopped on two devices: several sessions of one tracker sharing
/// one `startedAt` (00 §3.16, C-20).
public struct SessionConflict: Sendable, Hashable, Codable {
    public var trackerUri: String
    public var startedAt: String
    /// The stops, earliest `endedAt` first.
    public var sessions: [Stop]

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

/// A bar's period. The JS takes a string, and any other string counts by
/// the day: map such a value to `.day`.
public enum BucketPeriod: String, Sendable, CaseIterable {
    case day, week, month, year
}

/// How a bar's values become one. The JS takes a string, and any other
/// string adds them up: map such a value to `.sum`.
public enum BucketAggregation: String, Sendable, CaseIterable {
    case sum, mean, max, min, last, count
}

/// utils/analytics.js in one time zone and locale.
public struct Analytics: Sendable {
    public let cal: JSCalendar
    /// The words of the bar labels, in the same zone as `cal`.
    public let words: DateWords

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.words = DateWords(locale: locale, cal: cal)
    }

    /// `MAX_DENSE_DAYS`: about five years of days.
    static let maxDenseDays = 1830
    /// `MAX_DENSE_BUCKETS`: about ten years of weeks.
    static let maxDenseBuckets = 520

    // MARK: - Days

    /// `localKey`: the local day of a moment.
    public func localKey(_ d: Date) -> String {
        cal.dayKey(d)
    }

    /// `parseDay`: a day key's local midnight, or nil where the JS gives an
    /// Invalid Date.
    public func parseDay(_ key: String) -> Date? {
        cal.parseLocal(day: key)
    }

    // MARK: - Projections

    /// `dailyItemCounts`: how many entries each day holds, oldest day
    /// first, as the entry shape the numeric pipeline reads. An entry with
    /// no date, or an empty one, is left out.
    public static func dailyItemCounts(_ e: [EntryRef]) -> [DayValue] {
        var byDate = JSStringMap<Double>()
        for entry in e {
            guard let date = entry.value["date"]?.stringValue, !date.isEmpty else { continue }
            byDate.update(date, default: 0) { $0 += 1 }
        }
        return sortedByDate(byDate)
    }

    /// `dailyDurationTotals`: the seconds tracked each day, oldest day
    /// first. An entry with no date or no value (absent or `null`) is left
    /// out.
    public static func dailyDurationTotals(_ e: [EntryRef]) -> [DayValue] {
        var byDate = JSStringMap<Double>()
        for entry in e {
            guard let date = entry.value["date"]?.stringValue, !date.isEmpty,
                  let value = entry.value["value"], !value.isNull
            else { continue }
            // (byDate.get(d) || 0) + (Number(value) || 0): a total that has become NaN
            // (Infinity and -Infinity on one day) starts again from 0.
            byDate.update(date, default: 0) { $0 = MetricMath.numberOrZero($0) + MetricMath.numberOrZero(value) }
        }
        return sortedByDate(byDate)
    }

    private static func sortedByDate(_ byDate: JSStringMap<Double>) -> [DayValue] {
        zip(byDate.keys, byDate.values)
            .map { DayValue(date: $0, value: $1) }
            .stableSorted { jsLocaleCompare($0.date ?? "", $1.date ?? "") < 0 }
    }

    /// `fieldSeries`: one dataset field's real value for each row that has
    /// it, sorted by date. A row's first cell of that key is the one read;
    /// when it holds no value the row is left out.
    public static func fieldSeries(_ e: [EntryRef], fieldKey: String, scale: Int) -> [DayValue] {
        var out: [DayValue] = []
        for entry in e {
            guard let date = entry.value["date"]?.stringValue else { continue }
            let cells = entry.value["fields"]?.arrayValue ?? []
            // .find((f) => f?.key === fieldKey)
            let cell = cells.first { cell in
                guard let key = cell.objectValue?["key"]?.stringValue else { return false }
                return JSText.utf8Equal(key, fieldKey)
            }
            guard let value = cell?.objectValue?["value"], !value.isNull else { continue }
            out.append(DayValue(date: date, value: fromStored(MetricMath.numberOrZero(value), scale: scale)))
        }
        return out.stableSorted { jsLocaleCompare($0.date ?? "", $1.date ?? "") < 0 }
    }

    /// `rollupSeries`: a rollup worked out for each row over its real field
    /// values, sorted by date. `fieldScales` gives each field's scale, and
    /// its keys are the names the expression may use (any name, when it is
    /// empty). No points for a rollup with no expression or one that does
    /// not parse.
    ///
    /// Every row with a date gives a point: a field the row lacks reads 0
    /// (`reps * weight` with no weight is 0). `DatasetSchema.rowRollup` is
    /// the other reading, which leaves such a row out (04 fact 7).
    public static func rollupSeries(_ e: [EntryRef], rollup: RollupDef, fieldScales: [String: Int]) -> [DayValue] {
        let written = rollup.raw["expr"]
        guard jsTruthy(written), let ast = try? Rollup.parse(jsString(written), fieldKeys: Array(fieldScales.keys)) else { return [] }
        var out: [DayValue] = []
        for entry in e {
            guard let date = entry.value["date"]?.stringValue else { continue }
            var values: [String: Double] = [:]
            for cell in entry.value["fields"]?.arrayValue ?? [] {
                guard let object = cell.objectValue, let key = object["key"], !key.isNull,
                      let value = object["value"], !value.isNull
                else { continue }
                let name = jsString(key)
                // A JS object takes no number under this name, so the field reads 0 there.
                if name == "__proto__" { continue }
                values[name] = fromStored(MetricMath.numberOrZero(value), scale: fieldScales[name] ?? 0)
            }
            out.append(DayValue(date: date, value: Rollup.eval(ast, values)))
        }
        return out.stableSorted { jsLocaleCompare($0.date ?? "", $1.date ?? "") < 0 }
    }

    // MARK: - Range

    /// `withinRange`: the entries of the last `rangeDays` days ending on the
    /// day `now` is in; every entry when `rangeDays` is 0.
    ///
    /// The window has a start and no end. Dates are compared as text, so an
    /// entry with no date reads `undefined` and is kept. A window too long
    /// to have a start (JS: an Invalid Date) keeps only the entries whose
    /// date sorts after `NaN-NaN-NaN`, which no day key does.
    public func withinRange(_ e: [EntryRef], rangeDays: Int, now: Date) -> [EntryRef] {
        guard let cutoff = cutoffKey(rangeDays: rangeDays, now: now) else { return e }
        return e.filter { MetricMath.textAtLeast(jsString($0.value["date"]), cutoff) }
    }

    /// The same over `DayValue`s. An entry with no date is kept here too;
    /// `series` then drops it.
    public func withinRange(_ e: [DayValue], rangeDays: Int, now: Date) -> [DayValue] {
        guard let cutoff = cutoffKey(rangeDays: rangeDays, now: now) else { return e }
        return e.filter { MetricMath.textAtLeast($0.date ?? "undefined", cutoff) }
    }

    /// The first day of the window, as a key; nil when there is no window.
    private func cutoffKey(rangeDays: Int, now: Date) -> String? {
        rangeDays == 0 ? nil : cal.dayKeyOrInvalid(cutoff(rangeDays: rangeDays, now: now))
    }

    /// `cutoff.setDate(cutoff.getDate() - (Number(rangeDays) - 1))` from the
    /// start of `now`'s day.
    private func cutoff(rangeDays: Int, now: Date) -> Date? {
        cal.settingDayOrInvalid(of: cal.startOfDay(now)) { $0 - (Double(rangeDays) - 1) }
    }

    // MARK: - Series

    /// `series`: a point for each logged day in the range, oldest first,
    /// with real values. Several entries on one day stay several points.
    /// With `fill`, the days between are put in (`fillDays`).
    public func series(_ e: [DayValue], rangeDays: Int = 0, scale: Int = 0, fill: Bool = false, empty: Double? = 0,
                       now: Date) -> [SeriesPoint] {
        var points: [SeriesPoint] = []
        for entry in withinRange(e, rangeDays: rangeDays, now: now) {
            guard let date = entry.date else { continue }
            points.append(SeriesPoint(key: date, date: parseDay(date),
                                      value: fromStored(MetricMath.numberOrZero(entry.value), scale: scale)))
        }
        points = points.stableSorted { jsLocaleCompare($0.key, $1.key) < 0 }
        return fill ? fillDays(points, rangeDays: rangeDays, empty: empty, now: now) : points
    }

    /// `fillDays`: one point for every day of the window, the days with
    /// nothing logged included (`empty: true`, worth `empty`: 0 for a count,
    /// nil for a measure, where a missing day is a gap and not a zero).
    ///
    /// With `rangeDays` the window is that many days ending today, and never
    /// cuts a point after today; without, it is the span the points cover.
    /// At most 1830 days, the newest kept. Where two points share a day the
    /// last stands. No points at all when the first or the last key is no
    /// day.
    public func fillDays(_ p: [SeriesPoint], rangeDays: Int = 0, empty: Double? = 0, now: Date) -> [SeriesPoint] {
        let points = p.stableSorted { jsLocaleCompare($0.key, $1.key) < 0 }
        let todayKey = cal.dayKey(now)
        let firstKey = points.first?.key ?? todayKey
        let lastKey = points.last?.key ?? todayKey
        guard let end = parseDay(rangeDays > 0 && MetricMath.textAfter(todayKey, lastKey) ? todayKey : lastKey),
              var start = parseDay(firstKey)
        else { return [] }
        if rangeDays > 0, let cutoff = cutoff(rangeDays: rangeDays, now: now), cutoff < start { start = cutoff }
        // A day of 23 or 25 hours: the span is rounded, not cut.
        if jsRound((JSTime.ms(end) - JSTime.ms(start)) / JSTime.msPerDay) + 1 > Double(Self.maxDenseDays) {
            start = cal.addingDays(-(Self.maxDenseDays - 1), to: end)
        }

        var known = JSStringMap<SeriesPoint>()
        for point in points { known.set(point.key, point) }
        var out: [SeriesPoint] = []
        var d = start
        while d <= end {
            let key = cal.dayKey(d)
            out.append(known[key] ?? SeriesPoint(key: key, date: d, value: empty, empty: true))
            let next = cal.addingDays(1, to: d)
            guard next > d else { break }
            d = next
        }
        return out
    }

    // MARK: - Buckets

    /// `bucketStart`.
    private func bucketStart(_ d: Date, _ period: BucketPeriod) -> Date {
        switch period {
        case .week:
            return cal.startOfWeek(d)
        case .month:
            let p = cal.parts(of: d)
            return cal.make(p.year, p.month0, 1)
        case .year:
            return cal.make(cal.parts(of: d).year, 0, 1)
        case .day:
            return cal.startOfDay(d)
        }
    }

    /// `stepBucket`: one period on (`direction` 1) or back (-1).
    private func stepBucket(_ d: Date, _ period: BucketPeriod, _ direction: Int) -> Date {
        switch period {
        case .week: cal.addingDays(7 * direction, to: d)
        case .month: cal.addingMonths(direction, to: d)
        case .year: cal.addingYears(direction, to: d)
        case .day: cal.addingDays(direction, to: d)
        }
    }

    /// `bucketLabel`: the year for a year, `Oct 26` for a month, `Oct 12`
    /// for a week or a day, in the locale's words.
    public func bucketLabel(_ d: Date, _ period: BucketPeriod) -> String {
        switch period {
        case .year: String(cal.parts(of: d).year)
        case .month: words.string(d, .monthYear2)
        case .week, .day: words.string(d, .monthDayShort)
        }
    }

    /// `bucketLabel` of a start that may be an Invalid Date.
    private func bucketLabel(_ d: Date?, _ period: BucketPeriod) -> String {
        guard let d else { return period == .year ? "NaN" : "Invalid Date" }
        return bucketLabel(d, period)
    }

    /// `reduce`: a bar's values as one number. 0 for none.
    private static func reduce(_ values: [Double], _ aggregation: BucketAggregation) -> Double {
        guard let first = values.first, let last = values.last else { return 0 }
        switch aggregation {
        case .mean:
            return values.reduce(0, +) / Double(values.count)
        case .max:
            // Math.max: NaN if any is NaN, and +0 above -0.
            return values.dropFirst().reduce(first) { top, value in
                top.isNaN || value.isNaN ? .nan : value > top || (value == top && top.sign == .minus) ? value : top
            }
        case .min:
            return values.dropFirst().reduce(first) { low, value in
                low.isNaN || value.isNaN ? .nan : value < low || (value == low && value.sign == .minus) ? value : low
            }
        case .last:
            return last
        case .count:
            return Double(values.count)
        case .sum:
            return values.reduce(0, +)
        }
    }

    /// `buckets`: one bar for each period that holds an entry in the range,
    /// oldest first. With `fill`, the periods between are put in
    /// (`fillBuckets`).
    ///
    /// Entries whose date is no day gather in one bar with the key
    /// `NaN-NaN-NaN`, no `date` and the label `Invalid Date` (`NaN` for a
    /// year), sorted last, as in the JS.
    public func buckets(_ e: [DayValue], period: BucketPeriod = .week, aggregation: BucketAggregation = .sum,
                        rangeDays: Int = 0, scale: Int = 0, fill: Bool = false, empty: Double? = 0, now: Date) -> [Bucket] {
        var groups = JSStringMap<(date: Date?, values: [Double])>()
        for entry in withinRange(e, rangeDays: rangeDays, now: now) {
            guard let date = entry.date else { continue }
            let start = parseDay(date).map { bucketStart($0, period) }
            let value = fromStored(MetricMath.numberOrZero(entry.value), scale: scale)
            groups.update(cal.dayKeyOrInvalid(start), default: (start, [])) { $0.values.append(value) }
        }
        let bars = zip(groups.keys, groups.values)
            .map { key, group in
                Bucket(key: key, date: group.date, value: Self.reduce(group.values, aggregation),
                       label: bucketLabel(group.date, period))
            }
            .stableSorted { jsLocaleCompare($0.key, $1.key) < 0 }
        return fill ? fillBuckets(bars, period: period, rangeDays: rangeDays, empty: empty, now: now) : bars
    }

    /// `fillBuckets`: one bar for every period of the window, the periods
    /// with nothing logged included (`empty: true`, worth `empty`). At most
    /// 520 bars, the newest kept. No bars at all when the first or the last
    /// bar has no `date`.
    public func fillBuckets(_ b: [Bucket], period: BucketPeriod = .week, rangeDays: Int = 0, empty: Double? = 0, now: Date)
        -> [Bucket] {
        let bars = b.stableSorted { jsLocaleCompare($0.key, $1.key) < 0 }
        let today = cal.startOfDay(now)
        // `bars.length ? bars[bars.length - 1].date : today`, which may be an Invalid Date.
        let last: Date? = bars.isEmpty ? today : bars[bars.count - 1].date
        guard let last else { return [] }
        let end = bucketStart(rangeDays > 0 && today > last ? today : last, period)
        guard let first = bars.isEmpty ? end : bars[0].date else { return [] }
        var start = bucketStart(first, period)
        if rangeDays > 0, let cutoff = cutoff(rangeDays: rangeDays, now: now) {
            let cutoffStart = bucketStart(cutoff, period)
            if cutoffStart < start { start = cutoffStart }
        }

        var known = JSStringMap<Bucket>()
        for bar in bars { known.set(bar.key, bar) }
        // Walked backwards, so a window that is too long keeps its newest end.
        // Where a zone skipped a day (Pacific/Apia, 30 December 2011) the
        // step back from the day after lands on that day again, and its bar
        // repeats until the 520 are full, as in the JS.
        var out: [Bucket] = []
        var d = end
        while d >= start, out.count < Self.maxDenseBuckets {
            let key = cal.dayKey(d)
            out.append(known[key] ?? Bucket(key: key, date: d, value: empty, label: bucketLabel(d, period), empty: true))
            d = stepBucket(d, period, -1)
        }
        return out.reversed()
    }

    // MARK: - Calendar

    /// `calendarCells`: a cell for each day of the last `weeks` weeks, each
    /// week Monday to Sunday, ending with the Sunday of `now`'s week. A
    /// day's value is its last entry's.
    ///
    /// No cells for `weeks` of 0 or less, or for so many that the first day
    /// is past what a Date holds. Short of that the count is not capped, as
    /// in the JS: a caller that takes `weeks` from a record bounds it.
    public func calendarCells(_ e: [DayValue], weeks: Int = 26, scale: Int = 0, now: Date) -> [CalendarCell] {
        var values: [String: Double] = [:]
        for entry in e {
            if let date = entry.date { values[date] = fromStored(MetricMath.numberOrZero(entry.value), scale: scale) }
        }
        let end = cal.addingDays(6, to: cal.startOfWeek(cal.startOfDay(now)))
        guard let start = cal.settingDayOrInvalid(of: end, { $0 - (Double(weeks) * 7 - 1) }) else { return [] }
        let todayKey = cal.dayKey(now)
        var cells: [CalendarCell] = []
        var d = start
        while d <= end {
            let key = cal.dayKey(d)
            cells.append(CalendarCell(key: key, date: d, value: values[key], today: key == todayKey,
                                      future: MetricMath.textAfter(key, todayKey),
                                      weekday: (cal.parts(of: d).weekday0 + 6) % 7))
            let next = cal.addingDays(1, to: d)
            guard next > d else { break }
            d = next
        }
        return cells
    }

    /// `maxValue`: the largest finite value, and never below 0. A nil is
    /// JS `null`, which counts as 0.
    public static func maxValue(_ values: [Double?]) -> Double {
        var top = 0.0
        for value in values {
            let number = value ?? 0
            if number.isFinite, number > top { top = number }
        }
        return top
    }

    // MARK: - Choices and time

    /// `ch == null || ch === '' ? null : ch`: an entry's choice as a label.
    /// A choice that is not a string is none (see the top of the file).
    static func choiceLabel(_ entry: EntryRef) -> String? {
        guard let choice = entry.value["choice"]?.stringValue, !choice.isEmpty else { return nil }
        return choice
    }

    /// `distributionByChoice`: how often each choice was picked, the most
    /// picked first, then by name. `pct` is the share of the entries that
    /// carry a choice.
    public static func distributionByChoice(_ e: [EntryRef]) -> [ChoiceShare] {
        var counts = JSStringMap<Int>()
        var total = 0
        for entry in e {
            guard let choice = choiceLabel(entry) else { continue }
            counts.update(choice, default: 0) { $0 += 1 }
            total += 1
        }
        return zip(counts.keys, counts.values)
            .map { ChoiceShare(label: $0, count: $1, pct: total > 0 ? Double($1) / Double(total) : 0) }
            .stableSorted { a, b in
                a.count != b.count ? a.count > b.count : jsLocaleCompare(a.label, b.label) < 0
            }
    }

    /// `durationByCategory`: where the time of the range went, the largest
    /// share first, then by name (the sessions with no category sort as
    /// `null`).
    public func durationByCategory(_ e: [EntryRef], rangeDays: Int = 0, now: Date) -> [CategoryTime] {
        var named = JSStringMap<Int>()                       // a label's place in `groups`
        var unnamed: Int?
        var groups: [CategoryTime] = []
        var total = 0.0
        for entry in withinRange(e, rangeDays: rangeDays, now: now) {
            let label = Self.choiceLabel(entry)
            let seconds = MetricMath.numberOrZero(entry.value["value"])
            let at: Int
            if let found = label.map({ named[$0] }) ?? unnamed {
                at = found
            } else {
                at = groups.count
                groups.append(CategoryTime(label: label, seconds: 0, count: 0, pct: 0))
                if let label { named.set(label, at) } else { unnamed = at }
            }
            groups[at].seconds += seconds
            groups[at].count += 1
            total += seconds
        }
        // `total ? g.seconds / total : 0`: 0 for a total of 0 or NaN.
        let whole = total
        return groups
            .map { group in
                var group = group
                group.pct = whole == 0 || whole.isNaN ? 0 : group.seconds / whole
                return group
            }
            .stableSorted { a, b in
                // b.seconds - a.seconds || String(a.label).localeCompare(String(b.label))
                let bySeconds = b.seconds - a.seconds
                if bySeconds != 0, !bySeconds.isNaN { return bySeconds < 0 }
                return jsLocaleCompare(a.label ?? "null", b.label ?? "null") < 0
            }
    }

    /// `sessionsForDay`: the sessions of one local day, by start.
    ///
    /// An instance method: a `startedAt` with no offset is local time, so
    /// finding the end of a session with no `endedAt` reads the zone.
    ///
    /// Where the JS throws (the end is past what a Date holds, from a
    /// `value` no clock writes), `endedAt` is nil here.
    public func sessionsForDay(_ e: [EntryRef], _ dateKey: String) -> [DaySession] {
        var out: [DaySession] = []
        for entry in e {
            let value = entry.value
            guard let date = value["date"]?.stringValue, JSText.utf8Equal(date, dateKey) else { continue }
            let seconds = MetricMath.numberOrZero(value["value"])
            let startedAt = Self.text(value["startedAt"]) ?? Self.text(value["createdAt"])
            var endedAt = Self.text(value["endedAt"])
            if endedAt == nil, let startedAt, let start = JSDate.parse(startedAt, cal: cal) {
                // new Date(t + seconds * 1000).toISOString()
                let end = (JSTime.ms(start) + seconds * 1000).rounded(.towardZero)
                if abs(end) <= JSTime.maxMs { endedAt = ISOTime.string(JSTime.date(ms: end)) }
            }
            out.append(DaySession(rkey: entry.rkey, startedAt: startedAt, endedAt: endedAt, seconds: seconds,
                                  category: Self.choiceLabel(entry), note: Self.text(value["note"]), entry: entry))
        }
        return out.stableSorted { jsLocaleCompare($0.startedAt ?? "", $1.startedAt ?? "") < 0 }
    }

    /// JS `x || null` for a value that should be a string: nil for none,
    /// for an empty one, and for anything that is not a string.
    private static func text(_ value: JSONValue?) -> String? {
        guard let text = value?.stringValue, !text.isEmpty else { return nil }
        return text
    }

    /// `findSessionConflicts`: within each tracker, the entries that have
    /// both a `startedAt` and an `endedAt` and share the exact `startedAt`
    /// with another. Whatever the entry's kind.
    ///
    /// The JS walks the store's map in the order trackers were put in. A
    /// Swift dictionary has no such order, so the trackers come in the order
    /// of their URIs (00 C-19); within one tracker the conflicts come in the
    /// order their `startedAt` was first met.
    public static func findSessionConflicts(_ byTracker: [String: [EntryRef]]) -> [SessionConflict] {
        var conflicts: [SessionConflict] = []
        for trackerUri in byTracker.keys.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }) {
            var byStart = JSStringMap<[SessionConflict.Stop]>()
            for entry in byTracker[trackerUri] ?? [] {
                guard let startedAt = text(entry.value["startedAt"]), let endedAt = text(entry.value["endedAt"]) else { continue }
                let stop = SessionConflict.Stop(rkey: entry.rkey, endedAt: endedAt,
                                                seconds: MetricMath.numberOrZero(entry.value["value"]))
                byStart.update(startedAt, default: []) { $0.append(stop) }
            }
            for (startedAt, sessions) in zip(byStart.keys, byStart.values) where sessions.count > 1 {
                conflicts.append(SessionConflict(
                    trackerUri: trackerUri, startedAt: startedAt,
                    sessions: sessions.stableSorted { jsLocaleCompare($0.endedAt, $1.endedAt) < 0 }))
            }
        }
        return conflicts
    }
}
