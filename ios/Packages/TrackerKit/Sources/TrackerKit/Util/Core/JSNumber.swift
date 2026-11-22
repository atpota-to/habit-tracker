// JS number semantics (00 §3.10, 01 §3.5 and §4.11): Math.round,
// Number#toString and Number#toFixed, each computed on the exact binary
// value with whole-number arithmetic. Nothing here calls a formatter, so the
// answers are the same on Linux and on Apple platforms.

/// JS `Math.round`: the nearest whole number, a tie going toward +infinity
/// (`2.5` is `3`, `-2.5` is `-2`). NaN and the infinities pass through.
///
/// Swift's `rounded()` sends a tie away from zero, so it is wrong for every
/// negative half. A result of zero keeps the sign of `x`, as in JS
/// (`Math.round(-0.2)` is `-0`).
public func jsRound(_ x: Double) -> Double {
    guard x.isFinite else { return x }
    let floor = x.rounded(.down)
    // Exact: below 2^52 the difference is a multiple of the value's own
    // spacing, and from 2^52 up every double is whole (the difference is 0).
    let rounded = x - floor >= 0.5 ? floor + 1 : floor
    if rounded == 0, x.sign == .minus { return -0.0 }
    return rounded
}

/// JS `Number#toString()` (ECMA-262 Number::toString, radix 10): `5` not
/// `5.0`, `1e+21`, `1e-7`, `0.000001`, `10000000000000000`.
public func jsNumberString(_ x: Double) -> String {
    if x.isNaN { return "NaN" }
    if x == 0 { return "0" }                       // +0 and -0
    if x < 0 { return "-" + jsNumberString(-x) }
    if x.isInfinite { return "Infinity" }
    // A whole number below 2^53 is its own shortest digits.
    if x < 9_007_199_254_740_992, x == x.rounded(.towardZero) { return String(Int64(x)) }

    let decimal = JSDecimal(x)
    let digits = decimal.digits.map { Character(Unicode.Scalar($0 + 48)) }
    let k = digits.count
    let n = decimal.exponent
    if k <= n, n <= 21 {
        return String(digits) + String(repeating: "0", count: n - k)
    }
    if 0 < n, n <= 21 {
        return String(digits[..<n]) + "." + String(digits[n...])
    }
    if -6 < n, n <= 0 {
        return "0." + String(repeating: "0", count: -n) + String(digits)
    }
    let exponent = n - 1
    let sign = exponent < 0 ? "-" : "+"
    let mantissa = k == 1 ? String(digits) : String(digits[..<1]) + "." + String(digits[1...])
    return mantissa + "e" + sign + String(abs(exponent))
}

/// JS `Number#toFixed(digits)`: `x` rounded to `digits` fraction digits on
/// its exact binary value, a tie going to the larger magnitude
/// (`1.25.toFixed(1)` is `"1.3"`, `1.005.toFixed(2)` is `"1.00"` because the
/// double is just under 1.005). `|x| >= 1e21` reads as `jsNumberString(x)`.
///
/// A negative `x` keeps its sign even when it rounds to zero (`"-0.00"`);
/// `-0` has none. JS throws a RangeError for `digits` outside 0...100; here
/// `digits` is held to that range.
public func jsToFixed(_ x: Double, _ digits: Int) -> String {
    if x.isNaN { return "NaN" }
    let places = min(max(digits, 0), 100)
    let magnitude = abs(x)
    if magnitude >= 1e21 { return jsNumberString(x) }

    // magnitude = mantissa * 2^exponent exactly. Scale by 10^places, then
    // divide by the power of two, rounding half up: the whole number n for
    // which n / 10^places - x is closest to zero, the larger n on a tie.
    let (mantissa, exponent) = binaryParts(of: magnitude)
    var n = BigNatural(mantissa)
    n.multiplyByPowerOfTen(places)
    if exponent >= 0 {
        n.shiftLeft(exponent)
    } else {
        let roundUp = n.bit(-exponent - 1)
        n.shiftRight(-exponent)
        if roundUp { n.add(BigNatural(1)) }
    }

    var text = n.decimalDigits()
    if places > 0 {
        if text.count <= places { text = [UInt8](repeating: 0, count: places + 1 - text.count) + text }
        let whole = text[..<(text.count - places)]
        let fraction = text[(text.count - places)...]
        return (x < 0 ? "-" : "") + asciiDigits(whole) + "." + asciiDigits(fraction)
    }
    return (x < 0 ? "-" : "") + asciiDigits(text[...])
}

