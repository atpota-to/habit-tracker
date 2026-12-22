// A time session typed by hand (`src/utils/timeEntry.js`;
// docs/ios/port/04-utils-core.md §1.14, §2.16.3, §3.8, vectors §5.15):
// minutes since midnight in and out, the form's seed, the past-midnight wrap
// and the instants the session writes.
//
// The start and the end are minutes since local midnight. A session that ends
// before it starts ran past midnight and belongs wholly to the day it
// started. An edit that touches only the category or the note keeps the
// stored times and seconds exactly (`timeLocked`), so a sub-minute session
// survives a re-save.
//
// One deliberate difference from the JS: `seed` on an entry whose start isn't
// a date (no writer makes one) reads `now`'s time, where the JS's hours are
// NaN and its form prints "NaN:NaN".

import Foundation

/// `seedFor`'s form: the day, the start and the end as minutes since
/// midnight (`endMin` can pass 1440 for a session that ran past midnight;
/// `fmtMin` wraps it), the category and the note, `""` for none.
public struct TimeEntrySeed: Sendable, Hashable {
    public var date: String
    public var startMin: Int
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

/// `sessionTimes`' instants, as `toISOString` prints them, and the seconds
/// between them.
public struct TypedSessionTimes: Sendable, Hashable {
    public var startedAt: String
    public var endedAt: String
    public var durationSeconds: Int

    public init(startedAt: String, endedAt: String, durationSeconds: Int) {
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = durationSeconds
    }
}

/// `timeEntry.js` in one zone.
public struct TimeEntryForm: Sendable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// Minutes in a day.
    public static let dayMin = 1440
    /// The step a start or end picker moves in.
    public static let minStep = 5

    /// The day arithmetic of `dates.js`; its words are never asked for here.
    private var dates: Dates {
        Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_US_POSIX"), cal: cal))
    }

    // MARK: Minutes

    /// `fmtMin(v)`: minutes since midnight as `"HH:MM"`, rounded and wrapped
    /// past a day either way (1440 is `"00:00"`, -30 is `"23:30"`);
    /// `"NaN:NaN"` for a figure that isn't finite, as the JS prints.
    public static func fmtMin(_ v: Double) -> String {
        guard v.isFinite else { return "NaN:NaN" }
        let day = Double(dayMin)
        let m = Int((jsRound(v).truncatingRemainder(dividingBy: day) + day).truncatingRemainder(dividingBy: day))
        return "\(JSEpoch.pad2(m / 60)):\(JSEpoch.pad2(m % 60))"
    }

    /// `parseMin(raw)`: `"7:30"`, `"07:30"`, `"730"`, `"7h30"`, `"7.30"` and
    /// `"7"` as minutes since midnight, at most 1440; nil when it isn't a
    /// time. The JS's `/^(\d{1,2})\s*[:.h]?\s*(\d{2})?$/i` on the trimmed
    /// text: two hour digits when the rest still fits, else one (`"730"` is
    /// 7:30, `"1234"` 12:34).
    public static func parseMin(_ raw: String?) -> Int? {
        let s = Array(JSText.trim(raw ?? "").unicodeScalars)
        func digit(_ i: Int) -> Int? {
            guard s.indices.contains(i), (0x30 ... 0x39).contains(s[i].value) else { return nil }
            return Int(s[i].value - 0x30)
        }
        for count in [2, 1] {
            var hours = 0
            var fits = true
            for i in 0 ..< count {
                guard let d = digit(i) else { fits = false; break }
                hours = hours * 10 + d
            }
            guard fits else { continue }
            var i = count
            while i < s.count, JSText.isWhitespace(s[i]) { i += 1 }
            if i < s.count, [":", ".", "h", "H"].contains(s[i]) { i += 1 }
            while i < s.count, JSText.isWhitespace(s[i]) { i += 1 }
            if i == s.count { return min(dayMin, hours * 60) }
            guard s.count - i == 2, let tens = digit(i), let ones = digit(i + 1) else { continue }
            let minutes = tens * 10 + ones
            return minutes > 59 ? nil : min(dayMin, hours * 60 + minutes)
        }
        return nil
    }

