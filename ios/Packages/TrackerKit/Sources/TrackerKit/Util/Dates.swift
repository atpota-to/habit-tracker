import Foundation

// utils/dates.js (04 §2.12.1): local days, weeks and the small date readers
// the screens share. Every key is a LOCAL civil day `YYYY-MM-DD`, read and
// built through `JSCalendar`, so a week that holds a change of clocks still
// has seven local days.
//
// The JS takes a Date or a string in one parameter; here each is its own
// overload. Where it reads the real clock (`d = new Date()`), the moment is
// a parameter with no default (00 C-31).
//
// What reads a string reads it as `JSCalendar.parseLocal(day:)` and
// `JSDate.parse` do, which is narrower than V8 on purpose (01 §3.6): a day
// key is exactly `YYYY-MM-DD` (V8 also takes `2026-10` and `2026` there),
// and a timestamp names a real calendar day (V8 rolls `2026-02-31T…` into
// March).

/// One day of a `WeekWindow`.
public struct WeekColumn: Sendable, Hashable {
    /// The local day key.
    public var key: String
    /// `Mon 14` on the first column and on today, else the weekday alone.
    public var label: String
    /// Always with the date: `Wed 16`.
    public var long: String
    /// The weekday: `Wed`.
    public var short: String
    public var today: Bool
    /// After today.
    public var future: Bool

    public init(key: String, label: String, long: String, short: String, today: Bool, future: Bool) {
        self.key = key
        self.label = label
        self.long = long
        self.short = short
        self.today = today
        self.future = future
    }
}

/// A Monday-to-Sunday week: `start` is its Monday's first moment and `end`
/// the next Monday's.
public struct WeekWindow: Sendable, Hashable {
    public var start: Date
    public var end: Date
    /// Seven, Monday first.
    public var cols: [WeekColumn]

    public init(start: Date, end: Date, cols: [WeekColumn]) {
        self.start = start
        self.end = end
        self.cols = cols
    }
}

/// The entries of one day, as `groupByDay` cuts a list.
public struct DayBlock: Sendable, Hashable {
    /// The entries' `date`, as written.
    public var date: String
    /// `Sat 19`.
    public var label: String
    /// `today` on today, else empty.
    public var sub: String
    public var count: Int
    public var items: [EntryRef]

    public init(date: String, label: String, sub: String, count: Int, items: [EntryRef]) {
        self.date = date
        self.label = label
        self.sub = sub
        self.count = count
        self.items = items
    }
}

