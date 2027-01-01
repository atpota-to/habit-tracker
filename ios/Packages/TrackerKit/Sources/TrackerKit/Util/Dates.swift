// `src/utils/dates.js` (docs/ios/port/04-utils-core.md §1.12, §2.12.1, §3.3):
// local days, weeks and the small date readers the screens share, plus a
// route's day in words (`routeDayWords`, web P8.6) and a goal's stored days
// (`dayStamp`, `stampDay`, web P9.2: noon UTC, the same day in every zone).
//
// LOCAL DAYS. Every key is a local civil day `YYYY-MM-DD` in `cal`'s zone (the
// day `todayLocalDate`, `analytics.localKey` and the per-day entry rkey use).
// A key reads back as its local midnight through `parseDayKey`, never as UTC
// midnight. Day steps go through `JSCalendar` (`setDate` keeps the wall time
// and is DST-safe), `plusDays` on the day count as V8 does (`JSCalendar`
// clamps a day of the month past ±10⁸); `isoWeek` and `routeDayWords`
// subtract milliseconds, as the JS does (04 §2.0.1).
//
// `dayName`, `weekdayName` and `routeDayWords` are English whatever the
// locale (`DAY_SHORT`, `DAY_LONG`, `MONTH_SHORT`); only `shortDate` speaks
// the locale, through `words`.
//
// Invalid input reads as the JS reads it where the JS returns words: a day
// key no date parse takes names `"undefined NaN"` (`dayName`) and
// `"undefined"` (`weekdayName`), and `plusDays` from one is `"NaN-NaN-NaN"`.
// Text the JS parses leniently and 01's `JSDate` refuses (V8's legacy forms,
// `"Oct 18 2026"`, `"2026/10/18"`, an impossible day in a date-time; C-115,
// C-180) reads as no date in `isoToDate`, `hhmm` and `shortDate`. The JS's
// own `${key}T00:00:00` and `${key}T12:00:00` forms are read here as V8
// reads them (`esDay`): ECMAScript's date-only forms with V8's extended year,
// a day past the month's end rolling on (`2026-02-31` is 3 March), and
// nothing else (no legacy form survives the added time).

import Foundation

/// One of a week's seven columns (`weekWindow`).
public struct WeekColumn: Sendable, Hashable {
    /// The day key.
    public var key: String
    /// `"Mon 14"` on the first column and on today, else the weekday alone (`"Tue"`).
    public var label: String
    /// Always with the date: `"Wed 16"`.
    public var long: String
    /// The weekday: `"Wed"`.
    public var short: String
    public var today: Bool
    /// The key is after today's.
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

/// The Monday-to-Sunday week an anchor falls in (`weekWindow`).
public struct WeekWindow: Sendable, Hashable {
    /// Monday's local midnight.
    public var start: Date
    /// The next Monday's local midnight.
    public var end: Date
    /// Monday to Sunday.
    public var cols: [WeekColumn]

    public init(start: Date, end: Date, cols: [WeekColumn]) {
        self.start = start
        self.end = end
        self.cols = cols
    }
}

/// One day of `groupByDay`.
public struct DayBlock: Sendable, Hashable {
    /// The entries' `date` (`String(date)` when the record holds another kind of value).
    public var date: String
    /// `dayName` of the day: `"Sat 19"`.
    public var label: String
    /// `"today"` on today, else `""`.
    public var sub: String
    public var count: Int
    /// In the order given.
    public var items: [EntryRef]

    public init(date: String, label: String, sub: String, count: Int, items: [EntryRef]) {
        self.date = date
        self.label = label
        self.sub = sub
        self.count = count
        self.items = items
    }
}

/// `dates.js` in one zone (`cal`) and, for `shortDate`, one locale (`words`).
public struct Dates: Sendable {
    public let cal: JSCalendar
    public let words: DateWords

    /// Public, as 05 and 07 build it per call (C-31; 00 review notes).
    /// `words` gives `shortDate` its locale; every day, `shortDate`'s
    /// included, is read and printed in `cal`'s zone.
    public init(cal: JSCalendar, words: DateWords) {
        self.cal = cal
        self.words = words
    }

