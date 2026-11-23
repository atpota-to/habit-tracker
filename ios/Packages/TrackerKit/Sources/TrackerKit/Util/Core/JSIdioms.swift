// The JS idioms the web's code builds on the coercions of `JSCoercion.swift`
// (00 A6, §3.10): `Number(x) || 0`, `x || 1`, `x ? String(x) : …`, the
// relational operators on strings and on a record's values, and `===`. And
// what a Swift value does with a JS number once it holds one: an `Int` of
// it that cannot trap, and an equality that NaN does not break.
//
// Unit 2b wrote these while porting `metrics.js`, `analytics.js` and
// `goals.js`, which lean on them in most lines. They are here, once, for
// every later port. All but `jsInt(saturating:)` are internal.

// MARK: - `||`

/// JS `Number(x) || 0`, and `x || 0`, of a number already read: 0 for
/// none, for NaN and for -0.
func jsNumberOrZero(_ x: Double?) -> Double {
    guard let x, !x.isNaN, x != 0 else { return 0 }
    return x
}

/// JS `Number(x) || 0` of a record's value: a string is read as a number
/// (`"5"`), `true` is 1, and what is no number is 0.
func jsNumberOrZero(_ value: JSONValue?) -> Double {
    jsNumberOrZero(jsNumber(value))
}

/// JS `x || 1` of a number: 1 for 0, -0 and NaN.
func jsNumberOrOne(_ x: Double) -> Double {
    x == 0 || x.isNaN ? 1 : x
}

/// The text of a value that is truthy (`String(x)`), nil for one that is
/// not: what `x || fallback`, `` `${x || ''}` `` and `if (x)` hand on.
func jsTruthyText(_ value: JSONValue?) -> String? {
    jsTruthy(value) ? jsString(value) : nil
}

// MARK: - Comparisons

/// JS `a >= b` for two strings: by UTF-16 code unit.
func jsTextAtLeast(_ a: String, _ b: String) -> Bool {
    !a.utf16.lexicographicallyPrecedes(b.utf16)
}

/// JS `a > b` for two strings: by UTF-16 code unit.
func jsTextAfter(_ a: String, _ b: String) -> Bool {
    b.utf16.lexicographicallyPrecedes(a.utf16)
}

/// JS `a <= b` and `a >= b` for two record values. Two strings compare by
/// code unit. Anything else compares as numbers (`Number(x)`), and a side
/// that is no number makes both false. A list or an object is read as the
/// string `String(x)` gives first.
func jsOrder(_ a: JSONValue, _ b: JSONValue) -> (atMost: Bool, atLeast: Bool) {
    if let left = jsPrimitiveText(a), let right = jsPrimitiveText(b) {
        return (!right.utf16.lexicographicallyPrecedes(left.utf16), !left.utf16.lexicographicallyPrecedes(right.utf16))
    }
    let left = jsNumber(a)
    let right = jsNumber(b)
    return (left <= right, left >= right)
}

/// The string a value is once JS has made it a primitive, or nil when that
/// primitive is not a string.
private func jsPrimitiveText(_ value: JSONValue) -> String? {
    switch value {
    case .string(let text): text
    case .array, .object: jsString(value)
    default: nil
    }
}

/// JS `a === b` for two record values that are not both lists or objects:
/// numbers by value, strings by code unit. Two lists or two objects from
/// records are never the same one.
func jsStrictEquals(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
    switch (a, b) {
    case (nil, nil), (.null?, .null?): true
    case (.bool(let x)?, .bool(let y)?): x == y
    case (.string(let x)?, .string(let y)?): JSText.utf8Equal(x, y)
    case (.int(let x)?, .int(let y)?): x == y
    case (.int?, .double?), (.double?, .int?), (.double?, .double?): a?.doubleValue == b?.doubleValue
    default: false
    }
}

// MARK: - A JS number in a Swift value

/// A JS number as an `Int`: cut toward zero, held to what an `Int` holds,
/// and 0 for NaN.
///
/// `Int(_:)` traps on NaN, on an infinity and on a number at or past 2^63.
/// A figure worked out as the JS works it out can be any of the three (a
/// record's `timesPerPeriod` of `1e30`, a pace over a date that is no
/// date), so one that is to be an `Int` is read through this.
public func jsInt(saturating x: Double) -> Int {
    if x.isNaN { return 0 }
    // 2^63: the first whole number past `Int`. -(2^63) is `Int.min` itself.
    if x >= 0x1p63 { return .max }
    if x <= -0x1p63 { return .min }
    return Int(x.rounded(.towardZero))
}

/// Equality and hashing of the figures a value type holds, for a type that
/// must be equal to itself.
///
/// The ports keep the JS's numbers, and some are NaN (a pace over a date
/// that is no date). `Double`'s own `==` says NaN differs from NaN, so a
/// synthesized `==` over such a figure makes the whole value unequal to
/// itself: a SwiftUI `onChange(of:)` then fires on every pass, and a `Set`
/// holds the value twice. Here NaN equals NaN. Everything else is as
/// `Double` has it: 0 equals -0, and equal figures hash alike.
enum FigureEquality {
    static func same(_ a: Double?, _ b: Double?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (x?, y?): x == y || (x.isNaN && y.isNaN)
        default: false
        }
    }

    static func hash(_ x: Double?, into hasher: inout Hasher) {
        switch x {
        case nil:
            hasher.combine(0 as UInt8)
        case let x? where x.isNaN:
            // One hash for every NaN, whatever its payload.
            hasher.combine(1 as UInt8)
        case let x?:
            hasher.combine(2 as UInt8)
            hasher.combine(x)
        }
    }
}
