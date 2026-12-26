// JS local-time maths (docs/ios/port/04-utils-core.md §2.0.1, §3.2; 00-conventions
// §3.10, A6). Every JS `new Date(y, m0, d, …)`, `getFullYear()`…`getDay()`,
// `setHours(0,0,0,0)`, `setDate`, `setMonth` and `setFullYear` the web code runs
// in its engine's local zone goes through one `JSCalendar` value, so the port
// computes the same instants: MakeDay/MakeTime overflow on the proleptic
// Gregorian calendar, then ECMAScript's local → UTC disambiguation (a repeated
// wall time takes the EARLIER instant, a skipped one the offset before the gap).
//
// Never `Calendar.current` (an iPhone set to the Japanese or Buddhist calendar
// would print other years) and no hidden clock or zone: the zone is injected
// (C-31); only the app target and `SystemStoreClock` read `JSCalendar.current`.

import Foundation

/// A date's local fields as JS reads them: `getFullYear()`, `getMonth()`
/// (0-based), `getDate()`, `getHours()`, `getMinutes()`, `getSeconds()`,
/// `getMilliseconds()` and `getDay()` (0 = Sunday).
public struct JSDateParts: Sendable, Hashable {
    public var year: Int
    public var month0: Int
    public var day: Int
    public var hour: Int
    public var minute: Int
    public var second: Int
    public var millisecond: Int
    /// `getDay()`: 0 = Sunday … 6 = Saturday.
    public var weekday0: Int

