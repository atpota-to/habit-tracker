import Foundation

// utils/format.js (00 §3.10, 04 §2.0.2 and §2.12.3). The JS reads the real
// clock and the device locale; here both are parameters (00 C-31).

public enum JSFormat {
    /// format.js#formatNum: `Number(n).toLocaleString(undefined, { maximumFractionDigits: 3 })`,
    /// or `"0"` for nil and NaN.
    ///
    /// At most three fraction digits, rounded half away from zero on the
    /// shortest decimal (`1.0005` reads `1.001`), trailing zeros dropped,
    /// the whole part grouped as the locale groups it. A negative number
    /// that rounds to zero reads `-0`, as in JS, and so does `-0`.
    public static func formatNum(_ n: Double?, locale: Locale) -> String {
        guard let n, !n.isNaN else { return "0" }
        return LocaleNumberSymbols.of(locale).format(n, minFraction: 0, maxFraction: 3)
    }

    /// format.js#formatCompact: a number for a tight spot. Under 1,000 it is
    /// `formatNum`; from there `1.3k`, `12k`, `2.3M`, `1B`, one decimal with
    /// a trailing `.0` dropped. The decimal is `toFixed(1)`, so it is not
    /// localized and the largest unit is B (`1e21` reads `1000000000000B`).
    public static func formatCompact(_ n: Double?, locale: Locale) -> String {
        guard let n, !n.isNaN else { return "0" }
        let magnitude = abs(n)
        if magnitude < 1000 { return formatNum(n, locale: locale) }
        let units: [(value: Double, suffix: String)] = [(1e9, "B"), (1e6, "M"), (1e3, "k")]
        for unit in units where magnitude >= unit.value {
            var text = jsToFixed(n / unit.value, 1)
            if text.hasSuffix(".0") { text.removeLast(2) }
            return text + unit.suffix
        }
        return formatNum(n, locale: locale)
    }

    /// format.js#formatReading: a measured value at full precision with its
    /// unit (`2,000 ml`), or `dash` when there is none (nil or NaN). Never
    /// compact.
    public static func formatReading(_ value: Double?, unit: String, dash: String = "—", locale: Locale) -> String {
        guard let value, !value.isNaN else { return dash }
        let number = formatNum(value, locale: locale)
        return unit.isEmpty ? number : number + " " + unit
    }

    /// format.js#pluralize: `3 charts`, `1 chart`. `many` is `one` plus "s"
    /// when it is nil or empty.
    public static func pluralize(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        let word: String
        if n == 1 {
            word = one
        } else if let many, !many.isEmpty {
            word = many
        } else {
            word = one + "s"
        }
        return "\(n) \(word)"
    }

    /// format.js#relativeTime: `now` under 45 seconds, then `12m`, `3h`,
    /// `6d`, and from a week on the date (`Oct 11`). `""` for nil or `""`;
    /// a string that is not a date reads `Invalid Date`, as in JS.
    public static func relativeTime(_ iso: String?, now: Date, locale: Locale, cal: JSCalendar) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        guard let then = JSDate.parse(iso, cal: cal) else { return invalidDate }
        let seconds = ((JSTime.ms(now) - JSTime.ms(then)) / 1000).rounded(.down)
        if seconds < 45 { return "now" }
        if seconds < 3600 { return jsNumberString((seconds / 60).rounded(.down)) + "m" }
        if seconds < 86_400 { return jsNumberString((seconds / 3600).rounded(.down)) + "h" }
        let days = (seconds / 86_400).rounded(.down)
        if days < 7 { return jsNumberString(days) + "d" }
        return DateWords(locale: locale, cal: cal).string(then, .monthDayShort)
    }

    /// format.js#timeLabel: the time of day in the locale's own clock
    /// (`8:20 PM`, `20:20`). `""` for nil or `""`.
    public static func timeLabel(_ iso: String?, locale: Locale, cal: JSCalendar) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        guard let date = JSDate.parse(iso, cal: cal) else { return invalidDate }
        return DateWords(locale: locale, cal: cal).string(date, .hourMinute)
    }

    /// format.js#dayLabel: `Today`, `Yesterday`, else the day in words
    /// (`Tue, Jun 30`) for a `YYYY-MM-DD` day key.
    public static func dayLabel(_ dateStr: String, now: Date, cal: JSCalendar, locale: Locale) -> String {
        if JSText.utf8Equal(dateStr, cal.dayKey(now)) { return "Today" }
        if JSText.utf8Equal(dateStr, cal.dayKey(cal.addingDays(-1, to: now))) { return "Yesterday" }
        guard let date = cal.parseLocal(day: dateStr) else { return invalidDate }
        return DateWords(locale: locale, cal: cal).string(date, .weekdayMonthDayShort)
    }

    /// What `toLocaleDateString` and `toLocaleTimeString` return for an
    /// Invalid Date (they do not throw).
    static let invalidDate = "Invalid Date"
}
