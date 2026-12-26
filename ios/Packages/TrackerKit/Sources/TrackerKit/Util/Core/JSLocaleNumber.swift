// `Number#toLocaleString` (docs/ios/port/06-utils-social.md §2.0.2, §3.2; 04
// §2.0.2; 00-conventions §3.10). Intl rounds the SHORTEST decimal of the number
// half away from zero (`1.005` → `1.01`, where `toFixed` gives `1.00`), so the
// digits are worked out here (`JSDecimal`) and only the locale's symbols come
// from Foundation: never `NumberFormatter`'s own rounding (half-even on the
// binary value, 00 §6.4 pitfall 10).

import Foundation
import Synchronization

public enum JSLocaleNumber {
    /// `n.toLocaleString(locale, { minimumFractionDigits: d, maximumFractionDigits: d })`:
    /// the shortest decimal rounded half away from zero to `digits` places,
    /// zero-padded, grouped, with the locale's minus on any negative, even one
    /// that rounds to zero (`-0.004` → `"-0.00"`, `-0` → `"-0"` at 0 digits).
    /// NaN prints `"NaN"`, ±∞ `"∞"` / `"-∞"`. `digits` is held to 0…100.
    public static func fixed(_ n: Double, digits: Int, locale: Locale) -> String {
        format(n, minimumFractionDigits: digits, maximumFractionDigits: digits, locale: locale)
    }

    /// `n.toLocaleString(locale, { minimumFractionDigits, maximumFractionDigits })`
    /// with the rules of `fixed`; trailing zeros past the minimum are dropped.
    /// `grouped` false is `useGrouping: false`.
    static func format(_ n: Double, minimumFractionDigits: Int, maximumFractionDigits: Int, grouped: Bool = true,
                       locale: Locale) -> String {
        if n.isNaN { return "NaN" }
        let symbols = NumberSymbols.of(locale)
        let sign = n.sign == .minus ? symbols.minus : ""
        if n.isInfinite { return sign + "∞" }
        let maximum = min(max(maximumFractionDigits, 0), 100)
        let minimum = min(max(minimumFractionDigits, 0), maximum)
        let positional = JSDecimal.shortestPositional(abs(n))
        let rounded = JSDecimal.round(integer: positional.integer, fraction: positional.fraction, places: maximum)
        var fraction = rounded.fraction
        while fraction.count > minimum, fraction.last == 0 { fraction.removeLast() }
        return sign + (grouped ? symbols.integerText(rounded.integer) : symbols.digitText(rounded.integer))
            + (fraction.isEmpty ? "" : symbols.decimal + symbols.digitText(fraction))
    }
}

/// A locale's number symbols as ICU formats them, read once per locale from
/// `NumberFormatter` output (so grouping sizes, the minimum grouping digits of
/// `es`/`pl`/`it` and native digits come out as the platform's ICU has them)
/// and cached per locale identifier behind a `Mutex` (C-78).
struct NumberSymbols: Sendable, Equatable {
    var decimal: String
    var group: String
    var minus: String
    var digits: [String]
    var primaryGrouping: Int
    var secondaryGrouping: Int
    /// 2 where a four-digit number is not grouped (`es`: `1234`, `12.345`).
    var minimumGroupingDigits: Int
    var usesGrouping: Bool

    private static let cache = Mutex<[String: NumberSymbols]>([:])

    /// The symbols of the locale's identifier alone, as the web's
    /// `navigator.language` names a locale: a Darwin `Locale` can carry user
    /// preferences its identifier doesn't show (custom grouping and decimal
    /// symbols on `Locale.current`), and the cache is keyed by the identifier.
    static func of(_ locale: Locale) -> NumberSymbols {
        let id = locale.identifier
        if let cached = cache.withLock({ $0[id] }) { return cached }
        let made = make(identifier: id)
        cache.withLock { $0[id] = made }
        return made
    }

    /// The integer digits grouped as the locale groups them.
    func integerText(_ digits: [UInt8]) -> String {
        let count = digits.count
        guard usesGrouping, primaryGrouping > 0, count >= primaryGrouping + minimumGroupingDigits else {
            return digitText(digits)
        }
        var groups: [ArraySlice<UInt8>] = []
        var end = count
        var size = primaryGrouping
        while end > 0 {
            let start = max(0, end - size)
            groups.insert(digits[start ..< end], at: 0)
            end = start
            size = secondaryGrouping > 0 ? secondaryGrouping : primaryGrouping
        }
        return groups.map { digitText(Array($0)) }.joined(separator: group)
    }

    func digitText(_ digits: [UInt8]) -> String {
        digits.map { self.digits[Int($0)] }.joined()
    }

    /// The symbols of a locale identifier, uncached: the identifier is the
    /// cache key, so a cached value is always the one this builds.
    static func make(identifier id: String) -> NumberSymbols {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: id)
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.minimumFractionDigits = 0
        let digits = (0...9).map { formatter.string(from: NSNumber(value: $0)) ?? String($0) }
        let group = formatter.groupingSeparator ?? ","
        var symbols = NumberSymbols(
            decimal: formatter.decimalSeparator ?? ".", group: group, minus: formatter.minusSign ?? "-",
            digits: digits.count == 10 && digits.allSatisfy({ $0.unicodeScalars.count == 1 })
                ? digits : (0...9).map { String($0) },
            primaryGrouping: 3, secondaryGrouping: 0, minimumGroupingDigits: 1,
            usesGrouping: formatter.usesGroupingSeparator && !group.isEmpty)
        if symbols.usesGrouping, let long = formatter.string(from: NSNumber(value: 1_234_567_890)) {
            let sizes = long.components(separatedBy: group).map { $0.unicodeScalars.count }
            if sizes.count >= 2 {
                symbols.primaryGrouping = sizes[sizes.count - 1]
                if sizes.count >= 3, sizes[sizes.count - 2] != sizes[sizes.count - 1] {
                    symbols.secondaryGrouping = sizes[sizes.count - 2]
                }
            } else {
                symbols.usesGrouping = false
            }
            if let four = formatter.string(from: NSNumber(value: 1234)), !four.contains(group),
               symbols.primaryGrouping == 3 {
                symbols.minimumGroupingDigits = 2
            }
        }
        return symbols
    }
}
