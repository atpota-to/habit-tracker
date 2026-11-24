import Foundation

// utils/timeEntry.js (04 §1.14, §2.16.3): a time session typed by hand. The
// start and the end are minutes since midnight. A session that ends before
// it starts ran past midnight and belongs wholly to the day it started (the
// store's rule): `sessionTimes("2026-09-19", 1380, 0)` is 23:00 to 00:00 the
// next day, 3600 s. Editing only the category or the note keeps the stored
// times and seconds exactly (`timeLocked`), so a session shorter than a
// minute survives a save.
//
// The wraps are the JS's own double modulo, `((x % 1440) + 1440) % 1440`,
// worked in `Double` as JS works it, so no `Int` can overflow on the way.
//
// Three narrowings, on purpose. Two are in `seed`, where the JS is left
// holding a number an `Int` cannot. A session whose stored start
// (`startedAt`, else `createdAt`) is no date: the JS seeds the form with NaN
// minutes (it shows `NaN:NaN`, and its day is `NaN-NaN-NaN` when the entry
// has none); here such a start is read as `now`, as a session with no start
// is. And a stored length past what an `Int` holds in minutes (an infinity,
// `1e300`): the end is held to `Int`'s range (`jsInt(saturating:)`), where
// the JS's is that number. No clock writes either.
//
// The third is the day key `sessionTimes` and `dayBefore` read: exactly
// `YYYY-MM-DD` (`JSCalendar.parseLocal`). V8 also reads the shorter ES
// forms there (`2026-09` is 1 September, `2026` is 1 January, `+002026-09-19`
// is the 19th); here they are no day, so `sessionTimes` is nil and
// `dayBefore` is `NaN-NaN-NaN`. The app writes only `YYYY-MM-DD`, so such a
// key comes only from another client's record, through `seed`. The JS gives
// null too for `2026-9-19` while `canSaveSession` is true, so a nil
// `sessionTimes` is a form that cannot save its times (11 §8.2's session
// row); an untouched edit writes none and still saves.

/// The form's starting values (`seedFor`).
public struct TimeEntrySeed: Sendable, Hashable {
    public var date: String
    public var startMin: Int
    /// Can pass 1440 for an edited session that ran past midnight;
    /// `fmtMin` wraps it.
    public var endMin: Int
    public var category: String
    public var note: String

    public init(date: String, startMin: Int, endMin: Int, category: String, note: String) {
        self.date = date
        self.startMin = startMin
        self.endMin = endMin
        self.category = category
        self.note = note
    }
}

/// The instants a typed session writes (`sessionTimes`).
public struct TypedSessionTimes: Sendable, Hashable {
    /// ISO, from the local wall time on the session's day.
    public var startedAt: String
    public var endedAt: String
    public var durationSeconds: Int

    public init(startedAt: String, endedAt: String, durationSeconds: Int) {
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = durationSeconds
    }
}

/// utils/timeEntry.js in one time zone.
public struct TimeEntryForm: Sendable {
    public let cal: JSCalendar

    /// `DAY_MIN`: minutes in a day.
    public static let dayMin = 1440
    /// `MIN_STEP`: the step a start or end picker moves in.
    public static let minStep = 5

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// `((x % 1440) + 1440) % 1440`, as JS works it on a number.
    private static func wrapDay(_ x: Double) -> Double {
        let day = Double(dayMin)
        return (x.truncatingRemainder(dividingBy: day) + day).truncatingRemainder(dividingBy: day)
    }

    /// `fmtMin(v)`: minutes since midnight as `HH:MM`, rounded to the minute
    /// (`Math.round`) and wrapped past a day: 1440 is `00:00`, -30 is
    /// `23:30`. NaN and the infinities are `NaN:NaN`, as in JS.
    public static func fmtMin(_ v: Double) -> String {
        let m = wrapDay(jsRound(v))
        guard m.isFinite else { return "NaN:NaN" }
        let minutes = Int(m)
        return JSTime.padded(minutes / 60, 2) + ":" + JSTime.padded(minutes % 60, 2)
    }

    /// `parseMin(raw)`: typed words as minutes since midnight, or nil when
    /// they are not a time. `7:30`, `07:30`, `730`, `7.30`, `7h30` and
    /// `7 : 30` are 450; `7` and `7h` are 420; anything past 24:00 is 1440
    /// (`99:00`); minutes past 59 are no time (`7:61`).
    ///
    /// The JS's `/^(\d{1,2})\s*[:.h]?\s*(\d{2})?$/i` on the trimmed words:
    /// ASCII digits, the JS whitespace (`JSText.isWhitespace`), `h` in
    /// either case. Its backtracking is followed: `123` is 1:23 (two digits
    /// of hours leave one for the minutes, so the hours give one back), and
    /// `1234` is 12:34.
    public static func parseMin(_ raw: String?) -> Int? {
        let s = Array(JSText.trim(raw ?? "").unicodeScalars)
        func digit(_ i: Int) -> Int? {
            guard i < s.count, (0x30...0x39).contains(s[i].value) else { return nil }
            return Int(s[i].value - 0x30)
        }
        // After the hours, from `i`: \s* [:.h]? \s* (\d{2})? $, the minutes
        // (nil for none) when the rest matches.
        func rest(_ start: Int) -> Int?? {
            var i = start
            while i < s.count, JSText.isWhitespace(s[i]) { i += 1 }
            if i < s.count, [":", ".", "h", "H"].contains(s[i]) {
                i += 1
                while i < s.count, JSText.isWhitespace(s[i]) { i += 1 }
            }
            if i == s.count { return .some(nil) }
            if i + 2 == s.count, let tens = digit(i), let ones = digit(i + 1) { return .some(tens * 10 + ones) }
            return nil
        }
        // \d{1,2} is greedy: two digits of hours first, then one.
        for width in [2, 1] {
            guard let first = digit(0) else { return nil }
            var hours = first
            if width == 2 {
                guard let second = digit(1) else { continue }
                hours = first * 10 + second
            }
            guard let minutes = rest(width) else { continue }
            let mi = minutes ?? 0
            if mi > 59 { return nil }
            return Swift.min(dayMin, hours * 60 + mi)
        }
        return nil
    }

