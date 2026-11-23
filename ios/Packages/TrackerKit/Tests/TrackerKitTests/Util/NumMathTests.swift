import Foundation
import Testing
import TrackerKit

/// utils/num.js (04 §2.12.4): the num rows of 04 §5.12, which are
/// check-tracker-models' own, then every row of `js-small-num.json`.
@Suite struct NumMathTests {
    // MARK: 04 §5.12

    @Test func clampVectors() {
        #expect(NumMath.clamp(5, 0, 10) == 5)
        #expect(NumMath.clamp(-1, 0, 10) == 0)
        #expect(NumMath.clamp(11, 0, 10) == 10)
        // Any Comparable.
        #expect(NumMath.clamp(5.5, 0.0, 1.0) == 1.0)
        #expect(NumMath.clamp("m", "a", "f") == "f")
        // As the JS writes it: a NaN comes back, and a range the wrong way round answers `lo`.
        #expect(NumMath.clamp(Double.nan, 0, 10).isNaN)
        #expect(NumMath.clamp(5, 10, 0) == 10)
    }

    @Test func snapToStepVectors() {
        #expect(NumMath.snapToStep(13, step: 5, min: 0, max: 100) == 15)
        #expect(NumMath.snapToStep(0.123, step: 0.01, min: 0, max: 1) == 0.12)
        #expect(NumMath.snapToStep(150, step: 10, min: 0, max: 100) == 100)
        #expect(NumMath.snapToStep(-3, step: 2, min: 0, max: 9) == 0)
    }

    @Test func ratioPctAndPctStrVectors() {
        #expect(NumMath.ratio(5, 0, 10) == 0.5)
        #expect(NumMath.pct(5, 0, 10) == 50)
        #expect(NumMath.pctStr(5, 0, 10) == "50%")
        #expect(NumMath.ratio(5, 5, 5) == 0)                     // an empty span is 0
        #expect(NumMath.pctStr(20, 0, 10) == "100%")             // past the top is 100%
        #expect(NumMath.pctStr(1, 0, 3) == "33.33%")
        #expect(NumMath.ratio(2, 0, .infinity) == 0)
    }

