// Dates to words (docs/ios/port/04-utils-core.md §2.0.3, §3.2; 06 §2.0.3;
// 00-conventions §3.10). Each JS `toLocaleDateString(locale, options)` and
// `toLocaleTimeString` option set the app uses is one `DateTemplate`, a
// `DateFormatter` skeleton read with the injected locale and zone, on the
// calendar a browser would use for that locale (`webLocale`: the locale's
// default, never a calendar the iOS Calendar setting adds), and from the
// locale's identifier alone (never a `Locale`'s user preferences, which JS
// never sees). `DateFormatter` is not `Sendable`, so formatters are cached per
// (locale identifier, template) behind a `Mutex` (C-78) and used inside the
// lock (00 §6.4 pitfall 11).
//
// The zone never reaches a formatter: each one reads GMT and is handed the
// date's local wall time. Linux's `DateFormatter` traps on a zone id its
// system keeps no file for (`America/Godthab`, `Asia/Calcutta` and tzdata's
// other old names), and one source of offsets keeps the words on the day
// `JSCalendar` gives. No template prints a zone.
//
// Linux and Darwin ICU differ in punctuation (`Monday, 4 January 2027` or
// `Monday 4 January 2027`; U+202F or a space before `PM`): assert date words
// with the benches' tolerant patterns (00 §6.4 pitfall 12).

import Foundation
import Synchronization

/// The JS option sets, as `DateFormatter` skeletons (`setLocalizedDateFormatFromTemplate`).
public enum DateTemplate: String, Sendable, CaseIterable {
    /// `{ weekday: 'long' }`: "Sunday".
    case weekdayLong = "EEEE"
    /// `{ weekday: 'long', day: 'numeric', month: 'long' }`: "Sunday 18 October" / "Sunday, October 18".
    case weekdayDayMonth = "EEEEdMMMM"
    /// The same with `year: 'numeric'`.
    case weekdayDayMonthYear = "EEEEdMMMMy"
    /// `{ day: 'numeric', month: 'long' }`: "12 October" / "October 12".
    case dayMonthLong = "dMMMM"
    /// `{ day: 'numeric', month: 'long', year: 'numeric' }`: "12 October 2026" (Settings' build date).
    case dayMonthLongYear = "dMMMMy"
    /// `{ month: 'long' }`: "October".
    case monthLong = "MMMM"
    /// `{ month: 'long', year: 'numeric' }`: "October 2026" (07 `trackerMetrics`).
    case monthLongYear = "MMMMy"
    /// `{ month: 'short', day: 'numeric' }`: "20 Aug" / "Aug 20".
    case monthDayShort = "MMMd"
    /// `{ month: 'short', day: 'numeric', year: 'numeric' }`: "1 Oct 2026" / "Oct 1, 2026" (06 `groups`).
    case monthDayYearShort = "MMMdy"
    /// `{ day: 'numeric', month: 'short' }`: "31 Oct" / "Oct 31".
    case dayMonthShort = "dMMM"
    /// `{ month: 'short', year: '2-digit' }`: "Oct 26".
    case monthYear2 = "MMMyy"
    /// `{ weekday: 'short', month: 'short', day: 'numeric' }`: "Tue 30 Jun" / "Tue, Jun 30".
    case weekdayMonthDayShort = "EEEMMMd"
    /// The same with `year: 'numeric'` (05 `youSettings`).
    case weekdayMonthDayYearShort = "EEEMMMdy"
    /// `toLocaleTimeString({ hour: 'numeric', minute: '2-digit' })`: "20:20" / "8:20 PM".
    case hourMinute = "jmm"
}

/// Localized date words in one locale and zone.
public struct DateWords: Sendable {
    public let locale: Locale
    public let cal: JSCalendar

    public init(locale: Locale, cal: JSCalendar) {
        self.locale = locale
        self.cal = cal
    }

    public var timeZone: TimeZone { cal.timeZone }

