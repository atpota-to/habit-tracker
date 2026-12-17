// `src/utils/duration.js` (docs/ios/port/04-utils-core.md §1.12, §2.12.2, §3.3;
// 00-conventions §4.1, C-141): whole seconds in, the readings the screens
// print out. Two duration voices (04 §0 fact 9): `formatDuration` ("1h 6m",
// goal labels and share text) and `formatDurationPadded` ("1h 06m", every new
// screen); the ticking clock `formatClock` ("05:30"); the legacy clock face
// and spaced voices `hoursMins` and `hoursSpaced`; and, from web P8.5, a
// workout's moving time and a pace: `clockText` ("52:10", "1:02:05") and its
// reader `parseClock`. `parseClock` is not `CheckinModel.parseClock` (`'HH:MM'`
// → minutes of the day, C-141).
//
// The JS works in doubles throughout, so these do too: `Math.floor`, `%` (a
// truncated remainder), `Math.round` (`jsRound`, ties toward +∞) and a number
// printed in a template (`jsNumberString`), which keeps the JS words for
// inputs no screen sends (∞ prints `Infinity:NaN:NaN` from `formatClock`, as
// the JS does). nil is JS `null` or `undefined`: every function reads the two
// alike.

import Foundation

public enum DurationText {
    /// `formatDuration(s)`: `"2h 15m"`, `"2h"` (no minutes), `"45m"`, `"30s"`;
    /// `"0m"` for nothing, zero, a negative, NaN or ±∞ (`Math.floor(Number(s))`
    /// first, so 59.9 is `"59s"`).
    public static func formatDuration(_ seconds: Double?) -> String {
        hoursAndMinutes(seconds, padded: false)
    }

    /// `formatClock(s)`: the ticking stopwatch, zero-padded: `"05:30"` under
    /// an hour, `"1:02:05"` from an hour up; `"00:00"` for nothing, NaN or a
    /// negative (`Math.max(0, Math.floor(Number(s) || 0))`).
    public static func formatClock(_ seconds: Double?) -> String {
        let raw = seconds ?? 0
        let s = max0((raw.isNaN ? 0 : raw).rounded(.down))
        let h = (s / 3600).rounded(.down)
        let mm = padStart2(jsNumberString((s.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down)))
        let ss = padStart2(jsNumberString(s.truncatingRemainder(dividingBy: 60)))
        return truthy(h) ? "\(jsNumberString(h)):\(mm):\(ss)" : "\(mm):\(ss)"
    }

    /// `formatDurationPadded(s)`: the spec's voice (docs/design/spec.md §7),
    /// `formatDuration` with the minutes padded after an hour: `"1h 06m"`,
    /// `"2h"`, `"45m"`, `"30s"`, `"0m"`.
    public static func formatDurationPadded(_ seconds: Double?) -> String {
        hoursAndMinutes(seconds, padded: true)
    }

    /// `hoursMins(s)`: `"H:MM"` rounded to the minute (`Math.round`), never
    /// negative: `"0:42"`, `"1:32"`, `86399` → `"24:00"`.
    public static func hoursMins(_ seconds: Double?) -> String {
        let m = roundedMinutes(seconds)
        return "\(jsNumberString((m / 60).rounded(.down))):\(padStart2(jsNumberString(m.truncatingRemainder(dividingBy: 60))))"
    }

    /// `hoursSpaced(s)`: the legacy goal voice, rounded to the minute:
    /// `"42 min"`, `"2 h"`, `"1 h 06"`.
    public static func hoursSpaced(_ seconds: Double?) -> String {
        let m = roundedMinutes(seconds)
        let h = (m / 60).rounded(.down)
        if !truthy(h) { return "\(jsNumberString(m)) min" }
        let rest = m.truncatingRemainder(dividingBy: 60)
        if !truthy(rest) { return "\(jsNumberString(h)) h" }
        return "\(jsNumberString(h)) h \(padStart2(jsNumberString(rest)))"
    }

    /// `hmsToSeconds({ hours, minutes, seconds })`: each typed field read as JS
    /// `Math.floor(Number(x)) || 0` (`jsNumber(string:)`, so `" 2 "` is 2, `""`
    /// and nil 0, `"1.9"` 1, `"abc"` 0), then `Math.max(0, h * 3600 + m * 60 + s)`.
    /// The JS can also give NaN (`"Infinity"` hours and `"-Infinity"` minutes),
    /// ±∞ or a number past `Int`'s range (`"1e20"` hours); each reads 0 here.
    /// The goal form's typed hours and minutes can send them (04 `goalForm`'s
    /// `targetHours`, `targetMinutes`): where the JS would print and store
    /// such a target, Swift reads no target.
    public static func hmsToSeconds(hours: String?, minutes: String?, seconds: String? = nil) -> Int {
        func field(_ text: String?) -> Double {
            guard let text else { return 0 }
            let n = jsNumber(string: text).rounded(.down)
            return n.isNaN || n == 0 ? 0 : n
        }
        let total = field(hours) * 3600 + field(minutes) * 60 + field(seconds)
        if total.isNaN { return 0 }
        return Int(exactly: max0(total)) ?? 0
    }

    /// `clockText(s)` (P8.5): an unpadded clock, `"M:SS"` under an hour and
    /// `"H:MM:SS"` from an hour up (`"52:10"`, `"5:30"`, `"1:02:05"`), after
    /// `Math.round` (59.6 is `"1:00"`); `""` for nothing, zero, a negative,
    /// NaN or ±∞. A workout's moving time and a pace print this way (07
    /// `trackerMetrics`, `units.formatPace`; 09 `workout.movingText`).
    public static func clockText(_ seconds: Double?) -> String {
        let n = jsRound(seconds ?? .nan)
        guard n.isFinite, n > 0 else { return "" }
        let h = (n / 3600).rounded(.down)
        let mm = (n.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down)
        let ss = n.truncatingRemainder(dividingBy: 60)
        if h > 0 {
            return "\(jsNumberString(h)):\(padStart2(jsNumberString(mm))):\(padStart2(jsNumberString(ss)))"
        }
        return "\(jsNumberString(mm)):\(padStart2(jsNumberString(ss)))"
    }

