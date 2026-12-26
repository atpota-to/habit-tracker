// Scaled integers (docs/ios/port/01-model.md §3.5, §4.11, vectors §6.4;
// `src/utils/scale.js`). The rows marked Node were computed by Node 22,
// the `Scale.clamp(JSONValue)` rows (`.string("2")`, `.null`, `.bool(true)`)
// and the `jsNumber` rows (a caller's coercion) included.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ScaleTests {
    @Test func toStoredRows() {
        let rows: [(Double, Int?, Int?)] = [
            (1.5, 1, 15), (2.675, 2, 268), (1.005, 2, 100), (0.1 + 0.2, 1, 3), (-1.5, 0, -1), (-2.5, 0, -2),
            (2.5, 0, 3), (72.35, 1, 724), (3, 7, 3_000_000), (3.14159, -1, 3), (3.7, nil, 4),
            (1e21, 0, nil),
            // Node
            (-0.4, 0, 0), (9.2e18, 0, 9_200_000_000_000_000_000), (1e15, 6, nil), (.nan, 2, nil), (.infinity, 0, nil),
            (-.infinity, 0, nil), (0, 3, 0), (-0.0, 3, 0), (0.5, 0, 1), (-0.5, 0, 0),
            (0.49999999999999994, 0, 0), (123.4567, 3, 123_457), (-123.4565, 3, -123_456),
        ]
        for (value, scale, want) in rows {
            #expect(toStored(value, scale: scale) == want, "toStored(\(value), \(String(describing: scale)))")
        }
        // A scale that is not an integer clamps first (the JS takes any value).
        #expect(toStored(3.7, scale: Scale.clamp(Double.nan)) == 4)
        #expect(toStored(3.7, scale: Scale.clamp(2.9)) == 370)
        #expect(toStored(3.7, scale: Scale.clamp(-1.0)) == 4)
        #expect(toStored(1.5) == 2)
    }

    @Test func fromStoredRows() {
        let rows: [(Int, Int?, Double)] = [
            (15, 1, 1.5), (2675, 2, 26.75), (-25, 1, -2.5), (5, 0, 5), (1_234_567, 6, 1.234567), (7, 9, 0.000007),
            // Node
            (42, 1, 4.2), (1, 3, 0.001), (0, nil, 0),
        ]
        for (stored, scale, want) in rows {
            #expect(fromStored(stored, scale: scale) == want, "fromStored(\(stored), \(String(describing: scale)))")
            #expect(fromStored(Double(stored), scale: scale) == want)
        }
        #expect(fromStored(15) == 15)
        #expect(fromStored(1.25, scale: 1) == 0.125)
    }

    @Test func formatStoredRows() {
        let rows: [(Int, Int?, String)] = [
            (15, 1, "1.5"), (2675, 2, "26.75"), (-25, 1, "-2.5"), (5, 0, "5"), (1, 3, "0.001"), (5, 2, "0.05"),
            (125, 2, "1.25"), (-5, 1, "-0.5"), (0, 2, "0.00"), (1_234_567, 6, "1.234567"), (7, 9, "0.000007"),
            // Node: the quotient has too few bits for the integer's last digit here
            (8_215_986_821_699_064, 5, "82159868216.99065"), (-8_900_726_992_527_350, 6, "-8900726992.527349"),
            (4_503_599_627_370_497, 6, "4503599627.370497"),
        ]
        for (stored, scale, want) in rows {
            #expect(formatStored(stored, scale: scale) == want, "formatStored(\(stored), \(String(describing: scale)))")
        }
        #expect(formatStored(15, scale: Scale.clamp(0.5)) == "15")
        // Node: any double, through toFixed
        let doubles: [(Double, Int?, String)] = [
            (1.25, 1, "0.1"), (-0.4, 0, "-0"), (1e21, 0, "1e+21"), (-1e21, 2, "-10000000000000000000.00"),
            (.nan, 2, "NaN"), (2.5, 0, "3"), (-2.5, 0, "-3"),
        ]
        for (stored, scale, want) in doubles {
            #expect(formatStored(stored, scale: scale) == want, "formatStored(\(stored), \(String(describing: scale)))")
        }
    }

    @Test func clampJSONValue() {
        let rows: [(JSONValue?, Int)] = [
            (.int(2), 2), (.double(2.9), 2), (.string("2"), 0), (.null, 0), (nil, 0), (.int(-3), 0),
            (.int(9), 6), (.bool(true), 0), (.double(.nan), 0), (.double(.infinity), 0), (.array([.int(2)]), 0),
            (.object(["a": 1]), 0),
        ]
        for (scale, want) in rows {
            #expect(Scale.clamp(scale) == want, "clamp(\(String(describing: scale)))")
        }
        // A string scale is 0, so 3.7 rounds to 4 (`Number.isFinite("2")` is false).
        #expect(toStored(3.7, scale: Scale.clamp(JSONValue.string("2"))) == 4)
    }

    @Test func coercedValues() {
        // 01 §6.4: the caller coerces with jsNumber before toStored.
        #expect(toStored(jsNumber("4.2"), scale: 1) == 42)
        #expect(toStored(jsNumber(.null), scale: 1) == 0)
        #expect(toStored(jsNumber(.string("")), scale: 2) == 0)
        #expect(toStored(jsNumber(nil), scale: 1) == nil)
        #expect(toStored(jsNumber("abc"), scale: 1) == nil)
        #expect(fromStored(jsNumber("42"), scale: 1) == 4.2)
    }

    @Test func clamp() {
        #expect(Scale.clamp(2) == 2)
        #expect(Scale.clamp(2.9) == 2)
        #expect(Scale.clamp(nil as Int?) == 0)
        #expect(Scale.clamp(nil as Double?) == 0)
        #expect(Scale.clamp(-3) == 0)
        #expect(Scale.clamp(9) == 6)
        #expect(Scale.clamp(Double.nan) == 0)
        #expect(Scale.clamp(Double.infinity) == 0)
        #expect(Scale.clamp(-Double.infinity) == 0)
        #expect(Scale.clamp(-0.5) == 0)
        #expect(Scale.clamp(6.99) == 6)
        #expect(Scale.clamp(1e300) == 6)
        #expect(Scale.clamp(Int.min) == 0)
        #expect(Scale.pow10 == [1, 10, 100, 1000, 10000, 100_000, 1_000_000])
    }

    /// `jsRound`'s §6.4 rows (Math.round, ties toward +∞).
    @Test func jsRoundRows() {
        #expect(jsRound(0.49999999999999994) == 0)
        #expect(jsRound(0.5) == 1)
        #expect(jsRound(-0.5) == 0)
        #expect(jsRound(-0.5).sign == .minus)
        #expect(jsRound(-1.5) == -1)
        #expect(jsRound(1.5) == 2)
        #expect(jsRound(-2.6) == -3)
    }
}