/// utils/dates.js in one time zone and locale.
public struct Dates: Sendable {
    public let cal: JSCalendar
    /// The words of `shortDate`, in the same zone as `cal`.
    public let words: DateWords

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.words = DateWords(locale: locale, cal: cal)
    }

    /// `DAY_SHORT`, by `getDay()`: Sunday first. English on purpose
    /// (04 §2.0.3).
    public static let dayShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    /// `DAY_LONG`.
    public static let dayLong = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// `dayKey`: the local day of a moment.
    public func dayKey(_ d: Date) -> String {
        cal.dayKey(d)
    }

    /// `parseDayKey`: a day key's local midnight (the first moment after it
    /// where the clocks skip midnight), or nil where the JS gives an Invalid
    /// Date. A day its month lacks rolls on (`2026-02-31` is 3 March).
    public func parseDayKey(_ key: String) -> Date? {
        cal.parseLocal(day: key)
    }

    /// `dayName`: `Sat 19`, the short English weekday and the date.
    public func dayName(_ d: Date) -> String {
        let p = cal.parts(of: d)
        return Self.dayShort[p.weekday0] + " " + String(p.day)
    }

    /// `dayName` of a day key. A key that is no day reads `undefined NaN`,
    /// as it does in JS.
    public func dayName(_ key: String) -> String {
        parseDayKey(key).map(dayName) ?? "undefined NaN"
    }

    /// `isoWeek`: the ISO week number (weeks start on Monday, and week 1
    /// holds the year's first Thursday). 1 January 2027 is in week 53.
    public func isoWeek(_ d: Date) -> Int {
        let start = cal.startOfDay(d)
        let weekday = cal.parts(of: start).weekday0
        // The Thursday of the week: setDate(getDate() + 4 - (getDay() || 7)).
        let thursday = cal.addingDays(4 - (weekday == 0 ? 7 : weekday), to: start)
        let jan1 = cal.make(cal.parts(of: thursday).year, 0, 1)
        // Raw milliseconds, as the JS: a change of clocks between the two
        // leaves a fraction of a day, which the ceiling takes up.
        let days = (JSTime.ms(thursday) - JSTime.ms(jan1)) / JSTime.msPerDay
        return Int(((days + 1) / 7).rounded(.up))
    }

    /// `weekWindow`: the Monday-to-Sunday week `anchor` falls in, cut into
    /// seven day columns. `now` flags today's column and the ones after it.
    ///
    /// The columns are `setDate` steps from the Monday, so each is a local
    /// day. Where a zone skipped a whole day (Pacific/Apia, 30 December
    /// 2011) two columns share a key, as they do in JS.
    public func weekWindow(anchor: Date, now: Date) -> WeekWindow {
        let start = cal.startOfWeek(anchor)
        let todayKey = cal.dayKey(now)
        var cols: [WeekColumn] = []
        for i in 0..<7 {
            let day = cal.addingDays(i, to: start)
            let key = cal.dayKey(day)
            let today = JSText.utf8Equal(key, todayKey)
            let short = Self.dayShort[cal.parts(of: day).weekday0]
            let long = dayName(day)
            cols.append(WeekColumn(key: key, label: i == 0 || today ? long : short, long: long, short: short, today: today,
                                   future: Self.jsGreater(key, todayKey)))
        }
        return WeekWindow(start: start, end: cal.addingDays(7, to: start), cols: cols)
    }

    /// `shiftWeek`: `anchor` moved by whole weeks, at the same wall time.
    public func shiftWeek(_ anchor: Date, by delta: Int) -> Date {
        // No Int can overflow on the way: past the range the date stops at
        // the last a JS Date holds, as `addingDays` does.
        let (days, overflow) = delta.multipliedReportingOverflow(by: 7)
        return cal.addingDays(overflow ? (delta < 0 ? Int.min : Int.max) : days, to: anchor)
    }

    /// `weekDays`: the seven days ending today, oldest first. A rolling
    /// week, not a calendar one. `date` is each day's first moment.
    public func weekDays(now: Date) -> [(key: String, date: Date, label: String, today: Bool)] {
        let p = cal.parts(of: now)
        return stride(from: 6, through: 0, by: -1).map { back in
            let day = cal.make(p.year, p.month0, p.day - back)
            return (key: cal.dayKey(day), date: day, label: dayName(day), today: back == 0)
        }
    }

    /// `dateToIso`: a typed `YYYY-MM-DD` as the ISO instant of that day's
    /// local midnight, or nil when the text is not a year, a month and a
    /// day. This is how a goal's deadline and a challenge's dates are
    /// written. Whitespace around the text is dropped; a day its month
    /// lacks rolls on, as in V8.
    public func dateToIso(_ typed: String?) -> String? {
        let text = JSText.trim(typed ?? "")
        guard LocalDay.isValid(text), let date = cal.parseLocal(day: text) else { return nil }
        return ISOTime.string(date)
    }

    /// `isoToDate`: the local day of an ISO instant, `""` for none and for
    /// text that is no date. A deadline written as local midnight reads
    /// back its own day.
    public func isoToDate(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty, let date = JSDate.parse(iso, cal: cal) else { return "" }
        return cal.dayKey(date)
    }

    /// `plusDays`: the local day `n` days after a moment. A negative `n`
    /// goes back.
    public func plusDays(_ n: Int, from: Date) -> String {
        cal.dayKey(cal.addingDays(n, to: from))
    }

    /// `plusDays` from a day key. A key that is no day reads `NaN-NaN-NaN`,
    /// as it does in JS.
    public func plusDays(_ n: Int, fromDay: String) -> String {
        guard let base = parseDayKey(fromDay) else { return "NaN-NaN-NaN" }
        return plusDays(n, from: base)
    }

    /// `hhmm`: the local wall clock `HH:MM` of an ISO stamp, `""` for none
    /// and for text that is no date.
    public func hhmm(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty, let date = JSDate.parse(iso, cal: cal) else { return "" }
        return hhmm(date)
    }

    /// `hhmm` of a moment.
    public func hhmm(_ date: Date) -> String {
        let p = cal.parts(of: date)
        return JSTime.padded(p.hour, 2) + ":" + JSTime.padded(p.minute, 2)
    }

    /// `shortDate`: `Aug 20`, in the locale's own words. A bare day key is
    /// read as a local day, so it never slips a day west of Greenwich;
    /// anything else as an instant. `""` for none and for text that is no
    /// date.
    public func shortDate(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        guard let date = LocalDay.isValid(iso) ? parseDayKey(iso) : JSDate.parse(iso, cal: cal) else { return "" }
        return words.string(date, .monthDayShort)
    }

    /// `weekdayName`: a day key's weekday in full, in English (`Saturday`).
    /// `""` for a key that is no day, where the JS answers `undefined`.
    public func weekdayName(_ key: String) -> String {
        parseDayKey(key).map(weekdayName) ?? ""
    }

    /// `weekdayName` of a moment.
    public func weekdayName(_ d: Date) -> String {
        Self.dayLong[cal.parts(of: d).weekday0]
    }

    /// `groupByDay`: entries that are already in order, cut into day blocks
    /// in the order the days first appear. An entry with no `date`, or an
    /// empty one, is left out; `sub` is `today` on `now`'s day.
    ///
    /// A `date` that is no day still makes a block, labelled
    /// `undefined NaN`, as in JS. (The JS keeps its blocks in a plain
    /// object, so a `date` of `constructor` or `__proto__` throws there;
    /// here it is a block like any other.)
    public func groupByDay(_ entries: [EntryRef], now: Date) -> [DayBlock] {
        let today = cal.dayKey(now)
        var blocks: [DayBlock] = []
        // By code unit, as a JS object's keys are: two dates that are one
        // `String` to Swift (canonically equal) stay two blocks.
        var places: [[UInt8]: Int] = [:]
        for entry in entries {
            guard let date = entry.entry.date, !date.isEmpty else { continue }
            let units = Array(date.utf8)
            if let place = places[units] {
                blocks[place].items.append(entry)
                blocks[place].count += 1
            } else {
                places[units] = blocks.count
                blocks.append(DayBlock(date: date, label: dayName(date), sub: JSText.utf8Equal(date, today) ? "today" : "",
                                       count: 1, items: [entry]))
            }
        }
        return blocks
    }

    /// JS `a > b` on two strings: by UTF-16 code unit.
    private static func jsGreater(_ a: String, _ b: String) -> Bool {
        b.utf16.lexicographicallyPrecedes(a.utf16)
    }
}
