// utils/scale.js (01 §3.5, §4.11): scaled integers. An atproto record has no
// float type, so a decimal value is stored as `round(real * 10^scale)` with
// the `scale` on its tracker.

/// scale.js#clampScale: a tracker's `scale` as the number of decimal places,
/// 0...6.
public enum Scale {
    /// `10 ** s` for s in 0...6, each exact.
    static let pow10: [Double] = [1, 10, 100, 1_000, 10_000, 100_000, 1_000_000]

    /// The scale a record's `scale` value means. `Number.isFinite` does not
    /// coerce, so anything that is not a number is 0: a missing key, `null`,
    /// a bool, and the string `"2"`. A number is cut to its whole part and
    /// held to 0...6 (`2.9` is 2, `-1` is 0, `7` is 6).
    public static func clamp(_ scale: JSONValue?) -> Int {
        switch scale {
        case .int(let value)?: clamp(value)
        case .double(let value)?: clamp(value)
        default: 0
        }
    }

    /// The same for a number already in hand: nil, NaN and the infinities
    /// are 0.
    public static func clamp(_ scale: Double?) -> Int {
        guard let scale, scale.isFinite else { return 0 }
        return Int(max(0, min(6, scale.rounded(.towardZero))))
    }

    /// The same for a whole number: nil is 0.
    public static func clamp(_ scale: Int?) -> Int {
        max(0, min(6, scale ?? 0))
    }
}

/// scale.js#toStored: `Math.round(value * 10 ** scale)`, the whole number a
/// record stores for a real value. A tie rounds toward +infinity (`-1.5` is
/// `-1`), and the product is the IEEE one, as in JS: `2.675` at scale 2 is
/// 268 and `1.005` is 100.
///
/// Nil where the JS answer is not a number an `Int` holds: NaN (the JS
/// callers check `Number.isFinite` first), an infinity, or past `Int`'s
/// range. `scale` is clamped as `Scale.clamp` does; pass a record's own
/// value through `Scale.clamp` first. A value that is not yet a number is
/// the caller's to coerce (`jsNumber`).
public func toStored(_ value: Double, scale: Int? = 0) -> Int? {
    Int(exactly: jsRound(value * Scale.pow10[Scale.clamp(scale)]))
}

/// scale.js#fromStored: `stored / 10 ** scale`, the real value of a stored
/// number.
public func fromStored(_ stored: Double, scale: Int? = 0) -> Double {
    stored / Scale.pow10[Scale.clamp(scale)]
}

/// The same for a stored number as a record holds it.
public func fromStored(_ stored: Int, scale: Int? = 0) -> Double {
    fromStored(Double(stored), scale: scale)
}

/// scale.js#formatStored: `fromStored(stored, scale).toFixed(scale)`, a
/// stored number written with all of its decimal places (`5` at scale 2 is
/// `"0.05"`, `0` is `"0.00"`).
public func formatStored(_ stored: Double, scale: Int? = 0) -> String {
    let places = Scale.clamp(scale)
    return jsToFixed(fromStored(stored, scale: places), places)
}

/// The same for a whole number, which is what a record stores and the only
/// thing the JS passes: the digits of `stored` with the point `scale` places
/// from the right. Past 2^53 the JS holds the nearest double, and so does
/// this, so both print the same digits.
public func formatStored(_ stored: Int, scale: Int? = 0) -> String {
    formatStored(Double(stored), scale: scale)
}