    /// `dayBefore(key)`: the local day before a day key; `NaN-NaN-NaN` for a
    /// key that is not exactly `YYYY-MM-DD` (V8 reads `2026-09` and `2026`
    /// too: see the file's head).
    public func dayBefore(_ key: String) -> String {
        guard let day = cal.parseLocal(day: key) else { return JSCalendar.invalidDayKey }
        return cal.dayKey(cal.addingDays(-1, to: day))
    }

    /// `seedFor(entry, today, now)`: the form's starting values. An edited
    /// session seeds its own start (its `startedAt`, else its `createdAt`),
    /// its length rounded to the minute, its day (else its start's), its
    /// category and its note. A new one seeds the last half hour ending
    /// `now` on `today` (from 00:00 at the earliest).
    public func seed(entry: EntryRef?, today: String, now: Date) -> TimeEntrySeed {
        guard let entry else {
            let sm = minutesOf(now)
            return TimeEntrySeed(date: today, startMin: Swift.max(0, sm - 30), endMin: sm, category: "", note: "")
        }
        let v = entry.value
        let started = jsTruthy(v["startedAt"]) ? v["startedAt"] : v["createdAt"]
        let d = (jsTruthy(started) ? JSDate.newDate(started, cal: cal) : nil) ?? now
        let sm = minutesOf(d)
        let secs = jsNumberOrZero(v["value"])
        return TimeEntrySeed(
            date: jsTruthyText(v["date"]) ?? cal.dayKey(d),
            startMin: sm,
            endMin: jsInt(saturating: Double(sm) + jsRound(secs / 60)),
            category: jsTruthyText(v["choice"]) ?? "",
            note: jsTruthyText(v["note"]) ?? "")
    }

    /// `d.getHours() * 60 + d.getMinutes()`.
    private func minutesOf(_ d: Date) -> Int {
        let p = cal.parts(of: d)
        return p.hour * 60 + p.minute
    }

    /// `spanMinutes(start, end)`: the minutes from a start to an end,
    /// wrapping past midnight (0...1439).
    public static func spanMinutes(_ start: Int, _ end: Int) -> Int {
        Int(wrapDay(Double(end) - Double(start)))
    }

    /// `crossesMidnight(start, end)`: did the session run past midnight?
    public static func crossesMidnight(_ start: Int, _ end: Int) -> Bool {
        end <= start && spanMinutes(start, end) > 0
    }

    /// `timeLocked(editing, touched)`: an edited session whose start, end
    /// and day were not touched keeps its stored times.
    public static func timeLocked(editing: Bool, touched: Bool) -> Bool {
        editing && !touched
    }

    /// `canSaveSession(...)`: a tracker, a day, not busy, and either locked
    /// times or a span over zero.
    public static func canSaveSession(hasTracker: Bool = true, date: String?, busy: Bool = false, locked: Bool = false,
                                      startMin: Int, endMin: Int) -> Bool {
        hasTracker && !(date ?? "").isEmpty && !busy && (locked || spanMinutes(startMin, endMin) > 0)
    }

    /// `sessionTimes(date, startMin, endMin)`: the instants a typed session
    /// writes, from the local wall time `fmtMin(startMin)` on `date`, and
    /// its length in seconds; nil when `date` is not exactly `YYYY-MM-DD`
    /// (narrower than V8: see the file's head). A start the clocks skip
    /// moves forward by the gap, a repeated one is the earlier instant
    /// (`JSCalendar.parseLocal`), and the end is the start plus the span.
    /// The caller treats nil as a form that cannot save, even where
    /// `canSaveSession` is true, unless the times are locked.
    public func sessionTimes(date: String, startMin: Int, endMin: Int) -> TypedSessionTimes? {
        let m = Int(Self.wrapDay(Double(startMin)))
        guard let start = cal.parseLocal(day: date, hour: m / 60, minute: m % 60) else { return nil }
        let durationSeconds = Self.spanMinutes(startMin, endMin) * 60
        let end = JSTime.date(ms: JSTime.ms(start) + Double(durationSeconds) * 1000)
        return TypedSessionTimes(startedAt: ISOTime.string(start), endedAt: ISOTime.string(end), durationSeconds: durationSeconds)
    }

    /// `categoryOptions(categories, current)`: the category choices, with a
    /// removed one the session still carries kept first.
    public static func categoryOptions(_ categories: [String], current: String?) -> [String] {
        guard let current, !current.isEmpty, !categories.contains(where: { JSText.utf8Equal($0, current) }) else { return categories }
        return [current] + categories
    }
}
