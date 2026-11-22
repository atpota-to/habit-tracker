import Foundation
import Testing
import TrackerKit

/// The number rows of 06 §5.1 (`toLocaleFixed`), then every `fixed` row of
/// `js-core-format.json`, in seven locales.
@Suite struct JSLocaleNumberTests {
    let enUS = JSCoreFixture.enUS

    @Test func fixedVectors() {
        #expect(JSLocaleNumber.fixed(1.005, digits: 2, locale: enUS) == "1.01")
        #expect(JSLocaleNumber.fixed(2.345, digits: 2, locale: enUS) == "2.35")
        #expect(JSLocaleNumber.fixed(0.125, digits: 2, locale: enUS) == "0.13")
        #expect(JSLocaleNumber.fixed(-0.004, digits: 2, locale: enUS) == "-0.00")
        #expect(JSLocaleNumber.fixed(1_234_567.0 / 100, digits: 2, locale: enUS) == "12,345.67")
        // 06 §2.0.2 and fact 10: half away from zero, and the minus kept on a zero.
        #expect(JSLocaleNumber.fixed(-1.005, digits: 2, locale: enUS) == "-1.01")
        #expect(JSLocaleNumber.fixed(-0.0, digits: 0, locale: enUS) == "-0")
        #expect(JSLocaleNumber.fixed(7, digits: 3, locale: enUS) == "7.000")
        #expect(JSLocaleNumber.fixed(9.995, digits: 2, locale: enUS) == "10.00")
        #expect(JSLocaleNumber.fixed(.nan, digits: 2, locale: enUS) == "NaN")
        #expect(JSLocaleNumber.fixed(-.infinity, digits: 2, locale: enUS) == "-∞")
    }

    @Test func plainIsFormatNum() {
        // 06 §5.1's `JSLocaleNumber.plain`, which is JSFormat.formatNum (00 §3.10).
        #expect(JSFormat.formatNum(2000.5, locale: enUS) == "2,000.5")
        #expect(JSFormat.formatNum(1234.56789, locale: enUS) == "1,234.568")
    }

    @Test func aLocalesOwnConventions() {
        #expect(JSLocaleNumber.fixed(1234.5, digits: 1, locale: Locale(identifier: "de_DE")) == "1.234,5")
        #expect(JSLocaleNumber.fixed(1234.5, digits: 1, locale: Locale(identifier: "fr_FR")) == "1\u{202F}234,5")
        // Spanish groups from five digits; India groups in twos after the first three.
        #expect(JSLocaleNumber.fixed(1234, digits: 0, locale: Locale(identifier: "es_ES")) == "1234")
        #expect(JSLocaleNumber.fixed(12345, digits: 0, locale: Locale(identifier: "es_ES")) == "12.345")
        #expect(JSLocaleNumber.fixed(1_234_567.891, digits: 2, locale: Locale(identifier: "en_IN")) == "12,34,567.89")
        // Swedish writes a real minus sign.
        #expect(JSLocaleNumber.fixed(-1234.5, digits: 1, locale: Locale(identifier: "sv_SE")) == "\u{2212}1\u{00A0}234,5")
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var fixed: [Row]
        struct Row: Decodable { var l: String; var x: String; var d: Int; var s: String }
    }

    @Test func fixedMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-format")
        var rows = Mismatches()
        var locales: Set<String> = []
        for row in fixture.fixed {
            locales.insert(row.l)
            let x = try JSCoreFixture.double(row.x)
            rows.checkText(JSLocaleNumber.fixed(x, digits: row.d, locale: Locale(identifier: row.l)), row.s,
                           "(\(x)).toLocaleString(\(row.l), \(row.d) digits)")
        }
        #expect(locales == ["en_US", "en_GB", "de_DE", "fr_FR", "es_ES", "en_IN", "sv_SE"])
        rows.report("JSLocaleNumber.fixed")
    }
}