    /// `DAY_SHORT`, by `getDay()` (0 = Sunday).
    public static let dayShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    /// `DAY_LONG`, by `getDay()`.
    public static let dayLong = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    /// `MONTH_SHORT`, by `getMonth()`: English, never the locale's.
    public static let monthShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// `dayKey(d)`: `"2026-09-19"`, the local day (year unpadded, C-71).
    public func dayKey(_ d: Date) -> String {
        cal.dayKey(d)
    }

    /// `parseDayKey(key)`: `` new Date(`${key}T00:00:00`) ``, the key's local
    /// midnight (`2026-02-31` rolls to 3 March, as V8 rolls it; `2026-10` and
    /// `2026` are the first of the month and of the year; V8's extended year
    /// reads too, `+002026-10-18`, `+002026-10`, `-000001`), or nil for an
    /// Invalid Date (`esDay`).
    public func parseDayKey(_ key: String) -> Date? {
        localTime(key, hour: 0)
    }

    /// `dayName(d)`: `"Sat 19"`, the short weekday and the day of the month.
    public func dayName(_ d: Date) -> String {
        let p = cal.parts(of: d)
        return "\(Dates.dayShort[p.weekday0]) \(p.day)"
    }

    /// `dayName(key)`: the key's local day as `dayName`; `"undefined NaN"`
    /// for a key `parseDayKey` refuses, as the JS prints it.
    public func dayName(_ key: String) -> String {
        guard let d = parseDayKey(key) else { return "undefined NaN" }
        return dayName(d)
    }

    /// `isoWeek(d)`: the ISO week number (Monday weeks; the week holding the
    /// year's first Thursday is 1): the Thursday of `d`'s week, then
    /// `Math.ceil(((thursday - jan1) / 86400000 + 1) / 7)` in milliseconds,
    /// as the JS does (2026-12-31 and 2027-01-01 are week 53).
    public func isoWeek(_ d: Date) -> Int {
        let midnight = cal.startOfDay(d)
        let weekday = cal.parts(of: midnight).weekday0
        let thursday = cal.addingDays(4 - (weekday == 0 ? 7 : weekday), to: midnight)
        // `new Date(y, 0, 1)`: the constructor, so a year 0…99 is 1900 + y, as in JS.
        let jan1 = cal.make(cal.parts(of: thursday).year, 0, 1)
        let days = Double(JSEpoch.ms(thursday) - JSEpoch.ms(jan1)) / Double(JSEpoch.msPerDay)
        return Int(((days + 1) / 7).rounded(.up))
    }

    /// `weekWindow(anchor, now)`: the Monday-to-Sunday week `anchor` falls in,
    /// its local midnights and seven columns; `now` marks today's column and
    /// the future ones.
    public func weekWindow(anchor: Date, now: Date) -> WeekWindow {
        let start = cal.startOfWeek(anchor)
        let end = cal.addingDays(7, to: start)
        let todayKey = dayKey(now)
        var cols: [WeekColumn] = []
        for i in 0 ..< 7 {
            let day = cal.addingDays(i, to: start)
            let key = dayKey(day)
            let today = key == todayKey
            let short = Dates.dayShort[cal.parts(of: day).weekday0]
            cols.append(WeekColumn(key: key, label: i == 0 || today ? dayName(day) : short, long: dayName(day),
                                   short: short, today: today, future: key > todayKey))
        }
        return WeekWindow(start: start, end: end, cols: cols)
    }

    /// `shiftWeek(anchor, delta)`: `delta` whole weeks on (or back), keeping
    /// the wall time.
    public func shiftWeek(_ anchor: Date, by delta: Int) -> Date {
        cal.addingDays(Dates.boundedDays(delta, times: 7), to: anchor)
    }

    /// `weekDays(now)`: the seven days ending today, oldest first, today last
    /// (a rolling week): each `new Date(y, m, d - i)`.
    public func weekDays(now: Date) -> [(key: String, date: Date, label: String, today: Bool)] {
        let p = cal.parts(of: now)
        return (0 ... 6).reversed().map { i in
            let d = cal.make(p.year, p.month0, p.day - i)
            return (key: dayKey(d), date: d, label: dayName(d), today: i == 0)
        }
    }

