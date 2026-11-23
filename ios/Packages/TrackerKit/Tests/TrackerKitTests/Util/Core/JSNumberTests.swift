import Foundation
import Testing
import TrackerKit

/// 01 §6.5 (and the `jsRound` rows of §6.4), then every row of
/// `js-core-number.json`.
@Suite struct JSNumberTests {
    @Test func jsNumberStringVectors() {
        let rows: [(Double, String)] = [
            (5, "5"), (1.5, "1.5"), (0.1 + 0.2, "0.30000000000000004"), (1e21, "1e+21"), (1e-7, "1e-7"),
            (1.2345678901234568e20, "123456789012345680000"), (0.000001, "0.000001"), (5e-7, "5e-7"), (-0.0, "0"),
            (26.75, "26.75"), (100.0 / 3, "33.333333333333336"), (-2.5, "-2.5"), (1e16, "10000000000000000"),
            (1.23e-18, "1.23e-18"), (9_007_199_254_740_992, "9007199254740992"), (.nan, "NaN"), (.infinity, "Infinity"),
        ]
        for (x, want) in rows { #expect(jsNumberString(x) == want, "String(\(x))") }
        #expect(jsNumberString(-.infinity) == "-Infinity")
        // Exactly half way between two 17-digit candidates: the even one (ECMA-262).
        #expect(jsNumberString(2804449.60400390625) == "2804449.6040039062")
        #expect(jsNumberString(219279587856445.125) == "219279587856445.12")
        // 04 §2.0.2: goals.round(n) printed this way.
        for (x, want) in [(14.1, "14.1"), (20.0, "20"), (71.8, "71.8"), (0.82, "0.82")] { #expect(jsNumberString(x) == want) }
    }

    @Test func jsToFixedVectors() {
        let rows: [(Double, Int, String)] = [
            (1.25, 1, "1.3"), (0.125, 2, "0.13"), (-1.25, 1, "-1.3"), (2.5, 0, "3"), (1.005, 2, "1.00"), (1e21, 2, "1e+21"),
            (-0.001, 2, "-0.00"), (-0.0, 2, "0.00"), (0.5, 0, "1"), (-0.5, 0, "-1"), (1.45, 1, "1.4"), (8.345, 2, "8.35"),
            (1e-10, 3, "0.000"), (123.456, 0, "123"), (-1e21, 1, "-1e+21"),
            // 01 §4.11: the carry; 04 fact 8: the exact binary value.
            (9.996, 2, "10.00"), (2.345, 2, "2.35"),
        ]
        for (x, digits, want) in rows { #expect(jsToFixed(x, digits) == want, "(\(x)).toFixed(\(digits))") }
        #expect(jsToFixed(.nan, 2) == "NaN")
        #expect(jsToFixed(.infinity, 2) == "Infinity")
        // The digits argument is held to JS's 0...100.
        #expect(jsToFixed(1.5, -3) == "2")
        #expect(jsToFixed(0.5, 101) == jsToFixed(0.5, 100))
    }

    @Test func jsRoundVectors() {
        #expect(jsRound(0.49999999999999994) == 0)
        #expect(jsRound(0.5) == 1)
        #expect(jsRound(-0.5) == 0)
        #expect(jsRound(-0.5).sign == .minus)          // Math.round(-0.5) is -0
        #expect(jsRound(-1.5) == -1)
        #expect(jsRound(1.5) == 2)
        #expect(jsRound(-2.6) == -3)
        #expect(jsRound(2.5) == 3)
        #expect(jsRound(-2.5) == -2)
        #expect(jsRound(.nan).isNaN)
        #expect(jsRound(.infinity) == .infinity)
        #expect(jsRound(-.infinity) == -.infinity)
        // 01 §6.4: the products toStored rounds.
        #expect(jsRound(2.675 * 100) == 268)
        #expect(jsRound(1.005 * 100) == 100)
        #expect(jsRound(72.35 * 10) == 724)
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var round: [Round]
        var string: [Text]
        var fixed: [Fixed]
        struct Round: Decodable { var x: String; var r: String }
        struct Text: Decodable { var x: String; var s: String }
        struct Fixed: Decodable { var x: String; var d: Int; var s: String }
    }

    @Test func mathRoundMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-number")
        var rows = Mismatches()
        for row in fixture.round {
            let x = try JSCoreFixture.double(row.x)
            // Bit for bit, so -0 and NaN count; every NaN is one NaN.
            let got = jsRound(x)
            let want = try JSCoreFixture.double(row.r)
            rows.check(got.isNaN ? "NaN" : String(got.bitPattern, radix: 16), want.isNaN ? "NaN" : String(want.bitPattern, radix: 16),
                       "Math.round(\(x))")
        }
        rows.report("jsRound")
    }

    @Test func numberToStringMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-number")
        var rows = Mismatches()
        for row in fixture.string {
            let x = try JSCoreFixture.double(row.x)
            rows.check(jsNumberString(x), row.s, "String(\(row.x))")
        }
        rows.report("jsNumberString")
    }

    @Test func toFixedMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-number")
        var rows = Mismatches()
        for row in fixture.fixed {
            let x = try JSCoreFixture.double(row.x)
            rows.check(jsToFixed(x, row.d), row.s, "(\(x)).toFixed(\(row.d))")
        }
        rows.report("jsToFixed")
    }
}
