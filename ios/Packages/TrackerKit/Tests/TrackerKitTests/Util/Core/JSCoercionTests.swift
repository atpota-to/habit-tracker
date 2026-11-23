import Foundation
import Testing
import TrackerKit

/// `!!x`, `Number(x)` and `String(x)` over a record's values (00 §3.10,
/// 01 §4.2), then every row of `js-core-coercion.json`.
@Suite struct JSCoercionTests {
    /// A double bit for bit, so -0 counts; every NaN is one NaN.
    private static func bits(_ x: Double) -> String {
        x.isNaN ? "NaN" : String(x.bitPattern, radix: 16)
    }

    private static func bits(hex: String) throws -> String {
        bits(try JSCoreFixture.double(hex))
    }

    /// 01 §4.2's rule for `jsNumber`, case by case.
    @Test func numberVectors() {
        #expect(jsNumber(nil).isNaN)                               // undefined
        #expect(jsNumber(.null) == 0)
        #expect(jsNumber(.bool(true)) == 1)
        #expect(jsNumber(.bool(false)) == 0)
        #expect(jsNumber(.int(7)) == 7)
        #expect(jsNumber(.int(-3)) == -3)
        #expect(jsNumber(.double(2.5)) == 2.5)
        #expect(jsNumber(.double(.nan)).isNaN)
        #expect(jsNumber(.double(-0.0)).sign == .minus)
        #expect(jsNumber(.string("")) == 0)
        #expect(jsNumber("   ") == 0)
        #expect(jsNumber("4.2") == 4.2)
        #expect(jsNumber("42") == 42)
        #expect(jsNumber(" 12 ") == 12)                            // trimmed
        #expect(jsNumber("\u{A0}12\u{FEFF}") == 12)                // of everything `trim` strips
        #expect(jsNumber("\u{200B}12").isNaN)                      // which a zero-width space is not
        #expect(jsNumber("0x1A") == 26)
        #expect(jsNumber("Infinity") == .infinity)
        #expect(jsNumber("-Infinity") == -.infinity)
        #expect(jsNumber("abc").isNaN)
        #expect(jsNumber("12px").isNaN)
        #expect(jsNumber("1,5").isNaN)
        #expect(jsNumber(.array([])) == 0)                         // String([]) is ""
        #expect(jsNumber(.array([5])) == 5)
        #expect(jsNumber(.array(["5"])) == 5)
        #expect(jsNumber(.array([.null])) == 0)
        #expect(jsNumber(.array([1, 2])).isNaN)                    // "1,2"
        #expect(jsNumber(.array([true])).isNaN)                    // "true"
        #expect(jsNumber(.object([:])).isNaN)
        #expect(jsNumber(.object(["value": 5])).isNaN)
    }

    /// The spellings `Double(_: String)` reads differently from `Number()`:
    /// the reason `jsNumber` does not use it.
    @Test func aStringIsReadAsJSReadsIt() {
        for text in ["inf", "-inf", "INF", "infinity", "nan", "NaN", "0x1p3", "1_000", "+0x10", "-0x10", ".", "+", "e5", "1e", "5e+"] {
            #expect(jsNumber(.string(text)).isNaN, "Number(\"\(text)\")")
        }
        #expect(jsNumber("0b11") == 3)
        #expect(jsNumber("0o17") == 15)
        #expect(jsNumber("0XfF") == 255)
        #expect(jsNumber("010") == 10)                             // not octal
        #expect(jsNumber(" 1") == 1)
        #expect(jsNumber("1\n") == 1)
        #expect(jsNumber(".5") == 0.5)
        #expect(jsNumber("5.") == 5)
        #expect(jsNumber("+.5e1") == 5)
        #expect(jsNumber("1e3") == 1000)
        #expect(jsNumber("1E-3") == 0.001)
        #expect(jsNumber("-0").sign == .minus)
        #expect(jsNumber("-0") == 0)
        #expect(jsNumber("1e400") == .infinity)
        #expect(jsNumber("-1e400") == -.infinity)
        #expect(jsNumber("1e-400") == 0)
        #expect(jsNumber("1e99999999999999999999") == .infinity)   // an exponent no Int holds
        #expect(jsNumber("0e99999999999999999999") == 0)
    }

