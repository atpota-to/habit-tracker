import Foundation
import Testing
@testable import TrackerKit

/// 10 §13 "Geometry and values": `StepValue`, the rounding, clamping and
/// reading of a typed figure that AmountInput, CountInput and Stepper share.
/// The section's vectors, then every row of `js-design-step.json`, which
/// `ios/Tools/trackerkit-data/design-pure.mjs` takes from the three inputs'
/// own code.
@Suite struct StepValueTests {
    // MARK: 10 §13's vectors

    @Test func decimalsOfAStep() {
        #expect(StepValue.decimals(ofStep: 0.1) == 1)
        #expect(StepValue.decimals(ofStep: 0.25) == 2)
        #expect(StepValue.decimals(ofStep: 1) == 0)
        #expect(StepValue.decimals(ofStep: 1e-7) == 7)
        // It reads the printed text: the exponent of an e- form, whatever
        // digits stand before it, and what follows the point of an e+ form.
        #expect(StepValue.decimals(ofStep: 1.5e-7) == 7)
        #expect(StepValue.decimals(ofStep: 1e21) == 0)
        #expect(StepValue.decimals(ofStep: 1.5e25) == 5)
        #expect(StepValue.decimals(ofStep: 0.30000000000000004) == 17)
        #expect(StepValue.decimals(ofStep: -0.5) == 1)
        #expect(StepValue.decimals(ofStep: .nan) == 0)
        #expect(StepValue.decimals(ofStep: .infinity) == 0)
    }

    @Test func roundsToTheStepWithoutDrift() {
        #expect(StepValue.round(7.35, toStep: 0.1) == 7.4)
        #expect(StepValue.round(7.349999, toStep: 0.1) == 7.3)
        #expect(StepValue.round(0.30000000000000004, toStep: 0.1) == 0.3)
        #expect(StepValue.round(5.25, toStep: 0.5) == 5.5)
        #expect(StepValue.round(2.5, toStep: 1) == 3)
        #expect(StepValue.round(3.5, toStep: 1) == 4)
        #expect(StepValue.round(-2, toStep: 1) == 0)          // min is 0 unless the caller says
        #expect(StepValue.round(1e-7, toStep: 1e-7) == 1e-7)
    }

    @Test func aTieGoesUpAsMathRoundSendsIt() {
        // Below zero Math.round and Swift's rounded() part ways.
        #expect(StepValue.round(-2.5, toStep: 1, min: nil) == -2)
        #expect(StepValue.round(-1.5, toStep: 1, min: nil) == -1)
        #expect(StepValue.round(-0.75, toStep: 0.5, min: nil) == -0.5)
        // A value that rounds to nothing below zero is plain 0, not -0:
        // Number("0") after toFixed.
        let nothing = StepValue.round(-0.2, toStep: 1, min: nil)
        #expect(nothing == 0 && nothing.sign == .plus)
    }

    @Test func theGridStartsAtZeroNotAtMin() {
        #expect(StepValue.round(4, toStep: 5, min: 2) == 5)
        #expect(StepValue.round(1, toStep: 5, min: 2) == 2)     // 0 on the grid, then held to min
        #expect(StepValue.round(12, toStep: 5, min: 2, max: 9) == 9)
        #expect(StepValue.round(5, toStep: 1, min: 6, max: 3) == 3)   // max is applied last, as in the JS
    }

    @Test func whatIsNotANumberStaysSo() {
        #expect(StepValue.round(.nan, toStep: 1).isNaN)
        #expect(StepValue.round(5, toStep: 0).isNaN)
        #expect(StepValue.round(.infinity, toStep: 1, max: 10) == 10)
        #expect(StepValue.round(-.infinity, toStep: 1) == 0)
    }

    @Test func aSetThatChangesNothingCallsNothing() {
        #expect(StepValue.change(from: 7.4, to: 7.35, step: 0.1) == nil)
        #expect(StepValue.change(from: 7.3, to: 7.35, step: 0.1) == 7.4)
        #expect(StepValue.change(from: 0, to: -3, step: 1) == nil)          // held at min
        #expect(StepValue.change(from: 8, to: 9, step: 1, max: 8) == nil)   // held at max
        #expect(StepValue.current(nil) == 0)
        #expect(StepValue.current(.nan) == 0)
        #expect(StepValue.current(.infinity) == 0)
        #expect(StepValue.current(5.9) == 5.9)
    }

