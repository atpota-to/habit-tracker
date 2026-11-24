import Foundation

// JS local time (00 §3.10, 04 §2.0.1): what `new Date(y, m, d, …)`, the
// getters and `setDate` / `setMonth` / `setFullYear` / `setHours` do, in an
// injected time zone. The arithmetic is ECMA-262's MakeDay, MakeTime,
// LocalTime and UTC, written out here. The one thing taken from Foundation
// is a zone's offset at an instant, `TimeZone.secondsFromGMT(for:)`.

/// A Date's local fields, as its JS getters return them.
public struct JSDateParts: Sendable, Hashable {
    /// `getFullYear()`.
    public var year: Int
    /// `getMonth()`: 0 = January.
    public var month0: Int
    /// `getDate()`: 1...31.
    public var day: Int
    public var hour: Int
    public var minute: Int
    public var second: Int
    public var millisecond: Int
    /// `getDay()`: 0 = Sunday.
    public var weekday0: Int

    public init(year: Int, month0: Int, day: Int, hour: Int = 0, minute: Int = 0, second: Int = 0,
                millisecond: Int = 0, weekday0: Int) {
        self.year = year
        self.month0 = month0
        self.day = day
        self.hour = hour
        self.minute = minute
        self.second = second
        self.millisecond = millisecond
        self.weekday0 = weekday0
    }
}

/// JS `Date` local-time arithmetic in one time zone. Gregorian only: the
/// device's calendar setting never reaches it (01 §3.6).
public struct JSCalendar: Sendable, Hashable {
    public let timeZone: TimeZone

    /// No default: every caller says which zone it means (00 C-31).
    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    /// The device's zone at the time of the call. For the app target and
    /// `SystemStoreClock` only (00 §3.8); TrackerKit code takes a `cal:`.
    public static var current: JSCalendar {
        JSCalendar(timeZone: .current)
    }

    /// `new Date(y, m0, d, h, mi, s, ms)`: a local wall time, each field free
    /// to run past its range (`m0` 12 is next January, `d` 0 the last day of
    /// the month before, `mi` 90 an hour and a half).
    ///
    /// A wall time the clocks skip moves forward by the gap (London
    /// `make(2026, 2, 29, 1, 30)` is 02:30 BST); one they repeat is the
    /// earlier instant. As in JS, a year from 0 to 99 means 1900 + year.
    /// JS gives an Invalid Date beyond ±8.64e15 ms; Swift has none, so the
    /// result stops at that limit, for any `Int` in any field.
    public func make(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0, _ ms: Int = 0) -> Date {
        let year = (0...99).contains(y) ? 1900 + y : y
        return date(year: Double(year), month0: Double(m0), day: Double(d),
                    hour: Double(h), minute: Double(mi), second: Double(s), millisecond: Double(ms))
    }

    /// The local fields of an instant: `getFullYear()`, `getMonth()`,
    /// `getDate()`, `getHours()`, `getMinutes()`, `getSeconds()`,
    /// `getMilliseconds()` and `getDay()`.
    public func parts(of date: Date) -> JSDateParts {
        let utc = JSTime.ms(date)
        let local = utc + offsetMs(at: utc)
        let day = (local / JSTime.msPerDay).rounded(.down)
        let inDay = Int(local - day * JSTime.msPerDay)
        let dayNumber = Int(day)
        let civil = JSTime.civil(fromDay: dayNumber)
        return JSDateParts(
            year: civil.year, month0: civil.month - 1, day: civil.day,
            hour: inDay / 3_600_000, minute: inDay / 60_000 % 60, second: inDay / 1000 % 60,
            millisecond: inDay % 1000,
            weekday0: ((dayNumber + 4) % 7 + 7) % 7)             // 1970-01-01 was a Thursday
    }

    /// `x.setHours(0, 0, 0, 0)`: local midnight of the day `date` is on, or
    /// the first moment after it where the clocks skip midnight.
    public func startOfDay(_ date: Date) -> Date {
        let p = parts(of: date)
        return self.date(year: Double(p.year), month0: Double(p.month0), day: Double(p.day))
    }

