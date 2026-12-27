// How a typed number is read (`scale.js`' `typedText`, `typedNumber`,
// `typedDigits`, `latinDigits`, `plainFigure`; docs/ios/port/04-utils-core.md §2.12.1). Every
// number field of the app is read here, so one text means one thing all over it.
//
// The app fills a field with the plain figure in every language: a point for
// the decimals, at most the field's `places` of them, no grouping ("1500",
// "71.4"; `plain`). That always reads back as it was. Anything else was typed,
// by someone who reads figures as the app writes them for their `locale`, and
// is read so:
//
// - Grouped all through as the locale groups, it is that number: "1,500" and
//   "1,234.5" in English, "12,34,567" in Hindi, "1 500,5" in French, "1.234,5"
//   in German. Groups of three will do in every locale, since a measured
//   figure has them.
// - Any other single comma is a decimal comma: "7,5", "10,25" and "0,500" in
//   every locale, "1,500" where the comma is the decimal sign. A phone set to
//   German has no point on its number pad.
// - Any other text is what `Number()` makes of it.
//
// Only "1.500" where the point groups (German) could be two numbers: 1500 as
// people there write it, or the app's own 1.5 in a field of three places. So it
// is 1.5 where the field keeps three places or more, or doesn't say, and 1500
// where it keeps fewer, since the app never fills one of those with it.
//
// With no locale nothing is grouped. The caller passes the viewer's: nothing
// here asks the device.

import Foundation

/// A figure as someone typed it → a number, NaN where it is none.
public func typedNumber(_ typed: String, locale: Locale?, places: Int? = nil) -> Double {
    jsNumber(string: TypedNumber.text(typed, locale: locale, places: places))
}

public enum TypedNumber {
    /// `typedText`: the typed figure as the text `Number()` reads.
    public static func text(_ typed: String, locale: Locale?, places: Int? = nil) -> String {
        let signs = Signs(locale)
        var s = Array(JSText.trim(latin(typed, signs)).unicodeScalars)
        let maybeOurs = signs.group == "." && !((places ?? 3) < 3) && isPlainThousandths(s)
        if !maybeOurs, isGrouped(s, signs) { s.removeAll { signs.groups($0) } }
        if let comma = s.firstIndex(of: ",") { s[comma] = "." }
        return string(s)
    }

    /// `typedDigits`: what a stepper lets into its field: digits, with a point
    /// or a comma where the value has `places`.
    public static func digits(_ text: String, locale: Locale?, places: Int = 0) -> String {
        string(latin(text, Signs(locale)).unicodeScalars.filter { isDigit($0) || (places > 0 && ($0 == "." || $0 == ",")) })
    }

    /// What such a field changes its text to while it is typed in: nil where all
    /// of it can stay. The viewer's own digits stay as typed, since `text`
    /// reads them: others put in their place lose what a quick hand types next.
    public static func cleaned(_ text: String, locale: Locale?, places: Int = 0) -> String? {
        let kept = digits(text, locale: locale, places: places)
        return kept == latinDigits(text, locale: locale) ? nil : kept
    }

    /// `latinDigits`: the text with the viewer's own digits as 0 to 9 ("٥٢:١٠" →
    /// "52:10"), for what isn't a plain figure.
    public static func latinDigits(_ text: String, locale: Locale?) -> String { latin(text, Signs(locale)) }

    /// `plainFigure`: a figure as a field is filled with it: a point for the
    /// decimals, at most `places`, and no grouping. "" for no number.
    public static func plain(_ n: Double, places: Int = 0) -> String {
        n.isFinite ? jsNumberString(jsNumber(string: jsToFixed(n, min(max(places, 0), 6)))) : ""
    }

    // MARK: The locale's signs

    /// How a locale writes numbers; no locale groups nothing.
    private struct Signs {
        var group: Unicode.Scalar?
        var decimal: String = "."
        var digits: [Unicode.Scalar]?
        /// Twos after the first three, where the locale groups so (12,34,567).
        var lakh = false

        init(_ locale: Locale?) {
            guard let locale else { return }
            let symbols = NumberSymbols.of(locale)
            group = symbols.usesGrouping ? symbols.group.unicodeScalars.first : nil
            decimal = symbols.decimal
            lakh = symbols.secondaryGrouping == 2
            let own = symbols.digits.compactMap(\.unicodeScalars.first)
            digits = own.count == 10 && own.first != "0" ? own : nil
        }

        /// The thousands sign as it is typed: any space for a space, and
        /// either apostrophe for the Swiss one (each ICU has its own).
        func groups(_ s: Unicode.Scalar) -> Bool {
            guard let group else { return false }
            if JSText.isWhitespace(group) { return JSText.isWhitespace(s) }
            return s == group || (Self.apostrophes.contains(group) && Self.apostrophes.contains(s))
        }

        private static let apostrophes: [Unicode.Scalar] = ["’", "'"]

        /// The sign of a grouped figure's decimals: either but the one that groups.
        func starts(_ s: Unicode.Scalar) -> Bool { (s == "." || s == ",") && s != group }
    }

    /// The text with the locale's own digits as 0 to 9, a decimal sign that is
    /// neither a point nor a comma as a point, and any minus as "-".
    private static func latin(_ text: String, _ signs: Signs) -> String {
        let bare = text.unicodeScalars.compactMap { s -> Unicode.Scalar? in
            switch s {
            case "\u{200e}", "\u{200f}", "\u{061c}": nil
            case "\u{2212}": "-"
            default: signs.digits?.firstIndex(of: s).flatMap { Unicode.Scalar(UInt32(0x30 + $0)) } ?? s
            }
        }
        let out = string(bare)
        return signs.decimal == "." || signs.decimal == "," ? out : out.replacingOccurrences(of: signs.decimal, with: ".")
    }

    /// A figure grouped all through: `[1-9]\d{0,2}(G\d{3})+`, or a lakh
    /// locale's `[1-9]\d?(G\d{2})+G\d{3}`, with a sign before and decimals after.
    private static func isGrouped(_ text: [Unicode.Scalar], _ signs: Signs) -> Bool {
        guard signs.group != nil else { return false }
        var s = text[...]
        if s.first == "+" || s.first == "-" { s = s.dropFirst() }
        if let point = s.firstIndex(where: signs.starts) {
            guard s[s.index(after: point)...].allSatisfy(isDigit) else { return false }
            s = s[..<point]
        }
        let parts = s.split(omittingEmptySubsequences: false, whereSeparator: signs.groups)
        guard parts.count > 1, let first = parts.first, first.first != "0", parts.allSatisfy({ $0.allSatisfy(isDigit) }) else { return false }
        let rest = parts.dropFirst().map(\.count)
        if (1 ... 3).contains(first.count), rest.allSatisfy({ $0 == 3 }) { return true }
        return signs.lakh && (1 ... 2).contains(first.count) && rest.count > 1 && rest.last == 3 && rest.dropLast().allSatisfy { $0 == 2 }
    }

    /// `/^[+-]?\d+\.\d{3}$/`: what the app itself may have filled a field with.
    private static func isPlainThousandths(_ text: [Unicode.Scalar]) -> Bool {
        var s = text[...]
        if s.first == "+" || s.first == "-" { s = s.dropFirst() }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].count == 3 && parts.allSatisfy { $0.allSatisfy(isDigit) }
    }

    private static func isDigit(_ s: Unicode.Scalar) -> Bool { ("0" ... "9").contains(s) }

    private static func string(_ s: some Sequence<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: s)
        return String(view)
    }
}
