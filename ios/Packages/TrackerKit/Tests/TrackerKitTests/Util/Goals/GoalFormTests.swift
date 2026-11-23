import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias G = JSGoalsFixture

/// utils/goalForm.js (04 §2.9): the goal-form rows of 04 §5.14 (from
/// check-tracker-models), then every row of `js-goals-form.json`, which
/// holds what the web's own functions answered.
@Suite struct GoalFormTests {
    private static let cal = JSCoreFixture.london
    private static let model = GoalFormModel(cal: cal, locale: JSCoreFixture.enUS)

    private static let ctxN = GoalContext(type: .reach, substrate: .number, inputMethod: .value, scale: 1)
    private static let ctxT = GoalContext(type: .reach, substrate: .time, inputMethod: .clock, scale: 0)
    private static let ctxS = GoalContext(type: .streak, substrate: .number, inputMethod: .toggle, scale: 0)
    private static let ctxL = GoalContext(type: .limit, substrate: .number, inputMethod: .counter, scale: 0)
    private static let ctxR = GoalContext(type: .range, substrate: .number, inputMethod: .rating, scale: 0, bounds: RatingBounds(min: 1, max: 5))
    private static let ctxC = GoalContext(type: .reach, substrate: .list, inputMethod: .note, scale: 0)
    private static let ctxD = GoalContext(type: .reach, substrate: .dataset, inputMethod: .form, scale: 1, basis: .field, bindKey: "weight")

