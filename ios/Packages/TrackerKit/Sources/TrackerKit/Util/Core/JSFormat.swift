// `src/utils/format.js` (docs/ios/port/04-utils-core.md §2.0.2, §2.12.3, §3.2;
// 00-conventions §3.10, with `cal:` for the zone). The JS reads the real clock
// in `relativeTime` and `dayLabel`; here `now` is a parameter (C-31). `undefined`
// as a JS locale is the device's: callers pass the locale.

import Foundation

public enum JSFormat {
    /// `formatNum(n)`: `toLocaleString(undefined, { maximumFractionDigits: 3 })`.
    /// nil or NaN → `"0"`; ±∞ → `"∞"` / `"-∞"`; otherwise the shortest decimal
    /// rounded half away from zero to at most 3 places, grouped (`1,234.568`;
    /// de-DE `1.234,5`; fr-FR `1 234,5` with U+202F). `-0` and a negative that
    /// rounds to zero print `"-0"`, as JS does.
    public static func formatNum(_ n: Double?, locale: Locale) -> String {
        guard let n, !n.isNaN else { return "0" }
        return JSLocaleNumber.format(n, minimumFractionDigits: 0, maximumFractionDigits: 3, locale: locale)
    }

    /// `formatPlaces(n, places, { trim })`: a figure at `places` decimals in
    /// the reader's own signs ("1,650.50", "1.650,50"); `trim` drops the zeros
    /// at its end ("20", not "20.0"). What rounds to nothing has no minus.
    public static func formatPlaces(_ n: Double, _ places: Int, trim: Bool = false, locale: Locale) -> String {
        atPlaces(n, places, trim: trim, grouped: true, locale: locale)
    }

    /// `formatFixed(n, places, { trim })`: `toFixed` for a reader: the same
    /// digits, no thousands sign, the reader's decimal sign ("1500,25").
    public static func formatFixed(_ n: Double, _ places: Int, trim: Bool = false, locale: Locale) -> String {
        atPlaces(jsNumber(string: jsToFixed(n, places)), places, trim: trim, grouped: false, locale: locale)
    }

    private static func atPlaces(_ n: Double, _ places: Int, trim: Bool, grouped: Bool, locale: Locale) -> String {
        let value = abs(n) < 0.5 / pow(10, Double(places)) ? 0 : n
        return JSLocaleNumber.format(value, minimumFractionDigits: trim ? 0 : places, maximumFractionDigits: places,
                                     grouped: grouped, locale: locale)
    }

    /// `readerDigits(text)`: a clock's text ("52:10") in the reader's own
    /// digits, so it reads as the figures beside it do.
    public static func readerDigits(_ text: String, locale: Locale) -> String {
        let digits = NumberSymbols.of(locale).digits
        guard digits[9] != "9" else { return text }
        return text.unicodeScalars.reduce(into: "") { out, c in
            if let d = Int(String(c)), c.isASCII { out += digits[d] } else { out.unicodeScalars.append(c) }
        }
    }

    /// `formatCompact(n)`: under 1,000 as `formatNum`; above, one decimal of
    /// B, M or k with a trailing `.0` dropped (`1250` → `"1.3k"`, `12000` →
    /// `"12k"`).
    public static func formatCompact(_ n: Double?, locale: Locale) -> String {
        guard let n, !n.isNaN else { return "0" }
        let magnitude = abs(n)
        if magnitude < 1000 { return formatNum(n, locale: locale) }
        for (size, suffix) in [(1e9, "B"), (1e6, "M"), (1e3, "k")] where magnitude >= size {
            return formatFixed(n / size, 1, trim: true, locale: locale) + suffix
        }
        return formatNum(n, locale: locale)
    }

