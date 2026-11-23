// utils/duration.js (04 §2.12.2): whole seconds in, words out. The file is
// named for the JS module; the type is `DurationText` because `Duration` is
// the standard library's (00 §5).
//
// The arithmetic is the JS's, in doubles, and a number is written as JS
// writes one (`jsNumberString`), so an input no clock produces answers as
// it does there: `formatClock(.infinity)` is `Infinity:NaN:NaN`.

public enum DurationText {
    /// `formatDuration`: `2h 15m`, `2h` for a whole hour, `45m`, `30s`.
    /// Nil, NaN, an infinity, zero and anything under one second read `0m`.
    ///
    /// The minutes are not padded (`1h 6m`): this is the voice of goal
    /// labels and share text. Every screen uses `formatDurationPadded`.
    public static func formatDuration(_ seconds: Double?) -> String {
        compact(seconds, padded: false)
    }

    /// `formatDurationPadded`: the same with the minutes padded to two
    /// digits from an hour up, `1h 06m` (spec §7).
    public static func formatDurationPadded(_ seconds: Double?) -> String {
        compact(seconds, padded: true)
    }

    /// `formatClock`: a running clock's face, `MM:SS` under an hour and
    /// `H:MM:SS` from one (`100:00:00` at a hundred hours). Nil, NaN and a
    /// negative number read `00:00`.
    public static func formatClock(_ seconds: Double?) -> String {
        // Math.max(0, Math.floor(Number(x) || 0))
        let s = max(0, orZero(seconds).rounded(.down))
        let h = (s / 3600).rounded(.down)
        let mm = pad2((s.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down))
        let ss = pad2(s.truncatingRemainder(dividingBy: 60))
        return truthy(h) ? jsNumberString(h) + ":" + mm + ":" + ss : mm + ":" + ss
    }

    /// `hoursMins`: `H:MM`, rounded to the minute (`0:42`, `1:32`). 86399
    /// seconds read `24:00`. No screen uses it; the bench pins it.
    public static func hoursMins(_ seconds: Double?) -> String {
        let m = wholeMinutes(seconds)
        return jsNumberString((m / 60).rounded(.down)) + ":" + pad2(m.truncatingRemainder(dividingBy: 60))
    }

    /// `hoursSpaced`: `42 min`, `2 h`, `1 h 06`, rounded to the minute. No
    /// screen uses it; the bench pins it.
    public static func hoursSpaced(_ seconds: Double?) -> String {
        let m = wholeMinutes(seconds)
        let h = (m / 60).rounded(.down)
        let rest = m.truncatingRemainder(dividingBy: 60)
        if !truthy(h) { return jsNumberString(m) + " min" }
        if !truthy(rest) { return jsNumberString(h) + " h" }
        return jsNumberString(h) + " h " + pad2(rest)
    }

    /// `hmsToSeconds`: what the hours, minutes and seconds fields of a form
    /// add up to, never negative. Each field is read as JS reads one,
    /// `Math.floor(Number(x)) || 0`: nil, `""` and text that is no number
    /// are 0, `"1.9"` is 1, `" 30 "` is 30.
    ///
    /// The JS answers a double, and two of its answers are no `Int`: a total
    /// past `Int.max` (hours of `1e30`, or `Infinity`) is `Int.max` here,
    /// and NaN (`Infinity` hours and `-Infinity` minutes) is 0.
    public static func hmsToSeconds(hours: String?, minutes: String?, seconds: String? = nil) -> Int {
        func field(_ text: String?) -> Double {
            let n = (text.map(jsStringToNumber) ?? .nan).rounded(.down)
            return n.isNaN ? 0 : n
        }
        let total = field(hours) * 3600 + field(minutes) * 60 + field(seconds)
        // Math.max(0, total). Each term is whole or infinite, so the total
        // is whole, infinite or NaN.
        guard total > 0 else { return 0 }
        return total >= 0x1p63 ? Int.max : Int(total)
    }

    // MARK: Inside

    private static func compact(_ seconds: Double?, padded: Bool) -> String {
        // Math.floor(Number(seconds)): null is 0 and undefined NaN, and both read 0m.
        let s = (seconds ?? .nan).rounded(.down)
        guard s.isFinite, s > 0 else { return "0m" }
        if s >= 3600 {
            let h = (s / 3600).rounded(.down)
            let m = (s.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down)
            if m == 0 { return jsNumberString(h) + "h" }
            return jsNumberString(h) + "h " + (padded ? pad2(m) : jsNumberString(m)) + "m"
        }
        if s >= 60 { return jsNumberString((s / 60).rounded(.down)) + "m" }
        return jsNumberString(s) + "s"
    }

    /// `Math.max(0, Math.round((Number(seconds) || 0) / 60))`.
    private static func wholeMinutes(_ seconds: Double?) -> Double {
        max(0, jsRound(orZero(seconds) / 60))
    }

    /// `Number(x) || 0`: nil and NaN are 0.
    private static func orZero(_ x: Double?) -> Double {
        guard let x, !x.isNaN else { return 0 }
        return x
    }

    /// JS truthiness of a number: not 0 and not NaN.
    private static func truthy(_ x: Double) -> Bool {
        x != 0 && !x.isNaN
    }

    /// `String(x).padStart(2, '0')`.
    private static func pad2(_ x: Double) -> String {
        let text = jsNumberString(x)
        return text.utf16.count >= 2 ? text : "0" + text
    }
}