    /// `x.setDate(x.getDate() + n)`: the same wall time `n` days on. Never a
    /// step of 86 400 seconds: a day the clocks change is 23 or 25 hours.
    ///
    /// `n` may be any `Int` (it is often a number read from a record): the
    /// sum is made as JS makes it, in floating point, and a result past the
    /// JS range stops at ±8.64e15 ms, as `make` does. JS gives an Invalid
    /// Date there, which compares false with everything, so a JS loop that
    /// ends by running off the range (`d <= end` after `setDate`) has to be
    /// ended another way in Swift.
    public func addingDays(_ n: Int, to date: Date) -> Date {
        let p = parts(of: date)
        return self.date(year: Double(p.year), month0: Double(p.month0), day: Double(p.day) + Double(n), wallTimeOf: p)
    }

    /// `x.setMonth(x.getMonth() + n)`. A day the new month lacks rolls on:
    /// 31 January plus one month is 3 March (2 March in a leap year).
    /// Any `n`, as `addingDays`.
    public func addingMonths(_ n: Int, to date: Date) -> Date {
        let p = parts(of: date)
        return self.date(year: Double(p.year), month0: Double(p.month0) + Double(n), day: Double(p.day), wallTimeOf: p)
    }

    /// `x.setFullYear(x.getFullYear() + n)`. 29 February rolls to 1 March in
    /// a year without one. Any `n`, as `addingDays`.
    public func addingYears(_ n: Int, to date: Date) -> Date {
        let p = parts(of: date)
        return self.date(year: Double(p.year) + Double(n), month0: Double(p.month0), day: Double(p.day), wallTimeOf: p)
    }

    /// The Monday that starts `date`'s week (D-18), as the JS finds it
    /// (analytics.js and metrics.js `startOfWeek`, dates.js `mondayOf`):
    /// `startOfDay`, then `setDate` back to Monday. That keeps the start of
    /// day's wall time, so it is 00:00 on the Monday except in a zone whose
    /// clocks skipped midnight on `date`'s own day.
    public func startOfWeek(_ date: Date) -> Date {
        let start = startOfDay(date)
        return addingDays(-((parts(of: start).weekday0 + 6) % 7), to: start)
    }

    /// The local day key `${y}-${MM}-${dd}` (dates.js#dayKey,
    /// trackerService.js#todayLocalDate). The year is not padded, as in the
    /// JS, which only shows before the year 1000.
    public func dayKey(_ date: Date) -> String {
        let p = parts(of: date)
        return String(p.year) + "-" + JSTime.padded(p.month0 + 1, 2) + "-" + JSTime.padded(p.day, 2)
    }

    /// `` new Date(`${key}T00:00:00`) `` and `` new Date(`${key}T${HH}:${MM}:00`) ``:
    /// a day key at a local wall time, or nil.
    ///
    /// The key is exactly `YYYY-MM-DD` in ASCII digits, month 1...12 and day
    /// 1...31: nil wherever V8 gives an Invalid Date, and also for the
    /// shorter ES forms V8 reads (`2026-09`, `2026`, `+002026-09-19`). A day
    /// its month lacks rolls on, as in V8 (`2026-02-31` is 3 March). The
    /// time is 00:00 to 23:59, or 24:00 for the next midnight.
    public func parseLocal(day key: String, hour: Int = 0, minute: Int = 0) -> Date? {
        let b = Array(key.utf8)
        guard LocalDay.isValid(key),
              let year = JSTime.number(b, 0, 4), let month = JSTime.number(b, 5, 2), let day = JSTime.number(b, 8, 2),
              (1...12).contains(month), (1...31).contains(day),
              (0...59).contains(minute), (0...23).contains(hour) || (hour == 24 && minute == 0)
        else { return nil }
        return date(year: Double(year), month0: Double(month - 1), day: Double(day), hour: Double(hour), minute: Double(minute))
    }

    /// A Foundation Gregorian calendar in this zone, for the two system APIs
    /// that take one: HealthKit intervals and `UNCalendarNotificationTrigger`.
    /// Day keys and date arithmetic never go through it.
    public var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    // MARK: - ECMA-262 LocalTime and UTC

