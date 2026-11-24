import Foundation

// JS Date semantics for strings (00 §3.10, 01 §3.6 and §4.13): the local day
// key, Date#toISOString and the subset of Date.parse the app's stored
// strings and other apps' timestamps need. The calendar arithmetic is
// ECMA-262's own (proleptic Gregorian day numbers), not Foundation's
// `Calendar`, so a device set to the Japanese or Buddhist calendar reads the
// same days.

/// The local civil day `YYYY-MM-DD` (services/trackerService.js#todayLocalDate).
public enum LocalDay {
    /// The day `date` falls on in `cal`'s zone. The same string as
    /// `cal.dayKey(date)`: the year is not padded, as in the JS.
    public static func string(from date: Date, cal: JSCalendar) -> String {
        cal.dayKey(date)
    }

    /// JS `/^\d{4}-\d{2}-\d{2}$/` (mcp/src/rkey.js#isValidDate, the store's
    /// ISO_DATE_RE): ten ASCII characters and nothing else. It checks the
    /// shape, not the calendar (`2026-13-45` passes), and a JS `\d` is an
    /// ASCII digit, so `٢٠٢٦-١٠-٢٠` does not.
    public static func isValid(_ s: String) -> Bool {
        let bytes = Array(s.utf8)
        guard bytes.count == 10 else { return false }
        for (i, byte) in bytes.enumerated() {
            if i == 4 || i == 7 {
                if byte != UInt8(ascii: "-") { return false }
            } else if !JSTime.isDigit(byte) {
                return false
            }
        }
        return true
    }
}

/// `Date#toISOString()`.
public enum ISOTime {
    /// `YYYY-MM-DDTHH:mm:ss.sssZ` in UTC: always three fraction digits, cut
    /// to the whole millisecond and never rounded up (`…00.9999` reads
    /// `.999`). A year outside 0...9999 is written as JS writes it, a sign
    /// and six digits (`+010000-01-01T00:00:00.000Z`).
    public static func string(_ date: Date) -> String {
        let ms = JSTime.ms(date)
        let day = (ms / JSTime.msPerDay).rounded(.down)
        let inDay = Int(ms - day * JSTime.msPerDay)
        let civil = JSTime.civil(fromDay: Int(day))
        let year: String
        if (0...9999).contains(civil.year) {
            year = JSTime.padded(civil.year, 4)
        } else {
            year = (civil.year < 0 ? "-" : "+") + JSTime.padded(abs(civil.year), 6)
        }
        return year + "-" + JSTime.padded(civil.month, 2) + "-" + JSTime.padded(civil.day, 2)
            + "T" + JSTime.padded(inDay / 3_600_000, 2) + ":" + JSTime.padded(inDay / 60_000 % 60, 2)
            + ":" + JSTime.padded(inDay / 1000 % 60, 2) + "." + JSTime.padded(inDay % 1000, 3) + "Z"
    }
}