    private static let run: JSONObject = ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                                          "cadence": ["frequency": "weekly"]]
    private static let reading: JSONObject = ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
                                              "targetValue": 1800, "cadence": ["frequency": "daily"]]
    private static let coffee: JSONObject = ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]]
    private static let fields: [FieldDef] = [
        FieldDef(raw: ["key": "lift", "label": "Lift", "type": "text"]),
        FieldDef(raw: ["key": "reps", "label": "Reps", "type": "number", "scale": 0]),
        FieldDef(raw: ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1, "required": true]),
    ]
    private static let rollups = [RollupDef(raw: ["key": "volume", "label": "Volume", "expr": "reps * weight"])]

    /// A copy of `form` with some fields set.
    private static func with(_ form: GoalFormDraft, _ change: (inout GoalFormDraft) -> Void) -> GoalFormDraft {
        var form = form
        change(&form)
        return form
    }

    private static func goal(_ form: GoalFormDraft, _ ctx: GoalContext) -> JSONObject {
        model.goalFrom(form, ctx).raw
    }

    // MARK: - 04 §5.14: a reach

    @Test func aFreshReachForm() {
        let f0 = Self.model.formFrom(nil, Self.ctxN)
        #expect(f0.targetValue == "")
        #expect(f0.aggregation == "latest")
        #expect(f0.sumPeriod == "all")
        #expect(f0.direction == "increase")
        #expect(f0.deadline == "")
        #expect(f0 == GoalFormDraft(frequency: "daily", timesPerPeriod: "1", aggregation: "latest", direction: "increase", scope: "current",
                                    period: "week", sumPeriod: "all", rollingWindowDays: "7"))
    }

    @Test func aSumOverAPeriodAndOverAllTime() {
        let f0 = Self.model.formFrom(nil, Self.ctxN)
        let weekly = Self.with(f0) { $0.targetValue = "20"; $0.aggregation = "sum"; $0.sumPeriod = "week" }
        #expect(Self.goal(weekly, Self.ctxN) == ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                                                 "period": "week", "scope": "current"])
        let all = Self.with(f0) { $0.targetValue = "20"; $0.aggregation = "sum"; $0.sumPeriod = "all" }
        #expect(Self.goal(all, Self.ctxN) == ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200])
    }

    @Test func aRollingMeanDefaultsToSevenDays() {
        let f0 = Self.model.formFrom(nil, Self.ctxN)
        let form = Self.with(f0) { $0.targetValue = "5.5"; $0.aggregation = "mean"; $0.period = "rolling"; $0.rollingWindowDays = "0" }
        #expect(Self.goal(form, Self.ctxN) == ["type": "reach", "aggregation": "mean", "direction": "increase", "targetValue": 55,
                                               "scope": "current", "period": "rolling", "rollingWindowDays": 7])
    }

    @Test func aStartValueIsScaledAndABlankOneLeftOff() {
        let f0 = Self.model.formFrom(nil, Self.ctxN)
        let down = Self.goal(Self.with(f0) { $0.targetValue = "80"; $0.startValue = "95.5"; $0.direction = "decrease" }, Self.ctxN)
        #expect(down["startValue"] == 955)
        #expect(down["targetValue"] == 800)
        let blank = Self.goal(Self.with(f0) { $0.targetValue = "80"; $0.startValue = "" }, Self.ctxN)
        #expect(blank["startValue"] == nil)
        #expect(Self.goal(Self.with(f0) { $0.targetValue = "80"; $0.startValue = " " }, Self.ctxN)["startValue"] == nil)
    }

    @Test func aDeadlineIsLocalMidnight() {
        let f0 = Self.model.formFrom(nil, Self.ctxN)
        // 31 October is GMT in London, so local midnight is midnight UTC.
        let dated = Self.goal(Self.with(f0) { $0.targetValue = "1"; $0.deadline = "2026-10-31" }, Self.ctxN)
        #expect(dated["deadline"] == "2026-10-31T00:00:00.000Z")
        #expect(dated["deadline"]?.stringValue == ISOTime.string(Self.cal.make(2026, 9, 31)))
        // In summer time it is 23:00 UTC the day before.
        let summer = Self.goal(Self.with(f0) { $0.targetValue = "1"; $0.deadline = "2026-07-01" }, Self.ctxN)
        #expect(summer["deadline"] == "2026-06-30T23:00:00.000Z")
        let slashed = Self.goal(Self.with(f0) { $0.targetValue = "1"; $0.deadline = "31/10/2026" }, Self.ctxN)
        #expect(slashed["deadline"] == nil)
    }

    // MARK: - 04 §5.14: time

    @Test func aTimeTargetIsHoursAndMinutes() {
        let ft = Self.model.formFrom(Goal(raw: Self.reading), Self.ctxT)
        #expect(ft.targetHours == "0")
        #expect(ft.targetMinutes == "30")
        #expect(Self.goal(Self.with(ft) { $0.targetHours = "2"; $0.targetMinutes = "15" }, Self.ctxT)["targetValue"] == 8100)
        var limit = Self.ctxT
        limit.type = .limit
        #expect(Self.goal(Self.with(ft) { $0.targetHours = "1"; $0.targetMinutes = "6" }, limit)["targetValue"] == 3960)
        #expect(GoalFormModel.durationWords(GoalFormDraft(targetHours: "1", targetMinutes: "6")) == "That is 1h 06m.")
        #expect(GoalFormModel.durationWords(GoalFormDraft()) == "")
    }

    // MARK: - 04 §5.14: streak, limit, range, count, a bound dataset

    @Test func aStreak() {
        let fresh = Self.model.formFrom(nil, Self.ctxS)
        #expect(Self.goal(fresh, Self.ctxS) == ["type": "streak", "cadence": ["frequency": "daily"]])
        // Times, and a forgiving rate held to 100.
        #expect(Self.goal(GoalFormDraft(frequency: "weekly", timesPerPeriod: "3", rate: "150"), Self.ctxS)
            == ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 100]])
        // Defaults are not written.
        #expect(Self.goal(GoalFormDraft(frequency: "daily", timesPerPeriod: "0", rate: "-5"), Self.ctxS)
            == ["type": "streak", "cadence": ["frequency": "daily"]])
    }

    @Test func aLimitAndARange() {
        let limit = Self.with(Self.model.formFrom(nil, Self.ctxL)) { $0.targetValue = "2" }
        #expect(Self.goal(limit, Self.ctxL) == ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]])

        // A rating's range starts at its bounds, and its reach at its top, averaged.
        let fr = Self.model.formFrom(nil, Self.ctxR)
        #expect(fr.min == "1")
        #expect(fr.max == "5")
        var reach = Self.ctxR
        reach.type = .reach
        #expect(Self.model.formFrom(nil, reach).targetValue == "5")
        #expect(Self.model.formFrom(nil, reach).aggregation == "mean")

        let scaled = GoalContext(type: .range, substrate: .number, inputMethod: .value, scale: 1)
        #expect(Self.goal(GoalFormDraft(min: "6.5", max: "9"), scaled) == ["type": "range", "min": 65, "max": 90])
    }

    @Test func aListCountsEntriesAndADatasetWritesItsBinding() {
        #expect(Self.goal(GoalFormDraft(targetValue: "12.7"), Self.ctxC) == ["type": "reach", "basis": "count", "targetValue": 12])
        #expect(Self.goal(GoalFormDraft(aggregation: "latest", targetValue: "100"), Self.ctxD)
            == ["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest", "direction": "increase", "targetValue": 1000])
    }

    // MARK: - 04 §5.14: round trips

    /// trackerSettings.js#goalEquals' canon: what the engine treats as absent is no difference.
    private static func canon(_ goal: JSONObject) -> JSONObject {
        var out = goal
        if out["direction"] == "increase" { out["direction"] = nil }
        if out["scope"] != nil, out["period"] == nil { out["scope"] = nil }
        if out["basis"] == "value" { out["basis"] = nil }
        if out["cadence"] != nil, out["type"] == "reach" || out["type"] == "range" { out["cadence"] = nil }
        return out
    }

    @Test func aStoredGoalThroughTheFormComesBackTheSameGoal() {
        let deadline = "2026-10-31T00:00:00.000Z"
        var range = Self.ctxR
        range.type = .range
        let trips: [(JSONObject, GoalContext)] = [
            (Self.run, GoalContext(type: .reach, substrate: .number, inputMethod: .value, scale: 1)),
            (["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 200, "period": "week", "scope": "current"], Self.ctxN),
            (["type": "reach", "aggregation": "mean", "direction": "decrease", "targetValue": 55, "period": "month", "scope": "overall"], Self.ctxN),
            (["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 30, "deadline": .string(deadline), "startValue": 10],
             Self.ctxN),
            (Self.reading, Self.ctxT),
            (["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]], Self.ctxS),
            (Self.coffee, Self.ctxL),
            (["type": "range", "min": 2, "max": 4], range),
            (["type": "reach", "basis": "count", "targetValue": 12], Self.ctxC),
        ]
        for (goal, ctx) in trips {
            let back = Self.goal(Self.model.formFrom(Goal(raw: goal), ctx), ctx)
            #expect(Self.canon(back) == Self.canon(goal), "\(goal) came back \(back)")
        }
        // A goal of another kind starts the form fresh.
        var streak = Self.ctxN
        streak.type = .streak
        #expect(Self.model.formFrom(Goal(raw: Self.run), streak).frequency == "daily")
        #expect(Self.model.formFrom(Goal(raw: Self.run), streak) == Self.model.formFrom(nil, streak))
    }

    // MARK: - 04 §5.14: what a tracker offers, bindings, the context

    @Test func whatAnInputOffers() {
        #expect(GoalFormModel.reachAggs(.number, .rating) == [.latest, .mean])
        #expect(GoalFormModel.reachAggs(.list, .note) == [.count])
        // An input method this app does not know.
        #expect(GoalFormModel.reachAggs(.number, nil) == [.latest, .sum, .mean])
        #expect(GoalFormModel.reachAggs(.project, nil) == [.latest])
        #expect(GoalFormModel.defaultAgg(.number, .rating, bounds: true) == .mean)
        #expect(GoalFormModel.defaultAgg(.number, .value, bounds: false) == .latest)
        #expect(GoalFormModel.defaultAgg(.time, .clock, bounds: false) == .sum)
        #expect(GoalFormModel.goalKinds(.project, nil) == [])
        #expect(GoalFormModel.goalKinds(.list, .note) == [GoalChoice.none, .streak, .reach])
    }

    @Test func bindings() {
        let weight = GoalFormModel.resolveBinding(Goal(raw: ["basis": "field", "key": "weight"]), fields: Self.fields, rollups: [])
        #expect(weight == GoalBinding(basis: .field, key: "weight", scale: 1, unit: "kg"))
        #expect(GoalFormModel.resolveBinding(Goal(raw: ["basis": "count"]), fields: [], rollups: [])
            == GoalBinding(basis: .count, key: nil, scale: 0, unit: "rows"))
        #expect(GoalFormModel.resolveBinding(Goal(raw: [:]), fields: [], rollups: []) == nil)
        #expect(GoalFormModel.resolveBinding(nil, fields: Self.fields, rollups: Self.rollups) == nil)

        let ok = FieldDef(raw: ["key": "ok", "label": "OK", "type": "toggle"])
        let options = GoalFormModel.bindingOptions(fields: Self.fields + [ok], rollups: Self.rollups, goalType: .reach)
        #expect(options.map(\.id) == ["count::", "field:reps", "field:weight", "field:ok", "rollup:volume"])
        #expect(options[2] == GoalBindingOption(id: "field:weight", basis: .field, key: "weight", label: "Weight", scale: 1, unit: "kg"))
        // A limit binds no row count.
        #expect(GoalFormModel.bindingOptions(fields: Self.fields, rollups: [], goalType: .limit).first?.id == "field:reps")

        #expect(GoalFormModel.bindingId(GoalBinding(basis: .count)) == "count::")
        #expect(GoalFormModel.bindingId(GoalBinding(basis: .rollup, key: "volume")) == "rollup:volume")
        #expect(GoalFormModel.bindingId(nil) == "")
    }

    @Test func theContext() {
        let binding = GoalBinding(basis: .field, key: "weight", scale: 1, unit: "kg")
        let gc = GoalFormModel.context(type: .reach, substrate: .dataset, inputMethod: .form, scale: 3, binding: binding)
        #expect(gc.needsBinding)
        #expect(gc.scale == 1)
        #expect(gc.unit == "kg")
        #expect(gc.basis == .field)
        #expect(gc.bindKey == "weight")
        #expect(GoalFormModel.signature(gc) == "reach|field|weight|1")

        let gr = GoalFormModel.context(type: .reach, substrate: .number, inputMethod: .rating, scale: 0, unit: "",
                                       rating: RatingDef(raw: ["min": 1, "max": 5]))
        #expect(gr.bounds == RatingBounds(min: 1, max: 5))
        #expect(!gr.needsBinding)
        #expect(!GoalFormModel.context(type: .streak, substrate: .dataset, inputMethod: .form).needsBinding)
        #expect(!GoalFormModel.context(type: GoalChoice.none, substrate: .dataset, inputMethod: .form).needsBinding)
    }

    @Test func theTargetSpanAndThePace() {
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "20"), Self.ctxN) == (0, 400))
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: ""), Self.ctxC) == (0, 100))
        // A rating spans its bounds.
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "3"), Self.ctxR) == (1, 5))

        var km = Self.ctxN
        km.unit = "km"
        #expect(Self.model.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "week"), km) == "That is 2.9 km a day.")
        #expect(Self.model.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "all"), Self.ctxN) == "")
        #expect(Self.model.pace(GoalFormDraft(aggregation: "sum", targetValue: "1000", sumPeriod: "month"), km) == "That is 32.9 km a day.")
        // With no aggregation in the form, the input's own default: a toggle adds up.
        let toggle = GoalContext(type: .reach, substrate: .number, inputMethod: .toggle)
        #expect(Self.model.pace(GoalFormDraft(targetValue: "20", sumPeriod: "week"), toggle) == "That is 2.9 a day.")
        #expect(Self.model.pace(GoalFormDraft(aggregation: "sum", targetValue: "20", sumPeriod: "week"), Self.ctxT) == "")
    }

    @Test func theKindWordsAndTheOptions() {
        #expect(GoalFormModel.kindWords[.streak]?.long == "Do it often")
        #expect(GoalFormModel.kindWords[GoalChoice.none]?.blurb == "Just keep a record")
        #expect(GoalFormModel.perDay == ["day": 1, "week": 7, "month": 30.4, "year": 365])
        #expect(GoalFormModel.options.sumPeriod.map(\.id) == ["all", "day", "week", "month"])
    }

    // MARK: - A number no Int holds

    @Test func aFigurePastWhatARecordHolds() throws {
        // The JS holds a double there, and JSON has `null` for an infinity.
        #expect(Self.goal(GoalFormDraft(targetValue: "1e30"), Self.ctxN)["targetValue"] == .double(1e31))
        #expect(Self.goal(GoalFormDraft(targetValue: "Infinity"), Self.ctxN)["targetValue"] == .double(.infinity))
        let streak = Self.goal(GoalFormDraft(timesPerPeriod: "Infinity", rate: "Infinity"), Self.ctxS)
        #expect(streak["cadence"] == ["frequency": "daily", "timesPerPeriod": .double(.infinity), "rate": 100])
        let written = String(decoding: try TrackerJSON.encode(.object(Self.goal(GoalFormDraft(targetValue: "Infinity"), Self.ctxN))), as: UTF8.self)
        #expect(written.contains("\"targetValue\":null"), "\(written)")
        // The span is whole numbers: one past an Int is the nearest.
        #expect(GoalFormModel.targetSpan(GoalFormDraft(targetValue: "1e30"), Self.ctxN) == (0, Int.max))
        // Hours that are no Int of seconds (2a's `hmsToSeconds`).
        #expect(Self.goal(GoalFormDraft(targetHours: "1e30"), Self.ctxT)["targetValue"] == .int(.max))
    }

    // MARK: - The web's own answers

    private static func context(_ c: JSONObject) throws -> GoalContext {
        let bounds = try c["bounds"]?.objectValue.map {
            RatingBounds(min: try #require($0["min"]?.doubleValue), max: try #require($0["max"]?.doubleValue))
        }
        return GoalContext(
            type: try #require(GoalChoice(rawValue: try F.string(c["type"]))),
            substrate: try #require(Substrate(rawValue: try F.string(c["substrate"]))),
            inputMethod: c["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)),
            scale: c["scale"]?.intValue ?? 0, unit: c["unit"]?.stringValue ?? "", bounds: bounds,
            basis: c["basis"]?.stringValue.flatMap(GoalBasis.init(rawValue:)), bindKey: c["bindKey"]?.stringValue,
            needsBinding: c["needsBinding"]?.boolValue ?? false)
    }

    /// The form's sixteen fields, in the JS's order.
    private static func fields(_ f: GoalFormDraft) -> [String] {
        [f.targetHours, f.targetMinutes, f.frequency, f.timesPerPeriod, f.rate, f.aggregation, f.direction, f.targetValue, f.startValue,
         f.min, f.max, f.deadline, f.scope, f.period, f.sumPeriod, f.rollingWindowDays]
    }

    /// A form from the fields a row sets: one it leaves out is `""`.
    private static func draft(_ f: JSONObject) -> GoalFormDraft {
        func s(_ key: String) -> String { f[key]?.stringValue ?? "" }
        return GoalFormDraft(
            targetHours: s("targetHours"), targetMinutes: s("targetMinutes"), frequency: s("frequency"), timesPerPeriod: s("timesPerPeriod"),
            rate: s("rate"), aggregation: s("aggregation"), direction: s("direction"), targetValue: s("targetValue"),
            startValue: s("startValue"), min: s("min"), max: s("max"), deadline: s("deadline"), scope: s("scope"), period: s("period"),
            sumPeriod: s("sumPeriod"), rollingWindowDays: s("rollingWindowDays"))
    }

    @Test func whatEachSubstrateAndInputOffers() throws {
        let fixture = try G.load("js-goals-form")
        var m = Mismatches()
        for row in try F.rows(fixture["offers"]) {
            let substrate = try #require(Substrate(rawValue: try F.string(row["substrate"])))
            let method = row["method"]?.stringValue.flatMap(InputMethod.init(rawValue:))
            let name = "\(substrate.rawValue) \(method?.rawValue ?? "no input")"
            m.check(GoalFormModel.goalKinds(substrate, method).map(\.rawValue), try F.list(row["kinds"]).compactMap(\.stringValue),
                    "\(name) goalKindsFor")
            m.check(GoalFormModel.reachAggs(substrate, method).map(\.rawValue), try F.list(row["aggs"]).compactMap(\.stringValue),
                    "\(name) reachAggFor")
            m.check(GoalFormModel.defaultAgg(substrate, method, bounds: false).rawValue, try F.string(row["agg"]), "\(name) defaultAgg")
            m.check(GoalFormModel.defaultAgg(substrate, method, bounds: true).rawValue, try F.string(row["bounded"]),
                    "\(name) defaultAgg with bounds")
        }
        // The constants, whole.
        let perDay = try F.object(fixture["perDay"]).compactMapValues(\.doubleValue)
        m.check(GoalFormModel.perDay, perDay, "PER_DAY")
        for (kind, words) in try F.object(fixture["kindWords"]) {
            let got = GoalFormModel.kindWords[try #require(GoalChoice(rawValue: kind))]
            m.check([got?.short, got?.long, got?.blurb], [words.objectValue?["short"]?.stringValue, words.objectValue?["long"]?.stringValue,
                                                         words.objectValue?["blurb"]?.stringValue], "GOAL_KIND_WORDS.\(kind)")
        }
        m.check(GoalFormModel.kindWords.count, try F.object(fixture["kindWords"]).count, "GOAL_KIND_WORDS")
        let options = try F.object(fixture["options"])
        func wanted(_ key: String) throws -> [String] {
            try F.rows(options[key]).map { "\(try F.string($0["id"]))=\(try F.string($0["label"]))" }
        }
        func have(_ list: [(id: String, label: String)]) -> [String] { list.map { "\($0.id)=\($0.label)" } }
        m.check(have(GoalFormModel.options.frequency), try wanted("frequency"), "GOAL_FORM_OPTIONS.frequency")
        m.check(have(GoalFormModel.options.meanPeriod), try wanted("meanPeriod"), "GOAL_FORM_OPTIONS.meanPeriod")
        m.check(have(GoalFormModel.options.sumPeriod), try wanted("sumPeriod"), "GOAL_FORM_OPTIONS.sumPeriod")
        m.check(have(GoalFormModel.options.direction), try wanted("direction"), "GOAL_FORM_OPTIONS.direction")
        m.check(have(GoalFormModel.options.scope), try wanted("scope"), "GOAL_FORM_OPTIONS.scope")
        m.check(GoalFormModel.options.aggregation, try F.object(options["aggregation"]).compactMapValues(\.stringValue),
                "GOAL_FORM_OPTIONS.aggregation")
        m.check(options.count, 6, "GOAL_FORM_OPTIONS has six lists")
        m.report("what goalForm.js offers")
        #expect(m.checked > 290, "the form fixture has lost rows (\(m.checked) checked)")
    }

    @Test func everyBindingOfTheFixture() throws {
        let fixture = try G.load("js-goals-form")
        let fieldLists = try F.lists(fixture["fieldLists"]).map { try $0.map { FieldDef(raw: try F.object($0)) } }
        let rollupLists = try F.lists(fixture["rollupLists"]).map { try $0.map { RollupDef(raw: try F.object($0)) } }
        var m = Mismatches()

        func line(_ b: GoalBinding?) -> String {
            b.map { "\($0.basis.rawValue)|\($0.key ?? "-")|\($0.scale)|\($0.unit)" } ?? "none"
        }
        for (index, row) in try F.rows(fixture["bindings"]).enumerated() {
            let at = try F.int(row["fields"])
            let goal = row["g"]?.objectValue.map(Goal.init(raw:))
            let got = GoalFormModel.resolveBinding(goal, fields: fieldLists[at], rollups: rollupLists[at])
            let want = try row["r"]?.arrayValue.map { "\(try F.string($0[0]))|\($0[1].stringValue ?? "-")|\(try F.int($0[2]))|\(try F.string($0[3]))" }
            m.checkText(line(got), want ?? "none", "bindings[\(index)] resolveBinding(\(String(describing: row["g"])))")
            m.checkText(GoalFormModel.bindingId(got), try F.string(row["id"]), "bindings[\(index)] bindingId")
        }
        for (index, row) in try F.rows(fixture["bindingOptions"]).enumerated() {
            let at = try F.int(row["fields"])
            let type = try #require(GoalChoice(rawValue: try F.string(row["type"])))
            let got = GoalFormModel.bindingOptions(fields: fieldLists[at], rollups: rollupLists[at], goalType: type)
                .map { "\($0.id)|\($0.basis.rawValue)|\($0.key ?? "-")|\($0.label)|\($0.scale)|\($0.unit)" }
            let want = try F.lists(row["r"]).map {
                "\(try F.string($0[0]))|\(try F.string($0[1]))|\($0[2].stringValue ?? "-")|\(try F.string($0[3]))|\(try F.int($0[4]))|\(try F.string($0[5]))"
            }
            m.checkLines(got, want, "bindingOptions[\(index)] for \(type.rawValue)")
        }
        for row in try F.lists(fixture["ids"]) {
            let binding = try row[0].objectValue.map {
                GoalBinding(basis: try #require(GoalBasis(rawValue: try F.string($0["basis"]))), key: $0["key"]?.stringValue)
            }
            m.checkText(GoalFormModel.bindingId(binding), try F.string(row[1]), "bindingId(\(String(describing: row[0])))")
        }
        for (index, row) in try F.rows(fixture["contexts"]).enumerated() {
            let args = try F.object(row["args"])
            let binding = try args["binding"]?.objectValue.map {
                GoalBinding(basis: try #require(GoalBasis(rawValue: try F.string($0["basis"]))), key: $0["key"]?.stringValue,
                            scale: $0["scale"]?.intValue ?? 0, unit: $0["unit"]?.stringValue ?? "")
            }
            let got = GoalFormModel.context(
                type: try #require(GoalChoice(rawValue: try F.string(args["type"]))),
                substrate: try #require(Substrate(rawValue: try F.string(args["substrate"]))),
                inputMethod: args["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)),
                scale: try F.int(args["scale"]), unit: try F.string(args["unit"]),
                rating: args["rating"]?.objectValue.map(RatingDef.init(raw:)), binding: binding)
            let want = try F.object(row["r"])
            let name = "contexts[\(index)] \(args)"
            m.check(got.scale, try F.int(want["scale"]), "\(name) scale")
            m.checkText(got.unit, try F.string(want["unit"]), "\(name) unit")
            let bounds = try want["bounds"]?.arrayValue.map { [try F.number($0[0]), try F.number($0[1])] }
            m.check(got.bounds.map { [$0.min, $0.max] }, bounds, "\(name) bounds")
            m.check(got.basis?.rawValue, want["basis"]?.stringValue, "\(name) basis")
            m.check(got.bindKey, want["bindKey"]?.stringValue, "\(name) bindKey")
            m.check(got.needsBinding, try F.bool(want["needsBinding"]), "\(name) needsBinding")
            m.checkText(GoalFormModel.signature(got), try F.string(row["signature"]), "\(name) goalFormSignature")
        }
        m.report("goalForm.js bindings and contexts")
        #expect(m.checked > 650, "the form fixture has lost rows (\(m.checked) checked)")
    }

    @Test func everyGoalAsAFormAndEveryFormAsAGoal() throws {
        let fixture = try G.load("js-goals-form")
        var m = Mismatches()
        for (index, row) in try F.rows(fixture["from"]).enumerated() {
            let ctx = try Self.context(try F.object(row["ctx"]))
            let goal = row["g"]?.objectValue.map(Goal.init(raw:))
            let got = Self.fields(Self.model.formFrom(goal, ctx))
            m.checkLines(got, try F.list(row["r"]).map { try F.string($0) },
                         "from[\(index)] goalFormFrom(\(String(describing: row["g"])), \(String(describing: row["ctx"])))")
        }
        for (index, row) in try F.rows(fixture["to"]).enumerated() {
            let ctx = try Self.context(try F.object(row["ctx"]))
            let form = Self.draft(try F.object(row["f"]))
            let name = "to[\(index)] (\(String(describing: row["f"])), \(String(describing: row["ctx"])))"
            m.check(Self.model.goalFrom(form, ctx).raw, try F.object(row["r"]), "\(name) goalFromForm")
            m.checkText(Self.model.pace(form, ctx), try F.string(row["pace"]), "\(name) goalFormPace")
            if let span = row["span"]?.arrayValue {
                let got = GoalFormModel.targetSpan(form, ctx)
                m.check([got.min, got.max], [try F.int(span[0]), try F.int(span[1])], "\(name) goalTargetSpan")
            }
        }
        for row in try F.rows(fixture["duration"]) {
            let form = GoalFormDraft(targetHours: row["hours"]?.stringValue ?? "", targetMinutes: row["minutes"]?.stringValue ?? "")
            m.checkText(GoalFormModel.durationWords(form), try F.string(row["r"]),
                        "goalFormDuration(\(String(describing: row["hours"])), \(String(describing: row["minutes"])))")
        }
        m.report("goalForm.js forms and goals")
        G.note("goalForm.js forms and goals", m)
        #expect(m.checked > 600, "the form fixture has lost rows (\(m.checked) checked)")
    }
}