// MARK: - Shortest digits

/// The shortest decimal digits that read back as one double, as ECMA-262
/// Number::toString defines them: `value = 0.d1d2…dk * 10^exponent` with k as
/// small as possible and, among those, the digits closest to the value.
///
/// `JSFormat.formatNum` and `JSLocaleNumber.fixed` round these digits, not
/// the binary value, which is how `toLocaleString` reads `1.0005` as
/// `1.001` where `toFixed(3)` reads `1.000`.
struct JSDecimal: Sendable, Hashable {
    /// d1…dk, each 0...9, with no zero at either end. Empty for zero.
    var digits: [UInt8]
    /// n of `0.d1…dk * 10^n` (ECMA-262's n).
    var exponent: Int

    /// The digits of a finite magnitude. `magnitude` is taken as `abs`.
    init(_ magnitude: Double) {
        let value = abs(magnitude)
        precondition(value.isFinite, "JSDecimal needs a finite number")
        if value == 0 {
            digits = []
            exponent = 0
        } else {
            (digits, exponent) = shortestDigits(of: value)
        }
    }

    /// The value rounded half away from zero, in decimal, to `fraction`
    /// fraction digits: the whole part's digits (at least one) and exactly
    /// `fraction` fraction digits. `fraction` is at least 0.
    func rounded(toFraction fraction: Int) -> (whole: [UInt8], fraction: [UInt8]) {
        let wholeCount = max(exponent, 0)
        var kept = [UInt8](repeating: 0, count: wholeCount + fraction)
        // Position p of `kept` holds digit p + exponent - wholeCount.
        let shift = exponent - wholeCount
        for p in kept.indices {
            let i = p + shift
            if i >= 0, i < digits.count { kept[p] = digits[i] }
        }
        let next = kept.count + shift
        if next >= 0, next < digits.count, digits[next] >= 5 {
            var p = kept.count - 1
            var carry = true
            while carry, p >= 0 {
                if kept[p] == 9 { kept[p] = 0 } else { kept[p] += 1; carry = false }
                p -= 1
            }
            if carry { kept.insert(1, at: 0) }
        }
        let split = kept.count - fraction
        let whole = split > 0 ? Array(kept[..<split]) : [0]
        return (whole, Array(kept[split...]))
    }
}

/// `value = mantissa * 2^exponent` exactly, for a finite `value >= 0`.
private func binaryParts(of value: Double) -> (mantissa: UInt64, exponent: Int) {
    let bits = value.bitPattern
    let biased = Int((bits >> 52) & 0x7FF)
    let fraction = bits & 0x000F_FFFF_FFFF_FFFF
    if biased == 0 { return (fraction, -1074) }                 // zero and the subnormals
    return (fraction | 0x0010_0000_0000_0000, biased - 1075)
}