    @Test func limitsAndDragging() {
        #expect(StepValue.isAtMin(0))
        #expect(StepValue.isAtMin(-1))
        #expect(!StepValue.isAtMin(0.1))
        #expect(!StepValue.isAtMin(0, min: nil))
        #expect(StepValue.isAtMax(8, max: 8))
        #expect(!StepValue.isAtMax(7.9, max: 8))
        #expect(!StepValue.isAtMax(1e9, max: nil))
        // One step for each 8 points, from where the drag began; a half
        // rounds up, so 4 points right is a step and 4 points left is none.
        #expect(StepValue.dragTarget(from: 5, dx: 16, step: 0.5) == 6)
        #expect(StepValue.dragTarget(from: 5, dx: 4, step: 1) == 6)
        #expect(StepValue.dragTarget(from: 5, dx: -4, step: 1) == 5)
        #expect(StepValue.dragTarget(from: 5, dx: -12, step: 1) == 4)
        #expect(StepValue.dragTarget(from: 5, dx: 30, step: 1, dragStep: 10) == 8)
    }

    @Test func readsATypedFigure() {
        #expect(StepValue.parseDecimal("5.") == 5)
        #expect(StepValue.parseDecimal(".5") == 0.5)
        #expect(StepValue.parseDecimal("1,5") == 1.5)
        #expect(StepValue.parseDecimal("1,5,3") == nil)
        #expect(StepValue.parseDecimal("") == nil)
        #expect(StepValue.parseDecimal("   ") == nil)
        #expect(StepValue.parseDecimal(" 12 ") == 12)
        #expect(StepValue.parseDecimal("Infinity") == nil)
        #expect(StepValue.parseDecimal("12px") == nil)
        // AmountInput tests its draft untrimmed: spaces alone are Number("") there.
        #expect(StepValue.parseAmountDraft("   ") == 0)
        #expect(StepValue.parseAmountDraft("") == nil)
        #expect(StepValue.parseAmountDraft(" 7,5 ") == 7.5)
    }

    @Test func printsWithTheStepsDecimals() {
        #expect(StepValue.text(5, step: 0.1) == "5.0")
        #expect(StepValue.text(5, step: 1) == "5")
        #expect(StepValue.text(5.94, step: 0.1) == "5.9")
        #expect(StepValue.text(0.1, step: 0.1) == "0.1")
        #expect(StepValue.countText(6, step: 1) == "6")
        #expect(StepValue.countText(6.5, step: 1) == "6.5")
        #expect(StepValue.countText(6.5, step: 0.5) == "6.5")
        #expect(StepValue.countText(6, step: 0.5) == "6.0")
    }

    @Test func keepsOnlyWhatAFigureIsMadeOf() {
        #expect(StepValue.filterTyped("1.5 km", step: 1) == "15")
        #expect(StepValue.filterTyped("1.5 km", step: 0.5) == "1.5")
        #expect(StepValue.filterTyped("-7,25", step: 0.01) == "7,25")
        #expect(StepValue.filterTyped("٣4", step: 1) == "4")
    }

    @Test func mathMaxAndMinAreJavaScripts() {
        #expect(jsMathMax(1, 2) == 2)
        #expect(jsMathMin(1, 2) == 1)
        #expect(jsMathMax(.nan, 2).isNaN)
        #expect(jsMathMax(2, .nan).isNaN)
        #expect(jsMathMin(.nan, 2).isNaN)
        #expect(jsMathMin(2, .nan).isNaN)
        #expect(jsMathMax(-0.0, 0.0).sign == .plus)
        #expect(jsMathMax(0.0, -0.0).sign == .plus)
        #expect(jsMathMin(-0.0, 0.0).sign == .minus)
        #expect(jsMathMin(0.0, -0.0).sign == .minus)
        #expect(jsMathMax(-.infinity, .infinity) == .infinity)
        #expect(jsMathMin(-.infinity, .infinity) == -.infinity)
    }

    // MARK: Against the web's three inputs

    private struct Fixture: Decodable {
        var decimals: [Decimals]
        var round: [Round]
        var parse: [Parse]
        var filter: [Filter]
        var prints: [Print]

        struct Decimals: Decodable { var x: String; var d: Int }
        struct Round: Decodable { var v: String; var step: String; var min: String?; var max: String?; var r: String }
        struct Parse: Decodable { var s: String; var n: String?; var amount: String? }
        struct Filter: Decodable { var s: String; var whole: String; var decimal: String }
        struct Print: Decodable {
            var v: String
            var step: String
            var unit: String?
            var target: String?
            var fixed: String
            var valueText: String
            var less: String
            var more: String
            var log: String
            var count: String
            var countValueText: String?
            var countLess: String
            var countMore: String
            var countLog: String
            var unitLine: String?
        }
    }

    /// A double as its bits, so -0 and NaN count; every NaN is one NaN.
    private static func bits(_ x: Double?) -> String {
        guard let x else { return "none" }
        return x.isNaN ? "NaN" : String(x.bitPattern, radix: 16)
    }

