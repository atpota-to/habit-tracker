// Math.round, Number#toString and Number#toFixed (docs/ios/port/01-model.md
// §4.11, vectors §6.5; 00-conventions §3.10). The rows marked Node were
// computed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSNumberTests {
    // MARK: jsNumberString (01 §6.5)

    static let stringRows: [(Double, String)] = [
        (5, "5"), (1.5, "1.5"), (0.1 + 0.2, "0.30000000000000004"), (1e21, "1e+21"), (1e-7, "1e-7"),
        (1.2345678901234568e20, "123456789012345680000"), (0.000001, "0.000001"), (5e-7, "5e-7"), (-0.0, "0"),
        (26.75, "26.75"), (100.0 / 3, "33.333333333333336"), (-2.5, "-2.5"), (1e16, "10000000000000000"),
        (1.23e-18, "1.23e-18"), (9_007_199_254_740_992, "9007199254740992"),
        (.nan, "NaN"), (.infinity, "Infinity"), (-.infinity, "-Infinity"),
        // Node
        (.leastNonzeroMagnitude, "5e-324"), (1.7976931348623157e308, "1.7976931348623157e+308"),
        (999_999_999_999_999_868_928, "999999999999999900000"), (1.5e-7, "1.5e-7"), (-1e-7, "-1e-7"),
        (4.35, "4.35"), (0x1p70, "1.1805916207174113e+21"), (-1.5e300, "-1.5e+300"),
        (1e20, "100000000000000000000"), (123_456_789.12345679, "123456789.12345679"),
    ]

    @Test func numberString() {
        for (x, want) in Self.stringRows {
            #expect(jsNumberString(x) == want, "\(x)")
        }
    }

    // MARK: jsToFixed (01 §6.5)

    static let fixedRows: [(Double, Int, String)] = [
        (1.25, 1, "1.3"), (0.125, 2, "0.13"), (-1.25, 1, "-1.3"), (2.5, 0, "3"), (1.005, 2, "1.00"),
        (1e21, 2, "1e+21"), (-0.001, 2, "-0.00"), (-0.0, 2, "0.00"), (0.5, 0, "1"), (-0.5, 0, "-1"),
        (1.45, 1, "1.4"), (8.345, 2, "8.35"), (1e-10, 3, "0.000"), (123.456, 0, "123"), (-1e21, 1, "-1e+21"),
        // Node: the decision is on the exact binary value, half up
        (1.0005, 3, "1.000"), (2.0015, 3, "2.002"), (9.995, 2, "9.99"), (9.996, 2, "10.00"),
        (-0.0005, 3, "-0.001"), (-0.0004, 3, "-0.000"), (1e20, 2, "100000000000000000000.00"),
        (999_999_999_999_999_868_928, 0, "999999999999999868928"), (1.23e-10, 20, "0.00000000012300000000"),
        (0.000001, 7, "0.0000010"), (4_503_599_627_370_495.5, 0, "4503599627370496"),
        (-4_503_599_627_370_495.5, 0, "-4503599627370496"), (123.456, 10, "123.4560000000"),
        (0.1 + 0.2, 20, "0.30000000000000004441"), (.nan, 2, "NaN"), (.infinity, 1, "Infinity"),
    ]

    @Test func toFixed() {
        for (x, digits, want) in Self.fixedRows {
            #expect(jsToFixed(x, digits) == want, "(\(x)).toFixed(\(digits))")
        }
        #expect(jsToFixed(.leastNonzeroMagnitude, 100) == "0." + String(repeating: "0", count: 100))
    }

    // MARK: jsPrecision (Node: `Number(x.toPrecision(digits))`)

    static let precisionRows: [(Double, Int, Double)] = [
        (3.2497713353806144, 12, 3.24977133538), (1.0 / 3.6, 12, 0.277777777778), (1609.344, 12, 1609.344),
        (123_456_789_012_345.6, 12, 123_456_789_012_000), (1.0005, 4, 1), (0.000001234567890123, 12, 0.00000123456789012),
        (1e21, 12, 1e21), (5e-324, 12, 5e-324), (1.7976931348623157e308, 3, .infinity), (-9.9999999999995, 12, -10),
        (999_999_999_999.5, 12, 1e12), (2.5, 1, 3), (-2.5, 1, -3), (1.25, 2, 1.3), (0.1 + 0.2, 16, 0.3), (0, 12, 0),
        (-0.0, 12, 0), (123.456, 2, 120), (9.995, 3, 9.99), (.infinity, 12, .infinity),
    ]

    @Test func precision() {
        for (x, digits, want) in Self.precisionRows {
            #expect(jsPrecision(x, digits) == want, "(\(x)).toPrecision(\(digits))")
        }
        #expect(jsPrecision(.nan, 12).isNaN)
    }

    // MARK: jsRound (Node)

    static let roundRows: [(Double, Double)] = [
        (-0.5, -0.0), (-1.5, -1), (-2.5, -2), (2.5, 3), (0.5, 1), (0.49999999999999994, 0),
        (-0.49999999999999994, -0.0), (4_503_599_627_370_495.5, 4_503_599_627_370_496),
        (-4_503_599_627_370_495.5, -4_503_599_627_370_495), (-0.2, -0.0), (1e300, 1e300),
        (-3.5000000000000004, -4), (0, 0), (-0.0, -0.0),
    ]

    @Test func roundHalfUpKeepsNegativeZero() {
        for (x, want) in Self.roundRows {
            let got = jsRound(x)
            #expect(got == want && got.sign == want.sign, "Math.round(\(x)) = \(got)")
        }
        #expect(jsRound(.nan).isNaN)
        #expect(jsRound(.infinity) == .infinity)
    }
}
