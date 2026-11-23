import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias G = JSGoalsFixture

/// utils/goals.js (04 §2.6): the rows of 04 §5.8, then every row of
/// `js-goals-status-<zone>.json` and the statuses of
/// `js-goals-accounts.json`, which hold what the web's own
/// `deriveGoalStatus` answered.
@Suite struct GoalEngineTests {
    private static let cal = JSCoreFixture.london
    private static let engine = GoalEngine(cal: cal)
    /// `NOW`: Sunday 18 October 2026, 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)

    /// An entry of October 2026.
    private static func e(_ day: Int, _ value: JSONValue?, _ extra: JSONObject = [:]) -> JSONObject {
        var entry = extra
        entry["date"] = .string("2026-10-" + (day < 10 ? "0" : "") + String(day))
        if let value { entry["value"] = value }
        return entry
    }

    private static func ones(_ days: Int...) -> [JSONObject] {
        days.map { e($0, 1) }
    }

    /// A dataset row of October 2026.
    private static func row(_ day: Int, _ cells: KeyValuePairs<String, JSONValue>) -> JSONObject {
        e(day, nil, ["fields": .array(cells.map { ["key": .string($0.key), "value": $0.value] })])
    }

    private static func status(_ substrate: String, _ value: JSONObject, _ entries: [JSONObject]?, now: Date = now) -> GoalStatus {
        engine.deriveGoalStatus(G.tracker(substrate, value), entries: entries.map(G.entries), now: now)
    }

    private static let kg: JSONObject = ["scale": 1, "unit": "kg"]
    private static let hours: JSONObject = ["scale": 1, "unit": "h"]
    private static let down: JSONObject = ["type": "reach", "aggregation": "latest", "targetValue": 700, "direction": "decrease"]
    private static let strength: JSONObject = [
        "fields": [["key": "reps", "type": "number", "scale": 0], ["key": "weight", "type": "number", "unit": "kg", "scale": 1]],
        "rollups": [["key": "volume", "expr": "reps * weight"]],
    ]

    private static func with(_ value: JSONObject, goal: JSONObject) -> JSONObject {
        var value = value
        value["goal"] = .object(goal)
        return value
    }

    private static func adding(_ goal: JSONObject, _ more: JSONObject) -> JSONObject {
        goal.merging(more) { _, new in new }
    }

    // MARK: - 04 §5.8: no goal, and what cannot be worked out

    @Test func anOpenTrackerIsNeverMet() {
        let s = Self.status("number", Self.kg, [Self.e(17, 718)])
        #expect(s == GoalStatus(type: "none", met: nil, progress: nil, current: 71.8, unit: "kg", indeterminate: false))

        // A goal object with no type is no goal.
        let typeless = Self.status("number", ["goal": ["cadence": ["frequency": "daily"]]], [Self.e(17, 3)])
        #expect(typeless.type == "none")
        #expect(typeless.current == 3)
        #expect(typeless.met == nil)
    }

