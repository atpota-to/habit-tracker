import Foundation
import Synchronization

// `Number#toLocaleString` (00 §3.10, 06 §2.0.2, 04 §2.0.2).
//
// The digits are worked out here, in decimal, from the number's shortest
// round-trip digits and rounded half away from zero, which is what ICU does
// for JS and what no default `NumberFormatter` does. Only a locale's
// conventions come from Foundation: its digits, separators, group sizes and
// minus sign, read once per locale by formatting a few whole numbers
// (`LocaleNumberSymbols`).

public enum JSLocaleNumber {
    /// `n.toLocaleString(locale, { minimumFractionDigits: digits, maximumFractionDigits: digits })`:
    /// exactly `digits` fraction digits, the whole part grouped as the
    /// locale groups it.
    ///
    /// The rounding is half away from zero on the shortest decimal, so
    /// `1.005` reads `1.01` (where `toFixed(2)` reads `1.00`). A negative
    /// number keeps its minus when it rounds to zero (`-0.004` reads
    /// `-0.00`), and so does `-0`. NaN reads `NaN` and an infinity `∞`, as
    /// ICU writes them in English. `digits` is held to 0...100.
    public static func fixed(_ n: Double, digits: Int, locale: Locale) -> String {
        let places = min(max(digits, 0), 100)
        return LocaleNumberSymbols.of(locale).format(n, minFraction: places, maxFraction: places)
    }
}

/// How one locale writes a decimal number, and the writing itself.
struct LocaleNumberSymbols: Sendable, Hashable {
    /// The ten digits, `digits[0]` being zero.
    var digits: [String]
    var decimalSeparator: String
    var groupingSeparator: String
    /// Digits in the group next to the decimal point; 0 for no grouping.
    var primaryGroup: Int
    /// Digits in every group after that (2 in India: `12,34,567`).
    var secondaryGroup: Int
    /// Fewest whole digits that are grouped at all: 4 for most locales
    /// (`1,234`), 5 for Spanish, Italian, Polish and others (`1234`,
    /// `12.345`).
    var groupedFrom: Int
    var minusPrefix: String
    var minusSuffix: String

    /// The plain conventions, for a locale Foundation cannot format in.
    static let plain = LocaleNumberSymbols(
        digits: (0...9).map(String.init), decimalSeparator: ".", groupingSeparator: ",",
        primaryGroup: 3, secondaryGroup: 3, groupedFrom: 4, minusPrefix: "-", minusSuffix: "")

    private static let cache = Mutex<[Locale: LocaleNumberSymbols]>([:])

    /// The conventions of `locale`, read once and kept; the autoupdating
    /// locale's under the locale it stands for now (`lookupKey`).
    static func of(_ locale: Locale) -> LocaleNumberSymbols {
        let locale = locale.lookupKey
        return cache.withLock { known in
            if let symbols = known[locale] { return symbols }
            let symbols = LocaleNumberSymbols(reading: locale)
            known[locale] = symbols
            return symbols
        }
    }

    init(digits: [String], decimalSeparator: String, groupingSeparator: String, primaryGroup: Int,
         secondaryGroup: Int, groupedFrom: Int, minusPrefix: String, minusSuffix: String) {
        self.digits = digits
        self.decimalSeparator = decimalSeparator
        self.groupingSeparator = groupingSeparator
        self.primaryGroup = primaryGroup
        self.secondaryGroup = secondaryGroup
        self.groupedFrom = groupedFrom
        self.minusPrefix = minusPrefix
        self.minusSuffix = minusSuffix
    }