    /// The nearest double to the exact decimal, the even one from half way.
    @Test func aStringRoundsToTheNearestDouble() {
        #expect(jsNumber("0.1") == 0.1)
        #expect(jsNumber("0.30000000000000004") == 0.1 + 0.2)
        #expect(jsNumber("1e23") == 1e23)
        #expect(jsNumber("9007199254740993") == 9_007_199_254_740_992)                     // half way: the even one, down
        #expect(jsNumber("9007199254740995") == 9_007_199_254_740_996)                     // half way: the even one, up
        #expect(jsNumber("9007199254740993.000000000000000000000000000001") == 9_007_199_254_740_994)
        #expect(jsNumber("9007199254740992.999999999999999999999999999999") == 9_007_199_254_740_992)
        #expect(jsNumber("0x20000000000001") == 9_007_199_254_740_992)
        #expect(jsNumber("0x20000000000003") == 9_007_199_254_740_996)
        #expect(jsNumber("1.7976931348623157e308") == .greatestFiniteMagnitude)
        #expect(jsNumber("1.797693134862315807e308") == .greatestFiniteMagnitude)          // just under half way to 2^1024
        #expect(jsNumber("1.797693134862315808e308") == .infinity)
        #expect(jsNumber("5e-324") == .leastNonzeroMagnitude)
        #expect(jsNumber("2.4703282292062327e-324") == 0)                                  // just under half of it
        #expect(jsNumber("2.4703282292062328e-324") == .leastNonzeroMagnitude)
        #expect(jsNumber("2.2250738585072014e-308") == .leastNormalMagnitude)
        #expect(jsNumber("2.2250738585072011e-308") == Double(bitPattern: 0x000F_FFFF_FFFF_FFFF))   // the largest subnormal
    }

    @Test func truthyVectors() {
        #expect(!jsTruthy(nil))
        #expect(!jsTruthy(.null))
        #expect(!jsTruthy(.bool(false)))
        #expect(jsTruthy(.bool(true)))
        #expect(!jsTruthy(.int(0)))
        #expect(jsTruthy(.int(-1)))
        #expect(!jsTruthy(.double(0)))
        #expect(!jsTruthy(.double(-0.0)))
        #expect(!jsTruthy(.double(.nan)))
        #expect(jsTruthy(.double(0.5)))
        #expect(jsTruthy(.double(.infinity)))
        #expect(!jsTruthy(.string("")))
        #expect(jsTruthy(.string(" ")))
        #expect(jsTruthy(.string("0")))                            // a string, so true
        #expect(jsTruthy(.string("false")))
        #expect(jsTruthy(.array([])))
        #expect(jsTruthy(.object([:])))
    }

    @Test func stringVectors() {
        #expect(jsString(nil) == "undefined")
        #expect(jsString(.null) == "null")
        #expect(jsString(.bool(true)) == "true")
        #expect(jsString(.bool(false)) == "false")
        #expect(jsString(.int(123)) == "123")                      // 01 §4.14: String(123)
        #expect(jsString(.int(-5)) == "-5")
        #expect(jsString(.double(5)) == "5")                       // not "5.0"
        #expect(jsString(.double(1.5)) == "1.5")
        #expect(jsString(.double(1e21)) == "1e+21")
        #expect(jsString(.double(-0.0)) == "0")
        #expect(jsString(.double(.nan)) == "NaN")
        #expect(jsString(.string("Run")) == "Run")
        #expect(jsString(.string("")) == "")
        #expect(jsString(.array([])) == "")
        #expect(jsString(.array([1, .null, [2, 3]])) == "1,,2,3")
        #expect(jsString(.array([.null])) == "")
        #expect(jsString(.array(["a", true, 1.5])) == "a,true,1.5")
        #expect(jsString(.array([.object([:])])) == "[object Object]")
        #expect(jsString(.object(["a": 1])) == "[object Object]")
        // Past 2^53 a whole number is the double JS holds for it.
        #expect(jsString(.int(9_007_199_254_740_993)) == "9007199254740992")
        #expect(jsString(.int(.max)) == "9223372036854776000")
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var undefined: Three
        var values: [Value]
        var numbers: [Number]
        var wholes: [Whole]
        var strings: [Text]

        struct Three: Decodable { var n: String; var s: String; var t: Bool }
        struct Value: Decodable { var v: JSONValue; var n: String; var s: String; var t: Bool }
        struct Number: Decodable { var x: String; var n: String; var s: String; var t: Bool }
        struct Whole: Decodable { var i: String; var n: String; var s: String; var t: Bool }
        struct Text: Decodable { var v: String; var n: String; var t: Bool }
    }

