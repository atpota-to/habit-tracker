import Foundation
import Testing
import TrackerKit

/// `Readings` (04 §2.11, §3.6). For now the two number voices of 04
/// §2.11.1, `fmtReal` (and its locale-only static, which `ChartFormat`
/// reads) and `fmtShort`, with 04 §5.11's rows of them and the web's answers
/// in en-US and de-DE (`js-projects-numbers*.json`). Unit 2g2 adds the
/// readers' cases.
@Suite struct ReadingsTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSProjectsFixture
    private static let readings = Readings(cal: X.london, locale: Locale(identifier: "en_US"))

    // MARK: - 04 §5.11

    @Test func fmtRealOfNothing() {
        #expect(Self.readings.fmtReal(nil) == "" && Readings.fmtReal(nil, locale: Self.readings.locale) == "")
        // `fmtReal('x')`: Number('x') is NaN.
        #expect(Self.readings.fmtReal(.nan) == "")
        #expect(Self.readings.fmtReal(.infinity, scale: 1) == "" && Self.readings.fmtShort(-.infinity) == "")
        #expect(Self.readings.fmtShort(nil, scale: 2) == "")
    }

    @Test(arguments: [
        (14.1, 1, "14.1", "14.1"), (20, 1, "20.0", "20"), (5.9, 1, "5.9", "5.9"), (1250, 0, "1,250", "1,250"),
        (0.1 + 0.2, 1, "0.3", "0.3"), (71.4, 2, "71.40", "71.4"), (2.345, 2, "2.35", "2.35"), (1.005, 2, "1.00", "1"),
        (19.999, 1, "20.0", "20"), (1234.5, 1, "1234.5", "1234.5"), (7, 3, "7.000", "7"), (7, 4, "7.000", "7"),
    ] as [(Double, Int, String, String)])
    func theTwoVoices(n: Double, scale: Int, real: String, short: String) {
        #expect(Self.readings.fmtReal(n, scale: scale) == real)
        #expect(Readings.fmtReal(n, scale: scale, locale: Self.readings.locale) == real)
        #expect(Self.readings.fmtShort(n, scale: scale) == short)
    }

    /// The defaults are scale 0: `formatNum`, which groups.
    @Test func theDefaultScaleIsZero() {
        #expect(Self.readings.fmtReal(1234.5) == "1,234.5" && Self.readings.fmtShort(1234.5) == "1,234.5")
        #expect(Self.readings.fmtReal(-0.04, scale: 1) == "-0.0" && Self.readings.fmtShort(-0.04, scale: 1) == "-0")
    }

    // MARK: - The web's answers

    @Test func theWebsAnswersInEnUS() throws {
        let fixture = try X.load("js-projects-numbers")
        var m = Mismatches()
        for row in try F.lists(fixture["cases"]) {
            let n = try F.num(row[0])
            let scale = try F.int(row[1])
            m.checkText(Self.readings.fmtReal(n, scale: scale), try F.string(row[2]), "fmtReal(\(F.text(n)), \(scale))")
            m.checkText(Readings.fmtReal(n, scale: scale, locale: Self.readings.locale), try F.string(row[2]),
                        "static fmtReal(\(F.text(n)), \(scale))")
            m.checkText(Self.readings.fmtShort(n, scale: scale), try F.string(row[3]), "fmtShort(\(F.text(n)), \(scale))")
        }
        m.report("readings.js number voices, en-US")
        X.note("readings.js number voices, en-US", m)
    }

    /// In de-DE, where the full stop groups, 00 I-28's fix shows: the JS
    /// strips the zeros of `1.250` (a thousand two hundred and fifty) to
    /// `1.25`; the port strips a `toFixed` figure only, so its `fmtShort` is
    /// then its `fmtReal`. Every other answer is the JS's.
    @Test func theWebsAnswersInDeDE() throws {
        let fixture = try X.load("js-projects-numbers-de")
        let readings = Readings(cal: X.london, locale: Locale(identifier: "de_DE"))
        var m = Mismatches()
        var fixed = 0
        for row in try F.lists(fixture["cases"]) {
            let n = try F.num(row[0])
            let scale = try F.int(row[1])
            let real = try F.string(row[2])
            var short = try F.string(row[3])
            m.checkText(readings.fmtReal(n, scale: scale), real, "fmtReal(\(F.text(n)), \(scale))")
            m.checkText(Readings.fmtReal(n, scale: scale, locale: readings.locale), real, "static fmtReal(\(F.text(n)), \(scale))")
            if scale <= 0, short != real {
                fixed += 1
                short = real
            }
            m.checkText(readings.fmtShort(n, scale: scale), short, "fmtShort(\(F.text(n)), \(scale))")
        }
        m.report("readings.js number voices, de-DE")
        X.note("readings.js number voices, de-DE", m)
        #expect(fixed > 0, "the fixture no longer holds a figure that I-28's fix changes")
    }
}