    /// Reads a locale's conventions off Foundation's number format styles,
    /// which ask ICU, as `Intl.NumberFormat` does in a browser on the same
    /// device. It relies on those styles writing a whole number as its
    /// digits with one separator string between groups, `-1` as a prefix
    /// and a suffix around the digit 1, and `1.5` as the digits 1 and 5
    /// around the decimal separator. Only these small exact numbers are
    /// formatted this way: no rounding is ever left to Foundation.
    init(reading locale: Locale) {
        let whole = IntegerFormatStyle<Int>(locale: locale)
        let digits = (0...9).map { whole.format($0) }
        guard Set(digits).count == 10, digits.allSatisfy({ !$0.isEmpty }) else {
            self = .plain
            return
        }
        var symbols = LocaleNumberSymbols.plain
        symbols.digits = digits

        // 1234567890123456: the separator and the two group sizes, from the right.
        let probe: [Int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 0, 1, 2, 3, 4, 5, 6]
        let runs = Self.runs(in: whole.format(1_234_567_890_123_456), digits: digits)
        let groups = runs.compactMap { run -> [Int]? in if case .digits(let d) = run { return d } else { return nil } }
        let separators = runs.compactMap { run -> String? in if case .other(let s) = run { return s } else { return nil } }
        guard groups.flatMap({ $0 }) == probe, separators.count == groups.count - 1 else {
            self = symbols
            return
        }
        if let separator = separators.last, let last = groups.last {
            symbols.groupingSeparator = separator
            symbols.primaryGroup = last.count
            symbols.secondaryGroup = groups.count >= 3 ? groups[groups.count - 2].count : last.count
            // The fewest digits that get a separator: 10^primary has one
            // more digit than a group, 10^(primary + 1) two more.
            symbols.groupedFrom = Int.max
            var value = 1
            for _ in 0..<last.count { value *= 10 }
            for extra in 1...3 {
                if whole.format(value).contains(separator) {
                    symbols.groupedFrom = last.count + extra
                    break
                }
                value *= 10
            }
        } else {
            symbols.primaryGroup = 0                         // this locale does not group
        }

        // -1: what goes around the digit 1.
        let minus = whole.format(-1)
        if let one = minus.range(of: digits[1]) {
            symbols.minusPrefix = String(minus[..<one.lowerBound])
            symbols.minusSuffix = String(minus[one.upperBound...])
        }

        // 1.5: what stands between the digits 1 and 5.
        let half = FloatingPointFormatStyle<Double>(locale: locale).precision(.fractionLength(1)).format(1.5)
        if half.hasPrefix(digits[1]), half.hasSuffix(digits[5]), half.count > digits[1].count + digits[5].count {
            symbols.decimalSeparator = String(half.dropFirst(digits[1].count).dropLast(digits[5].count))
        } else if let separator = locale.decimalSeparator {
            symbols.decimalSeparator = separator
        }
        self = symbols
    }

    /// `n.toLocaleString(locale, { minimumFractionDigits, maximumFractionDigits })`.
    func format(_ n: Double, minFraction: Int, maxFraction: Int) -> String {
        if n.isNaN { return "NaN" }
        let negative = n.sign == .minus                       // -0 too, as in JS
        var body: String
        if n.isInfinite {
            body = "∞"
        } else {
            var (whole, fraction) = JSDecimal(n).rounded(toFraction: maxFraction)
            while fraction.count > minFraction, fraction.last == 0 { fraction.removeLast() }
            body = grouped(whole)
            if !fraction.isEmpty {
                body += decimalSeparator
                for digit in fraction { body += digits[Int(digit)] }
            }
        }
        return negative ? minusPrefix + body + minusSuffix : body
    }

    /// The whole part's digits with the locale's separators (ICU's rule: a
    /// separator before the digit `primaryGroup` places up, then every
    /// `secondaryGroup` places, and none at all below `groupedFrom` digits).
    private func grouped(_ whole: [UInt8]) -> String {
        let grouping = primaryGroup > 0 && whole.count >= groupedFrom
        let step = secondaryGroup > 0 ? secondaryGroup : primaryGroup
        var out = ""
        for (i, digit) in whole.enumerated() {
            let place = whole.count - i                        // digits from here to the end
            if grouping, i > 0, place >= primaryGroup, (place - primaryGroup) % step == 0 {
                out += groupingSeparator
            }
            out += digits[Int(digit)]
        }
        return out
    }

    private enum Run { case digits([Int]), other(String) }

    /// A formatted whole number as runs of the locale's digits and of
    /// whatever stands between them.
    private static func runs(in text: String, digits: [String]) -> [Run] {
        var runs: [Run] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            if let value = digits.firstIndex(where: { rest.hasPrefix($0) }) {
                if case .digits(let known) = runs.last {
                    runs[runs.count - 1] = .digits(known + [value])
                } else {
                    runs.append(.digits([value]))
                }
                rest = rest.dropFirst(digits[value].count)
            } else {
                let character = String(rest.removeFirst())
                if case .other(let known) = runs.last {
                    runs[runs.count - 1] = .other(known + character)
                } else {
                    runs.append(.other(character))
                }
            }
        }
        return runs
    }
}