    /// The instant of a local wall time whose fields may overflow. Unlike
    /// `make`, the year is taken as written (no 1900 + year).
    ///
    /// The fields are doubles, as ECMA-262's MakeDay and MakeTime take them:
    /// a sum such as `getDate() + n` is made in floating point by the
    /// caller, so no `Int` can overflow on the way here.
    func date(year: Double, month0: Double, day: Double, hour: Double = 0, minute: Double = 0, second: Double = 0,
              millisecond: Double = 0) -> Date {
        let timeMs = hour * 3_600_000 + minute * 60_000 + second * 1000 + millisecond
        let local = JSTime.localMs(year: year, month0: month0, day: day, timeMs: timeMs)
        return JSTime.date(ms: utc(fromLocal: local))
    }

    /// The same, at the wall time of `p`: what `setDate`, `setMonth` and
    /// `setFullYear` keep.
    private func date(year: Double, month0: Double, day: Double, wallTimeOf p: JSDateParts) -> Date {
        date(year: year, month0: month0, day: day, hour: Double(p.hour), minute: Double(p.minute),
             second: Double(p.second), millisecond: Double(p.millisecond))
    }

    /// The zone's offset from UTC, in milliseconds, at a UTC time value.
    /// Relies on `TimeZone.secondsFromGMT(for:)` giving the zone's rules at
    /// any instant, daylight time and the pre-standard local mean time
    /// included (London reads -75 s before 1847, as V8 does).
    func offsetMs(at utcMs: Double) -> Double {
        Double(timeZone.secondsFromGMT(for: JSTime.date(ms: utcMs))) * 1000
    }

    /// ECMA-262 `UTC(t)`: the time value of a local wall time given as if it
    /// were UTC, clipped to the range a JS Date holds.
    ///
    /// The offset in force a day before and a day after each gives a
    /// candidate instant; a candidate stands when the zone really has that
    /// offset at it. One stands for an ordinary time. Two stand for a wall
    /// time the clocks repeat, and the earlier wins. None stands for a wall
    /// time they skip, which is read with the offset from before the change
    /// and so lands after it. (V8 asks ICU for the same thing:
    /// `getOffsetFromLocal` with the "former" option both ways.)
    func utc(fromLocal localMs: Double) -> Double {
        // Past the JS range there is no Date to find, and no zone is asked.
        guard abs(localMs) <= JSTime.maxMs + 2 * JSTime.msPerDay else { return localMs < 0 ? -JSTime.maxMs : JSTime.maxMs }
        let before = offsetMs(at: localMs - JSTime.msPerDay)
        let after = offsetMs(at: localMs + JSTime.msPerDay)
        var result: Double?
        for offset in before == after ? [before] : [before, after] {
            let candidate = localMs - offset
            if offsetMs(at: candidate) == offset { result = min(result ?? candidate, candidate) }
        }
        return min(max(result ?? (localMs - before), -JSTime.maxMs), JSTime.maxMs)
    }
}

// MARK: - Where the JS is left with an Invalid Date

extension JSCalendar {
    /// `localKey` of an Invalid Date: what the JS writes for the day key of
    /// a date that is none.
    static let invalidDayKey = "NaN-NaN-NaN"

    /// `x.setDate(day(x.getDate()))` for a day worked out as any JS number,
    /// or nil where JS is left with an Invalid Date: the number is not
    /// finite, or the day is past what a Date holds (to within the zone's
    /// offset at the very ends of that range). The day is cut to a whole
    /// number toward zero, as MakeDay cuts it. `day` is handed `getDate()`
    /// so that the caller writes the JS's own arithmetic, in its order.
    ///
    /// `addingDays` clips such a result to the last Date there is. Use this
    /// where the JS goes on to read the Invalid Date (its key is
    /// `NaN-NaN-NaN`, and every comparison with it is false).
    func settingDayOrInvalid(of date: Date, _ day: (Double) -> Double) -> Date? {
        let p = parts(of: date)
        let whole = day(Double(p.day)).rounded(.towardZero)
        guard whole.isFinite else { return nil }
        let timeMs = Double(p.hour) * 3_600_000 + Double(p.minute) * 60_000 + Double(p.second) * 1000 + Double(p.millisecond)
        let local = JSTime.localMs(year: Double(p.year), month0: Double(p.month0), day: whole, timeMs: timeMs)
        guard abs(local) <= JSTime.maxMs else { return nil }
        return JSTime.date(ms: utc(fromLocal: local))
    }

    /// `localKey(d)` of a Date that may be invalid (nil).
    func dayKeyOrInvalid(_ date: Date?) -> String {
        date.map(dayKey) ?? Self.invalidDayKey
    }
}