/// `Date.parse(s)` / `new Date(s)` for the strings this app reads: its own
/// stored timestamps, and the date fields of other apps' records that a
/// connection counts (connection.js#recordLocalDate).
public enum JSDate {
    /// The instant a string names, or nil where JS gives NaN.
    ///
    /// Accepted, as V8 reads them:
    /// - `YYYY-MM-DD`: midnight **UTC**;
    /// - `YYYY-MM-DDTHH:mm`, `…:ss`, `…:ss.f…` with no offset: **local** time
    ///   in `cal`'s zone (a skipped wall time moves forward, a repeated one
    ///   is the earlier instant, as `JSCalendar.make`);
    /// - the same ending in `Z`, `±HH:MM` or `±HHMM`: that offset;
    /// - the same with one space where the `T` is (`2024-05-01 10:00:00`,
    ///   what Python and Postgres print), which may also end in `±HH`.
    ///
    /// A fraction of any length is cut to milliseconds; `T` and `Z` may be
    /// lower case; `24:00:00` is the next day's midnight.
    ///
    /// V8 reads the form with a space through its older parser. One of that
    /// parser's habits is kept: `24:00:00` may carry a fraction that is cut
    /// to nothing (`24:00:00.0001`), where after a `T` every fraction digit
    /// has to be 0.
    ///
    /// Everything else is nil. That is narrower than V8, on purpose (01
    /// §3.6). V8 also takes `YYYY`, `YYYY-MM` and six-digit years, and its
    /// older parser a space before the offset, one-digit fields and offsets
    /// past 23:59; it rolls an impossible day (`2026-02-30`) into March, and
    /// reads a year below 100 before a space as a month or as 19xx
    /// (`0010-10-16 17:00` is 10 October 2016). No writer of timestamps is
    /// known to produce any of them, and engines disagree about the day.
    public static func parse(_ s: String?, cal: JSCalendar) -> Date? {
        guard let s else { return nil }
        let b = Array(s.utf8)
        guard b.count >= 10,
              let year = JSTime.number(b, 0, 4), b[4] == UInt8(ascii: "-"),
              let month = JSTime.number(b, 5, 2), b[7] == UInt8(ascii: "-"),
              let day = JSTime.number(b, 8, 2),
              (1...12).contains(month), day >= 1
        else { return nil }
        if b.count == 10 {
            guard day <= JSTime.daysInMonth(year, month) else { return nil }
            return JSTime.date(ms: Double(JSTime.day(fromCivil: year, month, day)) * JSTime.msPerDay)
        }

        // ( T | space ) HH : mm [ : ss [ . f+ ] ] [ Z | ±HH:MM | ±HHMM | ±HH (after a space only) ]
        let spaced = b[10] == UInt8(ascii: " ")
        guard spaced || b[10] == UInt8(ascii: "T") || b[10] == UInt8(ascii: "t"),
              b.count >= 16,
              let hour = JSTime.number(b, 11, 2), b[13] == UInt8(ascii: ":"),
              let minute = JSTime.number(b, 14, 2)
        else { return nil }
        // Before a space, V8 takes a year below 100 for a month or for 19xx: refused.
        guard !spaced || year >= 100, day <= JSTime.daysInMonth(year, month) else { return nil }
        let dayMs = Double(JSTime.day(fromCivil: year, month, day)) * JSTime.msPerDay

        var i = 16
        var second = 0
        var millisecond = 0
        var fractionIsZero = true
        if i < b.count, b[i] == UInt8(ascii: ":") {
            guard let value = JSTime.number(b, i + 1, 2) else { return nil }
            second = value
            i += 3
            if i < b.count, b[i] == UInt8(ascii: ".") {
                i += 1
                let start = i
                var scale = 100
                while i < b.count, JSTime.isDigit(b[i]) {
                    if b[i] != UInt8(ascii: "0") { fractionIsZero = false }
                    millisecond += Int(b[i] - 48) * scale
                    scale /= 10
                    i += 1
                }
                if i == start { return nil }
            }
        }
        // 24:00:00 is the one time past 23:59:59. After a T, V8 wants every
        // fraction digit 0; after a space it looks at the milliseconds only.
        let midnight = hour == 24 && minute == 0 && second == 0 && (spaced ? millisecond == 0 : fractionIsZero)
        guard minute <= 59, second <= 59, hour <= 23 || midnight else { return nil }
        let timeMs = Double(hour * 3_600_000 + minute * 60_000 + second * 1000 + millisecond)

        if i == b.count {
            return JSTime.date(ms: cal.utc(fromLocal: dayMs + timeMs))
        }
        if b[i] == UInt8(ascii: "Z") || b[i] == UInt8(ascii: "z") {
            return i + 1 == b.count ? JSTime.date(ms: dayMs + timeMs) : nil
        }
        guard b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-"),
              let offsetHour = JSTime.number(b, i + 1, 2)
        else { return nil }
        let offsetMinute: Int
        switch b.count - (i + 3) {                               // what follows ±HH
        case 3:
            guard b[i + 3] == UInt8(ascii: ":"), let value = JSTime.number(b, i + 4, 2) else { return nil }
            offsetMinute = value
        case 2:
            guard let value = JSTime.number(b, i + 3, 2) else { return nil }
            offsetMinute = value
        case 0 where spaced:
            offsetMinute = 0
        default:
            return nil
        }
        guard offsetHour <= 23, offsetMinute <= 59 else { return nil }
        let offset = Double((offsetHour * 60 + offsetMinute) * 60_000)
        return JSTime.date(ms: dayMs + timeMs + (b[i] == UInt8(ascii: "-") ? offset : -offset))
    }

