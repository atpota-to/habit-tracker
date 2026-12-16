// Day keys, writer timestamps and `Date.parse` (docs/ios/port/01-model.md §3.6,
// §4.13; 00-conventions §3.10). Was 01's `Util/LocalDay.swift` and 02's
// `Util/ISOTime.swift`; the zone comes from an injected `JSCalendar` (C-31).

import Foundation

/// `trackerService.js#todayLocalDate` and the `YYYY-MM-DD` shape check.
public enum LocalDay {
    /// The local civil day of `date`: `cal.dayKey(date)` (Gregorian, year unpadded).
    public static func string(from date: Date, cal: JSCalendar) -> String {
        cal.dayKey(date)
    }

    /// `^\d{4}-\d{2}-\d{2}$` with ASCII digits (`mcp/src/rkey.js#isValidDate`,
    /// the store's `ISO_DATE_RE`). A shape check only: `2026-13-45` passes.
    public static func isValid(_ s: String) -> Bool {
        JSEpoch.isoDay(s) != nil
    }
}

/// `Date#toISOString()`.
public enum ISOTime {
    /// `YYYY-MM-DDTHH:mm:ss.sssZ` in UTC: the time cut to whole milliseconds
    /// toward zero (`12:00:00.9999` prints `.999`, never rounded up). Years
    /// outside 0…9999 print as JS does, `+YYYYYY` / `-YYYYYY`.
    public static func string(_ date: Date) -> String {
        let ms = JSEpoch.ms(date)
        let days = JSEpoch.floorDiv(ms, JSEpoch.msPerDay)
        let msOfDay = ms - days * JSEpoch.msPerDay
        let civil = JSEpoch.civil(fromDays: days)
        let year: String
        if (0...9999).contains(civil.year) {
            year = JSEpoch.pad(civil.year, 4)
        } else {
            year = (civil.year < 0 ? "-" : "+") + JSEpoch.pad(abs(civil.year), 6)
        }
        return year + "-" + JSEpoch.pad2(civil.month) + "-" + JSEpoch.pad2(civil.day)
            + "T" + JSEpoch.pad2(msOfDay / 3_600_000) + ":" + JSEpoch.pad2((msOfDay / 60_000) % 60)
            + ":" + JSEpoch.pad2((msOfDay / 1000) % 60) + "." + JSEpoch.pad(msOfDay % 1000, 3) + "Z"
    }
}

/// `Date.parse(s)` / `new Date(s)` on the strings the app stores (01 §3.6).
public enum JSDate {
    /// The subset of `Date.parse` the app's records use; nil where JS gives NaN.
    ///
    /// - `YYYY-MM-DD`: UTC midnight.
    /// - `YYYY-MM-DDTHH:mm[:ss[.fraction]]` (a lowercase `t` too): with no
    ///   offset, local time in `cal`'s zone; with `Z`, `z` or `±HH:MM`, that
    ///   offset. A fraction of any length is cut to milliseconds; `24:00` (and
    ///   `24:00:00.000`) is the next midnight, as in V8.
    /// - Anything else is nil, including forms V8's legacy parser also takes
    ///   (`2026-10-20 12:00:00`, `+0200`, `+002026-10-20`, `2026-10`) and an
    ///   impossible date such as `2026-02-30`, which V8 rolls into March: a
    ///   Swift choice no writer of this app reaches (01 §3.6).
    public static func parse(_ s: String?, cal: JSCalendar) -> Date? {
        guard let s, let fields = Fields(s) else { return nil }
        let local = JSEpoch.localMs(fields.year, fields.month - 1, fields.day, fields.hour, fields.minute,
                                    fields.second, fields.millisecond)
        switch fields.zone {
        case .local: return JSEpoch.date(ms: cal.utcMs(fromLocal: local))
        case let .offset(ms): return JSEpoch.date(ms: local - ms)
        }
    }

    private enum Zone { case local, offset(Int) }

    /// The fields of one accepted string, validated as V8 validates them.
    private struct Fields {
        var year = 0, month = 0, day = 0, hour = 0, minute = 0, second = 0, millisecond = 0
        var zone = Zone.offset(0)

        init?(_ s: String) {
            let b = Array(s.utf8)
            guard b.count >= 10, let ymd = JSEpoch.isoDay(String(decoding: b[0 ..< 10], as: UTF8.self)) else { return nil }
            (year, month, day) = ymd
            guard (1...12).contains(month), day >= 1, day <= Fields.daysIn(year: year, month: month) else { return nil }
            if b.count == 10 { return }                                   // date only: UTC midnight
            guard b.count >= 16, b[10] == UInt8(ascii: "T") || b[10] == UInt8(ascii: "t"),
                  let hh = JSEpoch.number(b, 11, 2), b[13] == UInt8(ascii: ":"),
                  let mm = JSEpoch.number(b, 14, 2) else { return nil }
            hour = hh
            minute = mm
            var i = 16
            if i < b.count, b[i] == UInt8(ascii: ":") {
                guard let ss = JSEpoch.number(b, i + 1, 2) else { return nil }
                second = ss
                i += 3
                if i < b.count, b[i] == UInt8(ascii: ".") {
                    i += 1
                    var digits = 0
                    while i < b.count, b[i] >= 0x30, b[i] <= 0x39 {
                        if digits < 3 { millisecond = millisecond * 10 + Int(b[i] - 0x30) }
                        digits += 1
                        i += 1
                    }
                    guard digits > 0 else { return nil }
                    for _ in digits ..< max(digits, 3) { millisecond *= 10 }
                }
            }
            guard hour <= 24, minute <= 59, second <= 59,
                  hour < 24 || (minute == 0 && second == 0 && millisecond == 0) else { return nil }
            if i == b.count {
                zone = .local
            } else if b[i] == UInt8(ascii: "Z") || b[i] == UInt8(ascii: "z") {
                guard i + 1 == b.count else { return nil }
                zone = .offset(0)
            } else if b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-") {
                guard i + 6 == b.count, let oh = JSEpoch.number(b, i + 1, 2), b[i + 3] == UInt8(ascii: ":"),
                      let om = JSEpoch.number(b, i + 4, 2), oh <= 23, om <= 59 else { return nil }
                let sign = b[i] == UInt8(ascii: "-") ? -1 : 1
                zone = .offset(sign * (oh * 3_600_000 + om * 60_000))
            } else {
                return nil
            }
        }

        static func daysIn(year: Int, month: Int) -> Int {
            let next = month == 12 ? JSEpoch.daysFromCivil(year: year + 1, month: 1, day: 1)
                : JSEpoch.daysFromCivil(year: year, month: month + 1, day: 1)
            return next - JSEpoch.daysFromCivil(year: year, month: month, day: 1)
        }
    }
}