    /// `dateToIso(d)`: a typed `YYYY-MM-DD` (trimmed, ASCII digits) to the
    /// ISO instant of its local midnight (`"2026-10-31"` →
    /// `"2026-10-31T00:00:00.000Z"` in London), or nil when it isn't one (a
    /// month past 12 or a day past 31; a day past the month's end rolls). How
    /// the spec parser's `by` date is written (`spec.js#parseSpec`). A goal's
    /// days are `dayStamp`s since P9.2 (D-30), and a challenge's dates are
    /// `Groups.dayIso`'s noon UTC (06).
    public func dateToIso(_ typed: String?) -> String? {
        let s = JSText.trim(typed ?? "")
        guard LocalDay.isValid(s), let midnight = cal.parseLocal(day: s) else { return nil }
        return ISOTime.string(midnight)
    }

    /// `isoToDate(iso)`: an ISO instant's local day (`""` for nothing or a
    /// string the date parse refuses). A deadline written as local midnight
    /// reads back as its day, west of Greenwich too.
    public func isoToDate(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty, let d = JSDate.parse(iso, cal: cal) else { return "" }
        return dayKey(d)
    }

    /// `dayStamp(key)` (P9.2, D-30): a calendar day as a goal stores it (By
    /// when, a checkpoint's date, the plan's `startDate`), its noon UTC, so
    /// the date part is the same day for every reader in every zone
    /// (`"2026-10-31"` → `"2026-10-31T12:00:00.000Z"`). The key is trimmed
    /// (JS whitespace) and must be `YYYY-MM-DD` in ASCII digits naming a real
    /// day of the proleptic Gregorian calendar, years 0000…9999 (`0000-02-29`
    /// is one); nil for anything else, a rolled day such as `2026-02-31`
    /// included (the JS's `toISOString().slice(0, 10) !== s`). No zone: the
    /// same in every one.
    public static func dayStamp(_ key: String?) -> String? {
        let s = JSText.trim(key ?? "")
        guard let ymd = JSEpoch.isoDay(s), (1 ... 12).contains(ymd.month), (1 ... 31).contains(ymd.day) else {
            return nil
        }
        // `new Date(`${s}T12:00:00.000Z`)`: V8 reads month 1…12 and day 1…31
        // and rolls a day past the month's end; the round trip refuses it.
        let days = JSEpoch.daysFromCivil(year: ymd.year, month: ymd.month, day: ymd.day)
        guard let stamp = ISOTime.string(ms: Double(days * JSEpoch.msPerDay + 12 * 3_600_000)),
              stamp.utf8.prefix(10).elementsEqual(s.utf8) else { return nil }
        return stamp
    }

    /// `dayStamp(key)` over a raw value, as the JS reads one: `String(key ||
    /// '')` (`jsTruthy`, then `jsString`), so a falsy value is nil and an
    /// array of one day key is that key.
    public static func dayStamp(raw: JSONValue?) -> String? {
        dayStamp(jsTruthy(raw) ? jsString(raw) : "")
    }

    /// `isDayStamp(iso, key)`: is `iso` only the day `key` (its noon in UTC,
    /// in any form of ISO), and no time anything happened? What an automatic
    /// figure carries, and keeps when it is changed by hand since.
    public static func isDayStamp(_ iso: String?, day key: String?, cal: JSCalendar) -> Bool {
        guard let noon = dayStamp(key), let at = JSDate.parseMs(iso, cal: cal) else { return false }
        return at == JSDate.parseMs(noon, cal: cal)
    }

    /// `isDayOnly(item)`: the same for a feed item. What started at a time has
    /// one, at noon too.
    public static func isDayOnly(_ item: FeedItem, cal: JSCalendar) -> Bool {
        (item.startedAt ?? "").isEmpty && isDayStamp(item.createdAt, day: item.date, cal: cal)
    }

    /// `countedAt(item)`: when a feed item that is only its day was counted,
    /// in epoch milliseconds: when the index last heard of it (`indexedAt`: it
    /// is written again each time its count changes), as long as its day
    /// wasn't over by then in `cal`'s zone. nil otherwise: a day counted to
    /// its end the morning after was not logged that morning, and an item the
    /// index never gave has no such moment.
    public static func countedAt(_ item: FeedItem, cal: JSCalendar) -> Double? {
        guard isDayOnly(item, cal: cal), let heard = JSDate.parseMs(item.indexedAt, cal: cal),
              let end = dayEnd(item.date, cal: cal), heard <= end else { return nil }
        return heard
    }

