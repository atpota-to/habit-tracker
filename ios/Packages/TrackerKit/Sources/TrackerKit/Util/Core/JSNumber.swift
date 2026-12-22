// JS number semantics (docs/ios/port/01-model.md §4.11; 04 §2.0.2; 00-conventions
// §3.10, A6): `Math.round`, `Number#toString` and `Number#toFixed`. Was 01's
// `Util/JSNumber.swift`. Never `Double.rounded()` for `Math.round` (it ties
// away from zero; JS ties toward +∞), never `String(format:)` for `toFixed`.

import Foundation

/// `Math.round(x)`: the nearest integer, ties toward +∞ (`-2.5` → `-2`).
/// NaN and ±∞ pass through; a result of zero from a negative input is `-0`
/// (`Math.round(-0.4)` is `-0`, which `formatNum` prints as "-0").
public func jsRound(_ x: Double) -> Double {
    guard x.isFinite else { return x }
    let floor = x.rounded(.down)
    let rounded = x - floor >= 0.5 ? floor + 1 : floor
    return rounded == 0 && x.sign == .minus ? -0.0 : rounded
}

/// `Number#toString()` (ECMAScript Number::toString, radix 10): the shortest
/// decimal that reads back as `x`, positional from 1e-6 up to 1e21 and
/// exponential outside (`1e+21`, `1e-7`, `1.23e-18`). `-0` prints `"0"`.
public func jsNumberString(_ x: Double) -> String {
    if x.isNaN { return "NaN" }
    if x == 0 { return "0" }
    if x < 0 { return "-" + jsNumberString(-x) }
    if x.isInfinite { return "Infinity" }
    let decimal = JSDecimal.shortest(x)
    let digits = decimal.digits.map { Character(Unicode.Scalar($0 + 0x30)) }
    let k = digits.count
    let n = decimal.exponent
    if k <= n && n <= 21 {
        return String(digits) + String(repeating: "0", count: n - k)
    }
    if 0 < n && n <= 21 {
        return String(digits[..<n]) + "." + String(digits[n...])
    }
    if -6 < n && n <= 0 {
        return "0." + String(repeating: "0", count: -n) + String(digits)
    }
    let e = n - 1
    let mantissa = k > 1 ? String(digits[0]) + "." + String(digits[1...]) : String(digits[0])
    return mantissa + "e" + (e >= 0 ? "+" : "-") + String(abs(e))
}

/// `Number#toFixed(digits)` on the exact binary value of `x`: the first
/// dropped digit of the exact decimal expansion decides, and a tie goes to the
/// larger magnitude (`1.005` is `1.00499…` so `(1.005).toFixed(2)` is `"1.00"`;
/// `(0.125).toFixed(2)` is `"0.13"`; `(-1.25).toFixed(1)` is `"-1.3"`). A
/// negative that rounds to zero keeps its sign (`-0.001` → `"-0.00"`) but `-0`
/// does not (`"0.00"`). `|x| >= 1e21` prints `jsNumberString(x)`. `digits` is
/// held to 0…100, the range JS accepts (JS throws outside it).
public func jsToFixed(_ x: Double, _ digits: Int) -> String {
    if x.isNaN { return "NaN" }
    let places = min(max(digits, 0), 100)
    let sign = x < 0 ? "-" : ""
    let magnitude = abs(x)
    if magnitude >= 1e21 { return sign + jsNumberString(magnitude) }
    let exact = JSDecimal.exactExpansion(magnitude)
    let rounded = JSDecimal.round(integer: exact.integer, fraction: exact.fraction, places: places)
    return sign + JSDecimal.text(rounded.integer) + (places > 0 ? "." + JSDecimal.text(rounded.fraction) : "")
}

/// `Number(x.toPrecision(digits))`: `x` at that many significant digits, a tie
/// on its exact binary value to the larger magnitude, so a sum's float noise
/// goes (`0.1 + 0.2` at 12 is `0.3`). `digits` is held to 1…100, the range JS
/// accepts; NaN and ±∞ pass through.
func jsPrecision(_ x: Double, _ digits: Int) -> Double {
    guard x.isFinite, x != 0 else { return x == 0 ? 0 : x }
    let exact = JSDecimal.exactExpansion(abs(x))
    let all = exact.integer + exact.fraction
    guard let first = all.firstIndex(where: { $0 != 0 }) else { return x }
    let count = min(max(digits, 1), 100)
    guard all.count - first > count else { return x }
    // As a fraction 0.d₁d₂…, rounded at `count` places; the exponent puts it back.
    let rounded = JSDecimal.round(integer: [0], fraction: Array(all[first...]), places: count)
    let text = JSDecimal.text(rounded.integer) + "." + JSDecimal.text(rounded.fraction)
        + "e\(exact.integer.count - first)"
    return (x < 0 ? -1 : 1) * jsNumber(string: text)
}

/// Decimal digit arithmetic shared by `jsNumberString`, `jsToFixed`,
/// `JSFormat.formatNum` and `JSLocaleNumber.fixed`. Digits are 0…9 values.
enum JSDecimal {
    /// The shortest round-trip decimal of a finite `x > 0`: digits with no
    /// leading or trailing zeros, and `exponent` such that the value is
    /// `0.d₁d₂…dₖ × 10^exponent` (ECMAScript's k digits and n). Swift's
    /// `description` is also the shortest round-trip (closest) decimal, so its
    /// digits are read back (`"1.5"`, `"5.0"`, `"1e-07"`, `"1.2345678901234568e+20"`).
    static func shortest(_ x: Double) -> (digits: [UInt8], exponent: Int) {
        let text = abs(x).description
        let parts = text.split(separator: "e", maxSplits: 1, omittingEmptySubsequences: false)
        let power = parts.count == 2 ? Int(parts[1]) ?? 0 : 0
        let mantissa = parts[0].split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let whole = mantissa[0].utf8.map { $0 - 0x30 }
        let fraction = mantissa.count == 2 ? mantissa[1].utf8.map { $0 - 0x30 } : []
        var digits = whole + fraction
        var exponent = whole.count + power
        while let first = digits.first, first == 0 {
            digits.removeFirst()
            exponent -= 1
        }
        while let last = digits.last, last == 0 { digits.removeLast() }
        return (digits, exponent)
    }

