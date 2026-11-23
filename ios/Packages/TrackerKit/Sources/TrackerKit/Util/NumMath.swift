// utils/num.js (04 §2.12.4): the small maths controls and drawing share.
// Clamping, stepping, ratios and the avatar's initials.

public enum NumMath {
    /// `clamp`: `v < lo ? lo : v > hi ? hi : v`. Written as the JS writes
    /// it, so a NaN comes back as it is and a range the wrong way round
    /// (`lo` above `hi`) answers `lo` for anything under it.
    public static func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T {
        v < lo ? lo : v > hi ? hi : v
    }

    /// `snapToStep`: `raw` on the nearest step, held inside `min...max`.
    ///
    /// A step of 0 or NaN is 1. A tie rounds toward +infinity, as
    /// `Math.round` does: -2.5 on a step of 1 is -2 (and then `min`, when
    /// that is above it). A step under 1 is rounded again at six decimal
    /// places, which drops the drift of `raw / step * step` (0.3 at a step
    /// of 0.1 is 0.3, not 0.30000000000000004).
    public static func snapToStep(_ raw: Double, step: Double = 1, min: Double = 0, max: Double = 100) -> Double {
        let s = step == 0 || step.isNaN ? 1 : step
        let n = jsRound(raw / s) * s
        // Number(n.toFixed(6))
        let fixed = abs(s) < 1 ? jsStringToNumber(jsToFixed(n, 6)) : n
        return clamp(fixed, min, max)
    }

    /// `ratio`: where `v` sits in `min...max`, from 0 to 1. A range with no
    /// width, or one that is not finite, reads 0.
    public static func ratio(_ v: Double, _ min: Double, _ max: Double) -> Double {
        let span = max - min
        if !span.isFinite || span == 0 { return 0 }
        return clamp((v - min) / span, 0, 1)
    }

    /// `pct`: `ratio` as 0 to 100.
    public static func pct(_ v: Double, _ min: Double, _ max: Double) -> Double {
        ratio(v, min, max) * 100
    }

    /// `pctStr`: `pct` at two decimal places with a percent sign, written as
    /// JS writes a number (`50%`, `33.33%`).
    public static func pctStr(_ v: Double, _ min: Double, _ max: Double) -> String {
        jsNumberString(jsRound(pct(v, min, max) * 100) / 100) + "%"
    }

    /// `initials`: up to two letters for an avatar with no picture, `?` for
    /// no name.
    ///
    /// The name is trimmed, one leading `@` goes, and it is split at
    /// whitespace, full stops, underscores and hyphens. One word gives its
    /// first two characters, more give the first character of the first
    /// two words; upper case either way (`ß` is `SS`, as in JS).
    ///
    /// A character here is a Swift `Character`. The JS takes UTF-16 units,
    /// so it differs where a character is more than one: an emoji gives half
    /// a surrogate pair there and the whole emoji here, and a letter written
    /// with a combining mark counts as two there and one here (04 §2.12.4).
    public static func initials(_ name: String?) -> String {
        var scalars = Array(JSText.trim(name ?? "").unicodeScalars)
        if scalars.isEmpty { return "?" }
        if scalars.first == "@" { scalars.removeFirst() }
        // .split(/[\s._-]+/).filter(Boolean)
        let parts = scalars
            .split { JSText.isWhitespace($0) || $0 == "." || $0 == "_" || $0 == "-" }
            .map { String(String.UnicodeScalarView($0)) }
        guard let first = parts.first else { return "?" }
        if parts.count == 1 { return String(first.prefix(2)).uppercased() }
        return (String(first.prefix(1)) + String(parts[1].prefix(1))).uppercased()
    }
}
