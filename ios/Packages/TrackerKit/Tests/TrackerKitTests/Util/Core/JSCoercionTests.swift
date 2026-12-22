// JS coercions (docs/ios/port/00-conventions.md §3.10; 01-model.md §4.1):
// `jsTruthy`, `jsNumber`, `jsString`. Every expected value was computed by
// Node 22 (`!!x`, `Number(x)`, `String(x)`) at web HEAD. 00 §4.6 names no
// suite for Util/Core/JSCoercion.swift; this one mirrors its source file.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSCoercionTests {
    /// Equal as JS numbers compare in a test: NaN equals NaN, and -0 is told
    /// apart from 0.
    private func same(_ a: Double, _ b: Double) -> Bool {
        if a.isNaN || b.isNaN { return a.isNaN && b.isNaN }
        return a == b && a.sign == b.sign
    }

    @Test func stringToNumberNodeRows() {
        let rows: [(String, Double)] = [
            ("", 0), (" ", 0), ("  12  ", 12), ("\u{a0}12\u{feff}", 12), ("\u{2028} 7 \u{3000}", 7),
            ("\u{85} 7", .nan), ("\u{200b}7", .nan),
            ("4.2", 4.2), ("42", 42), ("-90", -90), ("+5", 5), (".5", 0.5), ("5.", 5), ("-.5e1", -5),
            ("1e1", 10), ("1E-2", 0.01),
            ("1e", .nan), ("e1", .nan), (".", .nan), ("+", .nan), ("-", .nan),
            ("0x10", 16), ("0X1a", 26), ("0x", .nan), ("0xg", .nan), ("-0x10", .nan), ("+0x10", .nan),
            ("0b11", 3), ("0B102", .nan), ("0o7", 7), ("0O8", .nan), ("0o", .nan), ("00012", 12),
            ("1_0", .nan), ("\u{2212}5", .nan),
            ("Infinity", .infinity), ("-Infinity", -.infinity), ("+Infinity", .infinity),
            ("infinity", .nan), ("Inf", .nan), ("NaN", .nan), ("nan", .nan), ("inf", .nan),
            ("1e1000", .infinity), ("-1e1000", -.infinity), ("1e-1000", 0),
            ("0x1p3", .nan), ("12abc", .nan), ("abc", .nan), ("1,650", .nan), ("3.1", 3.1),
            ("9007199254740993", 9_007_199_254_740_992),
            ("0x20000000000001", 9_007_199_254_740_992),   // a tie: to even
            ("0x20000000000003", 9_007_199_254_740_996),   // a tie: to even, up
            ("0x1fffffffffffff8", 0x1p57),                 // 144115188075855870 in JS
            ("0b" + String(repeating: "1", count: 60), 0x1p60),   // 1152921504606847000 in JS
            ("0x" + String(repeating: "f", count: 300), .infinity),
            ("0.1e-6", 1e-7), ("-0", -0.0), ("\u{661}\u{662}", .nan), ("1 2", .nan), ("0.0000001", 1e-7),
            ("123456789012345678901234567890", 1.2345678901234568e+29),
        ]
        for (text, want) in rows {
            let got = jsNumber(string: text)
            #expect(same(got, want), "Number(\(text.debugDescription)) = \(got), want \(want)")
            #expect(same(jsNumber(.string(text)), want))
        }
    }

    @Test func valueNodeRows() {
        // value, Number(value), String(value), !!value
        let rows: [(JSONValue?, Double, String, Bool)] = [
            (.null, 0, "null", false), (true, 1, "true", true), (false, 0, "false", false),
            (0, 0, "0", false), (.double(-0.0), -0.0, "0", false), (1, 1, "1", true), (-1, -1, "-1", true),
            (1.5, 1.5, "1.5", true), (.double(.nan), .nan, "NaN", false),
            ("", 0, "", false), ("a", .nan, "a", true), ("0", 0, "0", true), ("false", .nan, "false", true),
            ([], 0, "", true), ([0], 0, "0", true), ([5], 5, "5", true), (["  7 "], 7, "  7 ", true),
            ([.null], 0, "", true), ([[]], 0, "", true), ([[5]], 5, "5", true), ([1, 2], .nan, "1,2", true),
            ([true], .nan, "true", true), ([[:]], .nan, "[object Object]", true),
            ([:], .nan, "[object Object]", true), (["a": 1], .nan, "[object Object]", true),
            ([.null, 1], .nan, ",1", true), ([[1, 2], 3], .nan, "1,2,3", true),
            ([1.5e21], 1.5e21, "1.5e+21", true), (1e21, 1e21, "1e+21", true), (1e-7, 1e-7, "1e-7", true),
            (9_007_199_254_740_992, 9_007_199_254_740_992, "9007199254740992", true),
            (-1e-7, -1e-7, "-1e-7", true),
            (nil, .nan, "undefined", false),
        ]
        for (value, number, string, truthy) in rows {
            let label = String(describing: value)
            #expect(same(jsNumber(value), number), "Number(\(label)) = \(jsNumber(value))")
            #expect(jsString(value) == string, "String(\(label))")
            #expect(jsTruthy(value) == truthy, "!!\(label)")
        }
    }

    @Test func extraTruthyRows() {
        // Node: !!0.0, !!-1.5, !!Infinity, !!" ".
        #expect(!jsTruthy(.double(0)))
        #expect(jsTruthy(.double(-1.5)))
        #expect(jsTruthy(.double(.infinity)))
        #expect(jsTruthy(" "))
    }

    /// A list inside a list, and the deepest one a record can hold, on a
    /// 512 KB stack.
    @Test func nestedListsAsText() async throws {
        // Node: String([1, [2, null, [], [3, [null]]], {}, [[]], "a,b"]).
        let list: JSONValue = [1, [2, .null, [], [3, [.null]]], [:], [[]], "a,b"]
        #expect(jsString(list) == "1,2,,,3,,[object Object],,a,b")
        #expect(jsString([[.null], [[], []]]) == ",,")
        let deep = String(repeating: "[", count: 500) + "7" + String(repeating: "]", count: 500)
        let value = try TrackerJSON.decode(Data(deep.utf8))
        let read = await withCheckedContinuation { (done: CheckedContinuation<(String, Double), Never>) in
            let thread = Thread { done.resume(returning: (jsString(value), jsNumber(value))) }
            thread.stackSize = 512 * 1024
            thread.start()
        }
        #expect(read.0 == "7" && read.1 == 7)
    }

    @Test func intPastDoublePrecisionPrintsAsJSHoldsIt() {
        // JS holds 9007199254740993 as …992; String() prints that.
        #expect(jsString(.int(9_007_199_254_740_993)) == "9007199254740992")
        #expect(same(jsNumber(.int(9_007_199_254_740_993)), 9_007_199_254_740_992))
    }
}
