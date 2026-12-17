// Figures: `src/utils/figures.js` (docs/ios/port/07-utils-units-metrics.md
// §2.2, §3.4, vectors §5.2; check-units "figures" and "a quick pick"). The
// rows marked Node were computed by Node 22 from the web module as it is
// (K2.1a's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FiguresTests {
    typealias F = MeasureFixtures
    let v = MeasureFixtures.viewer(.imperial, MeasureFixtures.me)

    @Test func freeText() {
        #expect(!Figures.isMeasured(F.water))
        #expect(!Figures.isMeasured(F.sleep))
        #expect(Figures.figureUnit(F.sleep, viewer: v) == "hrs")
        #expect(Figures.recordScale(F.sleep) == 1)
        #expect(Figures.figureDecimals(F.sleep, viewer: v) == 1)
        #expect(Figures.figureStep(F.sleep, viewer: v) == 0.1)
        #expect(Figures.figureUnit(F.odd, viewer: v) == "x")
        #expect(Figures.recordScale(F.odd) == 6)
        #expect(Figures.figureDecimals(F.odd, viewer: v) == 3)
        #expect(Figures.figureStep(F.odd, viewer: v) == 0.000001)
        func scaled(_ s: JSONValue) -> FigureHolder { FigureHolder(uri: nil, value: ["scale": s]) }
        #expect(Figures.recordScale(scaled("2")) == 2)
        #expect(Figures.recordScale(scaled(-1.5)) == 0)
        #expect(Figures.recordScale(scaled(2.9)) == 2)
        #expect(Figures.figureStep(scaled(2), viewer: v) == 0.01)
        #expect(Figures.figureStep(scaled(3), viewer: v) == 0.001)
        #expect(Figures.recordToDisplay(F.sleep, 7.5, viewer: v) == 7.5)
        #expect(Figures.displayToRecord(F.sleep, 7.5, viewer: v) == 7.5)
        #expect(Figures.displayToStoredNumber(F.sleep, 7.5, viewer: v) == 75)
        #expect(Figures.storedToDisplayNumber(F.sleep, 75, viewer: v) == 7.5)
        #expect(Figures.measuredFigure(F.sleep, 7.5, viewer: v) == nil)
        #expect(Figures.measuredFigureStored(F.sleep, 75, viewer: v) == nil)
        // Node: `Number(scale)`, not Scale.clamp.
        #expect(Figures.recordScale(scaled(true)) == 1)
        #expect(Figures.recordScale(scaled(.null)) == 0)
        #expect(Figures.recordScale(scaled("x")) == 0)
        #expect(Figures.recordScale(scaled(9)) == 6)
        #expect(Figures.recordScale(scaled(" 3 ")) == 3)
        #expect(Figures.recordScale(scaled([4])) == 4)
        #expect(Figures.recordScale(scaled(.double(.infinity))) == 0)
        #expect(Figures.recordScale(nil) == 0)
        #expect(Figures.figureStep(scaled(6), viewer: v) == 0.000001)
        #expect(Figures.figureUnit(nil, viewer: v) == "")
        #expect(Figures.figureUnit(FigureHolder(uri: nil, value: ["unit": 5]), viewer: v) == "5")
        #expect(Figures.figureUnit(FigureHolder(uri: nil, value: ["unit": 0]), viewer: v) == "")
        #expect(Figures.displayToStoredNumber(F.sleep, "7.25", viewer: v) == 73)
        #expect(Figures.displayToStoredNumber(F.sleep, "", viewer: v) == 0)
        #expect(Figures.displayToStoredNumber(F.sleep, .null, viewer: v) == nil)
        #expect(Figures.displayToStoredNumber(F.sleep, -0.05, viewer: v) == 0)
        #expect(Figures.displayToStoredNumber(F.odd, 1.0000005, viewer: v) == 1_000_001)
        #expect(Figures.storedToDisplayNumber(F.water, "3", viewer: v) == 3)
    }

    @Test func measured() {
        #expect(Figures.figureUnit(F.run(), viewer: v) == "mi")
        #expect(Figures.figureDecimals(F.run(), viewer: v) == 2)
        #expect(Figures.figureStep(F.run(), viewer: v) == 0.1)
        #expect(Figures.recordScale(F.run()) == 3)
        #expect(Figures.displayToStoredNumber(F.run(), 3.1, viewer: v) == 4_988_966)
        #expect(Figures.storedToDisplayNumber(F.run(), 4_988_966, viewer: v) == 3.099999751451523)
        #expect(Figures.measuredFigureStored(F.run(), 4_988_966, viewer: v) == "3.10 mi")
        #expect(Figures.measuredFigure(F.run(), 5000, FigureOpts(system: .metric), viewer: v) == "5.00 km")
        #expect(Figures.measuredFigure(F.run(), 5000, FigureOpts(system: .metric, trim: true), viewer: v) == "5 km")
        #expect(Figures.measuredFigure(F.run(), .null, viewer: v) == "")
        #expect(Figures.displayNumberText(F.run(), 3.1, viewer: v) == "3.10")
        #expect(Figures.displayNumberText(F.sleep, 7.5, viewer: v) == "7.5")
        #expect(Figures.displayNumberText(F.sleep, -0.01, viewer: v) == "-0.0")
        #expect(Figures.displayNumberText(F.sleep, 1234.56, viewer: v) == "1,234.6")
        #expect(Figures.displayNumberText(F.sleep, 7.5, FigureOpts(trim: true), viewer: v) == "7.5")
        #expect(Figures.displayNumberText(F.sleep, 7, FigureOpts(trim: true), viewer: v) == "7")
        #expect(Figures.displayNumberText(F.water, 1234, viewer: v) == "1,234")
        #expect(Figures.displayNumberText(F.run(), -0.001, viewer: v) == "0.00")
        #expect(Figures.displayNumberText(F.run(), .null, viewer: v) == "")
        #expect(Figures.displayNumberText(F.run(), "", viewer: v) == "0.00")
        #expect(Figures.recordToDisplay(F.run(), 5230, viewer: v) == 3.2497713354012565)
        #expect(Figures.displayToRecord(F.run(), 3.25, viewer: v) == 5230.368)
        #expect(Figures.recordToDisplay(F.run(), .null, viewer: v) == nil)
        #expect(Figures.recordToDisplay(F.run(), "x", viewer: v) == nil)
        #expect(Figures.recordToDisplay(F.run(), "", viewer: v) == 0)
        // Fact 12: opts.unit is honoured by displayToStoredNumber, ignored by recordToDisplay.
        #expect(Figures.displayToStoredNumber(F.run(), 3.1, FigureOpts(unit: .km), viewer: v) == 3_100_000)
        #expect(Figures.recordToDisplay(F.run(), 5000, FigureOpts(unit: .km), viewer: v) == 3.1068559611866697)
        // Node
        #expect(Figures.figureUnit(F.run(), FigureOpts(unit: .km), viewer: v) == "mi")
        #expect(Figures.figureDecimals(F.run(), FigureOpts(unit: .m), viewer: v) == 2)
        #expect(Figures.measuredFigure(F.run(), 5000, FigureOpts(unit: .m), viewer: v) == "5,000 m")
        #expect(Figures.measuredFigureStored(F.run(), 5_000_000, FigureOpts(unit: .yd), viewer: v) == "5,468 yd")
        #expect(Figures.displayNumberText(F.run(), 1.005, viewer: v) == "1.01")
        #expect(Figures.displayNumberText(F.run(), 1234.5, FigureOpts(trim: true), viewer: v) == "1,234.5")
        #expect(Figures.displayToStoredNumber(F.run(), 1e300, viewer: v) == nil)
        #expect(Figures.measuredFigure(F.run(), "", viewer: v) == "0.00 mi")
        #expect(Figures.measuredFigure(F.run(), nil, viewer: v) == "")
        #expect(Figures.storedToDisplayNumber(F.run(), .null, viewer: v) == nil)
        #expect(Figures.storedToDisplayNumber(F.run(), "", viewer: v) == 0)
        #expect(Figures.storedToDisplayNumber(F.temp, 0, viewer: v) == 32)
        #expect(Figures.displayToStoredNumber(F.temp, 32, viewer: v) == 0)
    }

    @Test func workoutDistanceText() {
        let swim = F.work(F.me, "swim")
        let field = FigureOpts(field: .column("distance"))
        #expect(Figures.displayNumberText(swim, 1500, field, viewer: F.viewer(.metric, F.me)) == "1,500")
        let run = F.work(F.me, "run")
        // The measure's trim applies unless opts.trim says otherwise.
        #expect(Figures.displayNumberText(run, 10.2, field, viewer: F.viewer(.metric, F.me)) == "10.2")
        #expect(Figures.displayNumberText(run, 10.2, FigureOpts(field: .column("distance"), trim: false),
                                          viewer: F.viewer(.metric, F.me)) == "10.20")
        #expect(Figures.measuredFigureStored(run, 10_000_000, field, viewer: F.viewer(.metric, F.me)) == "10 km")
        #expect(Figures.figureUnit(swim, field, viewer: v) == "yd")
        #expect(Figures.figureUnit(swim, FigureOpts(field: .column("moving")), viewer: v) == "s")
        #expect(Figures.recordScale(swim, FigureOpts(field: .column("moving"))) == 0)
    }

    @Test func columnsAndRollups() {
        let m = F.viewer(.metric, F.me)
        func col(_ k: String) -> FigureOpts { FigureOpts(field: .column(k)) }
        #expect(Figures.figureUnit(F.lift, col("weight"), viewer: m) == "kg")
        #expect(Figures.figureUnit(F.lift, col("reps"), viewer: m) == "reps")
        #expect(Figures.figureUnit(F.lift, col("secs"), viewer: m) == "min")
        #expect(Figures.recordScale(F.lift, col("secs")) == 2)
        #expect(Figures.figureDecimals(F.lift, col("secs"), viewer: m) == 2)
        #expect(Figures.figureStep(F.lift, col("secs"), viewer: m) == 0.01)
        #expect(Figures.figureUnit(F.lift, FigureOpts(field: .rollup("vol")), viewer: m) == "kg")
        #expect(Figures.recordScale(F.lift, FigureOpts(field: .rollup("vol"))) == 1)
        #expect(Figures.figureUnit(F.lift, FigureOpts(field: .rollup("n")), viewer: m) == "r")
        #expect(Figures.recordScale(F.lift, FigureOpts(field: .rollup("n"))) == 1)
        #expect(Figures.figureUnit(F.lift, col("nope"), viewer: m) == "")
        #expect(Figures.recordScale(F.lift, col("nope")) == 0)
        #expect(Figures.figureUnit(F.lift, viewer: m) == "")
        #expect(Figures.displayToStoredNumber(F.lift, 100, col("weight"), viewer: m) == 1_000_000)
        #expect(Figures.storedToDisplayNumber(F.lift, 1_000_000, col("weight"), viewer: m) == 100)
        #expect(Figures.displayToStoredNumber(F.lift, 1.239, col("secs"), viewer: m) == 124)
        #expect(Figures.measuredFigureStored(F.lift, 1_000_000, FigureOpts(field: .column("weight"), owner: true),
                                             viewer: m) == "220.5 lb")
        // Node: `.column("")` is the tracker level, `.rollup("")` measures nothing and reads `{}`.
        #expect(Figures.figureUnit(F.sleep, col(""), viewer: m) == "hrs")
        #expect(Figures.recordScale(F.sleep, col("")) == 1)
        #expect(Figures.figureUnit(F.sleep, FigureOpts(field: .rollup("")), viewer: m) == "")
        #expect(Figures.recordScale(F.sleep, FigureOpts(field: .rollup(""))) == 0)
        #expect(Figures.measureFor(F.run(), col("")) == Units.measureOf(F.run()))
        #expect(Figures.figureUnit(F.lift, FigureOpts(field: .rollup("nope")), viewer: m) == "")
        #expect(Figures.figureUnit(F.lift, col("weight"), viewer: F.viewer(.metric, F.them)) == "lb")
    }

    @Test func pickNames() {
        let figures: [JSONValue] = ["5 km", "5k", "+2.5", " 10 mi ", "−3", "5 km/h", "1,000 m", "5 ", "5.", "- 5 km",
                                    "5 km ", "5\u{00A0}km", .int(5)]
        for label in figures { #expect(Figures.pickName(F.run(), label: label) == nil, "\(label)") }
        for label in ["5km2", "10 km loop", "Short loop", ".5 km", "２ km"] {
            #expect(Figures.pickName(F.run(), label: .string(label)) == label, "\(label)")
        }
        #expect(Figures.pickName(F.run(), label: "") == nil)
        #expect(Figures.pickName(F.run(), label: nil) == nil)
        #expect(Figures.pickName(F.sleep, label: "8 hrs") == "8 hrs")
        // Node
        #expect(Figures.pickName(F.sleep, label: .int(0)) == nil)
        #expect(Figures.pickName(F.sleep, label: .int(5)) == "5")
        #expect(Figures.pickName(F.sleep, label: " \u{3000}8 hrs\u{FEFF}") == "8 hrs")
        #expect(Figures.pickName(F.run(), label: true) == "true")
        #expect(Figures.pickName(F.run(), label: "5 km\u{2003}") == nil)
        #expect(Figures.pickName(F.run(), label: "5\u{3000}km") == nil)
        #expect(Figures.pickName(F.run(), label: "5 \u{1F3C3}") == nil)
        #expect(Figures.pickName(F.run(), label: "+−5") == "+−5")
        #expect(Figures.pickName(F.run(), label: "5,5.5,,km") == nil)
        #expect(Figures.pickName(F.run(), label: "5 k m") == "5 k m")
        #expect(Figures.pickName(F.run(), label: "\u{2212} 5") == nil)
        #expect(Figures.pickName(F.run(), label: "5\u{0085}km") == nil)
        #expect(Figures.pickName(F.run(), label: "5\u{200B} km") == "5\u{200B} km")
        #expect(Figures.pickName(F.run(), label: "٥ km") == "٥ km")
        #expect(Figures.pickName(F.run(), label: [5]) == nil)
        #expect(Figures.pickName(F.run(), label: ["a", "b"]) == "a,b")
        for (label, want) in [("5", true), ("", false), ("km", false), ("-", false), ("5-", true), ("5 -", true),
                              ("5 5", false), ("5\u{2028}km", true), ("5km 2", false),
                              // Node (verify-K2.1a): U+FEFF is JS \s, so it may lead the digits but not a sign.
                              ("\u{FEFF}5 km", true), ("\u{FEFF}+1,", false), ("+\u{FEFF}5", true),
                              ("5\u{FEFF}km", true), ("\u{200B}5", false)] {
            #expect(Figures.isFigureText(label) == want, "\(label)")
        }
    }
}
