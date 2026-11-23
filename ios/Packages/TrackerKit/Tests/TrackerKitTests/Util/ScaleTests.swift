import Foundation
import Testing
import TrackerKit

/// 01 §6.4, then every row of `js-ids-scale.json`. (§6.4's `jsRound` rows
/// are in `JSNumberTests`.)
@Suite struct ScaleTests {
    @Test func toStoredVectors() {
        #expect(toStored(1.5, scale: 1) == 15)
        #expect(toStored(2.675, scale: 2) == 268)                  // the IEEE product is exactly 267.5, a tie, so up
        #expect(toStored(1.005, scale: 2) == 100)                  // the IEEE product is 100.49999999999999
        #expect(toStored(0.1 + 0.2, scale: 1) == 3)
        #expect(toStored(-1.5, scale: 0) == -1)                    // ties toward +infinity
        #expect(toStored(-2.5, scale: 0) == -2)
        #expect(toStored(2.5, scale: 0) == 3)
        #expect(toStored(72.35, scale: 1) == 724)                  // the product is 723.5
        #expect(toStored(3, scale: 7) == 3_000_000)                // the scale clamps to 6
        #expect(toStored(3.14159, scale: -1) == 3)                 // and to 0
        #expect(toStored(3.7, scale: Scale.clamp(Double.nan)) == 4)
        #expect(toStored(3.7, scale: nil) == 4)
        #expect(toStored(3.7) == 4)
        #expect(toStored(3.7, scale: Scale.clamp(2.9)) == 370)     // cut to 2
        #expect(toStored(1e21, scale: 0) == nil)                   // 1e21 in JS: past Int
        #expect(toStored(3.7, scale: Scale.clamp(.string("2"))) == 4)   // Number.isFinite("2") is false

        // A value that is not a number yet: scale.js runs `Number()` over
        // it, and here the caller does, with `jsNumber`.
        #expect(toStored(jsNumber("4.2"), scale: 1) == 42)
        #expect(toStored(jsNumber(.null), scale: 1) == 0)
        #expect(toStored(jsNumber(.string("")), scale: 2) == 0)
        #expect(toStored(jsNumber(nil), scale: 1) == nil)          // NaN in JS
        #expect(toStored(jsNumber("abc"), scale: 1) == nil)
    }

    @Test func toStoredIsNilWhereNoIntHoldsTheAnswer() {
        #expect(toStored(.infinity, scale: 2) == nil)
        #expect(toStored(-.infinity) == nil)
        #expect(toStored(1e300, scale: 6) == nil)
        #expect(toStored(9_223_372_036_854_775_808.0) == nil)                       // 2^63
        #expect(toStored(-9_223_372_036_854_775_808.0) == Int.min)
        #expect(toStored(9_223_372_036_854_774_784.0) == 9_223_372_036_854_774_784) // the largest double below 2^63
        #expect(toStored(-0.2) == 0)                                                // Math.round gives -0
        #expect(toStored(0.49999999999999994) == 0)
    }

    @Test func fromStoredVectors() {
        #expect(fromStored(15, scale: 1) == 1.5)
        #expect(fromStored(2675, scale: 2) == 26.75)
        #expect(fromStored(-25, scale: 1) == -2.5)
        #expect(fromStored(5, scale: 0) == 5)
        #expect(fromStored(1_234_567, scale: 6) == 1.234567)
        #expect(fromStored(7, scale: 9) == 0.000007)               // the scale clamps to 6
        #expect(fromStored(jsNumber("42"), scale: 1) == 4.2)
        #expect(fromStored(5) == 5)
        #expect(fromStored(15.0, scale: nil) == 15)
        #expect(fromStored(Double.nan, scale: 1).isNaN)
        #expect(fromStored(-0.0, scale: 2).sign == .minus)
    }

    @Test func formatStoredVectors() {
        #expect(formatStored(15, scale: 1) == "1.5")
        #expect(formatStored(2675, scale: 2) == "26.75")
        #expect(formatStored(-25, scale: 1) == "-2.5")
        #expect(formatStored(5, scale: 0) == "5")
        #expect(formatStored(1, scale: 3) == "0.001")
        #expect(formatStored(5, scale: 2) == "0.05")
        #expect(formatStored(125, scale: 2) == "1.25")
        #expect(formatStored(-5, scale: 1) == "-0.5")
        #expect(formatStored(0, scale: 2) == "0.00")
        #expect(formatStored(1_234_567, scale: 6) == "1.234567")
        #expect(formatStored(7, scale: 9) == "0.000007")
        #expect(formatStored(15, scale: Scale.clamp(0.5)) == "15")
        #expect(formatStored(15) == "15")
        // A value that is not whole is rounded on its binary value, a tie to
        // the larger magnitude (toFixed).
        #expect(formatStored(12.5, scale: 0) == "13")
        #expect(formatStored(-12.5, scale: 0) == "-13")
        #expect(formatStored(Double.nan, scale: 2) == "NaN")
        #expect(formatStored(1e21, scale: 0) == "1e+21")
    }