    @Test func entriesNotLoadedAndATrackerThatIsMissing() {
        let unloaded = Self.status("number", ["goal": ["type": "reach", "targetValue": 5]], nil)
        #expect(unloaded == GoalStatus(type: "reach", met: nil, indeterminate: true))

        let missing = Self.engine.deriveGoalStatus(nil, entries: [], now: Self.now)
        #expect(missing == GoalStatus(type: "none", indeterminate: true))
        #expect(missing == GoalStatus.shape(indeterminate: true))
        #expect(GoalStatus.shape() == GoalStatus(type: "none", met: nil, progress: nil, current: nil, target: nil, min: nil, max: nil,
                                                 unit: "", direction: nil, label: nil, indeterminate: false))
    }

    @Test func aTypeThisAppDoesNotKnow() {
        let s = Self.status("number", ["goal": ["type": "weird", "targetValue": 3]], [Self.e(18, 1)])
        #expect(s == GoalStatus(type: "weird", met: nil, indeterminate: true))
    }

    // MARK: - 04 §5.8: reach

    @Test func aLatestReachGoingDown() {
        // Progress and met disagree, and screens rely on both (04 fact 5).
        let s = Self.status("number", Self.with(Self.kg, goal: Self.down), [Self.e(17, 718)])
        #expect(s.met == false)
        #expect(s.progress == 1)
        #expect(s.current == 71.8)
        #expect(s.target == 70)
        #expect(s.direction == "decrease")
        #expect(s.label == "71.8 / 70 kg")
        #expect(s.type == "reach")
        #expect(s.unit == "kg")

        let from80 = Self.with(Self.kg, goal: Self.adding(Self.down, ["startValue": 800]))
        #expect(Self.status("number", from80, [Self.e(17, 718)]).progress == 0.8200000000000003)

        // With no entries the reading is the start.
        let empty = Self.status("number", from80, [])
        #expect(empty.met == false)
        #expect(empty.progress == 0)
        #expect(empty.current == 80)
        #expect(empty.label == "80 / 70 kg")
    }

    @Test func aSumReach() {
        let km: JSONObject = ["scale": 1, "unit": "km"]
        let entries = [Self.e(9, 75), Self.e(15, 80), Self.e(17, 61)]
        let week = Self.status("number", Self.with(km, goal: ["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week",
                                                               "scope": "current"]), entries)
        #expect(week.met == false)
        #expect(week.progress == 0.705)
        #expect(week.current == 14.1)
        #expect(week.target == 20)
        #expect(week.label == "14.1 / 20 km")

        let all = Self.status("number", Self.with(km, goal: ["type": "reach", "aggregation": "sum", "targetValue": 200]), entries)
        #expect(all.met == true)
        #expect(all.progress == 1)
        #expect(all.current == 21.6)
        #expect(all.label == "21.6 / 20 km")
    }

    @Test func aMeanReach() {
        let week = Self.status("number", ["goal": ["type": "reach", "aggregation": "mean", "targetValue": 4, "period": "week",
                                                   "scope": "current"]],
                               [Self.e(11, 1), Self.e(12, 3), Self.e(13, 4), Self.e(14, 5)])
        #expect(week.met == true)
        #expect(week.current == 4)
        #expect(week.label == "4 / 4")

        let rolling = Self.status("number", ["goal": ["type": "reach", "aggregation": "mean", "targetValue": 4, "period": "rolling",
                                                      "rollingWindowDays": 3, "scope": "current"]],
                                  [Self.e(14, 1), Self.e(16, 3), Self.e(17, 4), Self.e(18, 5)])
        #expect(rolling.current == 4)
        #expect(rolling.met == true)
    }

    @Test func aReachOfZero() {
        let s = Self.status("number", ["goal": ["type": "reach", "aggregation": "latest", "targetValue": 0]], [Self.e(18, 0)])
        #expect(s.met == true)
        #expect(s.progress == 1)
        #expect(s.label == "0 / 0")
    }

    // MARK: - 04 §5.8: range

    @Test func aRange() {
        let range: JSONObject = ["type": "range", "min": 70, "max": 90]
        let s = Self.status("number", Self.with(Self.hours, goal: range), [Self.e(17, 75), Self.e(18, 62)])
        #expect(s.met == false)
        #expect(s.progress == 0)
        #expect(s.current == 6.2)
        #expect(s.min == 7)
        #expect(s.max == 9)
        // An en dash.
        #expect(s.label == "6.2 h (7\u{2013}9)")

        let open = Self.status("number", Self.with(Self.hours, goal: ["type": "range", "min": 70]), [Self.e(17, 75)])
        #expect(open.met == true)
        #expect(open.progress == 1)
        #expect(open.label == "7.5 h (7\u{2013})")

        // No reading: the empty figure leaves the unit leading.
        let empty = Self.status("number", Self.with(Self.hours, goal: range), [])
        #expect(empty.met == nil)
        #expect(empty.progress == nil)
        #expect(empty.indeterminate)
        #expect(empty.label == "h (7\u{2013}9)")
    }

    // MARK: - 04 §5.8: limit

    @Test func aLimit() {
        let daily = Self.status("number", ["goal": ["type": "limit", "targetValue": 2, "cadence": ["frequency": "daily"]]],
                                [Self.e(17, 3), Self.e(18, 1)])
        #expect(daily.met == true)
        #expect(daily.progress == 0.5)
        #expect(daily.current == 1)
        #expect(daily.target == 2)
        #expect(daily.direction == "decrease")
        #expect(daily.label == "1 / 2")

        let weekly = Self.status("number", ["goal": ["type": "limit", "targetValue": 5, "cadence": ["frequency": "weekly"]]],
                                 [Self.e(12, 3), Self.e(18, 4)])
        #expect(weekly.met == false)
        #expect(weekly.progress == 1)
        #expect(weekly.current == 7)
        #expect(weekly.label == "7 / 5")
    }

    @Test func aCapOfZeroCountsTheDaysSince() {
        let quit: JSONObject = ["goal": ["type": "limit", "targetValue": 0, "cadence": ["frequency": "daily"]]]
        let clean = Self.status("number", quit, [Self.e(10, 2), Self.e(15, 0)])
        #expect(clean.met == true)
        #expect(clean.progress == nil)
        #expect(clean.current == 8)
        #expect(clean.target == 0)
        #expect(clean.unit == "days")
        #expect(clean.label == "8 days clean")

        let never = Self.status("number", quit, [])
        #expect(never.met == true)
        #expect(never.current == nil)
        #expect(never.label == "no logs yet")

        let today = Self.status("number", quit, [Self.e(18, 1)])
        #expect(today.met == false)
        #expect(today.current == 0)
        #expect(today.label == "0 days clean")
    }

    // MARK: - 04 §5.8: streak

    @Test func aStreak() {
        let daily: JSONObject = ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]]
        // Today is not met yet: it does not break the run, and the goal is not met.
        let open = Self.status("number", daily, Self.ones(13, 14, 15, 16, 17))
        #expect(open.met == false)
        #expect(open.progress == 0)
        #expect(open.current == 5)
        #expect(open.label == "5 day streak")
        #expect(open.target == nil)

        let done = Self.status("number", daily, Self.ones(14, 15, 16, 17, 18))
        #expect(done.met == true)
        #expect(done.progress == 1)
        #expect(done.current == 5)

        let weekly = Self.status("number", ["goal": ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]]],
                                 Self.ones(5, 6, 8, 12, 13, 14, 16))
        #expect(weekly.met == true)
        #expect(weekly.progress == 1)
        #expect(weekly.current == 2)
        #expect(weekly.label == "2 week streak")
    }

    @Test func aForgivingStreak() {
        let s = Self.status("number", ["goal": ["type": "streak", "cadence": ["frequency": "daily", "rate": 80]]],
                            [Self.e(14, 1), Self.e(15, 0), Self.e(16, 1), Self.e(17, 1), Self.e(18, 1)])
        #expect(s.met == true)
        #expect(s.progress == 1)
        #expect(s.current == 80)
        #expect(s.target == 80)
        #expect(s.unit == "%")
        #expect(s.label == "80% of days (goal 80%)")
    }

    @Test func aListStreakCountsRowsADay() {
        let s = Self.status("list", ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]],
                            [Self.e(16, 1), Self.e(16, 1), Self.e(17, 1)])
        #expect(s.met == false)
        #expect(s.current == 2)
        #expect(s.label == "2 day streak")
    }

    // MARK: - 04 §5.8: the other substrates

    @Test func timeGoalsReadSummedSeconds() {
        // The labels are in the unpadded voice (04 fact 9).
        let day = Self.status("time", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 1800, "cadence": ["frequency": "daily"]]],
                              [Self.e(17, 2100), Self.e(18, 1500), Self.e(18, 3960)])
        #expect(day.met == true)
        #expect(day.current == 7560)
        #expect(day.target == 1800)
        #expect(day.label == "2h 6m / 30m")

        let week = Self.status("time", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 36000, "period": "week",
                                                 "scope": "current"]], [Self.e(17, 2100), Self.e(18, 1500)])
        #expect(week.met == false)
        #expect(week.progress == 0.1)
        #expect(week.current == 3600)
        #expect(week.label == "1h / 10h")

        let limit = Self.status("time", ["goal": ["type": "limit", "targetValue": 3600, "cadence": ["frequency": "daily"]]],
                                [Self.e(18, 1500), Self.e(18, 3960)])
        #expect(limit.met == false)
        #expect(limit.progress == 1)
        #expect(limit.current == 5460)
        #expect(limit.label == "1h 31m / 1h")
    }

    @Test func aListAndAGameCountEntries() {
        let list = Self.status("list", ["goal": ["type": "reach", "basis": "count", "targetValue": 10]],
                               [Self.e(16, 1), Self.e(17, 1), Self.e(18, 1)])
        #expect(list.met == false)
        #expect(list.progress == 0.3)
        #expect(list.current == 3)
        #expect(list.unit == "items")
        #expect(list.label == "3 / 10 items")

        var september = Self.e(1, 1)
        september["date"] = "2026-09-30"
        let month = Self.status("list", ["goal": ["type": "reach", "basis": "count", "targetValue": 10, "period": "month",
                                                  "scope": "current"]], [september, Self.e(16, 1), Self.e(17, 1)])
        #expect(month.current == 2)
        #expect(month.progress == 0.2)

        let game = Self.status("game", ["goal": ["type": "reach", "targetValue": 3]], [Self.e(17, 301), Self.e(18, nil)])
        #expect(game.current == 2)
        #expect(game.unit == "games")
        #expect(game.progress == 0.6666666666666666)
        #expect(game.label == "2 / 3 games")
    }

    @Test func aDatasetGoalBindsAFieldARollupOrItsRows() {
        let field = Self.status("dataset", Self.with(Self.strength, goal: ["type": "reach", "basis": "field", "key": "weight",
                                                                           "aggregation": "latest", "targetValue": 1000]),
                                [Self.row(16, ["reps": 5, "weight": 800]), Self.row(18, ["reps": 5, "weight": 850])])
        #expect(field.current == 85)
        #expect(field.target == 100)
        #expect(field.progress == 0.85)
        #expect(field.label == "85 / 100 kg")

        // The goal's rollup reads a field the row lacks as 0 (04 fact 7).
        let rollup = Self.status("dataset", Self.with(Self.strength, goal: ["type": "reach", "basis": "rollup", "key": "volume",
                                                                            "aggregation": "sum", "targetValue": 1000]),
                                 [Self.row(16, ["reps": 5, "weight": 800]), Self.row(18, ["reps": 8])])
        #expect(rollup.current == 400)
        #expect(rollup.target == 1000)
        #expect(rollup.progress == 0.4)
        #expect(rollup.label == "400 / 1000")

        let count = Self.status("dataset", Self.with(Self.strength, goal: ["type": "reach", "basis": "count", "targetValue": 3]),
                                [Self.row(16, ["reps": 5]), Self.row(18, ["reps": 8])])
        #expect(count.current == 2)
        #expect(count.unit == "rows")

        let gone = Self.status("dataset", Self.with(Self.strength, goal: ["type": "reach", "basis": "field", "key": "gone", "targetValue": 3]),
                               [Self.row(16, ["reps": 5])])
        #expect(gone == GoalStatus(type: "reach", met: nil, indeterminate: true))

        let unbound = Self.status("dataset", Self.with(Self.strength, goal: ["type": "reach", "targetValue": 3]), [Self.row(16, ["reps": 5])])
        #expect(unbound == GoalStatus(type: "reach", met: nil, indeterminate: true))
    }

    @Test func aProjectWithAGoalIsReadAsANumber() {
        let s = Self.status("project", ["goal": ["type": "reach", "targetValue": 1]], [])
        #expect(s.met == false)
        #expect(s.current == 0)
        #expect(s.target == 1)
        #expect(s.label == "0 / 1")
    }

    // MARK: - 04 §5.8: the benches' own rows

    /// check-trackers: a latest reading going down is not met before the
    /// day's weigh-in, whatever period the goal names.
    @Test func aLatestReachIgnoresItsWindow() {
        let morning = Self.cal.make(2026, 9, 18, 7, 0)
        let goals: [JSONObject] = [
            Self.adding(Self.down, ["cadence": ["frequency": "daily"]]),
            Self.adding(Self.down, ["period": "day", "scope": "current"]),
            Self.adding(Self.down, ["cadence": ["frequency": "daily"], "period": "day", "scope": "current"]),
        ]
        for goal in goals {
            let before = Self.status("number", Self.with(Self.kg, goal: goal), [Self.e(17, 718)], now: morning)
            #expect(before.current == 71.8)
            #expect(before.met == false)
            let after = Self.status("number", Self.with(Self.kg, goal: goal), [Self.e(17, 718), Self.e(18, 699)], now: morning)
            #expect(after.met == true)
        }
    }

    /// check-tracker-models: the water goal a project step links.
    @Test func aLinkedGoalThatIsMet() {
        let water: JSONObject = ["unit": "gl", "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
                                                         "targetValue": 8, "cadence": ["frequency": "daily"]]]
        #expect(Self.status("number", water, [Self.e(18, 9)]).met == true)
    }

    // MARK: - Where the port is narrower than the JS, and where the JS throws

    @Test func aNumberEntryThatHoldsNoNumber() {
        // In a sum it counts as none (the JS would join the strings).
        let sum = Self.status("number", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 10]],
                              [Self.e(17, "5"), Self.e(18, 3)])
        #expect(sum.current == 3)
        // The latest reading and an open tracker read `Number(x)`, as the JS does.
        #expect(Self.status("number", Self.kg, [Self.e(18, "718")]).current == 71.8)
        #expect(Self.status("number", Self.kg, [Self.e(18, .null)]).current == 0)
        #expect(Self.status("number", Self.kg, [Self.e(18, nil)]).current == nil)
        #expect(Self.status("number", Self.kg, [Self.e(18, true)]).current == 0.1)
    }

    @Test func aDateThatIsNotAString() {
        let quit: JSONObject = ["goal": ["type": "limit", "targetValue": 0]]
        var odd = Self.e(18, 2)
        odd["date"] = 20261018
        let s = Self.status("number", quit, [odd])
        #expect(s.current == nil)
        #expect(s.label == "no logs yet")
        // A date that is no day: the JS subtracts an Invalid Date.
        var junk = Self.e(18, 2)
        junk["date"] = "zz"
        let nan = Self.status("number", quit, [junk])
        #expect(nan.current?.isNaN == true)
        #expect(nan.label == "NaN days clean")
        #expect(nan.met == true)
    }

    /// A status can hold NaN where the JS's does (a cap of 0 whose last
    /// entry has a date that is no day, a range bound that is no number).
    /// It is still equal to itself, so a view that watches it does not see
    /// a change on every pass, and a set holds it once.
    @Test func aStatusThatHoldsNaNIsEqualToItself() {
        var junk = Self.e(18, 1)
        junk["date"] = "2026-10-32"
        let clean = Self.status("number", ["goal": ["type": "limit", "targetValue": 0]], [junk])
        #expect(clean.current?.isNaN == true)
        let range = Self.status("number", ["goal": ["type": "range", "min": "low", "max": [1, 2]]], [Self.e(18, 5)])
        #expect(range.min?.isNaN == true && range.max?.isNaN == true)
        for status in [clean, range] {
            let again = status
            #expect(status == again)
            #expect(status.hashValue == again.hashValue)
            #expect(Set([status, again]).count == 1)
            #expect([status: 1][again] == 1)
        }
        #expect(clean != range)
        // An `Int` of such a figure, where `Int(_:)` would trap.
        #expect(jsInt(saturating: clean.current ?? 0) == 0)
        #expect(jsInt(saturating: range.min ?? 0) == 0)
        #expect(jsInt(saturating: range.current ?? 0) == 5)
        // Every NaN is one NaN, whatever its payload or sign.
        var other = clean
        other.current = -Double(nan: 7, signaling: false)
        #expect(other == clean && other.hashValue == clean.hashValue)
    }

    /// The equality is written out by hand (for NaN), so every field has
    /// to be in it: a status that differs in one field differs.
    @Test func everyFieldOfAStatusCountsInItsEquality() {
        let base = GoalStatus(type: "reach", met: false, progress: 0.5, current: 5, target: 10, min: 1, max: 9, unit: "km",
                              direction: "increase", label: "5 / 10 km", indeterminate: false)
        var variants: [GoalStatus] = []
        func change(_ edit: (inout GoalStatus) -> Void) {
            var copy = base
            edit(&copy)
            variants.append(copy)
        }
        change { $0.type = "limit" }
        change { $0.met = true }
        change { $0.met = nil }
        change { $0.progress = 0.25 }
        change { $0.progress = nil }
        change { $0.progress = .nan }
        change { $0.current = 6 }
        change { $0.current = nil }
        change { $0.current = .nan }
        change { $0.target = 11 }
        change { $0.target = nil }
        change { $0.target = .nan }
        change { $0.min = 2 }
        change { $0.min = nil }
        change { $0.min = .nan }
        change { $0.max = 8 }
        change { $0.max = nil }
        change { $0.max = .nan }
        change { $0.unit = "mi" }
        change { $0.direction = "decrease" }
        change { $0.direction = nil }
        change { $0.label = "5 of 10" }
        change { $0.label = nil }
        change { $0.indeterminate = true }
        #expect(variants.count == 24)
        for variant in variants {
            #expect(variant != base, "\(variant)")
            #expect(variant == variant, "\(variant)")
        }
        #expect(Set(variants + [base]).count == 25)
        #expect(Set(variants + variants).count == 24)
        // What `Double` calls equal stays equal: 0 and -0, with one hash.
        var zero = base
        zero.current = 0
        var minusZero = base
        minusZero.current = -0.0
        #expect(zero == minusZero && zero.hashValue == minusZero.hashValue)
    }

    @Test func aGoalKeyThatIsNotAStringBindsNothing() {
        var value = Self.strength
        value["fields"] = [["key": 5, "scale": 1], ["scale": 2]]
        for key: JSONValue? in [5, nil, .null] {
            var goal: JSONObject = ["type": "reach", "basis": "field", "targetValue": 3]
            goal["key"] = key
            #expect(Self.status("dataset", Self.with(value, goal: goal), [Self.row(16, ["reps": 5])]).indeterminate)
        }
    }

    @Test func aNullAmongADatasetsFieldsIsPassedOver() {
        var value = Self.strength
        value["fields"] = [.null, ["key": "reps", "scale": 0], ["key": "weight", "scale": 1]]
        let goal: JSONObject = ["type": "reach", "basis": "rollup", "key": "volume", "aggregation": "sum", "targetValue": 1000]
        let s = Self.status("dataset", Self.with(value, goal: goal), [Self.row(16, ["reps": 5, "weight": 800])])
        #expect(s.current == 400)

        // It gives an expression no name to use. (A field that is no object and
        // not null is one with no key, which the JS calls `undefined`.)
        value["rollups"] = [["key": "volume", "expr": "undefined + reps"]]
        value["fields"] = [.null, ["key": "reps", "scale": 0]]
        #expect(Self.status("dataset", Self.with(value, goal: goal), [Self.row(16, ["reps": 5])]).current == 0)
        value["fields"] = [5, ["key": "reps", "scale": 0]]
        #expect(Self.status("dataset", Self.with(value, goal: goal), [Self.row(16, ["reps": 5])]).current == 5)
    }

    @Test func aFrequencyNamedForAMemberOfObjectPrototype() {
        let s = Self.status("number", ["goal": ["type": "streak", "cadence": ["frequency": "constructor"]]], Self.ones(18))
        #expect(s.label == "1 day streak")
        #expect(s.met == true)
    }

    @Test func aFrequencyThatIsNoStringCountsByTheDay() {
        // The word is looked up by its text; the period is not that text.
        let s = Self.status("number", ["goal": ["type": "streak", "cadence": ["frequency": ["weekly"]]]], Self.ones(12))
        #expect(s.label == "0 week streak")
        #expect(s.met == false)
    }

    @Test func aTargetPastAnInt() {
        let s = Self.status("number", ["goal": ["type": "streak", "cadence": ["timesPerPeriod": 1e30]]], Self.ones(17, 18))
        #expect(s.met == false)
        #expect(s.current == 0)
        #expect(s.progress == 1 / 1e30)
    }

    @Test func numbersNoRecordHoldsNeverTrap() {
        let wild: [JSONValue] = [.double(.nan), .double(.infinity), .double(-.infinity), .double(1e308), .int(.max), .int(.min), -0.0]
        let goals: [JSONObject] = [
            ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": .double(.infinity), "rate": .double(.nan)]],
            ["type": "streak", "cadence": ["rate": .double(.infinity)]],
            ["type": "reach", "aggregation": "sum", "targetValue": .double(.infinity), "scope": "current", "period": "rolling",
             "rollingWindowDays": .int(.max)],
            ["type": "reach", "aggregation": "mean", "targetValue": .double(.nan), "startValue": .int(.min)],
            ["type": "range", "min": .double(.nan), "max": .int(.max)],
            ["type": "limit", "targetValue": .int(.max)],
            ["type": "limit", "targetValue": 0],
        ]
        for substrate in ["number", "time", "list", "dataset", "game", "project"] {
            for goal in goals {
                var goal = goal
                goal["basis"] = "count"
                let entries = wild.enumerated().map { Self.e(1 + $0.offset, $0.element) }
                let s = Self.status(substrate, ["scale": .int(.max), "goal": .object(goal)], entries)
                #expect(s.type == goal["type"]?.stringValue)
            }
        }
        // A sum that leaves what a double holds is an infinity, and its figure is empty.
        let s = Self.status("number", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 5]],
                            [Self.e(17, .double(1e308)), Self.e(18, .double(1e308))])
        #expect(s.current == .infinity)
        #expect(s.progress == nil)
        #expect(s.label == "/ 5")
    }

    // MARK: - The web's own answers

    @Test(arguments: JSGoalsFixture.zones)
    func everyRowOfTheStatusFixture(zone: String) throws {
        let (fixture, cal, zoneData, tz) = try G.loadZone("js-goals-status-\(zone)")
        let engine = GoalEngine(cal: cal)
        let trackers = try F.rows(fixture["trackers"])
        let lists = try F.lists(fixture["lists"])
        var m = Mismatches()
        for (index, row) in try F.lists(fixture["cases"]).enumerated() {
            let record = trackers[try F.int(row[0])]
            let substrate = try F.string(record["s"])
            let value = try F.object(record["v"])
            let entries = try row[1].intValue.map { G.entries(try lists[$0].map { try F.object($0) }) }
            let ms = try F.int(row[2])
            let got = engine.deriveGoalStatus(G.tracker(substrate, value), entries: entries, now: JSCoreFixture.date(ms: ms))
            m.checkLines([G.line(got)], [try G.line(row[3...])],
                         "\(zone) case \(index): \(substrate) \(value["goal"].map { String(describing: $0) } ?? "no goal")",
                         zoneDataDiffers: zoneData.differs(near: ms))
            // No goal is never met.
            if got.type == "none" { m.check(got.met, nil, "\(zone) case \(index): an open tracker's met") }
        }
        let missing = engine.deriveGoalStatus(nil, entries: [], now: JSCoreFixture.date(ms: 0))
        m.checkLines([G.line(missing)], [try G.line(try F.list(fixture["missing"])[...])], "\(zone): a tracker that is missing")
        m.report("deriveGoalStatus in \(zone)", tz: tz)
        G.note("deriveGoalStatus in \(zone)", m)
        #expect(m.checked > (zone == "london" ? 420 : 120), "the status fixture has lost rows (\(m.checked) checked)")
    }

    /// The London file holds every row of 04 §5.8, and every kind of goal
    /// for every substrate.
    @Test func theStatusFixtureCoversEveryGoalAndSubstrate() throws {
        let fixture = try G.load("js-goals-status-london")
        let trackers = try F.rows(fixture["trackers"])
        var seen: Set<String> = []
        var aggregations: Set<String> = []
        var frequencies: Set<String> = []
        for row in try F.lists(fixture["cases"]) {
            let record = trackers[try F.int(row[0])]
            let goal = record["v"]?.objectValue?["goal"]?.objectValue
            seen.insert("\(try F.string(record["s"])) \(try F.string(row[3]))")
            if let aggregation = goal?["aggregation"]?.stringValue { aggregations.insert(aggregation) }
            if let frequency = goal?["cadence"]?.objectValue?["frequency"]?.stringValue { frequencies.insert(frequency) }
        }
        for substrate in ["number", "time", "list", "dataset", "game", "project", "hologram"] {
            for type in ["streak", "reach", "range", "limit"] {
                #expect(seen.contains("\(substrate) \(type)"), "no \(type) goal on a \(substrate) tracker")
            }
        }
        #expect(seen.contains("number none"))
        #expect(aggregations.isSuperset(of: ["latest", "sum", "mean"]))
        #expect(frequencies.isSuperset(of: ["daily", "weekly", "monthly", "yearly"]))
    }

    @Test func twoWholeAccounts() throws {
        let answers = try G.load("js-goals-accounts")
        var m = Mismatches()
        let models = try G.other("models-fixture")
        try Self.check(&m, "models", try G.account(models["trackers"], models["entriesByTracker"]), try F.object(answers["models"]))
        let preview = try F.object(try G.other("preview-london-2026-10-18T2020")["variants"])
        for (variant, answer) in try F.object(answers["preview"]) {
            let snapshot = try F.object(preview[variant]?.objectValue?["snapshot"])
            try Self.check(&m, "preview \(variant)", try G.account(snapshot["trackers"], snapshot["entriesByTracker"]), try F.object(answer))
        }
        m.report("deriveGoalStatus over whole accounts")
        #expect(m.checked > 60, "the accounts fixture has lost rows (\(m.checked) checked)")
    }

    private static func check(_ m: inout Mismatches, _ account: String, _ data: (trackers: [TrackerRef], entries: [String: [EntryRef]]),
                              _ answers: JSONObject) throws {
        let now = JSCoreFixture.date(ms: try F.int(answers["now"]))
        let byURI = try F.object(answers["trackers"])
        #expect(byURI.count == data.trackers.count, "\(account): the fixture and the account hold different trackers")
        for tracker in data.trackers {
            let want = try F.object(byURI[tracker.uri])
            let name = "\(account) \(tracker.tracker.name)"
            let entries = data.entries[tracker.uri] ?? []
            m.checkLines([G.line(engine.deriveGoalStatus(tracker, entries: entries, now: now))], [try G.line(try F.list(want["status"])[...])],
                         "\(name) status")
            m.checkLines([G.line(engine.deriveGoalStatus(tracker, entries: nil, now: now))], [try G.line(try F.list(want["unloaded"])[...])],
                         "\(name) with entries not loaded")
        }
    }
}
