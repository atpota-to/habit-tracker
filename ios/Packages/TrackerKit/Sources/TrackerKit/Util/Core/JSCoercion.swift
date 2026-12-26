// The JS coercions util ports lean on (docs/ios/port/00-conventions.md §3.10;
// 01-model.md §4.1): `!!x`, `Number(x)` and `String(x)` over a JSON value,
// nil standing for `undefined`. Each follows ECMAScript's ToBoolean,
// ToNumber (StringToNumber for strings, ToPrimitive then ToNumber for an
// array or an object) and ToString exactly; the vectors were produced with
// node.

import Foundation

/// JS `!!x`: false for `undefined` (nil), `null`, `false`, `0`, `-0`,
/// `NaN` and `""`; true for everything else, `[]`, `{}` and `"0"` included.
public func jsTruthy(_ v: JSONValue?) -> Bool {
    switch v {
    case nil, .null?: false
    case .bool(let b)?: b
    case .int(let i)?: i != 0
    case .double(let d)?: !(d == 0 || d.isNaN)
    case .string(let s)?: !s.isEmpty
    case .array?, .object?: true
    }
}

/// JS `Number(x)`: `undefined` (nil) is NaN, `null` 0, a boolean 0 or 1, a
/// number itself, a string through StringToNumber (`jsNumber(string:)`), and
/// an array or an object through its string (`[]` is 0, `[5]` 5, `[1,2]`
/// and `{}` NaN).
public func jsNumber(_ v: JSONValue?) -> Double {
    switch v {
    case nil: .nan
    case .null?: 0
    case .bool(let b)?: b ? 1 : 0
    case .int(let i)?: Double(i)
    case .double(let d)?: d
    case .string(let s)?: jsNumber(string: s)
    case .array?, .object?: jsNumber(string: jsString(v))
    }
}

/// ECMAScript StringToNumber: the string trimmed of JS whitespace
/// (`JSText.trim`), then `""` is 0; a decimal literal with an optional sign,
/// fraction and exponent, or `Infinity` with an optional sign, is its
/// correctly rounded value (±∞ past the range); an unsigned `0x`/`0o`/`0b`
/// literal (either case) is its value rounded half to even; anything else
/// (`"1e"`, `"."`, `"1_0"`, `"-0x10"`, `"inf"`, `"NaN"`, non-ASCII digits,
/// inner spaces) is NaN.
public func jsNumber(string s: String) -> Double {
    let bytes = Array(JSText.trim(s).utf8)
    if bytes.isEmpty { return 0 }
    if bytes.count > 2, bytes[0] == UInt8(ascii: "0") {
        switch bytes[1] {
        case UInt8(ascii: "x"), UInt8(ascii: "X"): return radixValue(bytes[2...], bitsPerDigit: 4)
        case UInt8(ascii: "o"), UInt8(ascii: "O"): return radixValue(bytes[2...], bitsPerDigit: 3)
        case UInt8(ascii: "b"), UInt8(ascii: "B"): return radixValue(bytes[2...], bitsPerDigit: 1)
        default: break
        }
    }
    var body = bytes[...]
    var negative = false
    if let first = body.first, first == UInt8(ascii: "+") || first == UInt8(ascii: "-") {
        negative = first == UInt8(ascii: "-")
        body = body.dropFirst()
    }
    if body.elementsEqual("Infinity".utf8) { return negative ? -.infinity : .infinity }
    guard isDecimalLiteral(body), let d = Double(String(decoding: bytes, as: UTF8.self)) else { return .nan }
    return d
}

/// `scale.js#typedNumber(typed)`: a figure as someone typed it, as `Number()`
/// reads it but for a decimal comma: "7,5" is 7.5. The number pad of a phone
/// whose language writes it so has no point.
public func typedNumber(_ typed: String) -> Double {
    guard let comma = typed.firstIndex(of: ",") else { return jsNumber(string: typed) }
    return jsNumber(string: typed.replacingCharacters(in: comma ... comma, with: "."))
}

