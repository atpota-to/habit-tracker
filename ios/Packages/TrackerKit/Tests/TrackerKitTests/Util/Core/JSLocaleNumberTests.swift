// JSLocaleNumber: `n.toLocaleString(locale, { minimumFractionDigits: d,
// maximumFractionDigits: d })` (docs/ios/port/06-utils-social.md §2.0, vectors
// §5.1; 00-conventions §3.10, where `plain` became JSFormat.formatNum). The
// rows marked Node were computed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSLocaleNumberTests {
    static let enUS = Locale(identifier: "en_US")

    // MARK: 06 §5.1

    @Test func fixedRoundsTheShortestDecimalHalfAway() {
        #expect(JSLocaleNumber.fixed(1.005, digits: 2, locale: Self.enUS) == "1.01")
        #expect(JSLocaleNumber.fixed(2.345, digits: 2, locale: Self.enUS) == "2.35")
        #expect(JSLocaleNumber.fixed(0.125, digits: 2, locale: Self.enUS) == "0.13")
        #expect(JSLocaleNumber.fixed(-0.004, digits: 2, locale: Self.enUS) == "-0.00")
        #expect(JSLocaleNumber.fixed(1_234_567 / 100, digits: 2, locale: Self.enUS) == "12,345.67")
    }

    /// 06 §5.1's `JSLocaleNumber.plain` rows, now `JSFormat.formatNum` (00 §3.10).
    @Test func plainIsFormatNum() {
        #expect(JSFormat.formatNum(2000.5, locale: Self.enUS) == "2,000.5")
        #expect(JSFormat.formatNum(1234.56789, locale: Self.enUS) == "1,234.568")
    }

    // MARK: Node

    static let fixedRows: [(Double, Int, String)] = [
        (0, 0, "0"), (-0.0, 2, "-0.00"), (2.5, 0, "3"), (-2.5, 0, "-3"), (1.45, 1, "1.5"), (8.345, 2, "8.35"),
        (1e21, 0, "1,000,000,000,000,000,000,000"), (0.1 + 0.2, 4, "0.3000"), (999.995, 2, "1,000.00"),
        (1234.5, 4, "1,234.5000"), (-1234.5, 1, "-1,234.5"), (.nan, 2, "NaN"), (.infinity, 2, "∞"),
    ]

    @Test func fixedMatchesNode() {
        for (n, digits, want) in Self.fixedRows {
            #expect(JSLocaleNumber.fixed(n, digits: digits, locale: Self.enUS) == want, "(\(n)).toLocaleString(en-US, \(digits))")
        }
    }

    @Test func fixedInOtherLocales() {
        #expect(JSLocaleNumber.fixed(12345.678, digits: 2, locale: Locale(identifier: "de_DE")) == "12.345,68")
        #expect(JSLocaleNumber.fixed(12345.678, digits: 2, locale: Locale(identifier: "fr_FR")) == "12\u{202F}345,68")
        #expect(JSLocaleNumber.fixed(12345.678, digits: 2, locale: Locale(identifier: "es_ES")) == "12.345,68")
        #expect(JSLocaleNumber.fixed(1234.5, digits: 1, locale: Locale(identifier: "es_ES")) == "1234,5")
        #expect(JSLocaleNumber.fixed(12345.678, digits: 2, locale: Locale(identifier: "ar_EG")) == "١٢٬٣٤٥٫٦٨")
    }
}