    /// `dayEnd(key)`: the last millisecond of the local day `key`; nil when it
    /// names none.
    public static func dayEnd(_ key: String?, cal: JSCalendar) -> Double? {
        guard let first = key.flatMap({ cal.parseLocal(day: $0) }) else { return nil }
        return Double(JSEpoch.ms(cal.startOfDay(cal.addingDays(1, to: first))) - 1)
    }

    /// `stampDay(iso)` (P9.2): the day a goal's stored date names, `""` for
    /// none. A day stamp, `YYYY-MM-DDT12:00:00Z` or `…T12:00:00.000Z` in
    /// ASCII digits exactly, gives its first ten characters unvalidated
    /// (`"2026-02-31T12:00:00Z"` → `"2026-02-31"`); anything else is
    /// `isoToDate`, the local day in `cal`'s zone of an older full instant (a
    /// deadline written as local midnight before P9.2, a preset's "in 365
    /// days", a start stamped as the moment it was set), with `isoToDate`'s
    /// differences from V8 (04 §2.12.1: a form 01's `JSDate` refuses is `""`,
    /// and the local day follows the platform's zone data, as V8 follows ICU's).
    public func stampDay(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        if let day = Dates.noonStampDay(iso) { return day }
        return isoToDate(iso)
    }

    /// `stampDay(iso)` over a raw value, as the JS reads one: a falsy value
    /// is `""`, anything else its `String(iso)` (`jsString`).
    public func stampDay(raw: JSONValue?) -> String {
        jsTruthy(raw) ? stampDay(jsString(raw)) : ""
    }

    /// `/^\d{4}-\d{2}-\d{2}T12:00:00(\.000)?Z$/` (ASCII digits, no other
    /// text after the `Z`): the first ten characters, else nil.
    static func noonStampDay(_ s: String) -> String? {
        let b = Array(s.utf8)
        let noon = Array("T12:00:00".utf8)
        guard b.count == 20 || b.count == 24, JSEpoch.isoDay(String(decoding: b[0 ..< 10], as: UTF8.self)) != nil,
              b[10 ..< 19].elementsEqual(noon) else { return nil }
        let tail = b[19...]
        guard tail.elementsEqual("Z".utf8) || tail.elementsEqual(".000Z".utf8) else { return nil }
        return String(decoding: b[0 ..< 10], as: UTF8.self)
    }

    /// `plusDays(n, from)`: the day key `n` days after `from` (negative goes
    /// back); `"NaN-NaN-NaN"` past JS's ±8.64e15 ms, where `setDate` gives
    /// an Invalid Date, and from a `from` past it (a JS Invalid Date).
    ///
    /// Worked as V8's `setDate(getDate() + n)` works, on the day count, not
    /// through `JSCalendar.addingDays`, whose `Date` can't say it is past the
    /// range. The new day keeps `from`'s wall time, read in `cal`'s zone; the
    /// wall time must be within
    /// ten days of the range and the instant within it (V8's
    /// `SetLocalDateValue`, then TimeClip).
    public func plusDays(_ n: Int, from: Date) -> String {
        guard (from.timeIntervalSince1970 * 1000).magnitude <= JSEpoch.maxMs + 0.5 else { return "NaN-NaN-NaN" }
        let p = cal.parts(of: from)
        let start = JSEpoch.daysFromCivil(year: p.year, month: p.month0 + 1, day: p.day)
        // ±(10⁸ + 2) days holds every wall time V8 reads back; past it the
        // Int maths below stays far from overflow.
        let (day, overflow) = start.addingReportingOverflow(n)
        guard !overflow, day.magnitude <= 100_000_002 else { return "NaN-NaN-NaN" }
        let civil = JSEpoch.civil(fromDays: day)
        let local = JSEpoch.localMs(civil.year, civil.month - 1, civil.day, p.hour, p.minute, p.second, p.millisecond)
        guard abs(local) <= JSEpoch.maxMsInt + 10 * JSEpoch.msPerDay else { return "NaN-NaN-NaN" }
        let ms = cal.utcMs(fromLocal: local)
        guard abs(ms) <= JSEpoch.maxMsInt else { return "NaN-NaN-NaN" }
        return dayKey(JSEpoch.date(ms: ms))
    }