    /// `formatReading(value, unit, dash = '—')`: nil or NaN → `dash`; else
    /// `formatNum(value)`, then `" " + unit` when there is a unit
    /// (`(2000, "ml")` → `"2,000 ml"`).
    public static func formatReading(_ value: Double?, unit: String, dash: String = "—", locale: Locale) -> String {
        guard let value, !value.isNaN else { return dash }
        let number = formatNum(value, locale: locale)
        return unit.isEmpty ? number : number + " " + unit
    }

    /// `pluralize(n, one, many)`: `` `${n} ${n === 1 ? one : many || `${one}s`}` ``.
    public static func pluralize(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        let word = n == 1 ? one : (many.flatMap { $0.isEmpty ? nil : $0 } ?? one + "s")
        return "\(n) \(word)"
    }

    /// `relativeTime(iso)`: `""` for nil or `""`; whole seconds since `iso`
    /// under 45 → `"now"`, then `"5m"`, `"3h"`, `"2d"` (floored), and from 7
    /// days the date (`{ month: 'short', day: 'numeric' }`, "Oct 18"). A string
    /// `Date.parse` rejects prints `"Invalid Date"`, as JS does.
    public static func relativeTime(_ iso: String?, now: Date, locale: Locale, cal: JSCalendar) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        guard let then = JSDate.parse(iso, cal: cal) else { return invalidDate }
        let seconds = JSEpoch.floorDiv(JSEpoch.ms(now) - JSEpoch.ms(then), 1000)
        if seconds < 45 { return "now" }
        if seconds < 3600 { return "\(seconds / 60)m" }
        if seconds < 86_400 { return "\(seconds / 3600)h" }
        let days = seconds / 86_400
        if days < 7 { return "\(days)d" }
        return DateWords(locale: locale, cal: cal).string(then, .monthDayShort)
    }

    /// `timeLabel(iso)`: `""` for nil or `""`; else the local time
    /// (`{ hour: 'numeric', minute: '2-digit' }`: "20:20" / "8:20 PM").
    public static func timeLabel(_ iso: String?, locale: Locale, cal: JSCalendar) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        guard let date = JSDate.parse(iso, cal: cal) else { return invalidDate }
        return DateWords(locale: locale, cal: cal).string(date, .hourMinute)
    }

    /// `dayLabel(dateStr)`: `"Today"`, `"Yesterday"` (`setDate(getDate() - 1)`
    /// of `now`), else the day's local midnight as
    /// `{ weekday: 'short', month: 'short', day: 'numeric' }` ("Tue, Jun 30").
    public static func dayLabel(_ dateStr: String, now: Date, cal: JSCalendar, locale: Locale) -> String {
        if dateStr == cal.dayKey(now) { return "Today" }
        if dateStr == cal.dayKey(cal.addingDays(-1, to: now)) { return "Yesterday" }
        guard let midnight = cal.parseLocal(day: dateStr) else { return invalidDate }
        return DateWords(locale: locale, cal: cal).string(midnight, .weekdayMonthDayShort)
    }

    /// `namesWords(names)` (P8.4): the trimmed, non-empty names as
    /// "A", "A and B", "A, B and C", or "A, B, C and 2 more" past three.
    /// No Oxford comma.
    public static func namesWords(_ names: [String?]) -> String {
        let list = names.map { JSText.trim($0 ?? "") }.filter { !$0.isEmpty }
        if list.count > 3 { return list.prefix(3).joined(separator: ", ") + " and \(list.count - 3) more" }
        if list.count > 1 { return list.dropLast().joined(separator: ", ") + " and " + list[list.count - 1] }
        return list.first ?? ""
    }

    /// The words a menu's name joins with "or": "A", "A or B", "A, B or C"
    /// (`orWords` in `Profile.jsx` and `Challenge.jsx`). No Oxford comma.
    public static func orWords(_ words: [String]) -> String {
        guard words.count > 2 else { return words.joined(separator: " or ") }
        return words.dropLast().joined(separator: ", ") + " or " + words[words.count - 1]
    }

    /// What `toLocaleDateString` and `toLocaleTimeString` return for an Invalid Date.
    public static let invalidDate = "Invalid Date"
}
