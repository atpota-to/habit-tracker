// How a typed number is read (`scale.js`' `typedNumber`, `typedDigits`,
// `plainFigure`; docs/ios/port/04-utils-core.md §2.3): the cases of
// `scripts/check-units.mjs`, and every number a field can be filled with.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TypedNumberTests {
    static let locales = ["en-US", "en-GB", "de-DE", "fr-FR", "hi-IN"]

    static func reads(_ locale: String?, _ places: Int?, _ cases: [(String, Double)], sourceLocation: SourceLocation = #_sourceLocation) {
        for (text, n) in cases {
            let read = typedNumber(text, locale: locale.map(Locale.init(identifier:)), places: places)
            #expect(read == n || read.isNaN && n.isNaN, "\(locale ?? "no locale"), \(text) is \(n), not \(read)", sourceLocation: sourceLocation)
        }
    }

    @Test func theSameInEveryLanguage() {
        let same: [(String, Double)] = [
            ("1500", 1500), ("71.4", 71.4), ("7,5", 7.5), ("10,25", 10.25), ("0,500", 0.5), (" 12 ", 12), ("-4", -4), ("", 0),
            ("lots", .nan), ("1,2,3", .nan), ("1e400", .infinity),
        ]
        for locale in Self.locales + [nil] { Self.reads(locale, 1, same) }
    }

    @Test func groupedAsItsLanguageGroups() {
        for locale in ["en-US", "en-GB", "hi-IN"] {
            Self.reads(locale, 3, [
                ("1,500", 1500), ("12,000", 12000), ("1,234.5", 1234.5), ("1,234,567", 1_234_567), ("-1,500", -1500), ("1,500.", 1500),
                ("1.500", 1.5),
            ])
        }
        Self.reads("en-US", 0, [("12,34,567", .nan), ("01,500", 1.5), ("1,50", 1.5)])
        Self.reads("hi-IN", 2, [("12,34,567", 1_234_567), ("12,34,567.25", 1_234_567.25), ("1,00,000", 100_000)])
        for space in [" ", "\u{a0}", "\u{202f}", "\u{2009}"] {
            Self.reads("fr-FR", 2, [("1\(space)500", 1500), ("1\(space)234\(space)567,5", 1_234_567.5), ("12\(space)000.5", 12000.5)])
        }
        Self.reads("fr-FR", 2, [("1,500", 1.5)])
        Self.reads("de-CH", 2, [("1'500.5", 1500.5), ("1’500", 1500)])
        Self.reads("sv-SE", 0, [("\u{2212}1 500", -1500)])
        Self.reads("ar-EG", 2, [("١٬٥٠٠٫٥", 1500.5), ("٧٫٥", 7.5)])
        Self.reads("ne-NP", 2, [("१,५००", 1500), ("१२,३४,५६७.५", 1_234_567.5)])
        Self.reads(nil, 2, [("1,500", 1.5)])
    }

    /// A comma is the decimal sign, a point the thousands where it can only be:
    /// in a field of three places it is what the app filled it with.
    @Test func german() {
        Self.reads("de-DE", 2, [
            ("1,500", 1.5), ("1.500", 1500), ("12.000", 12000), ("1.234,5", 1234.5), ("1.234.567", 1_234_567), ("71.4", 71.4), ("0.500", 0.5),
        ])
        for places in [3, 6, nil] { Self.reads("de-DE", places, [("1.500", 1.5), ("1.500,5", 1500.5), ("1.234.567", 1_234_567)]) }
    }

    @Test func whatAStepperTakes() {
        func digits(_ text: String, _ locale: String? = nil, places: Int = 0) -> String {
            TypedNumber.digits(text, locale: locale.map(Locale.init(identifier:)), places: places)
        }
        #expect(digits("1.250 km", "de-DE") == "1250" && digits("1,5a", places: 1) == "1,5" && digits("٢٥", "ar-EG") == "25")
        #expect(digits("a1b2.5,c", places: 1) == "12.5," && digits("a1b2.5,c") == "125" && digits("-3 km", places: 2) == "3")
        #expect(digits("\u{0663}4", "en-US") == "4", "another language's digit is not one")
    }

    /// A field is written over only where something in it can't stay: never
    /// under a hand typing its own digits.
    @Test func whatAFieldIsWrittenOverWith() {
        func cleaned(_ text: String, _ locale: String, places: Int = 0) -> String? {
            TypedNumber.cleaned(text, locale: Locale(identifier: locale), places: places)
        }
        #expect(cleaned("\u{0661}\u{0662}\u{0663}", "ar-EG") == nil && cleaned("\u{0661}\u{066B}\u{0665}", "ar-EG", places: 1) == nil)
        #expect(cleaned("120", "en-US") == nil && cleaned("", "en-US") == nil && cleaned("1,5", "de-DE", places: 1) == nil)
        #expect(cleaned("12a4", "en-US") == "124" && cleaned("1.200", "de-DE") == "1200" && cleaned("\u{0661}a\u{0662}", "ar-EG") == "12")
        #expect(cleaned("\u{0661}\u{0662}", "en-US") == "")
    }

    @Test func theViewersOwnDigits() {
        #expect(TypedNumber.latinDigits("٥٢:١٠", locale: Locale(identifier: "ar-EG")) == "52:10")
        #expect(TypedNumber.latinDigits("٥٢:10", locale: Locale(identifier: "en-US")) == "٥٢:10" && TypedNumber.latinDigits("1h 5m", locale: nil) == "1h 5m")
    }

    @Test func aPlainFigure() {
        #expect(TypedNumber.plain(12500) == "12500" && TypedNumber.plain(71.4, places: 2) == "71.4" && TypedNumber.plain(1.005, places: 2) == "1")
        #expect(TypedNumber.plain(-0.001, places: 2) == "0" && TypedNumber.plain(.nan) == "" && TypedNumber.plain(2.5, places: -1) == "3")
    }

    /// What a field is filled with reads back, whoever reads it; and the figure
    /// as their language writes it, but for the one German has two ways.
    @Test func roundTrips() {
        var random = Mulberry32(17), wrong: [String] = []
        for id in Self.locales + ["de-CH", "sv-SE", "ar-EG"] {
            let locale = Locale(identifier: id), us = Locale(identifier: "en-US")
            for _ in 0 ..< 2000 {
                let places = random.next(7), size = pow(10, Double(random.next(8)))
                let some = Double(random.next(1_000_000)) / 1_000_000 * size * (random.next(5) == 0 ? -1 : 1)
                let v = jsNumber(string: jsToFixed(some, places))
                func printed(_ l: Locale) -> String { JSLocaleNumber.format(v, minimumFractionDigits: 0, maximumFractionDigits: places, locale: l) }
                var fills = [TypedNumber.plain(v, places: places), jsToFixed(v, places)]
                let own = printed(locale)
                if !(id == "de-DE" && places >= 3 && own.split(separator: ".").count == 2 && own.suffix(4).first == ".") { fills.append(own) }
                if id.hasPrefix("en") || id.hasPrefix("hi") { fills.append(printed(us)) }
                for text in fills where typedNumber(text, locale: locale, places: places) != v { wrong.append("\(id) \(places): \(text) for \(v)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(5))")
    }
}