    /// JS `new Date(x)` of a value read off a record (nil is `undefined`),
    /// or nil for an Invalid Date: a string as `parse` reads it (so as
    /// narrow as `parse`: V8 rolls `2026-02-30` into March, this refuses
    /// it), a list through its text (`String(x)`), a number, a boolean or
    /// `null` as milliseconds through TimeClip (cut toward zero),
    /// an object or `undefined` an Invalid Date. The one reading of a
    /// record's date for every port that meets one (Project's span,
    /// Challenge's bounds and dates).
    public static func newDate(_ x: JSONValue?, cal: JSCalendar) -> Date? {
        switch x {
        case .string(let text)?: return parse(text, cal: cal)
        case .array?: return parse(jsString(x), cal: cal)
        case .int?, .double?, .bool?, .null?:
            let ms = jsNumber(x)
            guard ms.isFinite, abs(ms) <= JSTime.maxMs else { return nil }
            return JSTime.date(ms: ms.rounded(.towardZero) + 0)
        case .object?, nil: return nil
        }
    }
}

/// The time value of a JS Date (whole milliseconds since 1970 UTC) and
/// ECMA-262's day arithmetic, shared by `JSCalendar`, `ISOTime` and `JSDate`.
enum JSTime {
    static let msPerDay = 86_400_000.0
    /// ECMA-262's limit: a time value beyond ±8.64e15 ms is an Invalid Date.
    static let maxMs = 8.64e15

    /// `date` as a JS time value: cut to the whole millisecond toward zero,
    /// as TimeClip does (after 1970 that is a floor).
    ///
    /// A `Date` counts seconds in a `Double` from 2001, so one made from
    /// whole milliseconds comes back a hair off (`…122.9998`). A value within
    /// that hair of a whole millisecond is that millisecond; anything further
    /// is cut (`…999.9` stays `999`). The hair is a microsecond, or the
    /// `Double`'s own spacing where that is coarser (dates far from today).
    /// A `Date` outside the JS range reads as the nearest end of it.
    static func ms(_ date: Date) -> Double {
        let exact = date.timeIntervalSince1970 * 1000
        guard exact.isFinite else { return exact.isNaN ? 0 : (exact < 0 ? -maxMs : maxMs) }
        let nearest = exact.rounded()
        let value = abs(exact - nearest) <= max(1e-3, 4 * exact.ulp) ? nearest : exact.rounded(.towardZero)
        return min(max(value, -maxMs), maxMs) + 0          // + 0: never -0
    }

    static func date(ms: Double) -> Date {
        Date(timeIntervalSince1970: ms / 1000)
    }

    /// Days from 1970-01-01 to a proleptic Gregorian date (month 1...12).
    static func day(fromCivil year: Int, _ month: Int, _ day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// The proleptic Gregorian date (month 1...12) of a day number.
    static func civil(fromDay day: Int) -> (year: Int, month: Int, day: Int) {
        let z = day + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shifted = (5 * dayOfYear + 2) / 153
        let dayOfMonth = dayOfYear - (153 * shifted + 2) / 5 + 1
        let month = shifted < 10 ? shifted + 3 : shifted - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, dayOfMonth)
    }

    static func daysInMonth(_ year: Int, _ month: Int) -> Int {
        switch month {
        case 2: return year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// ECMA-262 MakeDay and MakeDate: the local time value, as if it were
    /// UTC, of a year, a 0-based month and a day of the month that may each
    /// run past their range (month 12 is next January, day 0 is the last day
    /// of the month before), plus the milliseconds within the day. An
    /// infinity when the year is far outside what a JS Date can hold.
    static func localMs(year: Double, month0: Double, day: Double, timeMs: Double) -> Double {
        let carried = (month0 / 12).rounded(.down)
        let wholeYear = year + carried
        let monthInYear = month0 - 12 * carried
        guard abs(wholeYear) <= 400_000 else { return wholeYear < 0 ? -.infinity : .infinity }
        let first = JSTime.day(fromCivil: Int(wholeYear), Int(monthInYear) + 1, 1)
        return (Double(first) + day - 1) * msPerDay + timeMs
    }

    static func isDigit(_ byte: UInt8) -> Bool {
        byte >= 48 && byte <= 57
    }

    /// The `count` ASCII digits at `start` as a number, or nil.
    static func number(_ bytes: [UInt8], _ start: Int, _ count: Int) -> Int? {
        guard start >= 0, start + count <= bytes.count else { return nil }
        var value = 0
        for i in start..<(start + count) {
            guard isDigit(bytes[i]) else { return nil }
            value = value * 10 + Int(bytes[i] - 48)
        }
        return value
    }

    /// `String(value).padStart(width, '0')` for a value that is not negative.
    static func padded(_ value: Int, _ width: Int) -> String {
        let text = String(value)
        return text.count >= width ? text : String(repeating: "0", count: width - text.count) + text
    }
}
