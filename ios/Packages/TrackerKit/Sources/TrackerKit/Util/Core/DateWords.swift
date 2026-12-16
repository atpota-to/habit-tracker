// Dates to words (docs/ios/port/04-utils-core.md §2.0.3, §3.2; 06 §2.0.3;
// 00-conventions §3.10). Each JS `toLocaleDateString(locale, options)` and
// `toLocaleTimeString` option set the app uses is one `DateTemplate`, a
// `DateFormatter` skeleton read with the injected locale and zone on the
// Gregorian calendar (the web never prints another calendar). `DateFormatter`
// is not `Sendable`, so formatters are cached per (locale, zone, template)
// behind a `Mutex` (C-78) and used inside the lock (00 §6.4 pitfall 11).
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
        let key = "\(locale.identifier)|\(cal.timeZone.identifier)|\(template.rawValue)"
        let locale = self.locale
        let zone = cal.timeZone
        return DateWords.formatters.withLock { cache in
            let formatter: DateFormatter
            if let cached = cache[key] {
                formatter = cached
            } else {
                formatter = DateFormatter()
                var gregorian = Calendar(identifier: .gregorian)
                gregorian.timeZone = zone
                gregorian.locale = locale
                formatter.calendar = gregorian
                formatter.locale = locale
                formatter.timeZone = zone
                formatter.setLocalizedDateFormatFromTemplate(template.rawValue)
                cache[key] = formatter
            }
            return formatter.string(from: date)
        }
    }

    private static let formatters = Mutex<[String: DateFormatter]>([:])
}