/// JS `String(x)`: `undefined` (nil) is `"undefined"`, `null` `"null"`, a
/// boolean `"true"`/`"false"`, a number `Number#toString` (`jsNumberString`;
/// an `.int` past 2^53 prints as the double JS would hold), a string itself,
/// an array its elements' strings joined with `,` (a null element is empty,
/// a nested array its own string), and an object `"[object Object]"`.
public func jsString(_ v: JSONValue?) -> String {
    switch v {
    case nil: "undefined"
    case .null?: "null"
    case .bool(let b)?: b ? "true" : "false"
    case .int(let i)?: jsNumberString(Double(i))
    case .double(let d)?: jsNumberString(d)
    case .string(let s)?: s
    case .array(let a)?: joined(a)
    case .object?: "[object Object]"
    }
}

/// `array.join(',')`. The lists still open are kept here, not on the call
/// stack: a Darwin secondary thread has 512 KB, too little for a deep value.
private func joined(_ list: [JSONValue]) -> String {
    var out = "", open = [(list: list, next: 0)]
    while let (list, next) = open.last {
        guard next < list.count else {
            open.removeLast()
            continue
        }
        open[open.count - 1].next = next + 1
        if next > 0 { out += "," }
        switch list[next] {
        case .null: break
        case .array(let inner): open.append((inner, 0))
        case let leaf: out += jsString(leaf)
        }
    }
    return out
}

// MARK: - StringToNumber pieces

/// StrUnsignedDecimalLiteral without `Infinity`: `digits [. digits?] [exp]`
/// or `. digits [exp]`, ASCII only.
private func isDecimalLiteral(_ b: ArraySlice<UInt8>) -> Bool {
    var i = b.startIndex
    func digits() -> Int {
        let from = i
        while i < b.endIndex, b[i] >= 0x30, b[i] <= 0x39 { i += 1 }
        return i - from
    }
    var mantissa = digits()
    if i < b.endIndex, b[i] == UInt8(ascii: ".") {
        i += 1
        mantissa += digits()
    }
    guard mantissa > 0 else { return false }
    if i < b.endIndex, b[i] == UInt8(ascii: "e") || b[i] == UInt8(ascii: "E") {
        i += 1
        if i < b.endIndex, b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-") { i += 1 }
        guard digits() > 0 else { return false }
    }
    return i == b.endIndex
}

/// A binary, octal or hex integer literal's digits as the nearest double
/// (half to even), or NaN when a digit is out of range or there is none.
private func radixValue(_ b: ArraySlice<UInt8>, bitsPerDigit: Int) -> Double {
    let radix = 1 << bitsPerDigit
    var bits: [Bool] = []   // most significant first, leading zeros dropped
    for byte in b {
        let digit: Int
        switch byte {
        case 0x30...0x39: digit = Int(byte - 0x30)
        case 0x41...0x46: digit = Int(byte - 0x41) + 10
        case 0x61...0x66: digit = Int(byte - 0x61) + 10
        default: return .nan
        }
        guard digit < radix else { return .nan }
        for shift in stride(from: bitsPerDigit - 1, through: 0, by: -1) {
            let bit = (digit >> shift) & 1 == 1
            if bits.isEmpty && !bit { continue }
            bits.append(bit)
        }
    }
    guard !b.isEmpty else { return .nan }
    if bits.isEmpty { return 0 }
    // The top 53 bits, then round half to even on the rest.
    let kept = min(bits.count, 53)
    var mantissa: UInt64 = 0
    for bit in bits[..<kept] { mantissa = mantissa << 1 | (bit ? 1 : 0) }
    var exponent = bits.count - kept
    if exponent > 0 {
        let half = bits[kept]
        let sticky = bits[(kept + 1)...].contains(true)
        if half && (sticky || mantissa & 1 == 1) {
            mantissa += 1
            if mantissa == 1 << 53 {
                mantissa >>= 1
                exponent += 1
            }
        }
    }
    if exponent > 1100 { return .infinity }
    return Double(sign: .plus, exponent: exponent, significand: Double(mantissa))
}