    /// The shortest decimal of a finite `x >= 0` laid out positionally: the
    /// integer digits (at least one) and the fraction digits.
    static func shortestPositional(_ x: Double) -> (integer: [UInt8], fraction: [UInt8]) {
        guard x != 0 else { return ([0], []) }
        let (digits, n) = shortest(x)
        let k = digits.count
        if n <= 0 { return ([0], [UInt8](repeating: 0, count: -n) + digits) }
        if n >= k { return (digits + [UInt8](repeating: 0, count: n - k), []) }
        return (Array(digits[..<n]), Array(digits[n...]))
    }

    /// The exact decimal expansion of a finite `x >= 0` (a double is m·2^e, so
    /// its expansion is finite): the integer digits (at least one) and every
    /// fraction digit.
    static func exactExpansion(_ x: Double) -> (integer: [UInt8], fraction: [UInt8]) {
        guard x != 0 else { return ([0], []) }
        let biased = Int(x.exponentBitPattern)
        var mantissa = x.significandBitPattern
        var power: Int
        if biased == 0 {
            power = -1074
        } else {
            mantissa |= 1 << 52
            power = biased - 1075
        }
        while power < 0 && mantissa & 1 == 0 {
            mantissa >>= 1
            power += 1
        }
        var big = BigDecimal(mantissa)
        if power >= 0 {
            big.multiply(byPowerOf: 2, power)
            return (big.digits(), [])
        }
        let places = -power
        big.multiply(byPowerOf: 5, places)        // m / 2^p = m·5^p / 10^p
        let all = big.digits()
        if all.count <= places {
            return ([0], [UInt8](repeating: 0, count: places - all.count) + all)
        }
        return (Array(all[..<(all.count - places)]), Array(all[(all.count - places)...]))
    }

    /// Rounds a positional decimal to `places` fraction digits, half away from
    /// zero on the digits given (the first dropped digit ≥ 5 rounds up, with
    /// carry: `9.996` at 2 is `10.00`). The fraction comes back exactly
    /// `places` long; the integer part loses its leading zeros (one "0" kept).
    static func round(integer: [UInt8], fraction: [UInt8], places: Int) -> (integer: [UInt8], fraction: [UInt8]) {
        var kept = integer + Array(fraction.prefix(places))
        if fraction.count < places { kept += [UInt8](repeating: 0, count: places - fraction.count) }
        if places < fraction.count && fraction[places] >= 5 {
            var i = kept.count - 1
            while i >= 0 {
                if kept[i] == 9 {
                    kept[i] = 0
                    i -= 1
                } else {
                    kept[i] += 1
                    break
                }
            }
            if i < 0 { kept.insert(1, at: 0) }
        }
        var whole = Array(kept[..<(kept.count - places)])
        while whole.count > 1 && whole[0] == 0 { whole.removeFirst() }
        if whole.isEmpty { whole = [0] }
        return (whole, Array(kept[(kept.count - places)...]))
    }

    static func text(_ digits: [UInt8]) -> String {
        String(decoding: digits.map { $0 + 0x30 }, as: UTF8.self)
    }

    /// A non-negative integer in base 10⁹ limbs (least significant first),
    /// enough to expand a double exactly (at most ~770 decimal digits).
    struct BigDecimal {
        private static let base: UInt64 = 1_000_000_000
        private var limbs: [UInt64]

        init(_ value: UInt64) {
            var v = value
            limbs = []
            repeat {
                limbs.append(v % BigDecimal.base)
                v /= BigDecimal.base
            } while v > 0
        }

        /// self ×= factor^count, for factor 2 or 5, in chunks that keep every
        /// limb product under 2⁶³.
        mutating func multiply(byPowerOf factor: UInt64, _ count: Int) {
            let chunkCount = factor == 2 ? 30 : 13      // 2^30, 5^13 < 2^31
            var chunk: UInt64 = 1
            for _ in 0 ..< chunkCount { chunk *= factor }
            var remaining = count
            while remaining > 0 {
                let step = min(remaining, chunkCount)
                var m: UInt64 = 1
                if step == chunkCount {
                    m = chunk
                } else {
                    for _ in 0 ..< step { m *= factor }
                }
                multiply(by: m)
                remaining -= step
            }
        }

        private mutating func multiply(by m: UInt64) {
            var carry: UInt64 = 0
            for i in limbs.indices {
                let product = limbs[i] * m + carry
                limbs[i] = product % BigDecimal.base
                carry = product / BigDecimal.base
            }
            while carry > 0 {
                limbs.append(carry % BigDecimal.base)
                carry /= BigDecimal.base
            }
        }

        func digits() -> [UInt8] {
            var out: [UInt8] = []
            for (index, limb) in limbs.enumerated().reversed() {
                var chunk = [UInt8](repeating: 0, count: 9)
                var v = limb
                for j in stride(from: 8, through: 0, by: -1) {
                    chunk[j] = UInt8(v % 10)
                    v /= 10
                }
                if index == limbs.count - 1 {
                    let firstNonZero = chunk.firstIndex { $0 != 0 } ?? 8
                    out += chunk[firstNonZero...]
                } else {
                    out += chunk
                }
            }
            return out
        }
    }
}
