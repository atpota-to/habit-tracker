import Foundation
import Synchronization

// Dates as words in a locale (00 §3.10, 04 §2.0.3): the Swift side of
// `toLocaleDateString(locale, options)` and `toLocaleTimeString`.

/// The `Intl.DateTimeFormat` option sets the web app uses, each as the ICU
/// skeleton with the same fields.
public enum DateTemplate: String, Sendable, CaseIterable {
    /// `{ weekday: 'long' }`: Sunday.
    case weekdayLong = "EEEE"
    /// `{ weekday: 'long', day: 'numeric', month: 'long' }`: Sunday, October 18 (en-GB Sunday 18 October).
    case weekdayDayMonth = "EEEEdMMMM"
    /// The same with `year: 'numeric'`: Sunday, October 18, 2026.
    case weekdayDayMonthYear = "EEEEdMMMMy"
    /// `{ day: 'numeric', month: 'long' }`: October 18 (en-GB 18 October).
    case dayMonthLong = "dMMMM"
    /// `{ month: 'long' }`: October.
    case monthLong = "MMMM"
    /// `{ month: 'short', day: 'numeric' }`: Oct 18 (en-GB 18 Oct).
    case monthDayShort = "MMMd"
    /// `{ day: 'numeric', month: 'short' }`: the same fields, so the same words.
    case dayMonthShort = "dMMM"
    /// `{ month: 'short', year: '2-digit' }`: Oct 26.
    case monthYear2 = "MMMyy"
    /// `{ weekday: 'short', month: 'short', day: 'numeric' }`: Sun, Oct 18 (en-GB Sun 18 Oct).
    case weekdayMonthDayShort = "EEEMMMd"
    /// `toLocaleTimeString({ hour: 'numeric', minute: '2-digit' })`: 8:20 PM (en-GB 20:20).
    case hourMinute = "jmm"
}

/// Formats dates as words for one locale and time zone.
///
/// This is the one helper in `Util/Core` that hands the wording to
/// Foundation: `DateFormatter.setLocalizedDateFormatFromTemplate` asks ICU
/// for the locale's pattern, as `Intl.DateTimeFormat` does. ICU versions
/// differ in punctuation and spacing (a comma after the weekday, a narrow
/// no-break space before PM, "Sep" or "Sept" in en-GB), so nothing may
/// compare these strings exactly; the tests compare them loosely. The
/// formatter keeps the locale's own calendar, as JS does.
public struct DateWords: Sendable {
    public let locale: Locale
    public let cal: JSCalendar

    public var timeZone: TimeZone { cal.timeZone }

    public init(locale: Locale, cal: JSCalendar) {
        self.locale = locale
        self.cal = cal
    }

    public func string(_ date: Date, _ template: DateTemplate) -> String {
        let key = Key(locale: locale, timeZone: cal.timeZone, template: template)
        // A DateFormatter is not Sendable and is slow to make: one is kept
        // per locale, zone and template, and only ever used under the lock.
        return Self.formatters.withLock { formatters in
            if let formatter = formatters[key] { return formatter.string(from: date) }
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = cal.timeZone
            formatter.setLocalizedDateFormatFromTemplate(template.rawValue)
            formatters[key] = formatter
            return formatter.string(from: date)
        }
    }

    private struct Key: Hashable {
        var locale: Locale
        var timeZone: TimeZone
        var template: DateTemplate
    }

    private static let formatters = Mutex<[Key: DateFormatter]>([:])
}