/// Steele and White's free-format digit generation, as Burger and Dybvig
/// give it ("Printing Floating-Point Numbers Quickly and Accurately", 1996),
/// in exact arithmetic. The digits stop as soon as they name `value` and no
/// other double; the last one is the nearer of its two candidates, the even
/// one when the value lies exactly between them. A decimal exactly half way
/// between two doubles reads as the one with the even mantissa (IEEE round
/// to nearest even), so both ends of the interval count for an even mantissa
/// and neither for an odd one.
private func shortestDigits(of value: Double) -> (digits: [UInt8], exponent: Int) {
    let (mantissa, exponent) = binaryParts(of: value)
    let even = mantissa & 1 == 0
    // A power of two has a neighbour below at half the distance of the one
    // above, except the smallest normal number, whose neighbour is subnormal.
    let lowerIsCloser = mantissa == 0x0010_0000_0000_0000 && exponent > -1074

    // value = r / s; mPlus / s and mMinus / s are half the gaps to the
    // neighbours above and below.
    var r = BigNatural(mantissa)
    var s = BigNatural(1)
    var mPlus = BigNatural(1)
    var mMinus = BigNatural(1)
    if exponent >= 0 {
        r.shiftLeft(exponent + (lowerIsCloser ? 2 : 1))
        s.shiftLeft(lowerIsCloser ? 2 : 1)
        mPlus.shiftLeft(exponent + (lowerIsCloser ? 1 : 0))
        mMinus.shiftLeft(exponent)
    } else {
        r.shiftLeft(lowerIsCloser ? 2 : 1)
        s.shiftLeft(-exponent + (lowerIsCloser ? 2 : 1))
        if lowerIsCloser { mPlus.shiftLeft(1) }
    }

    func reaches(_ high: BigNatural, _ limit: BigNatural) -> Bool {
        let order = BigNatural.compare(high, limit)
        return even ? order >= 0 : order > 0
    }
    func sum(_ a: BigNatural, _ b: BigNatural) -> BigNatural {
        var total = a
        total.add(b)
        return total
    }

    // Scale to 0.1 <= (r + mPlus) / s <= 1, so the first digit made below is
    // d1. The estimate is ceil(log10(2^(exponent + 52))), within a few of the
    // truth for a subnormal; the two loops finish the job exactly.
    var k = Int((Double(exponent + 52) * 0.301_029_995_663_981_2).rounded(.up))
    if k > 0 {
        s.multiplyByPowerOfTen(k)
    } else if k < 0 {
        r.multiplyByPowerOfTen(-k)
        mPlus.multiplyByPowerOfTen(-k)
        mMinus.multiplyByPowerOfTen(-k)
    }
    while reaches(sum(r, mPlus), s) {
        s.multiply(by: 10)
        k += 1
    }
    while true {
        var high = sum(r, mPlus)
        high.multiply(by: 10)
        if reaches(high, s) { break }
        r.multiply(by: 10)
        mPlus.multiply(by: 10)
        mMinus.multiply(by: 10)
        k -= 1
    }

    var digits: [UInt8] = []
    while true {
        r.multiply(by: 10)
        mPlus.multiply(by: 10)
        mMinus.multiply(by: 10)
        var digit: UInt8 = 0
        while BigNatural.compare(r, s) >= 0 {
            r.subtract(s)
            digit += 1
        }
        let lowOrder = BigNatural.compare(r, mMinus)
        let low = even ? lowOrder <= 0 : lowOrder < 0
        let high = reaches(sum(r, mPlus), s)
        if !low, !high {
            digits.append(digit)
            continue
        }
        if low, high {
            // Both candidates name the value: the nearer one, and on an exact
            // tie the even one, as ECMA-262 says (2804449.60400390625 reads
            // …39062, not …39063).
            var twice = r
            twice.shiftLeft(1)
            let order = BigNatural.compare(twice, s)
            digits.append(order > 0 || (order == 0 && digit % 2 == 1) ? digit + 1 : digit)
        } else {
            digits.append(high ? digit + 1 : digit)
        }
        break
    }
    return (digits, k)
}

private func asciiDigits(_ digits: ArraySlice<UInt8>) -> String {
    String(decoding: digits.map { $0 + 48 }, as: UTF8.self)
}

// MARK: - Whole-number arithmetic

/// A natural number of any size, for the exact arithmetic above: 32-bit
/// limbs, least significant first, with no zero limb at the top.
private struct BigNatural {
    private(set) var limbs: [UInt32]

    init(_ value: UInt64) {
        limbs = []
        if value != 0 {
            limbs.append(UInt32(truncatingIfNeeded: value))
            if value >> 32 != 0 { limbs.append(UInt32(truncatingIfNeeded: value >> 32)) }
        }
    }

    mutating func multiply(by factor: UInt32) {
        var carry: UInt64 = 0
        for i in limbs.indices {
            let product = UInt64(limbs[i]) * UInt64(factor) + carry
            limbs[i] = UInt32(truncatingIfNeeded: product)
            carry = product >> 32
        }
        if carry != 0 { limbs.append(UInt32(carry)) }
    }

    mutating func multiplyByPowerOfTen(_ power: Int) {
        var left = power
        while left >= 9 {
            multiply(by: 1_000_000_000)
            left -= 9
        }
        var small: UInt32 = 1
        for _ in 0..<left { small *= 10 }
        if small != 1 { multiply(by: small) }
    }