    /// `date.toLocaleDateString(locale, options)` (or `toLocaleTimeString`) for
    /// the template's options.
    public func string(_ date: Date, _ template: DateTemplate) -> String {
        // The locale is its identifier alone, as the web's `navigator.language`
        // is: a Darwin `Locale` can carry user preferences its identifier
        // doesn't show (`Locale.current`'s 24-hour override), so the formatter
        // is built from the identifier and the key names every input.
        let id = DateWords.webLocaleIdentifier(self.locale.identifier)
        let key = "\(id)|\(template.rawValue)"
        let utc = JSEpoch.ms(date)
        let wall = JSEpoch.date(ms: utc + cal.offsetMs(atUTC: utc))
        return DateWords.formatters.withLock { cache in
            let formatter: DateFormatter
            if let cached = cache[key] {
                formatter = cached
            } else {
                formatter = DateWords.makeFormatter(identifier: id, template: template)
                cache[key] = formatter
            }
            return formatter.string(from: wall)
        }
    }

    private static let formatters = Mutex<[String: DateFormatter]>([:])

    /// Before JS's first date (-271821-04-20), so a Gregorian calendar never
    /// turns Julian: JS dates are Gregorian all the way back. It has to be this
    /// early: `Date.distantPast` is in the year 1.
    private static let alwaysGregorian = Date(timeIntervalSince1970: -8.64e12 - 864e3)

    /// The formatter for a web locale identifier (`webLocaleIdentifier`) and a
    /// template, reading GMT: its inputs are the cache key's, so a cached one
    /// is always the one this would build. Other calendars keep their own
    /// rules, as in V8 (a Buddhist year still turns Julian in 1582).
    static func makeFormatter(identifier id: String, template: DateTemplate) -> DateFormatter {
        let locale = Locale(identifier: id)
        let formatter = DateFormatter()
        var calendar = Calendar(identifier: locale.calendar.identifier)
        calendar.timeZone = .gmt
        calendar.locale = locale
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.gregorianStartDate = alwaysGregorian
        formatter.setLocalizedDateFormatFromTemplate(template.rawValue)
        if template.rawValue.contains("j") {
            formatter.dateFormat = DateWords.numericHour(formatter.dateFormat)
        }
        return formatter
    }

    /// The locale as a browser reports it: `navigator.language` carries no
    /// calendar, so a calendar the locale names (the iOS Calendar setting,
    /// `en_US@calendar=japanese`, or a `-u-ca-` key) is dropped and the
    /// language and region's own default calendar is used, as JS does:
    /// Gregorian for most, Buddhist for th-TH, Persian for fa-IR. Other
    /// keywords (numbering system, hour cycle) stay.
    /// Built from the identifier alone, never carrying a `Locale`'s user
    /// preferences.
    static func webLocale(_ locale: Locale) -> Locale {
        Locale(identifier: webLocaleIdentifier(locale.identifier))
    }

    /// `webLocale` on an identifier.
    static func webLocaleIdentifier(_ id: String) -> String {
        if let at = id.firstIndex(of: "@") {
            let keywords = id[id.index(after: at)...].split(separator: ";").map(String.init)
                .filter { !$0.lowercased().hasPrefix("calendar=") }
            return keywords.isEmpty ? String(id[..<at]) : id[..<at] + "@" + keywords.joined(separator: ";")
        }
        var tokens = id.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard let u = tokens.firstIndex(where: { $0.lowercased() == "u" }) else { return id }
        var end = u + 1
        while end < tokens.count, tokens[end].count != 1 { end += 1 }
        var i = u + 1
        while i < end {
            guard tokens[i].lowercased() == "ca" else { i += 1; continue }
            var j = i + 1
            while j < end, tokens[j].count > 2 { j += 1 }
            tokens.removeSubrange(i..<j)
            end -= j - i
        }
        if end == u + 1 { tokens.remove(at: u) } // an emptied -u- extension
        return tokens.joined(separator: "-")
    }

    /// `hour: 'numeric'` is one hour letter: V8 asks ICU's pattern generator to
    /// match the skeleton's hour length (`UDATPG_MATCH_HOUR_FIELD_LENGTH`), so
    /// en-GB and de-DE print "8:25", not the locale pattern's "08:25". Runs of
    /// H, h, k or K outside quoted literals shrink to one letter.
    static func numericHour(_ pattern: String) -> String {
        var out = ""
        var quoted = false
        var last: Character?
        for ch in pattern {
            if ch == "'" { quoted.toggle(); out.append(ch); last = nil; continue }
            if !quoted, "HhkK".contains(ch), ch == last { continue }
            out.append(ch)
            last = quoted ? nil : ch
        }
        return out
    }
}
