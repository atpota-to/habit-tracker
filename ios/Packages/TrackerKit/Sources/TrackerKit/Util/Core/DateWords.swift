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
    /// The same with `year: 'numeric'`: Mon, Jan 4, 2027 (en-GB Mon, 4 Jan 2027).
    case weekdayMonthDayYearShort = "EEEMMMdy"
    /// `{ month: 'short', day: 'numeric', year: 'numeric' }`: Oct 1, 2026 (en-GB 1 Oct 2026).
    case monthDayYearShort = "MMMdy"
    /// `toLocaleTimeString({ hour: 'numeric', minute: '2-digit' })`: 8:20 PM
    /// (en-GB 20:20), the hour never padded: 9:05 AM, and 9:05 in en-GB.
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
/// formatter keeps the locale's own calendar, as JS does (a Gregorian one
/// is Gregorian in every year, as V8's is: `startOfTime`), and on a device
/// the locale carries the user's own settings (12 or 24 hours), as the
/// browser's does.
public struct DateWords: Sendable {
    public let locale: Locale
    public let cal: JSCalendar

    public var timeZone: TimeZone { cal.timeZone }

    public init(locale: Locale, cal: JSCalendar) {
        self.locale = locale
        self.cal = cal
    }

    public func string(_ date: Date, _ template: DateTemplate) -> String {
        let locale = locale.lookupKey
        let timeZone = cal.timeZone.lookupKey
        let key = Key(locale: locale, timeZone: timeZone, template: template)
        // A DateFormatter is not Sendable and is slow to make: one is kept
        // per locale, zone and template, and only ever used under the lock.
        return Self.formatters.withLock { formatters in
            if let formatter = formatters[key] { return formatter.string(from: date) }
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = timeZone
            formatter.gregorianStartDate = Self.startOfTime
            formatter.setLocalizedDateFormatFromTemplate(template.rawValue)
            if template == .hourMinute, let pattern = formatter.dateFormat {
                formatter.dateFormat = Self.unpaddedHour(pattern)
            }
            formatters[key] = formatter
            return formatter.string(from: date)
        }
    }

    /// A date pattern with its hour field one letter long.
    ///
    /// JS `hour: 'numeric'` never pads the hour: `9:05` in en-GB, where the
    /// locale's own pattern is `HH:mm` and the template alone gives `09:05`.
    /// (`Intl.DateTimeFormat` asks ICU to keep the hour as wide as it was
    /// asked for; `DateFormatter` has no such option.) Letters between
    /// apostrophes are literal text and are left alone (fr-CA `HH 'h' mm`).
    static func unpaddedHour(_ pattern: String) -> String {
        var out = String.UnicodeScalarView()
        var quoted = false
        var last: Unicode.Scalar?
        for scalar in pattern.unicodeScalars {
            if scalar == "'" { quoted.toggle() }
            let isHour = !quoted && (scalar == "H" || scalar == "h" || scalar == "k" || scalar == "K")
            if isHour, last == scalar { continue }
            out.append(scalar)
            last = isHour ? scalar : nil
        }
        return String(out)
    }

    /// Where every formatter's Gregorian calendar starts: -(2^53) ms, before
    /// the first instant a JS Date holds.
    ///
    /// ICU's Gregorian calendar is the Julian one before 15 October 1582,
    /// so a formatter left as it is made writes 1 March 1500 as 20 February
    /// while `JSCalendar` (and `dayName`) say 1 March. JS words every date
    /// in the Gregorian calendar: V8 moves ICU's change to this same
    /// instant. ICU moves it for the Gregorian calendar alone, so a locale
    /// whose calendar is another one (Buddhist, Japanese) keeps its Julian
    /// days before 1582, as it does in V8.
    static let startOfTime = Date(timeIntervalSince1970: -9_007_199_254_740.992)

    private struct Key: Hashable {
        var locale: Locale
        var timeZone: TimeZone
        var template: DateTemplate
    }

    private static let formatters = Mutex<[Key: DateFormatter]>([:])
}

// What a cache is keyed by. The autoupdating locale and the autoupdating
// zone equal only themselves, whatever the device is set to, so a formatter
// or a locale's symbols kept under one would outlive a change in Settings
// (24-Hour Time, the number format, the zone) until the app restarts. Each
// is looked up as the fixed value it stands for at that moment, which is a
// new key once the setting changes.

extension Locale {
    var lookupKey: Locale { self == .autoupdatingCurrent ? .current : self }
}

extension TimeZone {
    var lookupKey: TimeZone { self == .autoupdatingCurrent ? .current : self }
}