    @Test func initialsVectors() {
        let rows: [(String?, String)] = [("", "?"), ("mira", "MI"), ("Mira Okafor", "MO"), ("@jonas.berg", "JB"), ("a-b-c", "AB"), (nil, "?")]
        for (name, want) in rows { #expect(NumMath.initials(name) == want, "initials(\(String(describing: name)))") }
    }

    // MARK: 04 §2.12.4

    /// `Math.round` sends a tie toward +infinity, where Swift's `rounded()`
    /// sends it away from zero.
    @Test func snapToStepRoundsAsMathRound() {
        #expect(NumMath.snapToStep(-2.5, step: 1, min: -10, max: 10) == -2)
        #expect(NumMath.snapToStep(2.5, step: 1, min: -10, max: 10) == 3)
        // With the default range, -2 is then held to 0.
        #expect(NumMath.snapToStep(-2.5, step: 1) == 0)
        #expect(NumMath.snapToStep(2.5) == 3)
        // A step of 0 or NaN is 1.
        #expect(NumMath.snapToStep(5.4, step: 0) == 5)
        #expect(NumMath.snapToStep(5.4, step: .nan) == 5)
        // A step under 1 is rounded again at six places: no drift.
        #expect(NumMath.snapToStep(0.3, step: 0.1, min: 0, max: 1) == 0.3)
        #expect(jsRound(0.3 / 0.1) * 0.1 == 0.30000000000000004)
        #expect(NumMath.snapToStep(0.7, step: 0.1, min: 0, max: 1) == 0.7)
    }

    /// The JS takes UTF-16 units and Swift characters (04 §2.12.4): the two
    /// differ where a character is more than one unit, on purpose.
    @Test func initialsTakeWholeCharacters() {
        // JS: "\uD83D" + "B", half an emoji.
        #expect(NumMath.initials("😀 Bob") == "😀B")
        // JS: the first two units, which is the one letter and its accent.
        #expect(NumMath.initials("e\u{301}a") == "E\u{301}A")
        #expect(NumMath.initials("👍🏽") == "👍🏽")
        // What both agree on.
        #expect(NumMath.initials("ßa") == "SSA")
        #expect(NumMath.initials("@") == "?")
        #expect(NumMath.initials("@@a") == "@A")
        #expect(NumMath.initials(" @a b") == "AB")
        #expect(NumMath.initials("a\u{A0}b") == "AB")
        #expect(NumMath.initials("._-") == "?")
        #expect(NumMath.initials("   ") == "?")
        #expect(NumMath.initials("m") == "M")
        #expect(NumMath.initials("Jean-Luc Picard Jr") == "JL")
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var clamp: [Clamp]
        var snapToStep: [Snap]
        var ratio: [Ratio]
        var initials: [Initials]
        struct Clamp: Decodable { var v: String; var lo: String; var hi: String; var r: String }
        /// A row that leaves `step` out leaves the range out too.
        struct Snap: Decodable { var raw: String; var step: String?; var min: String?; var max: String?; var r: String }
        struct Ratio: Decodable { var v: String; var min: String; var max: String; var ratio: String; var pct: String; var str: String }
        struct Initials: Decodable { var name: String?; var s: String }
    }

    /// The same double, bit for bit, or both NaN (a NaN's bits are not
    /// the same in every engine).
    private static func same(_ a: Double, _ b: Double) -> Bool {
        a.bitPattern == b.bitPattern || (a.isNaN && b.isNaN)
    }

    @Test func numbersMatchJS() throws {
        let fixture: Fixture = try JSSmallFixture.load("js-small-num")
        let double = JSCoreFixture.double
        var rows = Mismatches()
        for row in fixture.clamp {
            let (v, lo, hi) = (try double(row.v), try double(row.lo), try double(row.hi))
            rows.check(Self.same(NumMath.clamp(v, lo, hi), try double(row.r)), true, "clamp(\(v), \(lo), \(hi))")
        }
        var defaults = 0
        for row in fixture.snapToStep {
            let raw = try double(row.raw)
            let got: Double
            switch (try row.step.map(double), try row.min.map(double), try row.max.map(double)) {
            case let (step?, min?, max?): got = NumMath.snapToStep(raw, step: step, min: min, max: max)
            case let (step?, nil, nil):
                got = NumMath.snapToStep(raw, step: step)
                defaults += 1
            case (nil, nil, nil):
                got = NumMath.snapToStep(raw)
                defaults += 1
            default:
                Issue.record("a snapToStep row with half a range")
                continue
            }
            let want = try double(row.r)
            rows.check(Self.same(got, want), true, "snapToStep(\(raw), \(row.step ?? "-"), \(row.min ?? "-"), \(row.max ?? "-")) is \(got), JS \(want)")
        }
        #expect(defaults >= 20)
        for row in fixture.ratio {
            let (v, lo, hi) = (try double(row.v), try double(row.min), try double(row.max))
            rows.check(Self.same(NumMath.ratio(v, lo, hi), try double(row.ratio)), true, "ratio(\(v), \(lo), \(hi))")
            rows.check(Self.same(NumMath.pct(v, lo, hi), try double(row.pct)), true, "pct(\(v), \(lo), \(hi))")
            rows.checkText(NumMath.pctStr(v, lo, hi), row.str, "pctStr(\(v), \(lo), \(hi))")
        }
        #expect(fixture.clamp.count >= 120)
        #expect(fixture.snapToStep.count >= 200)
        #expect(fixture.ratio.count >= 150)
        rows.report("NumMath")
    }

    @Test func initialsMatchJS() throws {
        let fixture: Fixture = try JSSmallFixture.load("js-small-num")
        var rows = Mismatches()
        for row in fixture.initials {
            rows.checkText(NumMath.initials(row.name), row.s, "initials(\(row.name.map { "\"\($0)\"" } ?? "null"))")
        }
        #expect(fixture.initials.count >= 250)
        rows.report("NumMath.initials")
    }
}