    @Test func decimalsMatchTheWeb() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-design-step")
        var rows = Mismatches()
        for row in fixture.decimals {
            let step = try JSCoreFixture.double(row.x)
            rows.check(StepValue.decimals(ofStep: step), row.d, "decimalsOf(\(step))")
        }
        rows.report("StepValue.decimals(ofStep:)")
    }

    @Test func roundMatchesTheWeb() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-design-step")
        var rows = Mismatches()
        for row in fixture.round {
            let v = try JSCoreFixture.double(row.v)
            let step = try JSCoreFixture.double(row.step)
            let min = try row.min.map(JSCoreFixture.double)
            let max = try row.max.map(JSCoreFixture.double)
            let got = StepValue.round(v, toStep: step, min: min, max: max)
            rows.check(Self.bits(got), Self.bits(try JSCoreFixture.double(row.r)),
                       "clamp(\(v)) at step \(step), min \(min.map { "\($0)" } ?? "none"), max \(max.map { "\($0)" } ?? "none")")
        }
        #expect(fixture.round.count > 400)
        rows.report("StepValue.round")
    }

    @Test func aTypedDraftReadsAsOnTheWeb() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-design-step")
        var rows = Mismatches()
        var apart = 0
        for row in fixture.parse {
            rows.check(Self.bits(StepValue.parseDecimal(row.s)), Self.bits(try row.n.map(JSCoreFixture.double)), "Stepper reading \"\(row.s)\"")
            rows.check(Self.bits(StepValue.parseAmountDraft(row.s)), Self.bits(try row.amount.map(JSCoreFixture.double)),
                       "AmountInput reading \"\(row.s)\"")
            if row.n != row.amount { apart += 1 }
        }
        // The two readings part only on a draft of nothing but whitespace.
        #expect(apart > 0)
        for row in fixture.parse where row.n != row.amount {
            #expect(!row.s.isEmpty && JSText.trim(row.s).isEmpty, "\"\(row.s)\"")
        }
        rows.report("StepValue.parseDecimal and parseAmountDraft")
    }

    @Test func aKeystrokeIsFilteredAsOnTheWeb() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-design-step")
        var rows = Mismatches()
        for row in fixture.filter {
            rows.checkText(StepValue.filterTyped(row.s, step: 1), row.whole, "\"\(row.s)\" at a whole step")
            rows.checkText(StepValue.filterTyped(row.s, step: 0.01), row.decimal, "\"\(row.s)\" at a decimal step")
        }
        rows.report("StepValue.filterTyped")
    }

    /// The three inputs rendered: the figure, its spoken value, the nudges'
    /// names and the Log label (10 §9.4 Stepper, §9.11 AmountInput and
    /// CountInput, §10).
    @Test func theInputsPrintAsOnTheWeb() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-design-step")
        var rows = Mismatches()
        for row in fixture.prints {
            let v = try JSCoreFixture.double(row.v)
            let step = try JSCoreFixture.double(row.step)
            let what = "value \(v), step \(step), unit \(row.unit ?? "none")"
            let fixed = StepValue.text(StepValue.current(v), step: step)
            let stepText = StepValue.text(step, step: step)
            rows.checkText(fixed, row.fixed, "the figure, \(what)")
            rows.checkText(A11yText.amountValueText(fixed, unit: row.unit), row.valueText, "the value text, \(what)")
            rows.checkText(A11yText.nudgeName(stepText: stepText, unit: row.unit, more: false), row.less, "the minus nudge, \(what)")
            rows.checkText(A11yText.nudgeName(stepText: stepText, unit: row.unit, more: true), row.more, "the plus nudge, \(what)")
            rows.checkText(A11yText.logLabel(fixed, unit: row.unit), row.log, "Log, \(what)")

            let count = StepValue.countText(v, step: step)
            rows.checkText(count, row.count, "CountInput's figure, \(what)")
            // With no unit the web gives the field no value text.
            let hasUnit = !(row.unit ?? "").isEmpty
            rows.checkText(hasUnit ? A11yText.amountValueText(count, unit: row.unit) : nil, row.countValueText, "CountInput's value text, \(what)")
            rows.checkText(DesignStrings.oneLess, row.countLess, "CountInput's minus nudge")
            rows.checkText(DesignStrings.oneMore, row.countMore, "CountInput's plus nudge")
            rows.checkText(A11yText.logLabel(count, unit: row.unit), row.countLog, "CountInput's Log, \(what)")
            let line = A11yText.countUnitLine(unit: row.unit, target: row.target)
            rows.checkText(line.isEmpty ? nil : line, row.unitLine, "CountInput's unit line, \(what)")
        }
        rows.report("the inputs' words")
    }
}