    mutating func shiftLeft(_ bits: Int) {
        guard bits > 0, !limbs.isEmpty else { return }
        let words = bits / 32
        let rest = bits % 32
        if rest != 0 {
            var carry: UInt32 = 0
            for i in limbs.indices {
                let limb = limbs[i]
                limbs[i] = (limb << UInt32(rest)) | carry
                carry = limb >> UInt32(32 - rest)
            }
            if carry != 0 { limbs.append(carry) }
        }
        if words > 0 { limbs.insert(contentsOf: repeatElement(0, count: words), at: 0) }
    }

    mutating func shiftRight(_ bits: Int) {
        guard bits > 0 else { return }
        let words = bits / 32
        let rest = bits % 32
        guard words < limbs.count else {
            limbs = []
            return
        }
        limbs.removeFirst(words)
        if rest != 0 {
            for i in limbs.indices {
                let above = i + 1 < limbs.count ? limbs[i + 1] : 0
                limbs[i] = (limbs[i] >> UInt32(rest)) | (above << UInt32(32 - rest))
            }
        }
        while limbs.last == 0 { limbs.removeLast() }
    }

    /// Bit `index` (bit 0 is the ones place).
    func bit(_ index: Int) -> Bool {
        let word = index / 32
        guard index >= 0, word < limbs.count else { return false }
        return (limbs[word] >> UInt32(index % 32)) & 1 == 1
    }

    mutating func add(_ other: BigNatural) {
        var carry: UInt64 = 0
        for i in 0..<max(limbs.count, other.limbs.count) {
            let a = i < limbs.count ? UInt64(limbs[i]) : 0
            let b = i < other.limbs.count ? UInt64(other.limbs[i]) : 0
            let total = a + b + carry
            if i < limbs.count { limbs[i] = UInt32(truncatingIfNeeded: total) } else { limbs.append(UInt32(truncatingIfNeeded: total)) }
            carry = total >> 32
        }
        if carry != 0 { limbs.append(UInt32(carry)) }
    }

    /// `self -= other`, for `other <= self`.
    mutating func subtract(_ other: BigNatural) {
        var borrow: Int64 = 0
        for i in limbs.indices {
            let b = i < other.limbs.count ? Int64(other.limbs[i]) : 0
            var difference = Int64(limbs[i]) - b - borrow
            if difference < 0 {
                difference += 1 << 32
                borrow = 1
            } else {
                borrow = 0
            }
            limbs[i] = UInt32(truncatingIfNeeded: difference)
        }
        while limbs.last == 0 { limbs.removeLast() }
    }

    /// -1, 0 or 1 as `a` is below, equal to or above `b`.
    static func compare(_ a: BigNatural, _ b: BigNatural) -> Int {
        if a.limbs.count != b.limbs.count { return a.limbs.count < b.limbs.count ? -1 : 1 }
        var i = a.limbs.count - 1
        while i >= 0 {
            if a.limbs[i] != b.limbs[i] { return a.limbs[i] < b.limbs[i] ? -1 : 1 }
            i -= 1
        }
        return 0
    }

    /// The decimal digits, most significant first; `[0]` for zero.
    func decimalDigits() -> [UInt8] {
        var rest = limbs
        var groups: [UInt32] = []                  // base 10^9, least significant first
        while !rest.isEmpty {
            var remainder: UInt64 = 0
            var i = rest.count - 1
            while i >= 0 {
                let current = (remainder << 32) | UInt64(rest[i])
                rest[i] = UInt32(current / 1_000_000_000)
                remainder = current % 1_000_000_000
                i -= 1
            }
            groups.append(UInt32(remainder))
            while rest.last == 0 { rest.removeLast() }
        }
        guard let top = groups.last else { return [0] }
        var out = Array(String(top).utf8).map { $0 - 48 }
        for group in groups.dropLast().reversed() {
            let text = Array(String(group).utf8).map { $0 - 48 }
            out.append(contentsOf: repeatElement(0, count: 9 - text.count))
            out.append(contentsOf: text)
        }
        return out
    }
}