    /// `dayBefore(key)`: the local day before a day key; `"NaN-NaN-NaN"` for
    /// a key that isn't a day, as the JS prints.
    public func dayBefore(_ key: String) -> String {
        dates.plusDays(-1, fromDay: key)
    }

    // MARK: The form

    /// `seedFor(entry, today, now)`: the session being edited (its start's
    /// wall time, its seconds rounded to minutes), else the last half hour
    /// ending now, never before midnight.
    public func seed(entry: EntryRef?, today: String, now: Date) -> TimeEntrySeed {
        guard let entry else {
            let at = Self.minutes(cal.parts(of: now))
            return TimeEntrySeed(date: today, startMin: max(0, at - 30), endMin: at, category: "", note: "")
        }
        let v = entry.value
        let started = Analytics.truthyString(v["startedAt"]) ?? Analytics.truthyString(v["createdAt"])
        let d = started.flatMap { JSDate.parse($0, cal: cal) } ?? now
        let start = Self.minutes(cal.parts(of: d))
        // `Math.round(secs / 60)`, held far past any real session.
        let length = jsRound(Analytics.numberOr0(v["value"]) / 60)
        return TimeEntrySeed(date: Analytics.truthyString(v["date"]) ?? cal.dayKey(d), startMin: start,
                             endMin: start + Int(min(max(length, -1e12), 1e12)),
                             category: Analytics.truthyString(v["choice"]) ?? "",
                             note: Analytics.truthyString(v["note"]) ?? "")
    }

    /// `spanMinutes(start, end)`: the minutes between them, wrapping past
    /// midnight (0…1439).
    public static func spanMinutes(_ start: Int, _ end: Int) -> Int {
        ((end % dayMin - start % dayMin) % dayMin + dayMin) % dayMin
    }

    /// `crossesMidnight(start, end)`: did the session run past midnight?
    public static func crossesMidnight(_ start: Int, _ end: Int) -> Bool {
        end <= start && spanMinutes(start, end) > 0
    }

    /// `timeLocked(editing, touched)`: an edit whose start, end and day were
    /// not touched keeps its stored times.
    public static func timeLocked(editing: Bool, touched: Bool) -> Bool {
        editing && !touched
    }

    /// `canSaveSession({…})`: a tracker, a day, not busy, and either locked
    /// times or a span over zero.
    public static func canSaveSession(hasTracker: Bool = true, date: String?, busy: Bool = false,
                                      locked: Bool = false, startMin: Int, endMin: Int) -> Bool {
        hasTracker && !(date ?? "").isEmpty && !busy && (locked || spanMinutes(startMin, endMin) > 0)
    }

    /// `sessionTimes(date, start, end)`: the instants a typed session writes:
    /// the start as a local wall time on `date` (one a clock change skips
    /// moves on, as V8 moves it), and the end as many real minutes later as
    /// the span has. nil when the date isn't a day.
    public func sessionTimes(date: String, startMin: Int, endMin: Int) -> TypedSessionTimes? {
        let at = Self.spanMinutes(0, startMin)
        guard let start = dates.localTime(date, hour: at / 60, minute: at % 60) else { return nil }
        let seconds = Self.spanMinutes(startMin, endMin) * 60
        let startMs = Double(JSEpoch.ms(start))
        guard let startedAt = ISOTime.string(ms: startMs),
              let endedAt = ISOTime.string(ms: startMs + Double(seconds) * 1000) else { return nil }
        return TypedSessionTimes(startedAt: startedAt, endedAt: endedAt, durationSeconds: seconds)
    }

    /// `categoryOptions(categories, current)`: the tracker's own, with a
    /// removed one the session still carries kept first.
    public static func categoryOptions(_ categories: [String], current: String?) -> [String] {
        guard let current, !current.isEmpty, !categories.contains(where: { JSText.utf8Equal($0, current) }) else {
            return categories
        }
        return [current] + categories
    }

    /// `d.getHours() * 60 + d.getMinutes()`.
    private static func minutes(_ p: JSDateParts) -> Int {
        p.hour * 60 + p.minute
    }
}
