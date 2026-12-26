// GoalForm: `src/utils/goalForm.js` (docs/ios/port/04-utils-core.md §1.7,
// §2.9, §3.5; vectors §5.14, from check-tracker-models.mjs §9,
// check-goal-pace.mjs, check-tracker-form.mjs and the spec's scratch runs).
// Europe/London, en_US, the owner's viewer (metric unless a row says
// imperial). Every expected value is the bench's own or Node 22's from the
// web modules (TZ=Europe/London); a goal is compared as an unordered object
// (the JS's key order is not kept, 04 §3.5), and a round trip against the
// goal Node writes, which is what `goalEquals` compares. The rows past
// §5.14's come from K2.2g's scratch `vec.mjs` and `pins.mjs` and its
// differential run; the last six are the verifier's, and two of them run
// in New York and Auckland as well.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GoalFormTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let en = Locale(identifier: "en_US")
    static let metric = UnitsViewer(system: .metric, did: "did:plc:me")
    static let imperial = UnitsViewer(system: .imperial, did: "did:plc:me")
    static let dates = Dates(cal: london, words: DateWords(locale: en, cal: london))

    static let gf = GoalFormModel(cal: london, locale: en, viewer: metric)
    static let gfImperial = GoalFormModel(cal: london, locale: en, viewer: imperial)
    static func model(_ system: UnitSystem) -> GoalFormModel { system == .metric ? gf : gfImperial }

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: london)! }
    /// Thursday 17 December 2026, noon UTC (P9.2's `NOW`, P9.3's `NOW_P`).
    static let NOW = at("2026-12-17T12:00:00Z")

    /// `dateToIso(day)`: the day's local midnight.
    static func iso(_ day: String) -> JSONValue { .string(dates.dateToIso(day)!) }
    /// `dayStamp(day)`: the day's noon UTC.
    static func stamp(_ day: String) -> JSONValue { .string(Dates.dayStamp(day)!) }

    static func goal(_ raw: JSONObject) -> Goal { Goal(raw: raw) }

    // §5.14's bare contexts (the benches pass these objects straight in).
    static let ctxN = GoalContext(type: .reach, substrate: .number, inputMethod: .value, scale: 1)
    static let ctxT = GoalContext(type: .reach, substrate: .time, inputMethod: .clock, scale: 0)
    static let ctxS = GoalContext(type: .streak, substrate: .number, inputMethod: .toggle, scale: 0)
    static let ctxL = GoalContext(type: .limit, substrate: .number, inputMethod: .counter, scale: 0)
    static let ctxR = GoalContext(type: .range, substrate: .number, inputMethod: .rating, scale: 0,
                                  bounds: RatingBounds(min: 1, max: 5))
    static let ctxC = GoalContext(type: .reach, substrate: .list, inputMethod: .note, scale: 0)
    static let ctxD = GoalContext(type: .reach, substrate: .dataset, inputMethod: .form, scale: 1, basis: .field,
                                  bindKey: "weight")
    /// check-goal-pace's books context.
    static let ctx0 = GoalContext(type: .reach, substrate: .number, inputMethod: .value, scale: 0)

    /// check-tracker-models' Strength columns.
    static let strengthFields: [FieldDef] = [
        FieldDef(raw: ["key": "lift", "label": "Lift", "type": "text"]),
        FieldDef(raw: ["key": "reps", "label": "Reps", "type": "number", "scale": 0]),
        FieldDef(raw: ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1, "required": true]),
    ]
    static let strengthRollups = [RollupDef(raw: ["key": "volume", "label": "Volume", "expr": "reps * weight"])]

    static let readingGoal = goal(["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
                                   "targetValue": 1800, "cadence": ["frequency": "daily"]])
    static let runGoal = goal(["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
                               "targetValue": 200, "cadence": ["frequency": "weekly"]])

    // MARK: A reach (§5.14, check-tracker-models 876–885)

    @Test func aFreshReachForm() {
        let f0 = Self.gf.formFrom(nil, Self.ctxN)
        #expect(f0.targetValue == "" && f0.aggregation == "latest" && f0.sumPeriod == "all")
        #expect(f0.direction == "increase" && f0.deadline == "")
    }

    @Test func aReachFromTheForm() {
        let f0 = Self.gf.formFrom(nil, Self.ctxN)
        var f = f0
        f.targetValue = "20"; f.aggregation = "sum"; f.sumPeriod = "week"
        #expect(Self.gf.goalFrom(f, Self.ctxN).raw == ["type": "reach", "aggregation": "sum", "direction": "increase",
                                                       "targetValue": 200, "period": "week", "scope": "current"])
        f.sumPeriod = "all"
        #expect(Self.gf.goalFrom(f, Self.ctxN).raw == ["type": "reach", "aggregation": "sum", "direction": "increase",
                                                       "targetValue": 200])
        var mean = f0
        mean.targetValue = "5.5"; mean.aggregation = "mean"; mean.period = "rolling"; mean.rollingWindowDays = "0"
        #expect(Self.gf.goalFrom(mean, Self.ctxN).raw == [
            "type": "reach", "aggregation": "mean", "direction": "increase", "targetValue": 55, "scope": "current",
            "period": "rolling", "rollingWindowDays": 7,
        ])
        var start = f0
        start.targetValue = "80"; start.startValue = "95.5"; start.direction = "decrease"
        #expect(Self.gf.goalFrom(start, Self.ctxN).raw["startValue"] == 955)
        start.startValue = ""
        #expect(Self.gf.goalFrom(start, Self.ctxN).raw["startValue"] == nil)
        var dated = f0
        dated.targetValue = "1"; dated.deadline = "2026-10-31"
        #expect(Self.gf.goalFrom(dated, Self.ctxN).raw["deadline"] == "2026-10-31T12:00:00.000Z")
        dated.deadline = "31/10/2026"
        #expect(Self.gf.goalFrom(dated, Self.ctxN).raw["deadline"] == nil)
    }

    // MARK: Time, streaks, limits, ratings, counts (check-tracker-models 887–910)

    @Test func aTimeTargetInHoursAndMinutes() {
        let ft = Self.gf.formFrom(Self.readingGoal, Self.ctxT)
        #expect(ft.targetHours == "0" && ft.targetMinutes == "30")
        var f = ft
        f.targetHours = "2"; f.targetMinutes = "15"
        #expect(Self.gf.goalFrom(f, Self.ctxT).raw["targetValue"] == 8100)
        f.targetHours = "1"; f.targetMinutes = "6"
        var limit = Self.ctxT
        limit.type = .limit
        #expect(Self.gf.goalFrom(f, limit).raw["targetValue"] == 3960)
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "1", targetMinutes: "6")) == "That is 1h 06m.")
        // vec.mjs
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "2", targetMinutes: "15")) == "That is 2h 15m.")
        #expect(GoalFormModel.durationWords(GoalFormDraft()) == "")
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "0", targetMinutes: "45")) == "That is 45m.")
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "26", targetMinutes: "0")) == "That is 26h.")
    }

    @Test func streaks() {
        #expect(Self.gf.goalFrom(Self.gf.formFrom(nil, Self.ctxS), Self.ctxS).raw
            == ["type": "streak", "cadence": ["frequency": "daily"]])
        #expect(Self.gf.goalFrom(GoalFormDraft(frequency: "weekly", timesPerPeriod: "3", rate: "150"), Self.ctxS).raw
            == ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 100]])
        #expect(Self.gf.goalFrom(GoalFormDraft(frequency: "daily", timesPerPeriod: "0", rate: "-5"), Self.ctxS).raw
            == ["type": "streak", "cadence": ["frequency": "daily"]])
    }

    @Test func aDailyLimit() {
        var f = Self.gf.formFrom(nil, Self.ctxL)
        f.targetValue = "2"
        #expect(Self.gf.goalFrom(f, Self.ctxL).raw
            == ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]])
    }

    @Test func ratingsAndRanges() {
        let fr = Self.gf.formFrom(nil, Self.ctxR)
        #expect(fr.min == "1" && fr.max == "5")
        var reach = Self.ctxR
        reach.type = .reach
        let fre = Self.gf.formFrom(nil, reach)
        #expect(fre.targetValue == "5" && fre.aggregation == "mean")
        let range = GoalContext(type: .range, substrate: .number, inputMethod: .value, scale: 1)
        #expect(Self.gf.goalFrom(GoalFormDraft(min: "6.5", max: "9"), range).raw == ["type": "range", "min": 65, "max": 90])
    }

    @Test func countsAndBoundColumns() {
        #expect(Self.gf.goalFrom(GoalFormDraft(targetValue: "12.7"), Self.ctxC).raw
            == ["type": "reach", "basis": "count", "targetValue": 12])
        #expect(Self.gf.goalFrom(GoalFormDraft(aggregation: "latest", targetValue: "100"), Self.ctxD).raw == [
            "type": "reach", "basis": "field", "key": "weight", "aggregation": "latest", "direction": "increase",
            "targetValue": 1000,
        ])
    }

    /// check-tracker-models 912–927: each goal through the form and back, as
    /// Node writes it (a run's `basis: 'value'` is the default, so it goes).
    @Test func roundTrips() {
        let dl: JSONValue = "2026-10-31T12:00:00.000Z"
        let trips: [(JSONObject, GoalContext, JSONObject)] = [
            (Self.runGoal.raw, Self.ctxN,
             ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200,
              "cadence": ["frequency": "weekly"]]),
            (["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200, "period": "week",
              "scope": "current"], Self.ctxN,
             ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200, "period": "week",
              "scope": "current"]),
            (["type": "reach", "aggregation": "mean", "direction": "decrease", "targetValue": 55, "period": "month",
              "scope": "overall"], Self.ctxN,
             ["type": "reach", "aggregation": "mean", "direction": "decrease", "targetValue": 55, "scope": "overall",
              "period": "month"]),
            (["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 30, "deadline": dl,
              "startValue": 10], Self.ctxN,
             ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 30, "startValue": 10,
              "deadline": dl]),
            (Self.readingGoal.raw, Self.ctxT,
             ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 1800,
              "cadence": ["frequency": "daily"]]),
            (["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]], Self.ctxS,
             ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]]),
            (["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]], Self.ctxL,
             ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]]),
            (["type": "range", "min": 2, "max": 4], Self.ctxR, ["type": "range", "min": 2, "max": 4]),
            (["type": "reach", "basis": "count", "targetValue": 12], Self.ctxC,
             ["type": "reach", "basis": "count", "targetValue": 12]),
        ]
        for (g, ctx, want) in trips {
            #expect(Self.gf.goalFrom(Self.gf.formFrom(Self.goal(g), ctx), ctx).raw == want)
        }
    }

    @Test func aGoalOfAnotherKindStartsFresh() {
        var streak = Self.ctxN
        streak.type = .streak
        #expect(Self.gf.formFrom(Self.runGoal, streak).frequency == "daily")
    }

    // MARK: Kinds, aggregations, words (check-tracker-models 930–951)

    @Test func kindsAndAggregations() {
        #expect(GoalFormModel.reachAggs(.number, .rating) == [.latest, .mean])
        #expect(GoalFormModel.reachAggs(.list, .note) == [.count])
        #expect(GoalFormModel.reachAggs(.number, nil) == [.latest, .sum, .mean])
        #expect(GoalFormModel.defaultAgg(.number, .rating, bounds: true) == .mean)
        #expect(GoalFormModel.defaultAgg(.number, .value) == .latest)
        #expect(GoalFormModel.defaultAgg(.time, .clock) == .sum)
        #expect(GoalFormModel.goalKinds(.project, nil) == [])
        #expect(GoalFormModel.goalKinds(.list, .note) == [GoalChoice.none, .streak, .reach])
        // vec.mjs
        #expect(GoalFormModel.goalKinds(.number, .value) == [GoalChoice.none, .streak, .reach, .range, .limit])
        #expect(GoalFormModel.goalKinds(.time, .clock) == [GoalChoice.none, .streak, .reach, .limit])
        #expect(GoalFormModel.goalKinds(.game, .scorecard) == [GoalChoice.none, .streak, .reach])
        #expect(GoalFormModel.goalKinds(.number, .toggle) == [GoalChoice.none, .streak, .reach, .limit])
        #expect(GoalFormModel.reachAggs(.number, .counter) == [.latest, .sum, .mean])
        #expect(GoalFormModel.reachAggs(.number, .toggle) == [.sum])
        #expect(GoalFormModel.reachAggs(.time, .clock) == [.sum, .mean])
        #expect(GoalFormModel.reachAggs(.game, .scorecard) == [.count])
        #expect(GoalFormModel.reachAggs(.project, nil) == [.latest])
    }

    @Test func theWordsAndOptions() {
        #expect(GoalFormModel.kindWords[.streak]?.long == "Do it often")
        #expect(GoalFormModel.kindWords[GoalChoice.none]?.blurb == "Just keep a record")
        #expect(GoalFormModel.kindWords[.limit] == GoalKindWords(short: "Limit", long: "Stay under a limit",
                                                                  blurb: "Like fewer than 2 coffees a day"))
        #expect(GoalFormModel.kindWords.count == 5)
        let o = GoalFormModel.options
        #expect(o.frequency.map(\.id) == ["daily", "weekly", "monthly", "yearly"])
        #expect(o.frequency.map(\.label) == ["Day", "Week", "Month", "Year"])
        #expect(o.aggregation == ["latest": "Latest", "sum": "Total", "mean": "Average"])
        #expect(o.meanPeriod.map(\.id) == ["day", "week", "month", "rolling"])
        #expect(o.sumPeriod.map(\.label) == ["All time", "Day", "Week", "Month"])
        #expect(o.direction.map(\.label) == ["Up", "Down"])
        #expect(o.scope.map(\.label) == ["This one", "All time"])
        #expect(GoalFormModel.perDay == ["day": 1, "week": 7, "month": 30.4, "year": 365])
        #expect(GoalFormModel.checkpointNameMax == 60)
    }

    @Test func bindings() {
        let weight = Self.gf.resolveBinding(Self.goal(["basis": "field", "key": "weight"]), fields: Self.strengthFields)
        #expect(weight == GoalBinding(basis: .field, key: "weight", scale: 1, unit: "kg"))
        #expect(Self.gf.resolveBinding(Self.goal(["basis": "count"])) == GoalBinding(basis: .count, key: nil, scale: 0,
                                                                                     unit: "rows"))
        #expect(Self.gf.resolveBinding(Self.goal([:])) == nil)
        #expect(Self.gf.resolveBinding(nil) == nil)
        let opts = Self.gf.bindingOptions(fields: Self.strengthFields + [FieldDef(raw: ["key": "ok", "label": "OK", "type": "toggle"])],
                                          rollups: Self.strengthRollups, goalType: .reach)
        #expect(opts.map(\.id) == ["count::", "field:reps", "field:weight", "field:ok", "rollup:volume"])
        #expect(Self.gf.bindingOptions(fields: Self.strengthFields, rollups: [], goalType: .limit).first?.id == "field:reps")
        #expect(GoalFormModel.bindingId(GoalBinding(basis: .count)) == "count::")
        #expect(GoalFormModel.bindingId(GoalBinding(basis: .rollup, key: "volume")) == "rollup:volume")
        #expect(GoalFormModel.bindingId(nil) == "")
        // An option's id is its binding's.
        #expect(opts.allSatisfy { GoalFormModel.bindingId($0.binding) == $0.id })
    }

    @Test func contexts() {
        let gc = Self.gf.context(type: .reach, substrate: .dataset, inputMethod: .form, scale: 3,
                                 binding: GoalBinding(basis: .field, key: "weight", scale: 1, unit: "kg"))
        #expect(gc.needsBinding && gc.scale == 1 && gc.unit == "kg" && gc.basis == .field && gc.bindKey == "weight")
        #expect(GoalFormModel.signature(gc) == "reach|field|weight|1")
        let gr = Self.gf.context(type: .reach, substrate: .number, inputMethod: .rating, scale: 0, unit: "",
                                 rating: RatingDef(raw: ["min": 1, "max": 5]))
        #expect(gr.bounds == RatingBounds(min: 1, max: 5) && !gr.needsBinding)
        #expect(!Self.gf.context(type: .streak, substrate: .dataset, inputMethod: .form).needsBinding)
        // A rating whose bound isn't a number has none (`Number('a')`), a string one reads as its number.
        #expect(Self.gf.context(type: .range, substrate: .number, inputMethod: .rating,
                                rating: RatingDef(raw: ["min": "a", "max": 5])).bounds == nil)
        #expect(Self.gf.context(type: .range, substrate: .number, inputMethod: .rating,
                                rating: RatingDef(raw: ["min": "1", "max": "7"])).bounds == RatingBounds(min: 1, max: 7))
    }

    @Test func spansAndPace() {
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "20"), Self.ctxN) == (min: 0, max: 400))
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: ""), Self.ctxC) == (min: 0, max: 100))
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "3"), Self.ctxR) == (min: 1, max: 5))
        var km = Self.ctxN
        km.unit = "km"
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "week"), km)
            == "That is 2.9 km a day.")
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "all"), Self.ctxN) == "")
        // vec.mjs
        var s2 = Self.ctx0
        s2.scale = 2
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "0"), Self.ctx0) == (min: 0, max: 10))
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "-5"), s2) == (min: 0, max: 1000))
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "0.004"), s2) == (min: 0, max: 1000))
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "3"), Self.ctxC) == (min: 0, max: 10))
        // Past Int the span holds at its end (JS: 2e301).
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "1e300"), Self.ctxN) == (min: 0, max: .max))
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "month"), Self.ctx0)
            == "That is 0.7 a day.")
        var pages = Self.ctx0
        pages.unit = "pages"
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "1000", sumPeriod: "year"), pages)
            == "That is 2.7 pages a day.")
        #expect(Self.gf.pace(GoalFormDraft(targetValue: "20", sumPeriod: "week"), Self.ctxT) == "")
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "-5", sumPeriod: "week"), Self.ctx0) == "")
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "20000", sumPeriod: "day"), Self.ctx0)
            == "That is 20,000 a day.")
    }

    /// One of what a source counts reads singular, a unit typed by hand as typed.
    @Test func thePaceOfOne() {
        var shape = DraftShape(substrate: .number, inputMethod: .value, unit: "posts")
        func pace(_ target: String) -> String {
            let ctx = Self.gf.context(type: .reach, substrate: .number, inputMethod: .value, unit: "posts", spec: FigureHolder(uri: nil, value: shape.value))
            return Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: target, sumPeriod: "week"), ctx)
        }
        #expect(pace("7") == "That is 1 posts a day.")
        shape.connection = ConnectionConfig(json: ["collection": "app.bsky.feed.post", "metric": "count"])
        #expect(pace("7") == "That is 1 post a day." && pace("14") == "That is 2 posts a day.")
    }

    // MARK: Measured goal forms (P8.1, §5.14's metric | imperial table)

    static let mSpec = FigureHolder(uri: nil, value: ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3])
    static func ctxM(_ m: GoalFormModel, _ type: GoalChoice = .reach, spec: FigureHolder = mSpec) -> GoalContext {
        m.context(type: type, substrate: .number, inputMethod: .value, scale: 3, unit: "m", spec: spec)
    }
    static let RUN_GOAL = goal(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 20_000_000,
                                "period": "week", "scope": "current"])

    @Test(arguments: [UnitSystem.metric, .imperial])
    func aMeasuredAmount(_ system: UnitSystem) {
        let m = Self.model(system)
        let km = system == .metric
        let ctx = Self.ctxM(m)
        #expect(ctx.unit == (km ? "km" : "mi") && ctx.scale == 3 && ctx.measured)
        #expect(ctx.figure == FigureOpts() && ctx.step == 0.1 && ctx.decimals == 2)
        let streak = Self.ctxM(m, .streak)
        #expect(streak.unit == "m" && !streak.measured && streak.figure == nil)
        #expect(GoalFormModel.signature(streak) == "streak|||3")
        let f = m.formFrom(Self.RUN_GOAL, ctx)
        #expect(f.targetValue == (km ? "20" : "12.427423844746679") && f.sumPeriod == "week")
        #expect(m.goalFrom(f, ctx, prev: Self.RUN_GOAL).raw == Self.RUN_GOAL.raw)
        #expect(m.goalFrom(f, ctx).raw["targetValue"] == 20_000_000)
        var typed = f
        typed.targetValue = "15"
        #expect(m.goalFrom(typed, ctx, prev: Self.RUN_GOAL).raw["targetValue"] == (km ? 15_000_000 : 24_140_160))
        #expect(GoalFormModel.signature(ctx) == (km ? "reach|||3|km" : "reach|||3|mi"))
        #expect(m.pace(f, ctx) == (km ? "That is 2.86 km a day." : "That is 1.78 mi a day."))
        let limit = Self.ctxM(m, .limit)
        let lf = m.formFrom(Self.goal(["type": "limit", "targetValue": 10_000_000, "direction": "decrease",
                                       "cadence": ["frequency": "daily"]]), limit)
        #expect(lf.targetValue == (km ? "10" : "6.2137119223733395"))
        let range = Self.ctxM(m, .range)
        let rg = Self.goal(["type": "range", "min": 5_000_000, "max": 7_000_000])
        let rf = m.formFrom(rg, range)
        #expect([rf.min, rf.max] == (km ? ["5", "7"] : ["3.1068559611866697", "4.349598345661338"]))
        #expect(m.goalFrom(rf, range, prev: rg).raw == rg.raw)
    }

    @Test func aPinnedAndAFreeTextAmount() {
        let pinned = FigureHolder(uri: nil, value: ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
                                                    "unitOverride": "mi"])
        let ctx = Self.ctxM(Self.gf, spec: pinned)
        let f = Self.gf.formFrom(Self.RUN_GOAL, ctx)
        #expect(ctx.unit == "mi" && f.targetValue == "12.427423844746679")
        #expect(GoalFormModel.signature(ctx) == "reach|||3|mi" && Self.gf.pace(f, ctx) == "That is 1.78 mi a day.")
        #expect(Self.gf.goalFrom(f, ctx, prev: Self.RUN_GOAL).raw["targetValue"] == 20_000_000)
        let free = Self.gf.context(type: .reach, substrate: .number, inputMethod: .value, scale: 1, unit: "km",
                                   spec: FigureHolder(uri: nil, value: ["inputMethod": "value", "unit": "km", "scale": 1]))
        let ff = Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                                             "period": "week", "scope": "current"]), free)
        #expect(!free.measured && free.unit == "km" && ff.targetValue == "20")
        #expect(GoalFormModel.signature(free) == "reach|||1" && Self.gf.pace(ff, free) == "That is 2.9 km a day.")
    }

    /// check-tracker-form 834–866: imperial, the measured Run's shape.
    @Test func theOwnersUnitNeverRewritesATarget() {
        let m = Self.gfImperial
        let shape = FigureHolder(uri: nil, value: [
            "substrate": "number", "inputMethod": "value", "name": "Run", "unit": "m", "scale": 3, "rating": .null,
            "connection": .null, "dimension": "distance",
        ])
        let ctx = m.context(type: .reach, substrate: .number, inputMethod: .value, scale: 3, unit: "m", spec: shape)
        #expect(ctx.measured && ctx.unit == "mi" && ctx.step == 0.1 && ctx.decimals == 2 && ctx.scale == 3)
        #expect(GoalFormModel.signature(ctx) == "reach|||3|mi")
        let g = Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 20_000_000, "period": "week",
                           "scope": "current"])
        let f = m.formFrom(g, ctx)
        #expect(abs(Double(f.targetValue)! - 12.4274238) < 1e-6)
        #expect(m.goalFrom(f, ctx, prev: g).raw["targetValue"] == 20_000_000)
        var typed = f
        typed.targetValue = "12.43"
        #expect(m.goalFrom(typed, ctx, prev: g).raw["targetValue"] == 20_004_146)
        #expect(m.goalFrom(typed, ctx).raw["targetValue"] == 20_004_146)
        let range = m.context(type: .range, substrate: .number, inputMethod: .value, scale: 3, spec: shape)
        let rg = Self.goal(["type": "range", "min": 7_000_000, "max": 9_000_000])
        let rb = m.goalFrom(m.formFrom(rg, range), range, prev: rg)
        #expect(rb.raw["min"] == 7_000_000 && rb.raw["max"] == 9_000_000)
        var weekly = f
        weekly.sumPeriod = "week"; weekly.aggregation = "sum"
        #expect(m.pace(weekly, ctx) == "That is 1.78 mi a day.")

        let fields = [FieldDef(raw: ["key": "reps", "label": "Reps", "type": "number", "scale": 0]),
                      FieldDef(raw: ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g",
                                     "scale": 1])]
        let rollups = [RollupDef(raw: ["key": "volume", "label": "Volume", "expr": "reps * weight", "dimension": "mass"])]
        let opts = m.bindingOptions(fields: fields, rollups: rollups, goalType: .reach)
        let w = opts.first { $0.key == "weight" }!
        let v = opts.first { $0.key == "volume" }!
        #expect(w.unit == "lb" && w.figure == FigureOpts(field: .column("weight")))
        #expect(v.unit == "lb" && v.figure == FigureOpts(field: .rollup("volume")))
        #expect(opts.first { $0.key == "reps" }?.figure == nil)
        let b = m.resolveBinding(Self.goal(["basis": "rollup", "key": "volume"]), fields: fields, rollups: rollups)!
        #expect(b.scale == 0 && b.unit == "lb")
        let rc = m.context(type: .reach, substrate: .dataset, inputMethod: .form, binding: b,
                           spec: FigureHolder(uri: nil, value: ["substrate": "dataset", "fields": .array(fields.map { .object($0.raw) }),
                                                                "rollups": .array(rollups.map { .object($0.raw) })]))
        let vg = Self.goal(["type": "reach", "basis": "rollup", "key": "volume", "aggregation": "sum", "targetValue": 4_535_924])
        let vf = m.formFrom(vg, rc)
        #expect(abs(Double(vf.targetValue)! - 10000) < 0.01)
        #expect(m.goalFrom(vf, rc, prev: vg).raw["targetValue"] == 4_535_924)
        var twenty = vf
        twenty.targetValue = "20000"
        #expect(m.goalFrom(twenty, rc, prev: vg).raw["targetValue"] == 9_071_847)
    }

    // MARK: Lifts and workouts (§5.14's vec3.mjs tables)

    static let liftFields: [FieldDef] = [
        FieldDef(raw: ["key": "sets", "label": "Sets", "type": "number", "scale": 0]),
        FieldDef(raw: ["key": "reps", "label": "Reps", "type": "number", "scale": 0]),
        FieldDef(raw: ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]),
        FieldDef(raw: ["key": "note", "label": "Note", "type": "text"]),
    ]
    static let liftRollups = [
        RollupDef(raw: ["key": "volume", "label": "Volume", "expr": "sets * reps * weight", "dimension": "mass"]),
        RollupDef(raw: ["key": "reps2", "label": "Reps ×2", "expr": "reps * 2"]),
    ]

    @Test(arguments: [UnitSystem.metric, .imperial])
    func lifts(_ system: UnitSystem) {
        let m = Self.model(system)
        let kg = system == .metric ? "kg" : "lb"
        let opts = m.bindingOptions(fields: Self.liftFields, rollups: Self.liftRollups, goalType: .reach)
        #expect(opts == [
            GoalBindingOption(id: "count::", basis: .count, key: nil, label: "Row count", scale: 0, unit: "rows"),
            GoalBindingOption(id: "field:sets", basis: .field, key: "sets", label: "Sets", scale: 0, unit: ""),
            GoalBindingOption(id: "field:reps", basis: .field, key: "reps", label: "Reps", scale: 0, unit: ""),
            GoalBindingOption(id: "field:weight", basis: .field, key: "weight", label: "Weight", scale: 1, unit: kg,
                              figure: FigureOpts(field: .column("weight"))),
            GoalBindingOption(id: "rollup:volume", basis: .rollup, key: "volume", label: "Volume", scale: 0, unit: kg,
                              figure: FigureOpts(field: .rollup("volume"))),
            GoalBindingOption(id: "rollup:reps2", basis: .rollup, key: "reps2", label: "Reps ×2", scale: 0, unit: ""),
        ])
        let weight = m.resolveBinding(Self.goal(["basis": "field", "key": "weight"]), fields: Self.liftFields,
                                      rollups: Self.liftRollups)
        #expect(weight == GoalBinding(basis: .field, key: "weight", scale: 1, unit: kg, figure: FigureOpts(field: .column("weight"))))
        #expect(m.resolveBinding(Self.goal(["basis": "rollup", "key": "volume"]), fields: Self.liftFields, rollups: Self.liftRollups)
            == GoalBinding(basis: .rollup, key: "volume", scale: 0, unit: kg, figure: FigureOpts(field: .rollup("volume"))))
        #expect(m.resolveBinding(Self.goal(["basis": "count"]), fields: Self.liftFields, rollups: Self.liftRollups)
            == GoalBinding(basis: .count, key: nil, scale: 0, unit: "rows"))
        let spec = FigureHolder(uri: nil, value: ["fields": .array(Self.liftFields.map { .object($0.raw) }),
                                                  "rollups": .array(Self.liftRollups.map { .object($0.raw) })])
        let ctx = m.context(type: .reach, substrate: .dataset, inputMethod: .form, binding: weight, spec: spec)
        #expect(ctx.unit == kg && ctx.scale == 1 && ctx.measured && ctx.figure == FigureOpts(field: .column("weight")))
        #expect(ctx.step == 0.1 && ctx.decimals == 1)
        let g = Self.goal(["type": "reach", "basis": "field", "key": "weight", "aggregation": "sum", "direction": "increase",
                           "targetValue": 1_000_000])
        let f = m.formFrom(g, ctx)
        #expect(f.targetValue == (system == .metric ? "100" : "220.46226218487757"))
        #expect(m.goalFrom(f, ctx, prev: g).raw["targetValue"] == 1_000_000)
        #expect(GoalFormModel.signature(ctx) == "reach|field|weight|1|\(kg)")
    }

    static let workoutFields: [FieldDef] = [
        FieldDef(raw: ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3]),
        FieldDef(raw: ["key": "moving", "label": "Moving time", "type": "duration", "unit": "s"]),
        FieldDef(raw: ["key": "hr", "label": "Average heart rate", "type": "number", "unit": "bpm"]),
    ]
    static func workout(_ sport: String) -> WorkoutSubject {
        WorkoutSubject(jsObject: ["entryMode": "workout", "sport": .string(sport)])
    }

    @Test(arguments: [UnitSystem.metric, .imperial])
    func workouts(_ system: UnitSystem) {
        let m = Self.model(system)
        let run = Self.workout("run")
        let opts = m.bindingOptions(fields: Self.workoutFields,
                                    rollups: [RollupDef(raw: ["key": "x", "label": "X", "expr": "distance * 2"])],
                                    goalType: .reach, subject: run)
        #expect(opts == [
            GoalBindingOption(id: "count::", basis: .count, key: nil, label: "Runs", scale: 0, unit: "runs"),
            GoalBindingOption(id: "field:distance", basis: .field, key: "distance", label: "Distance", scale: 3,
                              unit: system == .metric ? "km" : "mi", figure: FigureOpts(field: .column("distance"))),
            GoalBindingOption(id: "field:moving", basis: .field, key: "moving", label: "Moving time", scale: 0, unit: "s"),
            GoalBindingOption(id: "field:hr", basis: .field, key: "hr", label: "Average heart rate", scale: 0, unit: "bpm"),
        ])
        #expect(m.bindingOptions(fields: Self.workoutFields, rollups: [], goalType: .limit, subject: run).map(\.id)
            == ["field:distance", "field:moving", "field:hr"])
        let swim = Self.workout("swim")
        #expect(m.resolveBinding(Self.goal(["basis": "count"]), fields: Self.workoutFields, subject: swim)
            == GoalBinding(basis: .count, key: nil, scale: 0, unit: "swims"))
        #expect(m.resolveBinding(Self.goal(["basis": "field", "key": "distance"]), fields: Self.workoutFields, subject: swim)
            == GoalBinding(basis: .field, key: "distance", scale: 3, unit: system == .metric ? "m" : "yd",
                           figure: FigureOpts(field: .column("distance"))))
        let skate = Self.workout("skate")
        #expect(m.resolveBinding(Self.goal(["basis": "count"]), fields: Self.workoutFields, subject: skate)?.unit == "workouts")
        #expect(m.bindingOptions(fields: Self.workoutFields, rollups: [], goalType: .reach, subject: skate).first
            == GoalBindingOption(id: "count::", basis: .count, key: nil, label: "Workouts", scale: 0, unit: "workouts"))
        // A store record names a workout the same way (C-183's overload).
        let record = TrackerRef(uri: "at://did:plc:me/to.atpota.tracker.dataset/r", rkey: "r",
                                collection: "to.atpota.tracker.dataset", value: ["entryMode": "workout", "sport": "run"])
        #expect(m.bindingOptions(fields: Self.workoutFields, rollups: [], goalType: .reach, tracker: record).first?.label == "Runs")
        // A plain form still reads rows.
        #expect(m.bindingOptions(fields: Self.workoutFields, rollups: [], goalType: .reach).first?.label == "Row count")
        #expect(m.resolveBinding(Self.goal(["basis": "count"])).map(\.unit) == "rows")
    }

    // MARK: A plan (P9.2: check-goal-pace 98–100, 311–360)

    static func booksGoal() -> Goal {
        goal(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
              "deadline": iso("2026-12-31"), "startDate": iso("2026-01-01"),
              "checkpoints": [["value": 10, "date": iso("2026-06-30")], ["value": 20, "name": "Almost there"]]])
    }

    @Test func aCounterReadingTakesNoDate() {
        let counter = GoalContext(type: .reach, substrate: .number, inputMethod: .counter, scale: 0)
        #expect(!Self.gf.builds(GoalFormDraft(aggregation: "latest", direction: "increase"), counter))
        #expect(Self.gf.goalFrom(GoalFormDraft(aggregation: "latest", targetValue: "8", deadline: "2026-12-31"), counter)
            .raw["deadline"] == nil)
    }

    @Test func aDateAndCheckpointsRoundTrip() {
        let goal = Self.booksGoal()
        let form = Self.gf.formFrom(goal, Self.ctx0)
        #expect(form.deadline == "2026-12-31" && form.startDate == "2026-01-01")
        #expect(form.checkpoints.map { [$0.value, $0.date, $0.name] } == [["10", "2026-06-30", ""], ["20", "", "Almost there"]])
        #expect(Self.gf.builds(form, Self.ctx0))
        // Node's form, whole (vec.mjs).
        #expect(form.deadlineStored == "2026-12-31T00:00:00.000Z" && form.startStored == "2026-01-01T00:00:00.000Z")
        #expect(form.planned && form.countFrom == "all" && form.reachKept == nil)
        #expect(form.checkpoints[0] == CheckpointRow(value: "10", read: "10", stored: 10, date: "2026-06-30",
                                                     dateRead: "2026-06-30", dateStored: "2026-06-29T23:00:00.000Z"))
        let back = Self.gf.goalFrom(form, Self.ctx0, prev: goal)
        #expect(back.raw == goal.raw)

        var edited = form
        edited.deadline = ""
        edited.checkpoints = [CheckpointRow(value: "15", date: "2026-08-01", name: String(repeating: "x", count: 80)),
                              CheckpointRow(value: ""), CheckpointRow(value: "5", name: " First ")]
        let g2 = Self.gf.goalFrom(edited, Self.ctx0, prev: goal)
        #expect(g2.raw["deadline"] == nil)
        #expect(g2.raw["checkpoints"] == [["value": 5, "name": "First"],
                                          ["value": 15, "date": "2026-08-01T12:00:00.000Z",
                                           "name": .string(String(repeating: "x", count: 60))]])
        #expect(g2.raw["startDate"] == goal.raw["startDate"])
        var neither = form
        neither.deadline = ""; neither.checkpoints = []
        let g3 = Self.gf.goalFrom(neither, Self.ctx0, prev: goal)
        #expect(g3.raw["startDate"] == nil && g3.raw["checkpoints"] == nil)

        var weekly = form
        weekly.sumPeriod = "week"
        #expect(!Self.gf.builds(weekly, Self.ctx0))
        let g4 = Self.gf.goalFrom(weekly, Self.ctx0, prev: goal)
        #expect(g4.raw["deadline"] == nil && g4.raw["checkpoints"] == nil && g4.raw["startDate"] == nil)

        var down = Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "latest", "direction": "decrease",
                                               "targetValue": 70]), Self.ctx0)
        down.checkpoints = [CheckpointRow(value: "78"), CheckpointRow(value: "74"), CheckpointRow(value: "80")]
        #expect(Self.gf.goalFrom(down, Self.ctx0).raw["checkpoints"] == [["value": 80], ["value": 78], ["value": 74]])

        let list = GoalContext(type: .reach, substrate: .list, inputMethod: .note)
        #expect(Self.gf.goalFrom(GoalFormDraft(targetValue: "30", checkpoints: [CheckpointRow(value: "10.7")]), list)
            .raw["checkpoints"] == [["value": 10]])
    }

    @Test func whatTheEditorMarksAndWhereAddStarts() {
        let issues = Self.gf.checkpointIssues(
            GoalFormDraft(targetValue: "24", deadline: "2026-12-31", startDate: "2026-01-01", checkpoints: [
                CheckpointRow(value: "24"), CheckpointRow(value: "10", date: "2027-01-02"),
                CheckpointRow(value: "12", date: "2026-12-01"), CheckpointRow(value: ""),
            ]), Self.ctx0, now: Self.NOW)
        #expect(issues.map(\.issue) == ["past", "late", "", ""])
        #expect(Self.gf.checkpointIssues(GoalFormDraft(targetValue: "24", deadline: "2026-12-31",
                                                       checkpoints: [CheckpointRow(value: "12", date: "2026-12-01")]),
                                         Self.ctx0, now: Self.NOW).map(\.issue) == ["early"])
        let order = Self.gf.checkpointIssues(
            GoalFormDraft(targetValue: "24", startDate: "2026-01-01",
                          checkpoints: [CheckpointRow(value: "12", date: "2026-06-01"), CheckpointRow(value: "10", date: "2026-08-01")]),
            Self.ctx0, now: Self.NOW)
        #expect(order == [GoalPace.CheckpointIssue(issue: "", prior: nil), GoalPace.CheckpointIssue(issue: "order", prior: 12)])
        let downForm = GoalFormDraft(direction: "decrease", targetValue: "70",
                                     checkpoints: [CheckpointRow(value: "69"), CheckpointRow(value: "72")])
        #expect(Self.gf.checkpointIssues(downForm, Self.ctx0, now: Self.NOW).map(\.issue) == ["past", ""])
        #expect(Self.gf.markedCheckpoints(downForm, Self.ctx0, now: Self.NOW) == 1)
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(targetValue: "24"), Self.ctx0).value == "12")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(targetValue: "24", checkpoints: [CheckpointRow(value: "12")]),
                                             Self.ctx0).value == "18")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(direction: "decrease", targetValue: "70", startValue: "80"),
                                             Self.ctx0).value == "75")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(targetValue: "24"), Self.ctx0) == CheckpointRow(value: "12"))
    }

    /// vec.mjs: Add at a stepper's places, V8's `10 ** -places` included.
    @Test func addAtASteppersPlaces() {
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(targetValue: "1"), Self.ctx0, decimals: 2).value == "0.5")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(targetValue: "0.01", checkpoints: [CheckpointRow(value: "0.005")]),
                                             Self.ctx0, decimals: 2).value == "0")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(direction: "decrease", targetValue: "5"), Self.ctx0, decimals: 1)
            .value == "5.3")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(direction: "decrease", targetValue: "0"), Self.ctx0).value == "5")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(targetValue: "-4"), Self.ctx0).value == "0")
        #expect(GoalFormModel.nextCheckpoint(GoalFormDraft(targetValue: "0.0003"), Self.ctx0, decimals: 4).value == "0.0001")
    }

    @Test func aMeasuredCheckpointKeptAsRead() {
        let shape = FigureHolder(uri: nil, value: ["substrate": "number", "inputMethod": "value", "unit": "m", "scale": 3,
                                                   "dimension": "distance", "unitOverride": "mi"])
        let ctx = Self.gf.context(type: .reach, substrate: .number, inputMethod: .value, scale: 3, unit: "m", spec: shape)
        #expect(ctx.measured)
        let goal = Self.goal(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 400_000_000,
                              "checkpoints": [["value": 123_456_789]]])
        let form = Self.gf.formFrom(goal, ctx)
        #expect(form.checkpoints == [CheckpointRow(value: "76.71249217072298", read: "76.71249217072298", stored: 123_456_789)])
        #expect(Self.gf.goalFrom(form, ctx, prev: goal).raw["checkpoints"] == goal.raw["checkpoints"])
        var typed = form
        typed.checkpoints[0].value = "100"
        #expect(Self.gf.goalFrom(typed, ctx, prev: goal).raw["checkpoints"] == [["value": 160_934_400]])
    }

    // MARK: What the form doesn't edit (check-tracker-form 2022–2061)

    @Test func aReachKeepsItsCadenceWhileItReadsTheSame() {
        let cctx = Self.gf.context(type: .reach, substrate: .number, inputMethod: .counter, scale: 0, unit: "glasses")
        let water = Self.goal(["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                               "cadence": ["frequency": "daily"]])
        let wf = Self.gf.formFrom(water, cctx)
        #expect(wf.reachKept == ReachKept(aggregation: "latest", sumPeriod: "all", period: "all",
                                          cadence: Cadence(raw: ["frequency": "daily"]), latestPeriod: ""))
        #expect(Self.gf.goalFrom(wf, cctx, prev: water).raw == water.raw)
        var ten = wf
        ten.targetValue = "10"
        #expect(Self.gf.goalFrom(ten, cctx, prev: water).raw == ["type": "reach", "aggregation": "latest", "direction": "increase",
                                                                 "targetValue": 10, "cadence": ["frequency": "daily"]])
        var toSum = wf
        toSum.aggregation = "sum"
        #expect(Self.gf.goalFrom(toSum, cctx, prev: water).raw
            == ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 8])
        #expect(!Self.gf.builds(wf, cctx))
        var typed = wf
        typed.deadline = "2026-12-31"; typed.checkpoints = [CheckpointRow(value: "4")]
        #expect(Self.gf.goalFrom(typed, cctx, prev: water).raw == water.raw)

        let vctx = Self.gf.context(type: .reach, substrate: .number, inputMethod: .value, scale: 1, unit: "km")
        let run = Self.goal(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                             "cadence": ["frequency": "weekly"]])
        let rf = Self.gf.formFrom(run, vctx)
        #expect(rf.sumPeriod == "all" && rf.targetValue == "20")
        #expect(rf.reachKept == ReachKept(aggregation: "sum", sumPeriod: "all", period: "all",
                                          cadence: Cadence(raw: ["frequency": "weekly"]), latestPeriod: ""))
        #expect(Self.gf.goalFrom(rf, vctx, prev: run).raw == run.raw)
        var week = rf
        week.sumPeriod = "week"
        #expect(Self.gf.goalFrom(week, vctx, prev: run).raw == ["type": "reach", "aggregation": "sum", "direction": "increase",
                                                                "targetValue": 200, "period": "week", "scope": "current"])
        var latest = rf
        latest.aggregation = "latest"
        #expect(Self.gf.goalFrom(latest, vctx, prev: run).raw
            == ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 200])
        var mean = rf
        mean.aggregation = "mean"
        #expect(Self.gf.goalFrom(mean, vctx, prev: run).raw == ["type": "reach", "aggregation": "mean", "direction": "increase",
                                                                "targetValue": 200, "scope": "current", "period": "week"])

        let kg = Self.gf.context(type: .reach, substrate: .number, inputMethod: .value, scale: 1, unit: "kg")
        let daily = Self.goal(["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 800,
                               "period": "day"])
        let df = Self.gf.formFrom(daily, kg)
        #expect(Self.gf.goalFrom(df, kg, prev: daily).raw == daily.raw)
        var dsum = df
        dsum.aggregation = "sum"
        #expect(Self.gf.goalFrom(dsum, kg, prev: daily).raw
            == ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 800])
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 200]), vctx).reachKept == nil)
        let lctx = Self.gf.context(type: .reach, substrate: .list, inputMethod: .note)
        let count = Self.goal(["type": "reach", "basis": "count", "targetValue": 30, "cadence": ["frequency": "weekly"]])
        #expect(Self.gf.goalFrom(Self.gf.formFrom(count, lctx), lctx).raw == ["type": "reach", "basis": "count", "targetValue": 30])
    }

    // MARK: A time tracker's checkpoints in hours (check-tracker-form 2063–2081)

    @Test func aTimeTrackersCheckpointsInHours() {
        let tctx = Self.gf.context(type: .reach, substrate: .time, inputMethod: .clock)
        let goal = Self.goal(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 360_000,
                              "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-01-01"),
                              "checkpoints": [["value": 90000, "date": Self.stamp("2026-03-31")],
                                              ["value": 180_000, "name": "Halfway"]]])
        let f = Self.gf.formFrom(goal, tctx)
        #expect(f.targetHours == "100" && f.targetMinutes == "0" && f.sumPeriod == "all")
        #expect(f.checkpoints.map { [$0.value, $0.date, $0.name] } == [["25", "2026-03-31", ""], ["50", "", "Halfway"]])
        #expect(Self.gf.builds(f, tctx))
        #expect(Self.gf.goalFrom(f, tctx, prev: goal).raw == goal.raw)
        var typed = f
        typed.checkpoints = [{ var r = f.checkpoints[0]; r.value = "37.5"; return r }(), f.checkpoints[1],
                             CheckpointRow(value: ""), CheckpointRow(value: "x")]
        #expect(Self.gf.goalFrom(typed, tctx, prev: goal).raw["checkpoints"]
            == [["value": 135_000, "date": Self.stamp("2026-03-31")], ["value": 180_000, "name": "Halfway"]])
        var issues = f
        issues.checkpoints = [CheckpointRow(value: "100"), CheckpointRow(value: "50")]
        #expect(Self.gf.checkpointIssues(issues, tctx, now: Self.NOW).map(\.issue) == ["past", ""])
        let minutes = GoalFormDraft(targetHours: "100", targetMinutes: "30", aggregation: "sum",
                                    checkpoints: [CheckpointRow(value: "100.25"), CheckpointRow(value: "100.5")])
        #expect(Self.gf.checkpointIssues(minutes, tctx, now: Self.NOW).map(\.issue) == ["", "past"])
        var add = f
        add.checkpoints = [CheckpointRow(value: "50")]
        #expect(GoalFormModel.nextCheckpoint(add, tctx).value == "75")
        add.checkpoints = []
        #expect(GoalFormModel.nextCheckpoint(add, tctx, current: 84).value == "92")
        let weekGoal = Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 36000, "period": "week",
                                  "scope": "current"])
        #expect(!Self.gf.builds(Self.gf.formFrom(weekGoal, tctx), tctx))
        let fresh = Self.gf.formFrom(nil, tctx)
        #expect(fresh.sumPeriod == "week" && !Self.gf.builds(fresh, tctx))
    }

    // MARK: Counting from the start (check-tracker-form 2083–2118)

    @Test func countingFromTheStart() {
        let bctx = Self.gf.context(type: .reach, substrate: .number, inputMethod: .value, scale: 0, unit: "books")
        let books = Self.goal(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                               "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-01-01"),
                               "countFrom": "start"])
        let f = Self.gf.formFrom(books, bctx)
        #expect(f.countFrom == "start" && Self.gf.canCountFrom(f, bctx) && Self.gf.countsFrom(f, bctx))
        #expect(Self.gf.goalFrom(f, bctx, prev: books).raw == books.raw)
        var all = f
        all.countFrom = "all"
        let ag = Self.gf.goalFrom(all, bctx, prev: books)
        #expect(ag.raw["countFrom"] == nil && ag.raw["startDate"] == books.raw["startDate"]
            && ag.raw["deadline"] == books.raw["deadline"])
        var noCount = books.raw
        noCount["countFrom"] = nil
        #expect(Self.gf.formFrom(Self.goal(noCount), bctx).countFrom == "all")
        var weekly = f
        weekly.sumPeriod = "week"
        #expect(!Self.gf.canCountFrom(weekly, bctx) && !Self.gf.countsFrom(weekly, bctx))
        #expect(Self.gf.goalFrom(weekly, bctx, prev: books).raw == ["type": "reach", "aggregation": "sum", "direction": "increase",
                                                                    "targetValue": 24, "period": "week", "scope": "current"])
        var latest = f
        latest.aggregation = "latest"
        #expect(Self.gf.builds(latest, bctx) && !Self.gf.canCountFrom(latest, bctx) && !Self.gf.countsFrom(latest, bctx))
        #expect(Self.gf.goalFrom(latest, bctx, prev: books).raw == [
            "type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 24,
            "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-01-01"),
        ])
        let kg = Self.gf.context(type: .reach, substrate: .number, inputMethod: .value, scale: 1, unit: "kg")
        let wf = Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "latest", "direction": "decrease",
                                             "targetValue": 700, "countFrom": "start"]), kg)
        #expect(wf.countFrom == "start" && !Self.gf.countsFrom(wf, kg))
        #expect(Self.gf.goalFrom(wf, kg).raw == ["type": "reach", "aggregation": "latest", "direction": "decrease",
                                                 "targetValue": 700])

        let lctx = Self.gf.context(type: .reach, substrate: .list, inputMethod: .note)
        let notes = Self.goal(["type": "reach", "basis": "count", "targetValue": 30, "countFrom": "start",
                               "startDate": Self.stamp("2026-11-01")])
        let nf = Self.gf.formFrom(notes, lctx)
        #expect(Self.gf.canCountFrom(nf, lctx) && Self.gf.countsFrom(nf, lctx))
        #expect(Self.gf.goalFrom(nf, lctx, prev: notes).raw == notes.raw)
        var nall = nf
        nall.countFrom = "all"
        #expect(Self.gf.goalFrom(nall, lctx, prev: notes).raw == ["type": "reach", "basis": "count", "targetValue": 30])

        var fresh = Self.gf.formFrom(nil, bctx)
        fresh.aggregation = "sum"; fresh.targetValue = "12"; fresh.countFrom = "start"; fresh.startDate = "2026-12-17"
        #expect(Self.gf.canCountFrom(fresh, bctx))
        #expect(Self.gf.goalFrom(fresh, bctx).raw == ["type": "reach", "aggregation": "sum", "direction": "increase",
                                                      "targetValue": 12, "countFrom": "start",
                                                      "startDate": "2026-12-17T12:00:00.000Z"])
        let tctx = Self.gf.context(type: .reach, substrate: .time, inputMethod: .clock)
        var hours = Self.gf.formFrom(nil, tctx)
        hours.sumPeriod = "all"; hours.aggregation = "sum"
        #expect(Self.gf.canCountFrom(hours, tctx))

        #expect(Self.gf.startDay(GoalFormDraft(startDate: "2026-03-01", planned: true), now: Self.NOW) == "2026-03-01")
        #expect(Self.gf.startDay(GoalFormDraft(planned: true), now: Self.NOW) == "")
        #expect(Self.gf.startDay(GoalFormDraft(), now: Self.NOW) == "2026-12-17")
    }

    // MARK: Edges (pins.mjs; Node 22 wrote each expected value)

    @Test func oddStoredCheckpoints() {
        let odd = Self.goal(["type": "reach", "basis": "count", "targetValue": 12.5, "checkpoints": [
            .null, 5, ["value": .null], ["value": ""], ["value": "12"], ["value": "x"], ["value": 3.9, "name": 7], [1],
        ]])
        let f = Self.gf.formFrom(odd, Self.ctxC)
        #expect(f.targetValue == "12.5")
        #expect(f.checkpoints == [CheckpointRow(value: "0", read: "0", stored: 0), CheckpointRow(value: "0", read: "0", stored: 0),
                                  CheckpointRow(value: "12", read: "12", stored: 12),
                                  CheckpointRow(value: "3", read: "3", stored: 3.9)])
        // A row left as read keeps its stored figure, a fraction too.
        #expect(Self.gf.goalFrom(f, Self.ctxC, prev: odd).raw == ["type": "reach", "basis": "count", "targetValue": 12,
                                                                  "checkpoints": [["value": 0], ["value": 0], ["value": 3.9],
                                                                                  ["value": 12]]])
    }

    @Test func figuresPastWhatAnIntHolds() {
        let huge = Self.gf.goalFrom(GoalFormDraft(aggregation: "sum", targetValue: "1e21"), Self.ctxN)
        #expect(huge.raw["targetValue"] == .double(1e22))
        #expect(Self.gf.goalFrom(GoalFormDraft(targetHours: "1e20", targetMinutes: "5"), Self.ctxT).raw["targetValue"]
            == .double(3.6e23))
        // NaN and ±∞ write `null`, as JSON.stringify does.
        guard case .double(let nan)? = Self.gf.goalFrom(GoalFormDraft(targetHours: "Infinity", targetMinutes: "-Infinity"),
                                                         Self.ctxT).raw["targetValue"] else { Issue.record("no figure"); return }
        #expect(nan.isNaN)
        let rolling = Self.gf.goalFrom(GoalFormDraft(aggregation: "mean", targetValue: "5", period: "rolling",
                                                     rollingWindowDays: "Infinity"), Self.ctxN)
        #expect(rolling.raw["rollingWindowDays"] == .double(.infinity))
        #expect(Self.gf.goalFrom(GoalFormDraft(aggregation: "mean", targetValue: "5", period: "rolling",
                                               rollingWindowDays: "2.9"), Self.ctxN).raw["rollingWindowDays"] == 2)
        #expect(Self.gf.goalFrom(GoalFormDraft(aggregation: "mean", targetValue: "5", period: "all"), Self.ctxN).raw
            == ["type": "reach", "aggregation": "mean", "direction": "increase", "targetValue": 50])
        let inf = Self.gf.formFrom(Self.goal(["type": "reach", "targetValue": .double(.infinity)]), Self.ctxT)
        #expect(inf.targetHours == "Infinity" && inf.targetMinutes == "NaN" && inf.sumPeriod == "week")
        let str = Self.gf.formFrom(Self.goal(["type": "reach", "targetValue": "5400"]), Self.ctxT)
        #expect(str.targetHours == "1" && str.targetMinutes == "30")
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "targetValue": -50]), Self.ctxT).targetHours == "0")
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "targetValue": "abc"]), Self.ctxN).targetValue == "NaN")
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "targetValue": true]), Self.ctxN).targetValue == "0.1")
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "targetValue": ""]), Self.ctxN).targetValue == "")
    }

    @Test func periodsReadIntoTheForm() {
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "mean", "period": "month"]), Self.ctxN).sumPeriod
            == "month")
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "mean", "period": "rolling"]), Self.ctxN).sumPeriod
            == "all")
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "mean"]), Self.ctxN).period == "all")
        #expect(Self.gf.formFrom(Self.goal(["type": "reach", "aggregation": "sum", "period": "month"]), Self.ctxT).sumPeriod
            == "month")
    }

    /// JS `{ ...'daily' }` keeps a string cadence's characters by index.
    @Test func aCadenceThatIsNoObject() {
        var ctx = Self.ctxL
        ctx.type = .reach
        let g = Self.goal(["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": "daily"])
        let f = Self.gf.formFrom(g, ctx)
        let spread: JSONObject = ["0": "d", "1": "a", "2": "i", "3": "l", "4": "y"]
        #expect(f.reachKept == ReachKept(aggregation: "latest", sumPeriod: "all", period: "all",
                                         cadence: Cadence(raw: spread), latestPeriod: ""))
        #expect(f.frequency == "daily")
        #expect(Self.gf.goalFrom(f, ctx).raw == ["type": "reach", "aggregation": "latest", "direction": "increase",
                                                 "targetValue": 8, "cadence": .object(spread)])
    }

    @Test func checkpointNamesAndTheirLimit() {
        let runner = String(repeating: "🏃‍♀️", count: 30)
        let rows = [CheckpointRow(value: "3", name: "  \(runner)  "),
                    CheckpointRow(value: "4", name: String(repeating: "é", count: 200))]
        let g = Self.gf.goalFrom(GoalFormDraft(targetValue: "30", checkpoints: rows), Self.ctxC)
        // 300 bytes hold 23 runners (13 bytes each); 60 graphemes of é.
        #expect(g.raw["checkpoints"] == [["value": 3, "name": .string(String(repeating: "🏃‍♀️", count: 23))],
                                         ["value": 4, "name": .string(String(repeating: "é", count: 60))]])
        let fourteen = (0..<14).map { CheckpointRow(value: String(14 - $0)) }
        let kept = Self.gf.goalFrom(GoalFormDraft(targetValue: "30", checkpoints: fourteen), Self.ctxC).raw["checkpoints"]
        #expect(kept == .array((1...12).map { ["value": .int($0)] }))
        let same = [CheckpointRow(value: "5"), CheckpointRow(value: "5", date: "2026-12-20"),
                    CheckpointRow(value: "5", date: "2026-11-20")]
        #expect(Self.gf.goalFrom(GoalFormDraft(targetValue: "30", checkpoints: same), Self.ctxC).raw["checkpoints"]
            == [["value": 5, "date": "2026-11-20T12:00:00.000Z"], ["value": 5, "date": "2026-12-20T12:00:00.000Z"],
                ["value": 5]])
    }

    // MARK: Other zones and odd stored days (the verifier's pins; Node 22 under each TZ)

    static func model(_ zone: String) -> GoalFormModel {
        GoalFormModel(cal: JSCalendar(timeZone: TimeZone(identifier: zone)!), locale: en, viewer: metric)
    }

    /// An older app stored a local midnight, not a noon stamp. The form reads
    /// the zone's day, and a day left as read writes its stored instant back.
    @Test(arguments: [("Europe/London", "2026-03-28T00:00:00.000Z", "2026-03-28"),
                      ("America/New_York", "2026-03-08T05:00:00.000Z", "2026-03-08"),
                      ("Pacific/Auckland", "2026-03-31T11:00:00.000Z", "2026-04-01")])
    func aLocalMidnightKeptAsRead(zone: String, stored: String, day: String) {
        let m = Self.model(zone)
        let g = Self.goal(["type": "reach", "basis": "count", "targetValue": 12, "deadline": .string(stored),
                           "startDate": "2026-01-01T12:00:00.000Z",
                           "checkpoints": [["value": 6, "date": .string(stored)], ["value": 3]]])
        let f = m.formFrom(g, Self.ctxC)
        #expect(f.deadline == day && f.startDate == "2026-01-01")
        #expect(f.checkpoints == [CheckpointRow(value: "6", read: "6", stored: 6, date: day, dateRead: day, dateStored: stored),
                                  CheckpointRow(value: "3", read: "3", stored: 3)])
        #expect(m.goalFrom(f, Self.ctxC, prev: g).raw
            == ["type": "reach", "basis": "count", "targetValue": 12, "deadline": .string(stored),
                "checkpoints": [["value": 3], ["value": 6, "date": .string(stored)]],
                "startDate": "2026-01-01T12:00:00.000Z"])
    }

    /// Today is the zone's day: just before New York's clocks go forward,
    /// and just after Auckland's go back.
    @Test(arguments: [("America/New_York", "2026-03-08T04:30:00.000Z", "2026-03-07"),
                      ("Pacific/Auckland", "2026-04-05T13:30:00.000Z", "2026-04-06")])
    func todayAcrossAClockChange(zone: String, iso: String, day: String) {
        let m = Self.model(zone)
        let now = JSDate.parse(iso, cal: JSCalendar(timeZone: TimeZone(identifier: zone)!))!
        #expect(m.startDay(GoalFormDraft(), now: now) == day)
        let f = GoalFormDraft(targetValue: "12", checkpoints: [CheckpointRow(value: "6", date: day)])
        // A checkpoint dated today is not past.
        #expect(m.checkpointIssues(f, Self.ctxC, now: now).map(\.issue) == [""])
        #expect(m.goalFrom(f, Self.ctxC).raw
            == ["type": "reach", "basis": "count", "targetValue": 12,
                "checkpoints": [["value": 6, "date": .string("\(day)T12:00:00.000Z")]]])
    }

    /// A noon stamp is read by its first ten characters, a month 13 or a
    /// 30 February too (C-237 is the pace's, not the form's). Left as read,
    /// both write back as stored and mark nothing.
    @Test func storedDaysOffTheCalendar() {
        let bad = Self.goal(["type": "reach", "basis": "count", "targetValue": 12,
                             "deadline": "2026-13-45T12:00:00.000Z",
                             "checkpoints": [["value": 4, "date": "2026-02-30T12:00:00.000Z"]]])
        let f = Self.gf.formFrom(bad, Self.ctxC)
        #expect(f.deadline == "2026-13-45" && f.planned)
        #expect(f.checkpoints == [CheckpointRow(value: "4", read: "4", stored: 4, date: "2026-02-30",
                                                dateRead: "2026-02-30", dateStored: "2026-02-30T12:00:00.000Z")])
        #expect(Self.gf.goalFrom(f, Self.ctxC, prev: bad).raw == bad.raw)
        #expect(Self.gf.checkpointIssues(f, Self.ctxC, now: Self.NOW).map(\.issue) == [""])
    }

    @Test func hoursAndMinutesPastWhatTheyRead() {
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "Infinity", targetMinutes: "0")) == "That is 0m.")
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "1e308", targetMinutes: "1e308")) == "That is 0m.")
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "-2", targetMinutes: "90")) == "")
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "0", targetMinutes: "59.9")) == "That is 59m.")
    }

    /// C-179: only `perDay`'s own keys are periods. The JS finds
    /// `PER_DAY.toString`, a function, and says nothing; Swift divides by 1.
    @Test func aPeriodNamedLikeAPrototypeKey() {
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "toString"), Self.ctxN)
            == "That is 20 a day.")
        #expect(Self.gf.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "week"), Self.ctxN)
            == "That is 2.9 a day.")
    }

    /// JS spreads whatever a cadence holds: an array by index, a number or a
    /// boolean to nothing. A null cadence is no cadence.
    @Test func cadencesOfOtherShapes() {
        var ctx = Self.ctxL
        ctx.type = .reach
        let cases: [(JSONValue, JSONObject?)] = [([1, 2], ["0": 1, "1": 2]), (5, [:]), (true, [:]), (.null, nil),
                                                  (.object([:]), [:])]
        for (cadence, spread) in cases {
            let g = Self.goal(["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": cadence])
            let f = Self.gf.formFrom(g, ctx)
            #expect(f.frequency == "daily")
            #expect(f.reachKept == spread.map {
                ReachKept(aggregation: "latest", sumPeriod: "all", period: "all", cadence: Cadence(raw: $0), latestPeriod: "")
            })
            var want: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8]
            if let spread { want["cadence"] = .object(spread) }
            #expect(Self.gf.goalFrom(f, ctx).raw == want)
        }
    }
}