    @Test func clampVectors() {
        #expect(Scale.clamp(.int(2)) == 2)
        #expect(Scale.clamp(.double(2.9)) == 2)
        #expect(Scale.clamp(.string("2")) == 0)
        #expect(Scale.clamp(.null) == 0)
        #expect(Scale.clamp(nil as JSONValue?) == 0)
        #expect(Scale.clamp(.int(-3)) == 0)
        #expect(Scale.clamp(.int(9)) == 6)
        #expect(Scale.clamp(.bool(true)) == 0)
        #expect(Scale.clamp(.array([2])) == 0)
        #expect(Scale.clamp(.object(["scale": 2])) == 0)
    }

    /// Each overload, and which one a literal picks.
    @Test func clampOverloads() {
        #expect(Scale.clamp(2) == 2)
        #expect(Scale.clamp(9) == 6)
        #expect(Scale.clamp(-1) == 0)
        #expect(Scale.clamp(Int.max) == 6)
        #expect(Scale.clamp(Int.min) == 0)
        #expect(Scale.clamp(nil as Int?) == 0)
        #expect(Scale.clamp(2.9) == 2)
        #expect(Scale.clamp(6.999) == 6)
        #expect(Scale.clamp(-0.5) == 0)
        #expect(Scale.clamp(1e300) == 6)
        #expect(Scale.clamp(-1e300) == 0)
        #expect(Scale.clamp(Double.nan) == 0)
        #expect(Scale.clamp(Double.infinity) == 0)                 // not finite, so 0 and not 6
        #expect(Scale.clamp(-Double.infinity) == 0)
        #expect(Scale.clamp(nil as Double?) == 0)
        #expect(Scale.clamp("2") == 0)                             // a string literal is JSON
        #expect(Scale.clamp(true) == 0)
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var clampNumber: [ClampNumber]
        var clampJSON: [ClampJSON]
        var rows: [Row]
        var ints: [IntRow]
        var coerced: [Coerced]

        struct ClampNumber: Decodable { var x: String; var c: Int }

        struct ClampJSON: Decodable {
            var s: JSONValue?
            var c: Int
            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: Key.self)
                s = try Fixture.scale(in: container)
                c = try container.decode(Int.self, forKey: .c)
            }
        }

        struct Row: Decodable {
            var x: String
            var s: JSONValue?
            var stored: String
            var real: String
            var text: String
            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: Key.self)
                x = try container.decode(String.self, forKey: .x)
                s = try Fixture.scale(in: container)
                stored = try container.decode(String.self, forKey: .stored)
                real = try container.decode(String.self, forKey: .real)
                text = try container.decode(String.self, forKey: .text)
            }
        }

        struct IntRow: Decodable {
            var i: Int
            var s: JSONValue?
            var f: String
            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: Key.self)
                i = try container.decode(Int.self, forKey: .i)
                s = try Fixture.scale(in: container)
                f = try container.decode(String.self, forKey: .f)
            }
        }

        struct Coerced: Decodable {
            var v: JSONValue
            var x: String
            var s: JSONValue?
            var stored: String
            var real: String
            var text: String
            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: Key.self)
                v = try container.decode(JSONValue.self, forKey: .v)
                x = try container.decode(String.self, forKey: .x)
                s = try Fixture.scale(in: container)
                stored = try container.decode(String.self, forKey: .stored)
                real = try container.decode(String.self, forKey: .real)
                text = try container.decode(String.self, forKey: .text)
            }
        }

        enum Key: String, CodingKey { case x, s, c, i, f, v, stored, real, text }

        /// A row's scale: nil where the JS was given none (the key is left
        /// out), `.null` where it was given `null`.
        static func scale(in container: KeyedDecodingContainer<Key>) throws -> JSONValue? {
            container.contains(.s) ? try container.decode(JSONValue.self, forKey: .s) : nil
        }
    }

    /// The three functions with a row's scale, each way Swift can pass it:
    /// left out, through `Scale.clamp`, and as it is when it is an `Int` or
    /// `null`.
    private struct Answers: Equatable {
        var stored: Int?
        var real: String
        var text: String

        static func all(_ x: Double, scale: JSONValue?) -> [Answers] {
            func answers(_ scale: Int?) -> Answers {
                Answers(stored: toStored(x, scale: scale), real: bits(fromStored(x, scale: scale)), text: formatStored(x, scale: scale))
            }
            guard let scale else {
                return [Answers(stored: toStored(x), real: bits(fromStored(x)), text: formatStored(x))]
            }
            var all = [answers(Scale.clamp(scale))]
            if case .int(let places) = scale { all.append(answers(places)) }
            if scale.isNull { all.append(answers(nil)) }
            return all
        }
    }

    /// A double bit for bit, so -0 counts; every NaN is one NaN.
    private static func bits(_ x: Double) -> String {
        x.isNaN ? "NaN" : String(x.bitPattern, radix: 16)
    }

    private static func bits(hex: String) throws -> String {
        bits(try JSCoreFixture.double(hex))
    }

    /// The JS `toStored` answer as the Swift one: nil where it is not a
    /// number an `Int` holds.
    private static func stored(hex: String) throws -> Int? {
        let value = try JSCoreFixture.double(hex)
        guard value.isFinite, value >= -0x1p63, value < 0x1p63 else { return nil }
        return Int(value)
    }

    @Test func clampMatchesScaleJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("scale")
        var rows = Mismatches()
        for row in fixture.clampNumber {
            let x = try JSCoreFixture.double(row.x)
            rows.check(Scale.clamp(x), row.c, "clampScale(\(x))")
        }
        for row in fixture.clampJSON {
            rows.check(Scale.clamp(row.s), row.c, "clampScale(\(row.s.map { "\($0)" } ?? "undefined"))")
            if case .int(let places)? = row.s { rows.check(Scale.clamp(places), row.c, "clampScale(\(places)) as an Int") }
            if case .double(let places)? = row.s { rows.check(Scale.clamp(places), row.c, "clampScale(\(places)) as a Double") }
        }
        rows.report("Scale.clamp")
    }

    @Test func storedRealAndTextMatchScaleJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("scale")
        var rows = Mismatches()
        var past = 0
        for row in fixture.rows {
            let x = try JSCoreFixture.double(row.x)
            let want = Answers(stored: try Self.stored(hex: row.stored), real: try Self.bits(hex: row.real), text: row.text)
            if want.stored == nil { past += 1 }
            for got in Answers.all(x, scale: row.s) {
                rows.check(got, want, "x \(x), scale \(row.s.map { "\($0)" } ?? "left out")")
            }
        }
        rows.report("toStored, fromStored and formatStored")
        #expect(past > 20)          // NaN, the infinities and numbers past Int are among the rows
    }

    /// `formatStored` of a whole number as a record holds one: the `Int`
    /// form gives the digits with the point `scale` places from the right.
    @Test func formatStoredIntMatchesScaleJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("scale")
        var rows = Mismatches()
        for row in fixture.ints {
            let text: [String]
            if let scale = row.s {
                var all = [formatStored(row.i, scale: Scale.clamp(scale))]
                if case .int(let places) = scale { all.append(formatStored(row.i, scale: places)) }
                if scale.isNull { all.append(formatStored(row.i, scale: nil)) }
                text = all
            } else {
                text = [formatStored(row.i)]
            }
            for got in text { rows.check(got, row.f, "formatStored(\(row.i), \(row.s.map { "\($0)" } ?? "left out"))") }
            // The Int forms are the Double forms of the same number.
            rows.check(Self.bits(fromStored(row.i, scale: Scale.clamp(row.s))), Self.bits(fromStored(Double(row.i), scale: Scale.clamp(row.s))),
                       "fromStored(\(row.i)) as an Int and as a Double")
        }
        rows.report("formatStored(Int)")
    }

    /// Values that are not numbers yet ("4.2", null, true, a list): scale.js
    /// runs `Number()` over them, and the row carries what that gave (`x`).
    /// `jsNumber` has to give the same number, and the three functions the
    /// JS's answers from it.
    @Test func coercedValuesMatchScaleJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("scale")
        var rows = Mismatches()
        for row in fixture.coerced {
            let x = jsNumber(row.v)
            rows.check(Self.bits(x), try Self.bits(hex: row.x), "Number(\(row.v))")
            let want = Answers(stored: try Self.stored(hex: row.stored), real: try Self.bits(hex: row.real), text: row.text)
            for got in Answers.all(x, scale: row.s) {
                rows.check(got, want, "value \(row.v), Number(value) \(x), scale \(row.s.map { "\($0)" } ?? "left out")")
            }
        }
        rows.report("toStored, fromStored and formatStored of a coerced value")
    }
}
