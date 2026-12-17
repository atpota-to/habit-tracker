// Scaled integers (docs/ios/port/01-model.md §3.5, §4.11; `src/utils/scale.js`).
// atproto has no float type, so a real value is stored as
// `Math.round(value * 10^scale)` with the tracker's (or column's) `scale`.
// The arithmetic is IEEE double exactly as the JS does it (`2.675 * 100` is
// 267.5, a tie, so 268; `1.005 * 100` is 100.49999999999999, so 100).
//
// `Scale.clamp(JSONValue?)` reads a scale off a record (a string `"2"` clamps
// to 0), and string coercion before `toStored` is the caller's, through
// `jsNumber` (Util/Core/JSCoercion.swift).

import Foundation

public enum Scale {
    /// `10 ** s` for s in 0…6, each exact.
    static let pow10: [Double] = [1, 10, 100, 1_000, 10_000, 100_000, 1_000_000]

    /// scale.js `clampScale`: a finite number truncated toward zero, then held
    /// to 0…6; nil, NaN and ±∞ are 0 (`2.9` → 2, `-1` → 0, `7` → 6).
    public static func clamp(_ scale: Double?) -> Int {
        guard let scale, scale.isFinite else { return 0 }
        return Int(max(0, min(6, scale.rounded(.towardZero))))
    }

    /// The same for an integer scale; nil is 0.
    public static func clamp(_ scale: Int?) -> Int {
        guard let scale else { return 0 }
        return max(0, min(6, scale))
    }

    /// The same for a scale read off a record: a number of either kind as
    /// above; anything else (nil, `null`, a string such as `"2"`, a boolean)
    /// is 0, as JS `Number.isFinite` rejects it.
    public static func clamp(_ scale: JSONValue?) -> Int {
        switch scale {
        case .int(let i)?: clamp(i)
        case .double(let d)?: clamp(d)
        default: 0
        }
    }
}

/// `toStored(value, scale)`: `Math.round(value * 10^s)`, ties toward +∞
/// (`-2.5` → -2). nil where JS gives NaN or ±∞ (a NaN or infinite `value`) and
/// where the result does not fit an `Int`. A nil scale is 0.
public func toStored(_ value: Double, scale: Int? = 0) -> Int? {
    let rounded = jsRound(value * Scale.pow10[Scale.clamp(scale)])
    guard rounded.isFinite, rounded >= -0x1p63, rounded < 0x1p63 else { return nil }
    return Int(rounded)
}

/// `fromStored(stored, scale)`: `stored / 10^s`.
public func fromStored(_ stored: Double, scale: Int? = 0) -> Double {
    stored / Scale.pow10[Scale.clamp(scale)]
}

/// `fromStored(stored, scale)` for an integer: `Number(stored) / 10^s`.
public func fromStored(_ stored: Int, scale: Int? = 0) -> Double {
    fromStored(Double(stored), scale: scale)
}

/// `formatStored(stored, scale)`: `fromStored(stored, s).toFixed(s)`
/// (`(5, 2)` → `0.05`, `(-5, 1)` → `-0.5`, `(0, 2)` → `0.00`). Computed as the
/// JS does, through the double: that is the integer's own digits up to about
/// 4.5e15 at scale 6 (beyond it the quotient has too few bits for six decimal
/// places, and the JS's last digit can differ from the integer's).
public func formatStored(_ stored: Int, scale: Int? = 0) -> String {
    formatStored(Double(stored), scale: scale)
}

/// `formatStored(stored, scale)` for any double, through `jsToFixed` (ties to
/// the larger magnitude on the exact binary value; `|x| >= 1e21` is
/// `jsNumberString`).
public func formatStored(_ stored: Double, scale: Int? = 0) -> String {
    let s = Scale.clamp(scale)
    return jsToFixed(fromStored(stored, scale: s), s)
}
