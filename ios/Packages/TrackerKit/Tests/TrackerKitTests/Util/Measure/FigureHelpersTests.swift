// FigureHelpers: `src/utils/figureHelpers.js` (docs/ios/port/07-utils-units-metrics.md
// §2.3, §3.4, vectors §5.3; check-trackers' figureHelpers groups). The rows
// marked Node were computed by Node 22 from the web module as it is (K2.1a's
// differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FigureHelpersTests {
    typealias F = MeasureFixtures
    typealias H = FigureHelpers
    let metric = MeasureFixtures.viewer(.metric, MeasureFixtures.me)
    let imperial = MeasureFixtures.viewer(.imperial, MeasureFixtures.me)

    // MARK: measuredOf and measuredChange

    @Test func measuredOfRows() {
        #expect(H.measuredOf(F.run(), 14100, 20000, viewer: metric) == "14.10 of 20 km")
        #expect(H.measuredOf(F.run(), .null, 20000, viewer: metric) == " of 20 km")
        #expect(H.measuredOf(F.run(), 0, 0, viewer: metric) == "0.00 of 0 km")
        #expect(H.measuredOf(F.glasses, 5, 8, viewer: metric) == nil)
        #expect(H.measuredOf(F.run(), 14100, 20000, viewer: imperial) == "8.76 of 12.43 mi")
        let pinned = F.run(F.me, ["unitOverride": "mi"])
        #expect(H.measuredOf(pinned, 14100, 20000, viewer: metric) == "8.76 of 12.43 mi")
        #expect(H.measuredOf(pinned, 14100, 20000, viewer: F.viewer(.metric, F.them)) == "14.10 of 20 km")
        #expect(H.measuredOf(pinned, 14100, 20000, viewer: F.viewer(.imperial, F.them)) == "8.76 of 12.43 mi")
        #expect(H.measuredOf(F.run(F.me, ["unitOverride": "km"]), 14100, 20000, viewer: imperial) == "14.10 of 20 km")
        let opts = FigureOpts(system: .metric, owner: false)
        for v in [metric, imperial, F.viewer(.imperial, nil)] {
            #expect(H.measuredOf(F.run(), 14100, 20000, opts, viewer: v) == "14.10 of 20 km")
        }
        // Node: a caller's bare reaches the target too; its trim false is overridden.
        #expect(H.measuredOf(F.run(), 14100, 20000, FigureOpts(bare: true), viewer: metric) == "14.10 of 20")
        #expect(H.measuredOf(F.run(), 14100, 20000, FigureOpts(trim: false), viewer: metric) == "14.10 of 20 km")
        #expect(H.measuredOf(F.run(), 14100, 20000, FigureOpts(unit: .m), viewer: metric) == "14,100 of 20,000 m")
        #expect(H.measuredOf(F.run(), nil, nil, viewer: metric) == " of ")
    }

    @Test func measuredChangeRows() {
        func c(_ zero: Bool, _ sign: String, _ text: String, _ display: Double) -> MeasuredChange {
            MeasuredChange(zero: zero, sign: sign, text: text, display: display)
        }
        #expect(H.measuredChange(F.run(), from: 14100, to: 20000, viewer: metric) == c(false, "+", "5.90 km", 5.9))
        #expect(H.measuredChange(F.run(), from: 20000, to: 14100, viewer: metric) == c(false, "\u{2212}", "5.90 km", -5.9))
        #expect(H.measuredChange(F.mass(), from: 82400, to: 82420, viewer: metric)
            == c(true, "+", "0.0 kg", 0.01999999999999602))
        #expect(H.measuredChange(F.mass(), from: 82400, to: 82450, viewer: metric)
            == c(true, "+", "0.0 kg", 0.04999999999999716))
        #expect(H.measuredChange(F.mass(), from: 82400, to: 82400, viewer: metric) == c(true, "+", "0.0 kg", 0))
        #expect(H.measuredChange(F.run(), from: .null, to: 5000, viewer: metric) == c(false, "+", "5.00 km", 5))
        #expect(H.measuredChange(F.temp, from: 20, to: 21, viewer: metric) == c(false, "+", "1.0 °C", 1))
        #expect(H.measuredChange(F.run(), from: 1000, to: 1000.004, viewer: metric)
            == c(true, "+", "0.00 km", 0.000004000000000115023))
        #expect(H.measuredChange(F.glasses, from: 1, to: 2, viewer: metric) == nil)
        #expect(H.measuredChange(F.temp, from: 20, to: 21, viewer: imperial) == c(false, "+", "1.8 °F", 1.7999999999999972))
        #expect(H.measuredChange(F.temp, from: 21, to: 20, viewer: imperial)
            == c(false, "\u{2212}", "1.8 °F", -1.7999999999999972))
        #expect(H.minusSign.unicodeScalars.map(\.value) == [0x2212])
        // Node: undefined and "x" read 0; a tiny negative keeps its sign though it prints as nothing.
        #expect(H.measuredChange(F.run(), from: nil, to: nil, viewer: metric) == c(true, "+", "0.00 km", 0))
        #expect(H.measuredChange(F.run(), from: "x", to: 5000, viewer: metric) == c(false, "+", "5.00 km", 5))
        #expect(H.measuredChange(F.run(), from: 5000, to: 4999, viewer: metric)
            == c(true, "\u{2212}", "0.00 km", -0.001000000000000334))
        #expect(H.measuredChange(F.run(), from: 0, to: 1_234_567, viewer: metric)
            == c(false, "+", "1,234.57 km", 1234.567))
        #expect(H.measuredChange(F.run(), from: 0, to: 10, FigureOpts(unit: .m), viewer: metric)
            == c(false, "+", "0.01 km", 0.01))
        let runw = F.work(F.me, "run")
        #expect(H.measuredChange(runw, from: 0, to: 10200, FigureOpts(field: .column("distance")), viewer: metric)
            == c(false, "+", "10.2 km", 10.2))
    }

    // MARK: itemTracker

    @Test func itemTrackers() {
        let run = RepoRecord.fixtureForFigures(uri: F.run().uri ?? "", value: F.run().value)
        let fromTracker = H.itemTracker(FigureItemFields(tracker: run, trackerUri: "at://x/y/z", unit: "glasses"))
        #expect(fromTracker == FigureHolder(run))
        let denorm = H.itemTracker(FigureItemFields(
            trackerUri: F.run().uri, uri: "at://x/entry/1", inputMethod: "value", unit: "m", scale: 3,
            dimension: "distance", unitOverride: "mi"))
        #expect(denorm == FigureHolder(uri: F.run().uri, value: [
            "inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance", "unitOverride": "mi",
        ]))
        #expect(H.itemTracker(FigureItemFields(trackerUri: "at://x/n/1", unit: "glasses"))
            == FigureHolder(uri: "at://x/n/1", value: ["unit": "glasses", "scale": 0]))
        #expect(H.itemTracker(FigureItemFields(uri: "at://did:plc:a/to.atpota.tracker.entry/1"))
            == FigureHolder(uri: "at://did:plc:a/to.atpota.tracker.entry/1", value: ["unit": "", "scale": 0]))
        let schema: JSONValue = ["key": "distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3]
        let workout = "at://did:plc:a/to.atpota.tracker.dataset/w"
        #expect(H.itemTracker(FigureItemFields(trackerUri: workout, fieldSchema: [schema], entryMode: "workout",
                                               sport: "swim"))
            == FigureHolder(uri: workout, value: ["unit": "", "scale": 0, "fields": [schema], "entryMode": "workout",
                                                  "sport": "swim"]))
        #expect(H.itemTracker(FigureItemFields(trackerUri: workout, entryMode: "workout"))
            == FigureHolder(uri: workout, value: ["unit": "", "scale": 0, "entryMode": "workout"]))
        #expect(H.itemTracker(FigureItemFields(trackerUri: workout, entryMode: "generic", sport: "swim"))
            == FigureHolder(uri: workout, value: ["unit": "", "scale": 0]))
        #expect(H.itemTracker(nil) == FigureHolder(uri: nil, value: ["unit": "", "scale": 0]))
        #expect(H.itemTracker(FigureItemFields(trackerUri: "t", inputMethod: "", unit: nil, scale: nil))
            == FigureHolder(uri: "t", value: ["unit": "", "scale": 0]))
        // Node: an empty schema is kept; "" uris fall through; an empty sport is dropped.
        #expect(H.itemTracker(FigureItemFields(trackerUri: "", uri: "u", fieldSchema: [], entryMode: "workout",
                                               sport: ""))
            == FigureHolder(uri: "u", value: ["unit": "", "scale": 0, "fields": [], "entryMode": "workout"]))
        #expect(H.itemTracker(FigureItemFields(trackerUri: "", uri: "")).uri == nil)
        // The swim's distance reads metres through the built holder.
        let swim = H.itemTracker(FigureItemFields(trackerUri: workout, fieldSchema: [schema], entryMode: "workout",
                                                  sport: "swim"))
        #expect(Figures.measuredFigureStored(swim, 1_500_000, FigureOpts(field: .column("distance")),
                                             viewer: F.viewer(.metric, nil)) == "1,500 m")
    }

    // MARK: Goals

    @Test func goalOpts() {
        #expect(H.goalFigureOpts(F.run()) == FigureOpts())
        #expect(H.goalFigureOpts(F.run(F.me, ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]])) == nil)
        #expect(H.goalFigureOpts(F.glasses) == nil)
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "reach", "basis": "count", "targetValue": 3]) == nil)
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "reach", "basis": "field", "key": "weight"])
            == FigureOpts(field: .column("weight")))
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "reach", "basis": "field", "key": "reps"]) == nil)
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "limit", "basis": "rollup", "key": "volume"])
            == FigureOpts(field: .rollup("volume")))
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "range"]) == nil)
        #expect(H.goalFigureOpts(F.run(), goal: ["type": "range", "min": 1, "max": 2]) == FigureOpts())
        var noGoal = F.run()
        noGoal.value["goal"] = nil
        #expect(H.goalFigureOpts(noGoal) == nil)
        // Node: an explicit nil goal is no goal; presence semantics on type and basis.
        #expect(H.goalFigureOpts(F.run(), goal: nil) == nil)
        #expect(H.goalFigureOpts(F.run(F.me, ["goal": .null])) == nil)
        #expect(H.goalFigureOpts(F.run(F.me, ["goal": "reach"])) == nil)
        #expect(H.goalFigureOpts(F.run(), goal: ["type": "Reach"]) == nil)
        #expect(H.goalFigureOpts(F.run(), goal: ["type": "limit", "basis": "value"]) == FigureOpts())
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "reach", "basis": "field", "key": ""]) == nil)
        #expect(H.goalFigureOpts(F.run(), goal: ["type": "reach", "basis": "field", "key": ""]) == FigureOpts())
        #expect(H.goalFigureOpts(F.run(), goal: ["type": "reach", "basis": "field"]) == FigureOpts())
        #expect(H.goalFigureOpts(F.run(), goal: ["type": "reach", "basis": "field", "key": 5]) == nil)
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "reach", "basis": "rollup", "key": ""]) == nil)
        #expect(H.goalFigureOpts(F.lifts, goal: ["type": "reach", "basis": "rollup"]) == nil)
        #expect(H.goalFigureOpts(F.run(), goal: ["type": "reach", "basis": "rollup"]) == nil)
        #expect(H.goalFigureOpts(nil, goal: ["type": "reach"]) == nil)
        #expect(H.goalFigureOpts(nil) == nil)
    }

    @Test func statusOpts() {
        func s(_ type: String, _ unit: String) -> (type: String, unit: String) { (type, unit) }
        #expect(H.statusFigureOpts(F.run(), status: s("reach", "m")) == FigureOpts())
        #expect(H.statusFigureOpts(F.run(), status: s("streak", "m")) == nil)
        #expect(H.statusFigureOpts(F.run(), status: s("limit", "days")) == nil)
        #expect(H.statusFigureOpts(F.run(), status: s("reach", "%")) == nil)
        #expect(H.statusFigureOpts(F.run(), status: nil as (type: String, unit: String)?) == nil)
        #expect(H.statusFigureOpts(F.lifts, status: s("reach", "kg"), goal: F.vol) == FigureOpts(field: .rollup("volume")))
        #expect(H.statusFigureOpts(F.glasses, status: s("reach", "glasses")) == nil)
    }

    /// 07 §3.4's public overloads over 04's GoalStatus: the same rows (§5.3),
    /// then statuses the engine derives.
    @Test func statusOptsOverGoalStatus() {
        func s(_ type: String, _ unit: String = "") -> GoalStatus { GoalStatus(type: type, unit: unit) }
        #expect(H.statusFigureOpts(F.run(), status: s("reach", "m")) == FigureOpts())
        #expect(H.statusFigureOpts(F.run(), status: s("streak")) == nil)
        #expect(H.statusFigureOpts(F.run(), status: s("streak", "m")) == nil)
        #expect(H.statusFigureOpts(F.run(), status: s("limit", "days")) == nil)
        #expect(H.statusFigureOpts(F.run(), status: s("reach", "%")) == nil)
        #expect(H.statusFigureOpts(F.run(), status: nil as GoalStatus?) == nil)
        #expect(H.statusFigureOpts(F.run(), status: s("limit", "m")) == FigureOpts())
        #expect(H.statusFigureOpts(F.run(), status: s("range", "m")) == FigureOpts())
        #expect(H.statusFigureOpts(F.lifts, status: s("reach", "kg"), goal: F.vol) == FigureOpts(field: .rollup("volume")))
        #expect(H.statusFigureOpts(F.lifts, status: s("reach", "kg"), goal: ["type": "reach", "basis": "field", "key": "weight"])
            == FigureOpts(field: .column("weight")))
        #expect(H.statusFigureOpts(F.lifts, status: nil as GoalStatus?, goal: F.vol) == nil)
        #expect(H.statusFigureOpts(F.lifts, status: s("streak"), goal: F.vol) == nil)
        #expect(H.statusFigureOpts(F.glasses, status: s("reach", "glasses")) == nil)
        #expect(H.statusFigureOpts(nil, status: s("reach", "m")) == nil)

        // Through the engine: a limit of 0 reads "days", a forgiving streak "%".
        let engine = GoalEngine(cal: MetricsTests.london, viewer: metric)
        let now = MetricsTests.D(2026, 9, 18, 20, 20)
        let quit = F.run(F.me, ["goal": ["type": "limit", "targetValue": 0, "cadence": ["frequency": "daily"]]])
        let quitStatus = engine.deriveGoalStatus(.fixtureForFigures(uri: quit.uri ?? "", value: quit.value), entries: [],
                                                 now: now)
        #expect(quitStatus.unit == "days")
        #expect(H.statusFigureOpts(quit, status: quitStatus) == nil)
        let reach = F.run(F.me, ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 20000]])
        let reachStatus = engine.deriveGoalStatus(.fixtureForFigures(uri: reach.uri ?? "", value: reach.value),
                                                  entries: [], now: now)
        #expect(reachStatus.unit == "m")
        #expect(H.statusFigureOpts(reach, status: reachStatus) == FigureOpts())
    }

    @Test func goalScales() {
        #expect(H.goalStoredScale(F.run(), goal: F.runGoal) == 3)
        #expect(H.goalStoredScale(F.lifts, goal: ["basis": "field", "key": "weight"]) == 1)
        #expect(H.goalStoredScale(F.lifts, goal: ["basis": "rollup", "key": "volume"]) == 0)
        #expect(H.goalStoredScale(F.lifts, goal: ["basis": "count"]) == 0)
        #expect(H.goalStoredScale(F.lifts, goal: ["basis": "field", "key": "nope"]) == 0)
        #expect(H.goalStoredScale(F.lifts, goal: ["basis": "field"]) == 0)
        #expect(H.goalStoredScale(F.sleep, goal: nil) == 1)
        // Node: the raw scale, clamped as fromStored and toStored clamp it.
        #expect(H.goalStoredScale(FigureHolder(uri: nil, value: ["scale": "2"]), goal: nil) == 0)
        #expect(H.goalStoredScale(FigureHolder(uri: nil, value: ["scale": 2.9]), goal: nil) == 2)
        #expect(H.goalStoredScale(FigureHolder(uri: nil, value: ["scale": 9]), goal: nil) == 6)
        #expect(H.goalStoredScale(FigureHolder(uri: nil, value: ["scale": 3, "fields": [["key": 5, "scale": 4]]]),
                                  goal: ["basis": "field", "key": 5]) == 4)
        #expect(H.goalStoredScale(F.lifts, goal: ["basis": "field", "key": ""]) == 0)
        #expect(H.goalStoredScale(F.sleep, goal: ["basis": "value"]) == 1)
        #expect(H.goalStoredScale(nil, goal: nil) == 0)
    }

    @Test func goalFiguresAndTyping() {
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: 20_000_000, FigureOpts(trim: true), viewer: metric) == "20 km")
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: 20_000_000, viewer: metric) == "20.00 km")
        #expect(H.goalFigure(F.glasses, goal: F.glassesGoal, raw: 8, viewer: metric) == nil)
        #expect(H.goalFigure(F.lifts, goal: F.vol, raw: 10_000_000, FigureOpts(trim: true), viewer: metric) == "10,000 kg")
        #expect(H.goalFigure(F.lifts, goal: ["type": "reach", "basis": "field", "key": "weight",
                                             "targetValue": 1_000_000], raw: 1_000_000, viewer: metric) == "100.0 kg")
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: "x", viewer: metric) == "0.00 km")
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: 20, viewer: metric) == 20_000_000)
        #expect(H.goalTyped(F.lifts, goal: F.vol, display: 10000, viewer: metric) == 10_000_000)
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: "", viewer: metric) == nil)
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: " ", viewer: metric) == 0)
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: "5.5", viewer: metric) == 5_500_000)
        #expect(H.goalTyped(F.glasses, goal: F.glassesGoal, display: 8, viewer: metric) == nil)
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: 20_000_000, FigureOpts(trim: true), viewer: imperial)
            == "12.43 mi")
        #expect(H.goalFigure(F.lifts, goal: F.vol, raw: 10_000_000, FigureOpts(trim: true), viewer: imperial)
            == "22,046.2 lb")
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: 12.4274238447, viewer: imperial) == 20_000_000)
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: 12.43, viewer: imperial) == 20_004_146)
        // Node: the caller's opts win over the goal's; Number(raw) || 0.
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: 20_000_000, FigureOpts(system: .imperial, trim: true),
                             viewer: metric) == "12.43 mi")
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: .null, viewer: metric) == "0.00 km")
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: nil, viewer: metric) == "0.00 km")
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: "1e7", FigureOpts(trim: true), viewer: metric) == "10 km")
        #expect(H.goalFigure(F.run(), goal: F.runGoal, raw: .double(.infinity), viewer: metric) == "")
        #expect(H.goalFigure(F.lifts, goal: F.vol, raw: 10_000_000, FigureOpts(field: .column("weight")),
                             viewer: metric) == "10,000.0 kg")
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: .null, viewer: metric) == nil)
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: "x", viewer: metric) == nil)
        // JS gives 1e306 past Int; Swift's stored integers are `Int?` (§2.1.1).
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: 1e300, viewer: metric) == nil)
        #expect(H.goalTyped(F.temp, goal: ["type": "reach"], display: 68, viewer: imperial) == 2000)
        #expect(H.goalTyped(F.run(), goal: F.runGoal, display: 5, FigureOpts(unit: .m), viewer: metric) == 5_000_000)
    }

    // MARK: Typed figures

    @Test func inputTexts() {
        #expect(H.inputText(F.run(), 1650.123, viewer: metric) == "1650.12")
        #expect(H.inputText(F.run(), 3.1, viewer: metric) == "3.1")
        #expect(H.inputText(F.run(), 1.005, viewer: metric) == "1")
        #expect(H.inputText(F.run(), -0.001, viewer: metric) == "0")
        #expect(H.inputText(F.run(), 1e21, viewer: metric) == "1e+21")
        #expect(H.inputText(F.run(), "", viewer: metric) == "")
        #expect(H.inputText(F.run(), .null, viewer: metric) == "")
        #expect(H.inputText(F.sleep, 7.25, viewer: metric) == "7.3")
        #expect(H.inputText(F.glasses, 2.5, viewer: metric) == "3")
        // Node
        #expect(H.inputText(F.run(), " ", viewer: metric) == "0")
        #expect(H.inputText(F.run(), "1,650", viewer: metric) == "")
        #expect(H.inputText(F.run(), nil, viewer: metric) == "")
        #expect(H.inputText(F.run(), 123_456_789.555, viewer: metric) == "123456789.56")
        #expect(H.inputText(F.run(), -2.5, viewer: metric) == "-2.5")
        #expect(H.inputText(F.glasses, -2.5, viewer: metric) == "-3")
        #expect(H.inputText(F.run(), 9.995, viewer: metric) == "9.99")
        #expect(H.inputText(F.odd, 1e-7, viewer: metric) == "0")
        #expect(H.inputText(F.run(), 1e20, viewer: metric) == "100000000000000000000")
        #expect(H.inputText(F.temp, 98.65, viewer: imperial) == "98.7")
        #expect(H.inputText(F.run(), true, viewer: metric) == "1")
    }

    @Test func typedFigures() {
        let s5230400: [FigureSeed?] = [FigureSeed(stored: 5_230_400)]
        #expect(H.typedToStored(F.run(), 5.23, seeds: s5230400, viewer: metric) == 5_230_400)
        #expect(H.typedToStored(F.run(), 5.24, seeds: s5230400, viewer: metric) == 5_240_000)
        #expect(H.typedToStored(F.run(), 5.24, viewer: metric) == 5_240_000)
        #expect(H.typedToStored(F.run(), "", viewer: metric) == nil)
        #expect(H.typedToStored(F.run(), 2, seeds: [FigureSeed(stored: "x"), FigureSeed(stored: 1_999_000, display: 2)],
                                viewer: metric) == 1_999_000)
        #expect(H.typedToStored(F.run(), 5.23, seeds: [FigureSeed(stored: 5_229_999.5)], viewer: metric) == 5_230_000)
        #expect(H.typedToStored(F.run(), 5.23, seeds: [nil, FigureSeed(stored: 5_230_400), FigureSeed(stored: 5_230_001)],
                                viewer: metric) == 5_230_400)
        #expect(H.storedDelta(F.run(), 0.5, viewer: metric) == 500_000)
        #expect(H.storedDelta(F.run(), -0.5, viewer: metric) == -500_000)
        #expect(H.storedDelta(F.run(), "", viewer: metric) == nil)
        #expect(H.storedDelta(F.glasses, 2, viewer: metric) == 2)
        #expect(H.typedToStored(F.glasses, 3, seeds: [FigureSeed(stored: 3)], viewer: metric) == 3)
        #expect(H.storedDelta(F.sleep, 0.25, viewer: metric) == 3)
        #expect(H.typedToStored(F.sleep, 7.25, viewer: metric) == 73)
        #expect(H.typedToStored(F.run(), 3.25, seeds: [FigureSeed(stored: 5_230_000)], viewer: imperial) == 5_230_000)
        #expect(H.typedToStored(F.run(), 3.25, viewer: imperial) == 5_230_368)
        #expect(H.storedDelta(F.temp, 1.8, viewer: imperial) == 100)
        #expect(H.storedDelta(F.temp, 1, viewer: imperial) == 56)
        #expect(H.typedToStored(F.temp, 68, viewer: imperial) == 2000)
        #expect(H.storedDelta(F.run(), 0.1, viewer: imperial) == 160_934)
        // Node: an integral double seed counts; a string or bool seed does not; display "2" reads 2.
        #expect(H.typedToStored(F.run(), 5.23, seeds: [FigureSeed(stored: 5_230_400.0)], viewer: metric) == 5_230_400)
        #expect(H.typedToStored(F.run(), 5.23, seeds: [FigureSeed(stored: "5230400")], viewer: metric) == 5_230_000)
        #expect(H.typedToStored(F.run(), 1, seeds: [FigureSeed(stored: true)], viewer: metric) == 1_000_000)
        #expect(H.typedToStored(F.run(), 2, seeds: [FigureSeed(stored: 7, display: "2")], viewer: metric) == 7)
        #expect(H.typedToStored(F.run(), 2, seeds: [FigureSeed(stored: 7, display: .null)], viewer: metric) == 2_000_000)
        #expect(H.typedToStored(F.run(), 0.01, seeds: [FigureSeed(stored: 7)], viewer: metric) == 10000)
        #expect(H.typedToStored(F.run(), " ", viewer: metric) == 0)
        #expect(H.typedToStored(F.run(), 1e300, viewer: metric) == nil)
        #expect(H.typedToStored(F.run(), 5, seeds: [FigureSeed(stored: 5000)], FigureOpts(unit: .m), viewer: metric)
            == 5000)
        #expect(H.storedDelta(F.run(), 1e300, viewer: metric) == nil)
        #expect(H.storedDelta(F.run(), .null, viewer: metric) == nil)
        #expect(H.storedDelta(F.temp, 0, viewer: imperial) == 0)
        #expect(H.storedDelta(F.temp, -1, viewer: imperial) == -55)
        // Node (verify-K2.1a): past 2^53 the difference is the JS one of two
        // doubles (62549994824588448 + 1778 rounds to ...590224; exact Int
        // subtraction gives ...590226).
        #expect(H.storedDelta(F.temp, 1_125_899_906_842_624, viewer: imperial) == 62_549_994_824_590_224)
        #expect(H.storedDelta(F.temp, 1e17, viewer: imperial) == 5_555_555_555_555_556_352)
        #expect(H.storedDelta(F.temp, 1.6e17, viewer: imperial) == 8_888_888_888_888_890_368)
        #expect(H.storedDelta(F.temp, -1e17, viewer: imperial) == -5_555_555_555_555_554_304)
        // Node (verify-K2.1a): a JS-integer seed past Int that matches is the
        // JS answer (2^63), which has no Int: nil, never the next seed; one that
        // doesn't match is passed over; one inside Int is kept.
        #expect(H.typedToStored(F.run(), 5, seeds: [FigureSeed(stored: .double(0x1p63), display: 5),
                                                     FigureSeed(stored: 7, display: 5)], viewer: metric) == nil)
        #expect(H.typedToStored(F.run(), 5, seeds: [FigureSeed(stored: 1e300), FigureSeed(stored: 7, display: 5)],
                                viewer: metric) == 7)
        #expect(H.typedToStored(F.run(), 5, seeds: [FigureSeed(stored: .double(0x1p62), display: 5)], viewer: metric)
            == 4_611_686_018_427_387_904)
        #expect(H.finite(" "))
        #expect(!H.finite(""))
        #expect(!H.finite(nil))
        #expect(!H.finite(.null))
        #expect(H.finite(false))
        #expect(!H.finite("x"))
        #expect(H.finite([]))
        #expect(!H.finite(.double(.infinity)))
    }
}

extension RepoRecord {
    /// A tracker record for the figures suites (its rkey the URI's last segment).
    static func fixtureForFigures(uri: String, value: JSONObject) -> RepoRecord {
        let rkey = String(uri.split(separator: "/").last ?? "")
        return RepoRecord(uri: uri, rkey: rkey, collection: "to.atpota.tracker.number", value: value)
    }
}