    /// The three coercions of one value, as the fixture spells them.
    private struct Answers: Equatable {
        var n: String
        var s: String
        var t: Bool

        init(of value: JSONValue?) {
            n = JSCoercionTests.bits(jsNumber(value))
            s = jsString(value)
            t = jsTruthy(value)
        }

        init(n: String, s: String, t: Bool) throws {
            self.n = try JSCoercionTests.bits(hex: n)
            self.s = s
            self.t = t
        }
    }

    @Test func valuesMatchJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-coercion")
        var rows = Mismatches()
        rows.check(Answers(of: nil), try Answers(n: fixture.undefined.n, s: fixture.undefined.s, t: fixture.undefined.t), "undefined")
        var kinds = Set<String>()
        for row in fixture.values {
            rows.check(Answers(of: row.v), try Answers(n: row.n, s: row.s, t: row.t), "\(row.v)")
            switch row.v {
            case .null: kinds.insert("null")
            case .bool: kinds.insert("bool")
            case .int: kinds.insert("int")
            case .double: kinds.insert("double")
            case .string: kinds.insert("string")
            case .array: kinds.insert("array")
            case .object: kinds.insert("object")
            }
        }
        rows.report("jsNumber, jsString and jsTruthy of a JSON value")
        #expect(kinds.count == 7)                                  // every kind of value is among the rows
    }

    /// A number is itself, written as JS writes it. A whole one is asked
    /// both ways a record can hold it.
    @Test func numbersMatchJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-coercion")
        var rows = Mismatches()
        var wholes = 0
        for row in fixture.numbers {
            let x = try JSCoreFixture.double(row.x)
            let want = try Answers(n: row.n, s: row.s, t: row.t)
            rows.check(Answers(of: .double(x)), want, "the double \(x)")
            // -0 is not an Int: as one it would lose its sign.
            if let whole = Int(exactly: x), !(x == 0 && x.sign == .minus) {
                wholes += 1
                rows.check(Answers(of: .int(whole)), want, "the Int \(whole)")
            }
        }
        rows.report("jsNumber, jsString and jsTruthy of a number")
        #expect(wholes > 40)
    }

    /// A whole number past 2^53, which a record's `.int` holds exactly and
    /// JS as the nearest double.
    @Test func wholeNumbersPastADoubleMatchJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-coercion")
        var rows = Mismatches()
        for row in fixture.wholes {
            let whole = try #require(Int(row.i), "\(row.i) is not an Int")
            rows.check(Answers(of: .int(whole)), try Answers(n: row.n, s: row.s, t: row.t), row.i)
        }
        rows.report("jsNumber and jsString of a whole number past 2^53")
    }

    @Test func numberOfAStringMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-coercion")
        var rows = Mismatches()
        var notNumbers = 0
        var long = 0
        for row in fixture.strings {
            let want = try Self.bits(hex: row.n)
            if want == "NaN" { notNumbers += 1 }
            if row.v.utf8.count > 800 { long += 1 }
            rows.check(Self.bits(jsNumber(.string(row.v))), want, "Number(\(row.v.debugDescription))")
            rows.check(jsTruthy(.string(row.v)), row.t, "!!\(row.v.debugDescription)")
            rows.checkText(jsString(.string(row.v)), row.v, "String(\(row.v.debugDescription))")
            // A list of one string is the number that string spells.
            rows.check(Self.bits(jsNumber(.array([.string(row.v)]))), want, "Number([\(row.v.debugDescription)])")
        }
        rows.report("jsNumber of a string")
        #expect(notNumbers > 200)                                  // what is not a number is among the rows
        #expect(long > 20)                                         // and so are runs of digits past the 800 kept
    }
}