    /// `plusDays(n, key)`: from a day key's local midnight; `"NaN-NaN-NaN"`
    /// for a key `parseDayKey` refuses, as the JS gives.
    public func plusDays(_ n: Int, fromDay: String) -> String {
        guard let base = parseDayKey(fromDay) else { return "NaN-NaN-NaN" }
        return plusDays(n, from: base)
    }

    /// `hhmm(x)`: the local wall clock `"HH:MM"` of an ISO stamp; `""` for
    /// nothing or a string the date parse refuses.
    public func hhmm(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty, let d = JSDate.parse(iso, cal: cal) else { return "" }
        return hhmm(d)
    }

    /// `hhmm(date)`: `"07:03"`.
    public func hhmm(_ date: Date) -> String {
        let p = cal.parts(of: date)
        return JSEpoch.pad2(p.hour) + ":" + JSEpoch.pad2(p.minute)
    }

    /// `shortDate(iso)`: `"Aug 20"` / `"20 Aug"` in the locale
    /// (`{ month: 'short', day: 'numeric' }`). A bare `YYYY-MM-DD` is a local
    /// day (it never slips a day west of Greenwich); anything else goes
    /// through the date parse. `""` for nothing or what doesn't parse.
    public func shortDate(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        let date = LocalDay.isValid(iso) ? parseDayKey(iso) : JSDate.parse(iso, cal: cal)
        guard let date else { return "" }
        // In `cal`'s zone whatever zone `words` was built with: the JS reads
        // and prints a day in one zone, so a key never slips a day here.
        return DateWords(locale: words.locale, cal: cal).string(date, .monthDayShort)
    }

    /// `weekdayName(key)`: the key's weekday in full, in English
    /// (`"Saturday"`); `"undefined"` for a key `parseDayKey` refuses (the JS
    /// returns `undefined`, which its callers print).
    public func weekdayName(_ key: String) -> String {
        guard let d = parseDayKey(key) else { return "undefined" }
        return weekdayName(d)
    }

    /// `weekdayName(d)` of a `Date`.
    public func weekdayName(_ d: Date) -> String {
        Dates.dayLong[cal.parts(of: d).weekday0]
    }

    /// `groupByDay(entries, now)`: the entries cut into day blocks in the
    /// order their days first appear (entries keep their order inside a
    /// block); an entry with no `date` (or a falsy one) is left out. `sub` is
    /// `"today"` on today's block. Blocks are found by the date's exact text,
    /// code unit by code unit, as a JS object's keys are (a prototype word
    /// such as `constructor` is a day like any other, C-179, where the JS
    /// throws).
    public func groupByDay(_ entries: [EntryRef], now: Date) -> [DayBlock] {
        let today = dayKey(now)
        var out: [DayBlock] = []
        var index: [CodeUnits: Int] = [:]
        for entry in entries {
            let raw = entry.value["date"]
            guard jsTruthy(raw) else { continue }
            let date = jsString(raw)
            let key = CodeUnits(date)
            if let at = index[key] {
                out[at].items.append(entry)
                out[at].count += 1
            } else {
                let isToday = raw?.stringValue.map { JSText.utf8Equal($0, today) } ?? false
                index[key] = out.count
                out.append(DayBlock(date: date, label: dayName(date), sub: isToday ? "today" : "", count: 1,
                                    items: [entry]))
            }
        }
        return out
    }