    public init(year: Int, month0: Int, day: Int, hour: Int, minute: Int, second: Int,
                millisecond: Int, weekday0: Int) {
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

/// The JS engine's local calendar in one injected zone (Gregorian only).
public struct JSCalendar: Sendable, Hashable {
    public let timeZone: TimeZone

    /// No default zone (C-31): tests pin one, the app passes `.current`.
    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    /// The device's zone. Read only by the app target and `SystemStoreClock`.
    public static var current: JSCalendar { JSCalendar(timeZone: .current) }

    /// `new Date(y, m0, d, h, mi, s, ms)`: a year 0…99 is 1900 + y, as the
    /// constructor's MakeFullYear reads it (`make(50, 0, 1)` is 1950-01-01);
    /// every field may overflow (`m0 = 12` is next January, `d = 32` rolls,
    /// `mi = 90` is +1h30), then the wall time is read in `timeZone`.
    public func make(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0,
                     _ ms: Int = 0) -> Date {
        makeRaw((0 ... 99).contains(y) ? 1900 + y : y, m0, d, h, mi, s, ms)
    }

    /// MakeDate(MakeDay(y, m0, d), MakeTime(h, mi, s, ms)) read in `timeZone`,
    /// WITHOUT the constructor's two-digit-year rule: the setters (`setHours`,
    /// `setDate`, `setMonth`, `setFullYear`) and the ISO parse keep year 50 as
    /// year 50, so `startOfDay`, `adding*` and `parseLocal` come through here.
    func makeRaw(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0,
                 _ ms: Int = 0) -> Date {
        JSEpoch.date(ms: utcMs(fromLocal: JSEpoch.localMs(y, m0, d, h, mi, s, ms)))
    }

    /// The local fields of `date` (`getFullYear()` … `getDay()`).
    public func parts(of date: Date) -> JSDateParts {
        let utc = JSEpoch.ms(date)
        let local = utc + offsetMs(atUTC: utc)
        let days = JSEpoch.floorDiv(local, JSEpoch.msPerDay)
        let msOfDay = local - days * JSEpoch.msPerDay
        let civil = JSEpoch.civil(fromDays: days)
        return JSDateParts(
            year: civil.year, month0: civil.month - 1, day: civil.day,
            hour: msOfDay / 3_600_000, minute: (msOfDay / 60_000) % 60,
            second: (msOfDay / 1000) % 60, millisecond: msOfDay % 1000,
            weekday0: JSEpoch.weekday0(days: days))
    }

    /// `x.setHours(0, 0, 0, 0)`: local midnight, or the first instant after a
    /// skipped midnight (America/Santiago's spring change gives 01:00).
    public func startOfDay(_ date: Date) -> Date {
        let p = parts(of: date)
        return makeRaw(p.year, p.month0, p.day)
    }

    /// `x.setDate(x.getDate() + n)`: the same wall time `n` days on.
    public func addingDays(_ n: Int, to date: Date) -> Date {
        let p = parts(of: date)
        return makeRaw(p.year, p.month0, JSEpoch.sum(p.day, n), p.hour, p.minute, p.second, p.millisecond)
    }

    /// `dayBefore(x)`: the day before a moment's, at the same wall time. Where the
    /// calendar skipped a day (Samoa had no 30 December 2011), a step back into
    /// it lands on the day it left, so a walk goes on to the one before that.
    public func dayBefore(_ date: Date) -> Date {
        let before = addingDays(-1, to: date)
        return dayKey(before) == dayKey(date) ? addingDays(-2, to: date) : before
    }

    /// `x.setMonth(x.getMonth() + n)`: the day overflows (Jan 31 + 1 month = Mar 3).
    public func addingMonths(_ n: Int, to date: Date) -> Date {
        let p = parts(of: date)
        return makeRaw(p.year, JSEpoch.sum(p.month0, n), p.day, p.hour, p.minute, p.second, p.millisecond)
    }

    /// `x.setFullYear(x.getFullYear() + n)`.
    public func addingYears(_ n: Int, to date: Date) -> Date {
        let p = parts(of: date)
        return makeRaw(JSEpoch.sum(p.year, n), p.month0, p.day, p.hour, p.minute, p.second, p.millisecond)
    }

    /// Monday 00:00 of `date`'s week (D-18), as `analytics.js#startOfWeek`:
    /// `startOfDay`, then `setDate(getDate() - (getDay() + 6) % 7)`.
    public func startOfWeek(_ date: Date) -> Date {
        let midnight = startOfDay(date)
        let diff = (parts(of: midnight).weekday0 + 6) % 7
        return addingDays(-diff, to: midnight)
    }

    /// `` `${y}-${MM}-${dd}` `` of the local date: `todayLocalDate`, `dates.dayKey`.
    /// The year is not padded (JS `${y}`; C-71).
    public func dayKey(_ date: Date) -> String {
        let p = parts(of: date)
        return "\(p.year)-\(JSEpoch.pad2(p.month0 + 1))-\(JSEpoch.pad2(p.day))"
    }

    /// `` new Date(`${key}T${HH}:${MM}:00`) ``: a day key at a local wall time.
    /// `key` must be `YYYY-MM-DD` (ASCII digits) with month 1…12 and day 1…31;
    /// a day past the month's end rolls as V8 rolls it (`2026-02-31` is
    /// March 3). nil where V8 gives Invalid Date: any other shape, a month or
    /// day out of range, an hour past 24 or 24 with minutes, a minute past 59.
    public func parseLocal(day key: String, hour: Int = 0, minute: Int = 0) -> Date? {
        guard let ymd = JSEpoch.isoDay(key) else { return nil }
        guard (1...12).contains(ymd.month), (1...31).contains(ymd.day) else { return nil }
        guard (0...24).contains(hour), (0...59).contains(minute), hour < 24 || minute == 0 else { return nil }
        return makeRaw(ymd.year, ymd.month - 1, ymd.day, hour, minute)
    }

    /// `Calendar(identifier: .gregorian)` in `timeZone`. Only for the Apple APIs
    /// that take a `Calendar` (HealthKit intervals, `UNCalendarNotificationTrigger`);
    /// the JS maths never goes through it.
    public var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    // MARK: Offsets

    /// The zone's offset at a UTC instant, in milliseconds (`LocalTZA(t, true)`).
    func offsetMs(atUTC ms: Int) -> Int {
        timeZone.secondsFromGMT(for: JSEpoch.date(ms: ms)) * 1000
    }

    /// ECMAScript `UTC(t)` for a local wall time `t` (04 §2.0.1): the offsets a
    /// day either side are the candidates; one that reads back is kept, the
    /// earlier instant when both do (a repeated hour); with none (a skipped
    /// hour) the offset before the gap moves the time forward.
    func utcMs(fromLocal t: Int) -> Int {
        let before = offsetMs(atUTC: t - JSEpoch.msPerDay)
        let after = offsetMs(atUTC: t + JSEpoch.msPerDay)
        var best: Int?
        for offset in before == after ? [before] : [before, after] {
            let instant = t - offset
            if offsetMs(atUTC: instant) == offset {
                best = min(best ?? instant, instant)
            }
        }
        return best ?? t - before
    }
}

/// Epoch milliseconds and the proleptic Gregorian day arithmetic the JS Date
/// object is built on. Internal: `JSCalendar`, `ISOTime` and `JSDate` share it.
enum JSEpoch {
    static let msPerDay = 86_400_000
    /// TimeClip's range: a JS time value is at most ±8.64e15 ms.
    static let maxMsInt = 8_640_000_000_000_000
    static let maxMs = 8.64e15
    /// 2001-01-01T00:00:00Z (Foundation's reference date) in epoch ms.
    static let referenceMs = 978_307_200_000

    /// A JS time value (whole ms since the epoch) for `date`. JS times are
    /// whole milliseconds and TimeClip truncates toward zero; a `Date` built
    /// from whole milliseconds can read back a hair under them (binary
    /// seconds), so a value within float noise of a whole millisecond is that
    /// millisecond.
    static func ms(_ date: Date) -> Int {
        let fromReference = date.timeIntervalSinceReferenceDate * 1000
        guard fromReference.isFinite else { return 0 }
        // Far past JS's ±8.64e15 range, so the Int math below can't overflow.
        let bounded = min(max(fromReference, -1e16), 1e16)
        let nearest = bounded.rounded()
        let epoch: Int
        if abs(bounded - nearest) <= max(0.001, 8 * bounded.ulp) {
            epoch = Int(nearest) + referenceMs
        } else {
            // TimeClip: toward zero on the epoch value, not the reference one.
            epoch = Int((bounded + Double(referenceMs)).rounded(.towardZero))
        }
        // TimeClip's range: a Date past ±8.64e15 ms is the nearest end of it
        // (JS would say Invalid Date; nothing in the app gets there).
        return min(max(epoch, -8_640_000_000_000_000), 8_640_000_000_000_000)
    }

    /// The `Date` of a JS time value.
    static func date(ms: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(ms - referenceMs) / 1000)
    }

    /// MakeDate(MakeDay(y, m0, d), MakeTime(h, mi, s, ms)) for a wall time read
    /// as if it were UTC. Each field is clamped only past the longest jump from
    /// one end of JS's range to the other (547,581 years, 2·10⁸ days), so any
    /// jump that stays in the range is exact, and nothing traps: past it the
    /// answer lies outside the range, where JS gives an Invalid Date.
    static func localMs(_ y: Int, _ m0: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Int, _ ms: Int) -> Int {
        let year = clamp(y, 1_000_000)
        let month0 = clamp(m0, 10_000_000) // V8's MakeDay takes no more of either
        let day = clamp(d, 1_000_000_000)
        let fullYear = year + floorDiv(month0, 12)
        let month = month0 - floorDiv(month0, 12) * 12
        let days = daysFromCivil(year: fullYear, month: month + 1, day: 1) + day - 1
        let time = clamp(h, 10_000_000_000) * 3_600_000 + clamp(mi, 1_000_000_000_000) * 60_000
            + clamp(s, 100_000_000_000_000) * 1000 + clamp(ms, 100_000_000_000_000_000)
        return days * msPerDay + time
    }

    /// `a + b`, stopping at the ends of `Int` rather than trapping.
    static func sum(_ a: Int, _ b: Int) -> Int {
        let (sum, overflow) = a.addingReportingOverflow(b)
        return overflow ? (b < 0 ? .min : .max) : sum
    }

    /// Days since 1970-01-01 of a proleptic Gregorian date (month 1…12).
    static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = floorDiv(y, 400)
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// The proleptic Gregorian date (month 1…12) of a day count since 1970-01-01.
    static func civil(fromDays days: Int) -> (year: Int, month: Int, day: Int) {
        let z = days + 719_468
        let era = floorDiv(z, 146_097)
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let day = doy - (153 * mp + 2) / 5 + 1
        let month = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }

    /// `getDay()` of a day count since 1970-01-01 (a Thursday).
    static func weekday0(days: Int) -> Int {
        ((days % 7) + 11) % 7
    }

    static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }

    static func pad2(_ n: Int) -> String {
        n >= 0 && n < 10 ? "0\(n)" : "\(n)"
    }

    static func pad(_ n: Int, _ width: Int) -> String {
        let digits = String(n)
        return digits.count >= width ? digits : String(repeating: "0", count: width - digits.count) + digits
    }

    /// `YYYY-MM-DD` with ASCII digits only (JS `\d` is ASCII; Swift `Regex`'s
    /// is not): the numbers, unvalidated, or nil for any other shape.
    static func isoDay(_ s: String) -> (year: Int, month: Int, day: Int)? {
        let b = Array(s.utf8)
        guard b.count == 10, b[4] == UInt8(ascii: "-"), b[7] == UInt8(ascii: "-") else { return nil }
        guard let year = number(b, 0, 4), let month = number(b, 5, 2), let day = number(b, 8, 2) else { return nil }
        return (year, month, day)
    }

    /// The ASCII decimal number in `bytes[from ..< from + count]`, or nil.
    static func number(_ bytes: [UInt8], _ from: Int, _ count: Int) -> Int? {
        guard from >= 0, count > 0, from + count <= bytes.count else { return nil }
        var value = 0
        for byte in bytes[from ..< from + count] {
            guard byte >= 0x30, byte <= 0x39 else { return nil }
            value = value * 10 + Int(byte - 0x30)
        }
        return value
    }

    private static func clamp(_ x: Int, _ limit: Int) -> Int {
        min(max(x, -limit), limit)
    }
}
