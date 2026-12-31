// Day keys, writer timestamps and `Date.parse` (docs/ios/port/01-model.md §3.6,
// §4.13; 00-conventions §3.10). Was 01's `Util/LocalDay.swift` and 02's
// `Util/ISOTime.swift`; the zone comes from an injected `JSCalendar` (C-31).
// C-115 adds the millisecond forms (`ISOTime.string(ms:)`,
// `JSDate.parseMs`) and V8's extended year; C-116 adds `JSDate.Forms`
// and the two forms GPX writers emit (`.gpx`).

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
        // JSEpoch.ms clamps to ±8.64e15, so this is never nil.
        string(ms: Double(JSEpoch.ms(date)))!
    }

    /// `new Date(ms).toISOString()` (C-115): `ms` truncated toward zero
    /// (1.9 → `…00.001Z`, -1.9 → `1969-12-31T23:59:59.999Z`, -0 →
    /// `1970-01-01T00:00:00.000Z`); a year outside 0…9999 as `±YYYYYY`; nil
    /// for NaN, ±∞ or |ms| > 8.64e15, where the JS throws a RangeError.
    public static func string(ms: Double) -> String? {
        guard ms.isFinite, abs(ms) <= JSEpoch.maxMs else { return nil }
        let t = Int(ms.rounded(.towardZero))
        let days = JSEpoch.floorDiv(t, JSEpoch.msPerDay)
        let msOfDay = t - days * JSEpoch.msPerDay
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

/// `Date.parse(s)` / `new Date(s)` on the strings the app stores (01 §3.6)
/// and, asked for by name, on a GPX file's times (01 §4.13).
public enum JSDate {
    /// Which strings a parse takes (C-116). `.model` is the record
    /// subset (01 §3.6); `.gpx` adds the two forms GPX writers emit. No
    /// record of this app's own is read with `.gpx`; a GPX file's times and
    /// other apps' records are.
    public enum Forms: Sendable { case model, gpx }

    /// `Date.parse(s)` as epoch milliseconds (a whole number), nil where the
    /// JS gives NaN or the form is refused (C-115). Keeps every
    /// millisecond, which `Date(timeIntervalSince1970: ms / 1000)` and back
    /// does not (09 §5.1.11), so an import's rkey and times go through it.
    ///
    /// `.model`:
    /// - `YYYY-MM-DD`: UTC midnight.
    /// - `YYYY-MM-DDTHH:mm[:ss[.fraction]]` (a lowercase `t` too): with no
    ///   offset, local time in `cal`'s zone; with `Z`, `z` or `±HH:MM` (hours
    ///   to 23, minutes to 59), that offset. A fraction of any length is cut
    ///   to milliseconds; `24:00` (and `24:00:00.000`) is the next midnight,
    ///   as in V8.
    /// - The year is four ASCII digits or V8's extended `±YYYYYY` (six
    ///   digits; `-000000` refused), in both forms.
    ///
    /// `.gpx` adds, and nothing else:
    /// - the date-time form with one space (U+0020) for the `T`, read exactly
    ///   as with the `T`, for a year outside 0…99 (V8 reads `0049-10-20
    ///   07:00:00` as 2049, so those years are refused in this form);
    /// - RFC 1123, `[Www, ]D[D] Mmm YYYY HH:MM[:SS] zone`: an optional English
    ///   weekday (not checked against the date, as V8 does not), a comma and
    ///   one space; a one- or two-digit day; an English month; a four-digit
    ///   year from 0100; one space and `GMT`, `UTC`, `Z` or `±HHMM` (hours to
    ///   23, minutes to 59). Letters are ASCII case-insensitive; `24:00` is
    ///   the next midnight.
    ///
    /// Anything else is nil, including forms V8's legacy parser also takes
    /// (`+0200` after a `T`, `2026-10`, RFC 1123 with no zone, a two-digit
    /// year, …) and an impossible date such as `2026-02-30`, which V8 rolls
    /// into March: a Swift choice no writer of this app reaches (01 §3.6,
    /// §4.13). A result past ±8.64e15 ms is nil (V8's NaN).
    public static func parseMs(_ s: String?, cal: JSCalendar, forms: Forms = .model) -> Double? {
        guard let s else { return nil }
        let b = Array(s.utf8)
        guard let fields = Fields(iso: b, space: forms == .gpx) ?? (forms == .gpx ? Fields(rfc1123: b) : nil)
        else { return nil }
        let local = JSEpoch.localMs(fields.year, fields.month - 1, fields.day, fields.hour, fields.minute,
                                    fields.second, fields.millisecond)
        let ms: Int
        switch fields.zone {
        case .local:
            // V8 converts a local time only within ten days of the range.
            guard abs(local) <= JSEpoch.maxMsInt + 10 * JSEpoch.msPerDay else { return nil }
            ms = cal.utcMs(fromLocal: local)
        case let .offset(offset):
            ms = local - offset
        }
        guard abs(ms) <= JSEpoch.maxMsInt else { return nil }
        return Double(ms)
    }

    /// `parseMs(s, cal:, forms:)` as a `Date`.
    public static func parse(_ s: String?, cal: JSCalendar, forms: Forms = .model) -> Date? {
        parseMs(s, cal: cal, forms: forms).map { JSEpoch.date(ms: Int($0)) }
    }

    private enum Zone { case local, offset(Int) }

    /// The fields of one accepted string, validated as V8 validates them.
    private struct Fields {
        var year = 0, month = 0, day = 0, hour = 0, minute = 0, second = 0, millisecond = 0
        var zone = Zone.offset(0)

        /// The ISO forms; with `space`, one U+0020 may stand for the `T`.
        init?(iso b: [UInt8], space: Bool) {
            guard let (ymd, d) = Fields.isoDate(b) else { return nil }
            (year, month, day) = ymd
            guard Fields.realDay(year, month, day) else { return nil }
            if b.count == d { return }                                    // date only: UTC midnight
            let sep = b[d]
            // V8 reads the space form's year 0…99 as 1950…2049 (its legacy
            // parser's two-digit years), so that is refused, not misread.
            let spaced = space && sep == UInt8(ascii: " ") && !(0...99).contains(year)
            guard b.count >= d + 6, sep == UInt8(ascii: "T") || sep == UInt8(ascii: "t") || spaced,
                  let hh = JSEpoch.number(b, d + 1, 2), b[d + 3] == UInt8(ascii: ":"),
                  let mm = JSEpoch.number(b, d + 4, 2) else { return nil }
            hour = hh
            minute = mm
            var i = d + 6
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
            guard validTime() else { return nil }
            if i == b.count {
                zone = .local
            } else if b[i] == UInt8(ascii: "Z") || b[i] == UInt8(ascii: "z") {
                guard i + 1 == b.count else { return nil }
                zone = .offset(0)
            } else if b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-") {
                guard i + 6 == b.count, let oh = JSEpoch.number(b, i + 1, 2), b[i + 3] == UInt8(ascii: ":"),
                      let om = JSEpoch.number(b, i + 4, 2), oh <= 23, om <= 59 else { return nil }
                zone = .offset((b[i] == UInt8(ascii: "-") ? -1 : 1) * (oh * 3_600_000 + om * 60_000))
            } else {
                return nil
            }
        }

        /// RFC 1123 (`.gpx` only): `[Www, ]D[D] Mmm YYYY HH:MM[:SS] zone`.
        init?(rfc1123 b: [UInt8]) {
            var i = 0
            if b.count >= 5, Fields.word(b, 0, Fields.weekdays) != nil,
               b[3] == UInt8(ascii: ","), b[4] == UInt8(ascii: " ") {
                i = 5
            }
            // The day: one or two digits, then a space.
            if let dd = JSEpoch.number(b, i, 2), i + 2 < b.count, b[i + 2] == UInt8(ascii: " ") {
                day = dd
                i += 3
            } else if let d = JSEpoch.number(b, i, 1), i + 1 < b.count, b[i + 1] == UInt8(ascii: " ") {
                day = d
                i += 2
            } else {
                return nil
            }
            guard let m = Fields.word(b, i, Fields.months), i + 3 < b.count, b[i + 3] == UInt8(ascii: " "),
                  let y = JSEpoch.number(b, i + 4, 4), y >= 100, i + 8 < b.count, b[i + 8] == UInt8(ascii: " "),
                  let hh = JSEpoch.number(b, i + 9, 2), i + 11 < b.count, b[i + 11] == UInt8(ascii: ":"),
                  let mm = JSEpoch.number(b, i + 12, 2) else { return nil }
            month = m + 1
            year = y
            hour = hh
            minute = mm
            i += 14
            if i < b.count, b[i] == UInt8(ascii: ":") {
                guard let ss = JSEpoch.number(b, i + 1, 2) else { return nil }
                second = ss
                i += 3
            }
            guard Fields.realDay(year, month, day), validTime(),
                  i < b.count, b[i] == UInt8(ascii: " ") else { return nil }
            let zoneBytes = Array(b[(i + 1)...])
            if Fields.lettersEqual(zoneBytes, "GMT") || Fields.lettersEqual(zoneBytes, "UTC")
                || Fields.lettersEqual(zoneBytes, "Z") {
                zone = .offset(0)
            } else if zoneBytes.count == 5, zoneBytes[0] == UInt8(ascii: "+") || zoneBytes[0] == UInt8(ascii: "-"),
                      let oh = JSEpoch.number(zoneBytes, 1, 2), let om = JSEpoch.number(zoneBytes, 3, 2),
                      oh <= 23, om <= 59 {
                zone = .offset((zoneBytes[0] == UInt8(ascii: "-") ? -1 : 1) * (oh * 3_600_000 + om * 60_000))
            } else {
                return nil
            }
        }

        /// Hours to 24 (only as `24:00:00.000`), minutes and seconds to 59.
        private func validTime() -> Bool {
            hour <= 24 && minute <= 59 && second <= 59
                && (hour < 24 || (minute == 0 && second == 0 && millisecond == 0))
        }

        /// `YYYY-MM-DD` or `±YYYYYY-MM-DD` at the start of `b` (`-000000`
        /// refused), and the index after it.
        private static func isoDate(_ b: [UInt8]) -> ((Int, Int, Int), Int)? {
            if b.count >= 10, let ymd = JSEpoch.isoDay(String(decoding: b[0 ..< 10], as: UTF8.self)) {
                return ((ymd.year, ymd.month, ymd.day), 10)
            }
            guard b.count >= 13, b[0] == UInt8(ascii: "+") || b[0] == UInt8(ascii: "-"),
                  let y = JSEpoch.number(b, 1, 6), b[7] == UInt8(ascii: "-"),
                  let m = JSEpoch.number(b, 8, 2), b[10] == UInt8(ascii: "-"),
                  let d = JSEpoch.number(b, 11, 2) else { return nil }
            if b[0] == UInt8(ascii: "-") && y == 0 { return nil }
            return ((b[0] == UInt8(ascii: "-") ? -y : y, m, d), 13)
        }

        /// A real day: month 1…12 and a day the month has (V8 rolls the rest).
        private static func realDay(_ year: Int, _ month: Int, _ day: Int) -> Bool {
            (1...12).contains(month) && day >= 1 && day <= daysIn(year: year, month: month)
        }

        static func daysIn(year: Int, month: Int) -> Int {
            let next = month == 12 ? JSEpoch.daysFromCivil(year: year + 1, month: 1, day: 1)
                : JSEpoch.daysFromCivil(year: year, month: month + 1, day: 1)
            return next - JSEpoch.daysFromCivil(year: year, month: month, day: 1)
        }

        static let weekdays = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

        /// The index in `words` of the three ASCII letters at `b[from...]`,
        /// case-insensitive.
        private static func word(_ b: [UInt8], _ from: Int, _ words: [String]) -> Int? {
            guard from + 3 <= b.count else { return nil }
            return words.firstIndex { lettersEqual(Array(b[from ..< from + 3]), $0) }
        }

        /// `bytes` equals the ASCII `word`, letters compared case-insensitively.
        private static func lettersEqual(_ bytes: [UInt8], _ word: String) -> Bool {
            let w = Array(word.utf8)
            guard bytes.count == w.count else { return false }
            return zip(bytes, w).allSatisfy { a, c in
                let lower = a >= 0x41 && a <= 0x5A ? a + 0x20 : a
                let wordLower = c >= 0x41 && c <= 0x5A ? c + 0x20 : c
                return lower == wordLower
            }
        }
    }
}