    /// `routeDayWords(date, now)` (P8.6): a route's day as its accessible name
    /// says it, in English: `"today"`, `"yesterday"`, the weekday within the
    /// week (`"Friday"`), else the date (`"11 Oct"`, with the year when it
    /// isn't `now`'s: `"30 Dec 2025"`). A future day reads its date. `""`
    /// without a day or for one the date parse refuses. The day is read at
    /// local noon (`` `${date}T12:00:00` ``) and counted back from `now` in
    /// whole days of local midnights (`Math.round`, so a 23- or 25-hour day
    /// is one).
    public func routeDayWords(_ day: String?, now: Date) -> String {
        guard let day, !day.isEmpty, let noon = localTime(day, hour: 12) else { return "" }
        let gap = Double(JSEpoch.ms(cal.startOfDay(now)) - JSEpoch.ms(cal.startOfDay(noon)))
        let back = jsRound(gap / Double(JSEpoch.msPerDay))
        if back == 0 { return "today" }
        if back == 1 { return "yesterday" }
        let p = cal.parts(of: noon)
        if back > 1 && back < 7 { return Dates.dayLong[p.weekday0] }
        let year = p.year != cal.parts(of: now).year ? " \(p.year)" : ""
        return "\(p.day) \(Dates.monthShort[p.month0])\(year)"
    }

    // MARK: Pieces

    /// `` new Date(`${key}T${HH}:${MM}:00`) `` as V8 reads it: the key must be
    /// one of ECMAScript's date-only forms (`esDay`), and the wall time is
    /// read in `cal`'s zone (a skipped one moves on, a repeated one takes the
    /// earlier instant), then held to V8's range: the wall time within ten
    /// days of ±8.64e15 ms, the instant within it (`+275760-09-13` at
    /// midnight reads in London, at noon it doesn't). nil for an Invalid Date.
    func localTime(_ key: String, hour: Int, minute: Int = 0) -> Date? {
        guard let ymd = Dates.esDay(key) else { return nil }
        let local = JSEpoch.localMs(ymd.year, ymd.month - 1, ymd.day, hour, minute, 0, 0)
        guard abs(local) <= JSEpoch.maxMsInt + 10 * JSEpoch.msPerDay else { return nil }
        let ms = cal.utcMs(fromLocal: local)
        guard abs(ms) <= JSEpoch.maxMsInt else { return nil }
        return JSEpoch.date(ms: ms)
    }

    /// ECMAScript's date-only forms, which V8 reads before a `T` and a time:
    /// the year as four ASCII digits or V8's extended `±YYYYYY` (`-000000`
    /// refused), then `-MM`, then `-DD`, each optional (the first of the
    /// month and of the year), and nothing else; month 1…12 and day 1…31,
    /// a day past the month's end rolling on (`2026-02-31` is 3 March).
    /// Any other text (`2026-1-2`, `2026/10/18`, a space) is an Invalid Date
    /// once the time is added, as V8's legacy parser reads none of them then.
    static func esDay(_ s: String) -> (year: Int, month: Int, day: Int)? {
        let b = Array(s.utf8)
        guard let first = b.first else { return nil }
        var year: Int
        var i: Int
        if first == UInt8(ascii: "+") || first == UInt8(ascii: "-") {
            guard let y = JSEpoch.number(b, 1, 6), !(first == UInt8(ascii: "-") && y == 0) else { return nil }
            year = first == UInt8(ascii: "-") ? -y : y
            i = 7
        } else {
            guard let y = JSEpoch.number(b, 0, 4) else { return nil }
            year = y
            i = 4
        }
        var month = 1, day = 1
        if i < b.count {
            guard b[i] == UInt8(ascii: "-"), let m = JSEpoch.number(b, i + 1, 2) else { return nil }
            month = m
            i += 3
            if i < b.count {
                guard b[i] == UInt8(ascii: "-"), let d = JSEpoch.number(b, i + 1, 2) else { return nil }
                day = d
                i += 3
            }
        }
        guard i == b.count, (1 ... 12).contains(month), (1 ... 31).contains(day) else { return nil }
        return (year, month, day)
    }

    /// `n × times` days, held where `JSCalendar`'s day arithmetic can't
    /// overflow (±10⁹ days is far past JS's ±8.64e15 ms, where the JS says
    /// Invalid Date and `JSCalendar` clamps).
    private static func boundedDays(_ n: Int, times: Int) -> Int {
        let limit = 1_000_000_000
        let (product, overflow) = n.multipliedReportingOverflow(by: times)
        if overflow { return n < 0 ? -limit : limit }
        return min(max(product, -limit), limit)
    }
}
