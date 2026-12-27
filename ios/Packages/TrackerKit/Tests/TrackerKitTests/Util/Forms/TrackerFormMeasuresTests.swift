// docs/ios/port/05-utils-trackers.md §5.3, Measures and Unit (05 §2.3.6 to
// §2.3.8): what they do to a draft's goal, its quick picks and its metrics,
// and what a measured tracker's settings read and write.
// `scripts/check-tracker-form.mjs`'s "units" groups and its "columns, totals
// and measures move them", computed by Node 22, `TZ=Europe/London`, en-US.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerFormMeasuresTests {
    typealias X = FormsFixture
    typealias F = TrackerForm

    /// `amountDraft(extra)`: km at one place, 20 km a week.
    private static let amount = X.pick(.amount).with("""
    {"name":"Run","config":{"unit":"km","scale":1,"presets":[{"id":"a","value":"5","op":"set"},{"id":"b","value":"10","op":"set"}]},
     "goal":{"type":"reach","aggregation":"sum","targetValue":200,"period":"week","scope":"current"}}
    """)

    private func picks(_ d: TrackerDraft) -> [String] { d.config.presets?.map(\.value) ?? [] }
    private func stored(_ built: JSONObject) -> [JSONValue] {
        (built["presets"]?.arrayValue ?? []).compactMap { $0.objectValue?["value"] }
    }
    private func measure(_ d: TrackerDraft, _ dimension: String, _ unit: String? = nil, _ system: UnitSystem = .metric) -> TrackerDraft {
        F.setMeasure(d, dimension, unit: unit, system: system)
    }
    private func measureColumn(_ d: TrackerDraft, _ id: String, _ dimension: String, _ unit: String? = nil,
                               _ system: UnitSystem = .metric) -> TrackerDraft {
        F.setColumnMeasure(d, rowId: id, dimension, unit: unit, system: system)
    }
    private func target(_ d: TrackerDraft, _ key: String) -> Int? { X.target(X.byKey(d.metrics, key)) }
    private func locked(_ t: TrackerRef, _ count: Int) -> Locks { F.locks(for: t, count: count) }

    // MARK: - An amount

    @Test func measuringMovesTheGoalNotThePicks() {
        let d = Self.amount
        #expect(F.draftMeasure(d, system: .metric) == nil && d.config.dimension == nil && d.config.unitPick == nil)
        let km = measure(d, "distance", "km"), m = F.draftMeasure(km, system: .metric)
        #expect(m?.dimension == "distance" && m?.unit == "km" && m?.scale == 3)
        #expect(km.config.dimension == "distance" && km.config.unitPick == "km")
        // What was typed is kept, hidden.
        #expect(km.config.unit == "km" && km.config.scale == 1)
        #expect(km.goal?.targetValue == 20_000_000 && picks(km) == ["5", "10"])
        let built = X.built(km)
        #expect(built["dimension"] == "distance" && built["unit"] == "m" && built["scale"] == 3 && built["unitOverride"] == nil)
        #expect(stored(built) == [5_000_000, 10_000_000])
        #expect(measure(km, "distance", "km") == km)
        // A count never measures; with no unit given, the owner's system's.
        #expect(measure(X.pick(.count), "distance") == X.pick(.count))
        #expect(measure(d, "mass").config.unitPick == "kg" && measure(d, "distance", nil, .imperial).config.unitPick == "mi")
    }

    @Test func aPinLeavesTheGoal() throws {
        let km = measure(Self.amount, "distance", "km"), mi = F.setMeasureUnit(km, "mi", system: .metric)
        #expect(mi.config.unitPick == "mi" && mi.goal == km.goal)
        // The same amount, at full precision.
        let first = try #require(picks(mi).first.flatMap(Double.init))
        #expect(abs(first - 3.10686) < 1e-4)
        let built = X.built(mi)
        #expect(built["unitOverride"] == "mi" && stored(built) == [5_000_000, 10_000_000])
        #expect(F.setMeasureUnit(mi, "kg", system: .metric) == mi && F.setMeasureUnit(mi, "mi", system: .metric) == mi)
        // Another dimension: the goal reads the same number in the new unit.
        #expect(measure(km, "mass", "kg").goal?.targetValue == 200_000)
        let warm = measure(km, "temperature")
        #expect(warm.config.dimension == "temperature" && warm.config.unitPick == "°C" && warm.goal?.targetValue == 2000)
    }

    @Test func backToSomethingElse() throws {
        let d = Self.amount, km = measure(d, "distance", "km"), free = measure(km, "")
        #expect(free.config.dimension == nil && free.config.unitPick == nil && F.draftMeasure(free, system: .metric) == nil)
        #expect(free.config.unit == "km" && free.config.scale == 1 && free.goal?.targetValue == 200)
        #expect(X.built(free) == X.built(d))
        let miles = measure(F.setMeasureUnit(km, "mi", system: .metric), "")
        #expect(miles.goal?.targetValue == 124)
        #expect(miles.config == TrackerDraft(#"{"config":{"unit":"mi","scale":1,"presets":[{"id":"a","value":"3.1","op":"set"},{"id":"b","value":"6.2","op":"set"}]}}"#).config)
        #expect(measure(d, "bogus") == d)
        // Nothing typed: the pick becomes the free-text unit.
        let idea = try #require(F.draftFromIdea(OnboardingPresets.preset("athlete-run"), now: X.nowM, viewer: X.metric, cal: X.cal))
        #expect(measure(idea, "").config.unit == "km")
        // Precision is hidden while it measures: it moves only the hidden figure.
        let two = F.setPrecision(km, 2, viewer: X.metric)
        #expect(two.config.scale == 2 && two.goal == km.goal)
        // Leaving the amount drops the measure.
        let auto = X.pick(.auto, from: km)
        #expect(auto.connection != nil && auto.config.dimension == nil && auto.config.unitPick == nil)
        #expect(X.pick(.count, from: km).config.dimension == nil)
    }

    /// A plan's checkpoints move with its target, each keeping its day (D-30).
    @Test func aPlansCheckpointsMove() {
        func plan(_ target: Int, _ first: Int, _ second: Int) -> Goal {
            Goal(raw: X.object(#"{"type":"reach","aggregation":"sum","targetValue":\#(target),"checkpoints":[{"value":\#(first),"date":"2026-06-30T12:00:00.000Z"},{"value":\#(second)}]}"#))
        }
        var d = X.pick(.amount).with(#"{"name":"Run","config":{"unit":"km","scale":1}}"#)
        d.goal = plan(1000, 250, 500)
        let far = measure(d, "distance")
        #expect(far.config == TrackerDraft(#"{"config":{"unit":"km","scale":1,"dimension":"distance","unitPick":"km"}}"#).config)
        #expect(far.goal == plan(100_000_000, 25_000_000, 50_000_000))
        #expect(measure(far, "").goal == d.goal)
    }

    // MARK: - A form's column

    private static let load = X.pick(.form).with("""
    {"name":"Strength","config":{"fields":[{"id":"r1","key":"exercise","label":"Exercise","type":"text"},
      {"id":"r2","key":"weight","label":"Weight","type":"number","unit":"lb","scale":1}],"rollups":[]},
     "goal":{"type":"reach","basis":"field","key":"weight","aggregation":"latest","direction":"increase","targetValue":2000}}
    """)

    @Test func aColumnsMeasureMovesItsGoal() throws {
        let d = Self.load, m = measureColumn(d, "r2", "mass", nil, .imperial)
        let row = try #require(m.config.fields?[1])
        #expect(row.dimension == "mass" && row.unitPick == "lb" && row.unit == "lb" && row.scale == 1)
        #expect(F.columnMeasure(row, system: .imperial)?.unit == "lb")
        #expect(try F.columnMeasure(#require(m.config.fields?[0]), system: .imperial) == nil)
        #expect(m.goal?.targetValue == 907_185)
        let stored = X.built(m, .imperial)["fields"]?.arrayValue?.last?.objectValue
        #expect(stored?["dimension"] == "mass" && stored?["unit"] == "g")
        let kg = measureColumn(m, "r2", "mass", "kg", .imperial)
        #expect(kg.goal == m.goal && kg.config.fields?[1].unitPick == "kg")
        let back = measureColumn(m, "r2", "", nil, .imperial)
        #expect(back.config.fields?[1].dimension == nil && back.goal?.targetValue == 2000)
        var other = d
        other.goal?.raw["key"] = "exercise"
        #expect(measureColumn(other, "r2", "mass", nil, .imperial).goal == other.goal)
        #expect(measureColumn(d, "nope", "mass", nil, .imperial) == d && measureColumn(d, "r1", "mass", nil, .imperial) == d)
    }

    /// A goal on a total (stored at scale 0) moves when the column it reads
    /// changes what the total measures.
    @Test func aTotalsGoalMovesWithItsColumn() {
        let d = Self.load.with("""
        {"config":{"fields":[{"id":"r1","key":"reps","label":"Reps","type":"number"},
           {"id":"r2","key":"weight","label":"Weight","type":"number","unit":"kg","scale":1}],
          "rollups":[{"id":"v1","key":"volume","label":"Volume","expr":"reps * weight"}]},
         "goal":{"type":"reach","basis":"rollup","key":"volume","aggregation":"sum","direction":"increase","targetValue":5000}}
        """)
        let m = measureColumn(d, "r2", "mass")
        #expect(m.goal?.targetValue == 5_000_000 && measureColumn(m, "r2", "").goal?.targetValue == 5000)
        #expect(measureColumn(m, "r2", "mass", "lb").goal == m.goal)
        #expect(measureColumn(d, "r1", "mass").goal?.targetValue == 5_000_000)
    }

    // MARK: - In a tracker's settings

    @Test func aStoredMeasureReadsBackExactly() {
        for viewer in [X.metric, X.imperial] {
            let metric = viewer.system == .metric
            for pin in [nil, "yd", metric ? "mi" : "km"] as [String?] {
                let t = pin.map { X.changed(X.measuredRun, #"{"unitOverride":"\#($0)"}"#) } ?? X.measuredRun
                let d = X.draft(t, viewer), want = pin ?? (metric ? "km" : "mi")
                #expect(d.config.dimension == "distance" && d.config.unitPick == want && d.config.unit == "")
                #expect(d.config.scale == MeasureUnit(rawValue: want)?.decimals)
                let b = X.built(d, viewer.system)
                #expect(b["dimension"] == "distance" && b["unit"] == "m" && b["scale"] == 3 && b["unitOverride"] == pin.map(JSONValue.string))
                #expect(stored(b) == [5_000_000, 1_609_344])
                #expect(X.patch(d, d, t, count: 3, viewer.system) == RecordPatch() && !F.draftChanged(d, d, system: viewer.system))
            }
        }
        let strength = X.tracker(.dataset, "s", """
        {"name":"Strength","inputMethod":"form","fields":[{"key":"exercise","label":"Exercise","type":"text"},
          {"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1,"unitOverride":"lb"}]}
        """)
        let d = X.draft(strength)
        #expect(d.config.fields?[1].dimension == "mass" && d.config.fields?[1].unitPick == "lb")
        #expect(X.built(d)["fields"] == strength.value["fields"])
    }

    @Test func whatItMeasuresLocksItsUnitDoesNot() {
        let t = X.measuredRun, d = X.draft(t)
        #expect(locked(t, 3).dimension && locked(t, 3).scale && !locked(t, 0).dimension)
        #expect(!locked(X.metricRide, 3).dimension)
        let pinned = F.setMeasureUnit(d, "mi", system: .metric), patch = X.patch(d, pinned, t, count: 3)
        #expect(patch == ["unitOverride": .set("mi")])
        let shown = F.previewTracker(t, pinned, fields: patch)
        #expect(shown.uri == t.uri && shown.value["dimension"] == "distance" && shown.value["unitOverride"] == "mi" && shown.value["unit"] == "m")
        let miles = X.changed(t, #"{"unitOverride":"mi"}"#), md = X.draft(miles)
        #expect(X.patch(md, F.setMeasureUnit(md, "km", system: .metric), miles, count: 3) == RecordPatch(removing: ["unitOverride"]))
        // Locked, a measured record stays measured.
        let freed = X.patch(d, measure(d, ""), t, count: 3)
        #expect(["dimension", "unit", "scale", "presets"].allSatisfy { freed[$0] == nil })

        let free = X.tracker(.number, "f", #"{"name":"Run","inputMethod":"value","unit":"km","scale":1,"presets":[{"id":"a","value":50,"op":"set"}]}"#)
        let fd = X.draft(free), measured = measure(fd, "distance", "mi")
        #expect(X.patch(fd, measured, free, count: 3) == RecordPatch())
        let open = X.patch(fd, measured, free, count: 0)
        #expect(open.values["dimension"] == "distance" && open.values["unit"] == "m" && open.values["scale"] == 3)
        #expect(open.values["unitOverride"] == "mi" && stored(open.values) == [8_046_720])
        let back = X.patch(d, measure(d, ""), t, count: 0)
        #expect(back.removed.contains("dimension") && back.values["unit"] == "km" && back.values["scale"] == 2)
    }

    @Test func lockedColumns() {
        let strength = X.tracker(.dataset, "s", """
        {"name":"Strength","fields":[{"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1},
          {"key":"load","label":"Load","type":"number","unit":"kg","scale":1}]}
        """)
        let d = X.draft(strength)
        var edited = d
        edited.config.fields?[0].unitPick = "lb"
        edited.config.fields?[1].dimension = "mass"
        edited.config.fields?[1].unitPick = "kg"
        #expect(X.patch(d, edited, strength, count: 2).values["fields"] == StoreVectors.json("""
        [{"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1,"unitOverride":"lb"},
         {"key":"load","label":"Load","type":"number","unit":"kg","scale":1}]
        """))
    }

    // MARK: - What the owner reads

    private func line(_ g: Goal?, _ shape: DraftShape, _ viewer: UnitsViewer = FormsFixture.metric) -> String {
        F.goalLine(for: g, shape: shape, viewer: viewer, now: X.nowM, cal: X.cal, locale: X.locale)
    }
    private func goal(_ text: String) -> Goal { Goal(raw: X.object(text)) }

    @Test func thePreviewReadsTheOwnersUnit() {
        let km = measure(Self.amount, "distance", "km"), m = F.previewModel(km, viewer: X.metric, locale: X.locale)
        #expect(m.card.value == "0.00" && m.card.unit == "km" && m.card.picks == ["5 km", "10 km"])
        #expect(m.tile.value == "0.00" && m.tile.unit == "km this week")
        #expect(m.question == "How many km today?")
        let stored = DraftShape(substrate: .number, inputMethod: .value, name: "Run", unit: "m", scale: 3, dimension: "distance")
        #expect(F.questionFor(stored, viewer: X.metric) == "How many km today?")
        #expect(F.previewModel(Self.amount, viewer: X.metric, locale: X.locale).card.value == "0.0")
    }

    @Test func goalLinesReadTheOwnersUnit() {
        let km = measure(Self.amount, "distance", "km"), shape = F.shapeOf(km, system: .metric)
        #expect(shape.dimension == "distance" && shape.unitOverride == nil && F.shapeOf(Self.amount, system: .metric).dimension == nil)
        #expect(line(km.goal, shape) == "20 km a week, in total")
        #expect(F.stepValue(.goal, km, viewer: X.metric, now: X.nowM, cal: X.cal, locale: X.locale) == "20 km a week, in total")
        #expect(line(goal(#"{"type":"range","min":7000000,"max":9000000}"#), shape) == "7 to 9 km")
        // A total's goal is stored at scale 0, in the base unit.
        let form = DraftShape(
            substrate: .dataset,
            fields: [FieldDef(raw: ["key": "reps", "label": "Reps", "type": "number", "scale": 0]),
                     FieldDef(raw: ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1])],
            rollups: [RollupDef(raw: ["key": "volume", "label": "Volume", "expr": "reps * weight", "dimension": "mass"])])
        #expect(line(goal(#"{"type":"reach","basis":"rollup","key":"volume","aggregation":"sum","targetValue":5000000,"period":"week"}"#), form)
            == "5,000 kg a week, in total")
        #expect(line(goal(#"{"type":"reach","basis":"field","key":"weight","aggregation":"latest","targetValue":1000000}"#), form)
            == "100 kg, the latest one")
        #expect(line(Self.amount.goal, F.shapeOf(Self.amount, system: .metric)) == "20 km a week, in total")

        let mi = F.shapeOf(measure(Self.amount, "distance", nil, .imperial), system: .imperial)
        #expect(line(goal(#"{"type":"reach","aggregation":"sum","targetValue":20000000,"period":"week","scope":"current"}"#), mi, X.imperial)
            == "12.43 mi a week, in total")
        #expect(F.defaultGoal(.reach, shape: mi, viewer: X.imperial)?.targetValue == 16_093_440)
        #expect(F.defaultGoal(.limit, shape: mi, viewer: X.imperial)?.targetValue == 3_218_688)
        let free = DraftShape(substrate: .number, inputMethod: .value, scale: 1)
        #expect(F.defaultGoal(.reach, shape: free, viewer: X.imperial)?.targetValue == 100)
    }

    // MARK: - Metrics follow (07, D-26)

    @Test func anAmountsMetricsMoveWithItsGoal() {
        var d = Self.amount
        d.metrics = X.metrics("""
        [{"key":"week","label":"This week","basis":"value","aggregation":"sum","period":"week","goal":{"type":"reach","targetValue":200,"direction":"increase"}},
         {"key":"days","label":"Days logged","basis":"count","aggregation":"count","period":"week","goal":{"type":"reach","targetValue":3,"direction":"increase"}},
         {"key":"runs","label":"Runs","basis":"value","aggregation":"count","period":"week","goal":{"type":"reach","targetValue":4,"direction":"increase"}}]
        """)
        func counts(_ d: TrackerDraft) -> [Int?] { [target(d, "days"), target(d, "runs")] }
        let m = measure(d, "distance", "km")
        #expect(target(m, "week") == 20_000_000 && m.goal?.targetValue == 20_000_000 && counts(m) == [3, 4])
        #expect(F.setMeasureUnit(m, "mi", system: .metric).metrics == m.metrics)
        let back = measure(m, "")
        #expect(target(back, "week") == 200 && back.goal?.targetValue == 200 && counts(back) == [3, 4])
        let kg = measure(m, "mass", "kg")
        #expect(target(kg, "week") == 200_000 && kg.goal?.targetValue == 200_000)
        let two = F.setPrecision(d, 2, viewer: X.metric)
        #expect(target(two, "week") == 2000 && two.goal?.targetValue == 2000 && counts(two) == [3, 4])
        #expect(F.setPrecision(m, 2, viewer: X.metric).metrics == m.metrics)
        // The setters never add the key to a draft without it.
        #expect(measure(Self.amount, "distance", "km").metrics == nil && F.setPrecision(Self.amount, 2, viewer: X.metric).metrics == nil)
    }

    @Test func aRenamedNewColumnMovesItsMetrics() throws {
        let ride = X.pick(.form).with("""
        {"name":"Ride","config":{"fields":[{"id":"n1","key":"dist","label":"Dist","type":"number","dimension":"distance","unitPick":"km","unit":"","scale":2},
           {"id":"n2","key":"time","label":"Time","type":"duration","unit":"min","scale":0}],"rollups":[{"id":"t1","key":"vol","label":"Vol","expr":"dist * 2"}]},
         "metrics":[{"key":"far","label":"Distance","basis":"field","field":"dist","aggregation":"sum","period":"week"},
          {"key":"pace","label":"Pace","basis":"ratio","field":"time","over":"dist","aggregation":"sum","period":"all","goal":{"type":"reach","targetValue":300000,"direction":"decrease"}},
          {"key":"vol","label":"Vol","basis":"rollup","field":"vol","aggregation":"sum","period":"all"}]}
        """)
        let rows = try #require(ride.config.fields)
        var renamed = rows
        renamed[0].key = "distance"
        renamed[0].label = "Distance"
        let rn = F.setColumns(ride, renamed, system: .metric)
        #expect(X.byKey(rn.metrics, "far")?.raw["field"] == "distance")
        #expect(X.byKey(rn.metrics, "pace")?.raw["over"] == "distance" && X.byKey(rn.metrics, "pace")?.raw["field"] == "time")
        #expect(target(rn, "pace") == 300_000 && X.byKey(rn.metrics, "vol")?.raw["field"] == "vol")
        #expect(F.setColumns(ride, rows, system: .metric).metrics == ride.metrics)
        var typed = rows
        typed[1].type = "number"
        #expect(X.byKey(F.setColumns(ride, typed, system: .metric).metrics, "pace")?.raw["goal"] == nil)
        var totals = try #require(ride.config.rollups)
        #expect(F.setTotals(ride, totals, system: .metric).metrics == ride.metrics)
        totals[0].key = "load"
        totals[0].label = "Load"
        let load = F.setTotals(ride, totals, system: .metric)
        #expect(X.byKey(load.metrics, "vol")?.raw["field"] == "load" && load.metrics?.prefix(2) == ride.metrics?.prefix(2))
    }

    @Test func aTotalsMetricMovesWithWhatItMeasures() throws {
        let d = X.pick(.form).with("""
        {"name":"Strength","config":{"fields":[{"id":"r1","key":"reps","label":"Reps","type":"number"},
           {"id":"r2","key":"weight","label":"Weight","type":"number","unit":"kg","scale":1}],
          "rollups":[{"id":"v1","key":"volume","label":"Volume","expr":"reps * weight"}]},
         "goal":{"type":"reach","basis":"rollup","key":"volume","aggregation":"sum","direction":"increase","targetValue":5000},
         "metrics":[{"key":"vol","label":"Volume","basis":"rollup","field":"volume","aggregation":"sum","period":"week","goal":{"type":"reach","targetValue":5000,"direction":"increase"}},
          {"key":"heavy","label":"Heaviest","basis":"field","field":"weight","aggregation":"max","period":"all","goal":{"type":"reach","targetValue":1000,"direction":"increase"}},
          {"key":"sets","label":"Sets with weight","basis":"field","field":"weight","aggregation":"count","period":"all","goal":{"type":"reach","targetValue":7,"direction":"increase"}},
          {"key":"rows","label":"Rows","basis":"count","aggregation":"count","period":"week","goal":{"type":"reach","targetValue":9,"direction":"increase"}}]}
        """)
        let m = measureColumn(d, "r2", "mass")
        #expect(m.goal?.targetValue == 5_000_000)
        #expect(["vol", "heavy", "sets", "rows"].map { target(m, $0) } == [5_000_000, 1_000_000, 7, 9])
        let onWeight = d.with(#"{"goal":{"type":"reach","basis":"field","key":"weight","aggregation":"max","direction":"increase","targetValue":1000}}"#)
        #expect(measureColumn(onWeight, "r2", "mass").goal?.targetValue == 1_000_000)
        let back = measureColumn(m, "r2", "")
        #expect(target(back, "vol") == 5000 && target(back, "heavy") == 1000)
        #expect(measureColumn(m, "r2", "mass", "lb").metrics == m.metrics)
        // A total that stops measuring moves them back.
        var totals = try #require(m.config.rollups)
        totals[0].expr = "reps * 2"
        let plain = F.setTotals(m, totals, system: .metric)
        #expect(target(plain, "vol") == 5000 && plain.goal?.targetValue == 5000)
    }

    @Test func aColumnThatStopsMeasuring() throws {
        var d = Self.load
        d.metrics = X.metrics("""
        [{"key":"heavy","label":"Heaviest","basis":"field","field":"weight","aggregation":"max","period":"all","goal":{"type":"reach","targetValue":2000,"direction":"increase"}}]
        """)
        let m = measureColumn(d, "r2", "mass", nil, .imperial)
        #expect(target(m, "heavy") == 907_185 && m.goal?.targetValue == 907_185)
        var rows = try #require(m.config.fields)
        rows[1].type = "duration"
        let duration = F.setColumns(m, rows, system: .imperial)
        #expect(target(duration, "heavy") == 2000 && duration.goal?.targetValue == 2000)
    }

    /// A ratio loses its target when what its distance column measures
    /// changes; a pin keeps it.
    @Test func aRatiosTarget() throws {
        let d = X.draft(X.metricRide, X.imperial)
        let id = try #require(d.config.fields?.first { $0.key == "distance" }?.id)
        #expect(measureColumn(d, id, "distance", "km", .imperial).metrics == d.metrics)
        let onDistance = d.with(#"{"goal":{"type":"reach","basis":"field","key":"distance","aggregation":"sum","direction":"increase","targetValue":60000000}}"#)
        let length = measureColumn(onDistance, id, "length", nil, .imperial), free = measureColumn(d, id, "", nil, .imperial)
        for moved in [length, free] {
            #expect(X.byKey(moved.metrics, "speed")?.raw["goal"] == nil && X.byKey(moved.metrics, "pace")?.raw["goal"] == nil)
        }
        #expect(target(length, "week-distance") == length.goal?.targetValue && target(length, "week-distance") != 60_000_000)
    }
}