    /// `parseClock(text)` (P8.5): typed clock text to whole seconds, or nil.
    /// The text is trimmed (`JSText.trim`); then whole or decimal minutes
    /// (`"52"`, `"52.5"`: `Math.round(min * 60)`, so `"0.004"` is 0, not nil),
    /// or `M:SS`, `MM:SS` or `H:MM:SS` with ASCII digits (`"5:30"`, `"05:30"`,
    /// `"1:02:05"`, one-digit parts too: `"1:2"` is 62). Seconds past a colon
    /// are under 60, and so are minutes after hours; minutes alone take two
    /// digits (`"60:00"` is 3600, `"100:00"` nil). Nothing, or nothing above
    /// zero, is nil. Reads back both `clockText` and `formatClock`.
    /// The JS works in doubles: a result past `Int`'s range (a typed run of
    /// twenty digits) is nil here, where the JS returns a number no caller
    /// keeps (09 `workout.parseMoving` refuses it, as it does anything past
    /// 99:59:59).
    public static func parseClock(_ text: String?) -> Int? {
        let s = JSText.trim(text ?? "")
        if s.isEmpty { return nil }
        let bytes = Array(s.utf8)
        if isMinutes(bytes) {
            let minutes = jsNumber(string: s)
            guard minutes > 0 else { return nil }
            return Int(exactly: jsRound(minutes * 60))
        }
        guard let parts = clockParts(bytes) else { return nil }
        let h = parts.hours.map { jsNumber(string: $0) } ?? 0
        let mm = jsNumber(string: parts.minutes)
        let ss = jsNumber(string: parts.seconds)
        if ss >= 60 || (parts.hours != nil && mm >= 60) { return nil }
        let total = h * 3600 + mm * 60 + ss
        guard total > 0 else { return nil }
        return Int(exactly: total)
    }

    // MARK: Pieces

    /// The shared body of `formatDuration` and `formatDurationPadded`.
    private static func hoursAndMinutes(_ seconds: Double?, padded: Bool) -> String {
        let s = (seconds ?? .nan).rounded(.down)
        guard s.isFinite, s > 0 else { return "0m" }
        if s >= 3600 {
            let h = (s / 3600).rounded(.down)
            let m = (s.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down)
            guard truthy(m) else { return "\(jsNumberString(h))h" }
            let minutes = jsNumberString(m)
            return "\(jsNumberString(h))h \(padded ? padStart2(minutes) : minutes)m"
        }
        if s >= 60 { return "\(jsNumberString((s / 60).rounded(.down)))m" }
        return "\(jsNumberString(s))s"
    }

    /// `Math.max(0, Math.round((Number(s) || 0) / 60))`.
    private static func roundedMinutes(_ seconds: Double?) -> Double {
        let raw = seconds ?? 0
        return max0(jsRound((raw.isNaN ? 0 : raw) / 60))
    }

    /// `Math.max(0, x)` for a number that isn't NaN: -0 reads +0.
    private static func max0(_ x: Double) -> Double {
        x > 0 ? x : 0
    }

    /// A number in a JS condition: false for ±0 and NaN.
    private static func truthy(_ x: Double) -> Bool {
        x != 0 && !x.isNaN
    }

    /// `String(n).padStart(2, '0')` on a number's text (`"NaN"` stays as it is).
    private static func padStart2(_ text: String) -> String {
        text.utf16.count < 2 ? String(repeating: "0", count: 2 - text.utf16.count) + text : text
    }

    /// `/^\d+(?:\.\d+)?$/` (ASCII digits, as JS `\d`).
    private static func isMinutes(_ b: [UInt8]) -> Bool {
        var i = 0
        let whole = digitRun(b, &i)
        guard whole > 0 else { return false }
        if i == b.count { return true }
        guard b[i] == UInt8(ascii: ".") else { return false }
        i += 1
        return digitRun(b, &i) > 0 && i == b.count
    }

    /// `/^(?:(\d+):)?(\d{1,2}):(\d{1,2})$/`: the hours (when given), the
    /// minutes and the seconds, as their digits.
    private static func clockParts(_ b: [UInt8]) -> (hours: String?, minutes: String, seconds: String)? {
        var runs: [ArraySlice<UInt8>] = []
        var i = 0
        while true {
            let from = i
            guard digitRun(b, &i) > 0 else { return nil }
            runs.append(b[from ..< i])
            if i == b.count { break }
            guard b[i] == UInt8(ascii: ":") else { return nil }
            i += 1
        }
        guard runs.count == 2 || runs.count == 3 else { return nil }
        let minutes = runs[runs.count - 2], seconds = runs[runs.count - 1]
        guard minutes.count <= 2, seconds.count <= 2 else { return nil }
        let text = { (run: ArraySlice<UInt8>) in String(decoding: run, as: UTF8.self) }
        return (runs.count == 3 ? text(runs[0]) : nil, text(minutes), text(seconds))
    }

    /// Advances `i` over ASCII digits; how many there were.
    private static func digitRun(_ b: [UInt8], _ i: inout Int) -> Int {
        let from = i
        while i < b.count, b[i] >= 0x30, b[i] <= 0x39 { i += 1 }
        return i - from
    }
}
