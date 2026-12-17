// `src/utils/num.js` (docs/ios/port/04-utils-core.md §1.12, §2.12.4, §3.3):
// small maths for controls and drawing (clamping, stepping onto a grid, the
// 0…1 position in a range, a CSS-ish percentage) and an avatar's initials.
// No trackers, no store. `Math.round` is `jsRound` (ties toward +∞:
// `snapToStep(-2.5)` is -2), `toFixed` is `jsToFixed` and a number printed in
// a template is `jsNumberString`.

import Foundation

public enum NumMath {
    /// `clamp(v, lo, hi)`: `v < lo ? lo : v > hi ? hi : v` (a NaN `v` comes back
    /// as it is, as in JS).
    public static func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T {
        v < lo ? lo : v > hi ? hi : v
    }

    /// `snapToStep(raw, step = 1, min = 0, max = 100)`: `raw` rounded to the
    /// nearest whole step (`Math.round(raw / step) * step`; a step of 0 or NaN
    /// is 1), re-read through `toFixed(6)` when the step is under 1 in size
    /// (float drift: 0.123 on 0.01 is 0.12, not 0.12000000000000001), then
    /// clamped into `[min, max]`.
    public static func snapToStep(_ raw: Double, step: Double = 1, min: Double = 0, max: Double = 100) -> Double {
        let s = step == 0 || step.isNaN ? 1 : step
        let n = jsRound(raw / s) * s
        let fixed = abs(s) < 1 ? jsNumber(string: jsToFixed(n, 6)) : n
        return clamp(fixed, min, max)
    }

    /// `ratio(value, min, max)`: the 0…1 position of `v` in `[min, max]`; 0
    /// for an empty or infinite span (a NaN `v` gives NaN, as in JS).
    public static func ratio(_ v: Double, _ min: Double, _ max: Double) -> Double {
        let span = max - min
        guard span.isFinite, span != 0 else { return 0 }
        return clamp((v - min) / span, 0, 1)
    }

    /// `pct(value, min, max)`: `ratio` × 100, for a width in percent.
    public static func pct(_ v: Double, _ min: Double, _ max: Double) -> Double {
        ratio(v, min, max) * 100
    }

    /// `pctStr(value, min, max)`: `pct` rounded to 2 places and printed as JS
    /// prints a number, then `%` (`"50%"`, `"33.33%"`, `"100%"`).
    public static func pctStr(_ v: Double, _ min: Double, _ max: Double) -> String {
        jsNumberString(jsRound(pct(v, min, max) * 100) / 100) + "%"
    }

    /// `initials(name)`: up to two initials for an avatar, `"?"` for none.
    /// The name is trimmed (`JSText.trim`), one leading `@` dropped, and split
    /// on runs of JS whitespace, `.`, `_` and `-`: one word gives its first two
    /// letters (`"mira"` → `"MI"`), more give the first letter of the first
    /// two (`"Mira Okafor"` → `"MO"`, `"@jonas.berg"` → `"JB"`), upper-cased
    /// (JS `toUpperCase`: `"ß"` → `"SS"`).
    ///
    /// The JS slices UTF-16 code units (`slice(0, 2)`, `[0]`), and so does
    /// this: a combining mark counts as its own letter (`"e\u{301}mile"` →
    /// `"E\u{301}"`), as in JS. Where the JS cuts an astral character in half
    /// (a lone surrogate, which a Swift string can't hold) the half is dropped
    /// (`JSText.utf16Prefix`): `"x😀"` → `"X"`, `"😀 Okafor"` → `"O"`.
    public static func initials(_ name: String?) -> String {
        let s = JSText.trim(name ?? "")
        if s.isEmpty { return "?" }
        // `/^@/`: the first code unit (`hasPrefix` would compare characters,
        // and "@" with a combining mark is another character).
        let bare = s.unicodeScalars.first == "@" ? String(s.unicodeScalars.dropFirst()) : s
        var parts: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in bare.unicodeScalars {
            if JSText.isWhitespace(scalar) || scalar == "." || scalar == "_" || scalar == "-" {
                if !current.isEmpty { parts.append(String(current)) }
                current = String.UnicodeScalarView()
            } else {
                current.append(scalar)
            }
        }
        if !current.isEmpty { parts.append(String(current)) }
        if parts.isEmpty { return "?" }
        if parts.count == 1 { return JSText.utf16Prefix(parts[0], 2).uppercased() }
        return (JSText.utf16Prefix(parts[0], 1) + JSText.utf16Prefix(parts[1], 1)).uppercased()
    }
}
