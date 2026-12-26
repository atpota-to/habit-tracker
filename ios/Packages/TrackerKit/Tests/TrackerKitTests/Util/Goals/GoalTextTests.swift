// GoalText: `src/utils/goalText.js` (+ trackerSettings' `goalScaleOf` and
// `goalMeasure(...).unit`; docs/ios/port/04-utils-core.md §1.8, §2.10,
// §3.5; vectors §5.14, from check-tracker-models.mjs, check-goal-pace.mjs
// and the spec's scratch runs). Europe/London, en_US, the owner's viewer
// (metric unless a row says imperial). Every expected value is the bench's
// own or Node 22's from the web modules (TZ=Europe/London, the real clock
// pinned to the row's `now`); the rows past §5.14's come from K2.2f's
// scratch `pins.mjs` and its differential run.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GoalTextTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let en = Locale(identifier: "en_US")
    static let metric = UnitsViewer(system: .metric, did: "did:plc:me")
    static let imperial = UnitsViewer(system: .imperial, did: "did:plc:me")
    static let words = DateWords(locale: en, cal: london)
    static let dates = Dates(cal: london, words: words)

    static func text(_ viewer: UnitsViewer = metric) -> GoalText {
        GoalText(cal: london, locale: en, words: words, viewer: viewer)
    }

    static let gt = text()

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: london)! }

    /// Thursday 17 December 2026, noon in London (P9.2's `NOW`).
    static let NOW = at("2026-12-17T12:00:00Z")
    /// check-tracker-models' `NOW2`: `new Date(2026, 8, 19, 14, 32)` in London.
    static let NOW2 = at("2026-09-19T13:32:00Z")

    /// `dateToIso(day)`: the day's local midnight.
    static func iso(_ day: String) -> JSONValue { .string(dates.dateToIso(day)!) }
    /// `dayStamp(day)`: the day's noon UTC.
    static func stamp(_ day: String) -> JSONValue { .string(Dates.dayStamp(day)!) }

    static func record(_ substrate: String, _ value: JSONObject, did: String = "did:plc:me",
                       collection: String? = nil) -> TrackerRef {
        TrackerRef(uri: "at://\(did)/\(collection ?? "to.atpota.tracker.\(substrate)")/x", rkey: "x",
                   collection: collection ?? "to.atpota.tracker.\(substrate)", value: value)
    }

    static func goal(_ raw: JSONObject) -> Goal { Goal(raw: raw) }

    // MARK: check-tracker-models' fixture (§5.14)

    /// `tracker(substrate, rkey, value)`: public, made 21 June 2026.
    static func fixture(_ substrate: String, _ value: JSONObject) -> TrackerRef {
        record(substrate, ["visibility": "public", "createdAt": "2026-06-21T08:00:00.000Z"].merging(value) { $1 },
               did: "did:plc:test")
    }

    static let run = fixture("number", [
        "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                 "cadence": ["frequency": "weekly"]],
    ])
    static let floss = fixture("number", [
        "name": "Floss", "inputMethod": "toggle", "scale": 0,
        "goal": ["type": "streak", "basis": "count", "cadence": ["frequency": "daily", "timesPerPeriod": 1]],
    ])
    static let coffee = fixture("number", [
        "name": "Coffee", "inputMethod": "counter", "scale": 0,
        "goal": ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]],
    ])
    static let sleep = fixture("number", [
        "name": "Sleep", "inputMethod": "value", "unit": "h", "scale": 1, "goal": ["type": "range", "min": 70, "max": 90],
    ])
    static let reading = fixture("time", [
        "name": "Reading", "inputMethod": "clock", "categories": ["Fiction", "Papers", "With kid"],
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 1800,
                 "cadence": ["frequency": "daily"]],
    ])
    static let meals = fixture("list", [
        "name": "Meals", "inputMethod": "choice", "vocabulary": ["Pasta", "Curry", "Soup", "Salad", "Stew"],
    ])

    // MARK: goalLine (§5.14)

    @Test func goalLineVectors() {
        let gt = Self.gt
        #expect(gt.goalLine(Self.goal(["type": "reach", "targetValue": 5, "deadline": Self.iso("2026-10-31")]), scale: 0)
            == "reach 5 by 2026-10-31")
        #expect(gt.goalLine(Self.reading.goal, scale: 0, substrate: .time) == "reach 30m sum")
        #expect(gt.goalLine(Self.goal(["type": "limit", "targetValue": 8100, "cadence": ["frequency": "daily"]]),
                            scale: 0, substrate: .time) == "limit 2h 15m daily")
    }

    @Test func goalLineGrammar() {
        let gt = Self.gt
        func line(_ g: JSONObject, _ scale: Int = 0, _ sub: Substrate? = nil) -> String {
            gt.goalLine(Self.goal(g), scale: scale, substrate: sub)
        }
        #expect(line(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]])
            == "streak weekly ×3 80%")
        #expect(line(["type": "streak"]) == "streak daily")
        #expect(line(["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week", "scope": "current"], 1)
            == "reach 20 sum per week")
        #expect(line(["type": "reach", "aggregation": "mean", "targetValue": 55, "period": "rolling", "rollingWindowDays": 14], 1)
            == "reach 5.5 mean per 14d")
        #expect(line(["type": "reach", "aggregation": "mean", "targetValue": 55, "period": "rolling", "rollingWindowDays": 0], 1)
            == "reach 5.5 mean per 7d")
        #expect(line(["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 800, "startValue": 955,
                      "scope": "overall"], 1) == "reach 80 latest down from 95.5 overall")
        // A field basis names its key, whitespace runs collapsed.
        #expect(line(["type": "reach", "basis": "field", "key": " a  b ", "targetValue": 1000], 1) == "reach field a b 100")
        #expect(line(["type": "limit", "basis": "count", "targetValue": 3, "cadence": ["frequency": "weekly"]])
            == "limit count 3 weekly")
        #expect(line(["type": "range", "min": 25200, "max": 32400], 0, .time) == "range 7h-9h")
        // A deadline stampDay can't read prints its first ten units; C-237's noon stamp its key.
        #expect(line(["type": "reach", "targetValue": 5, "deadline": "junk deadline!"]) == "reach 5 by junk deadl")
        #expect(line(["type": "reach", "targetValue": 5, "deadline": "2026-13-45T12:00:00Z"]) == "reach 5 by 2026-13-45")
        // A scale past 6 reads as 6.
        #expect(line(["type": "reach", "targetValue": 1, "aggregation": "sum"], 7) == "reach 0.000001 sum")
        #expect(gt.goalLine(nil) == "none")
        #expect(line(["type": ""]) == "none")
        #expect(line([:]) == "none")
    }

    // MARK: goalClause, specLine (§5.14)

    @Test func goalClauseVectors() {
        let gt = Self.gt
        let floss3 = Self.fixture("number", ["name": "Floss", "inputMethod": "toggle", "scale": 0,
                                             "goal": ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]]])
        #expect(gt.goalClause(Self.reading, now: Self.NOW2) == "goal 30m a day")
        #expect(gt.goalClause(Self.run, now: Self.NOW2) == "goal 20 km a week")
        #expect(gt.goalClause(floss3, now: Self.NOW2) == "goal 3 times a week")
        #expect(gt.goalClause(Self.coffee, now: Self.NOW2) == "goal under 2 a day")
        #expect(gt.goalClause(Self.sleep, now: Self.NOW2) == "goal 7 h to 9 h")
        #expect(gt.goalClause(Self.meals, now: Self.NOW2) == nil)
    }

    @Test func goalClauseOddShapes() {
        let gt = Self.gt
        func clause(_ sub: String, _ v: JSONObject) -> String? { gt.goalClause(Self.record(sub, v), now: Self.NOW) }
        // A string scale sets the places (`"1" > 0`) but divides by 1 (`fromStored` reads it as 0).
        #expect(clause("number", ["inputMethod": "value", "unit": "km", "scale": "1",
                                  "goal": ["type": "reach", "aggregation": "latest", "targetValue": 90]]) == "goal 90 km")
        #expect(clause("number", ["inputMethod": "value", "unit": "kg", "scale": 2,
                                  "goal": ["type": "reach", "aggregation": "latest", "targetValue": 7550]]) == "goal 75.5 kg")
        #expect(clause("number", ["inputMethod": "value", "scale": 1,
                                  "goal": ["type": "reach", "aggregation": "mean", "targetValue": 75]]) == "goal 7.5 on average")
        #expect(clause("time", ["inputMethod": "clock", "goal": ["type": "range", "min": 1800, "max": 3960]])
            == "goal 30m to 1h 06m")
        #expect(clause("number", ["inputMethod": "toggle", "goal": ["type": "streak", "cadence": ["frequency": "monthly"]]])
            == "goal every month")
        #expect(clause("number", ["inputMethod": "toggle", "goal": ["targetValue": 3]]) == nil)
        #expect(clause("dataset", ["inputMethod": "form", "entryMode": "workout", "sport": "ride", "fields": [],
                                   "goal": ["type": "reach", "basis": "count", "targetValue": 1]]) == "goal 1 ride in all")
    }

    @Test func specLineVectors() {
        let gt = Self.gt
        #expect(gt.specLine(Self.reading, now: Self.NOW2) == "Time · a timer · goal 30m a day")
        #expect(gt.specLine(Self.meals, now: Self.NOW2) == "List · pick a word · Pasta, Curry, Soup and 2 more")
        #expect(gt.specLine(Self.run, goal: false, now: Self.NOW2) == "Number · an amount · km")
        #expect(gt.specLine(nil, now: Self.NOW2) == "")
    }

    @Test func specLineByKind() {
        let gt = Self.gt
        func spec(_ sub: String, _ v: JSONObject) -> String { gt.specLine(Self.record(sub, v), now: Self.NOW) }
        #expect(spec("project", ["targetDate": "2027-01-28T12:00:00Z"]) == "Project · due Jan 28 · 6 weeks left")
        #expect(spec("project", ["targetDate": "junk"]) == "Project")
        #expect(spec("number", ["inputMethod": "rating", "rating": ["min": 0, "max": 10]]) == "Number · a rating · 0 to 10")
        #expect(spec("number", ["inputMethod": "rating", "rating": ["min": "x"]]) == "Number · a rating · 1 to 5")
        // An input the words table doesn't name prints lowercased.
        #expect(spec("number", ["inputMethod": "Weird", "unit": "u"]) == "Number · weird · u")
        #expect(spec("list", ["inputMethod": "choice", "vocabulary": ["", "Run", .null, 0, "Swim"]]) == "List · pick a word · Run, Swim")
        #expect(spec("dataset", ["inputMethod": "form", "fields": []]) == "Dataset · rows of fields")
        #expect(gt.specLine(Self.record("", ["inputMethod": "value"], collection: "x.y"), now: Self.NOW) == "Tracker · an amount")
    }

    // MARK: runOut (§5.14)

    @Test func runOutVectors() {
        #expect(GoalText.runOut("", now: Self.NOW2, cal: Self.london) == "")
        #expect(GoalText.runOut("x", now: Self.NOW2, cal: Self.london) == "")
        #expect(GoalText.runOut(nil, now: Self.NOW2, cal: Self.london) == "")
    }

    @Test func runOutCountsRawDays() {
        func left(_ s: String) -> String { GoalText.runOut(s, now: Self.NOW, cal: Self.london) }
        #expect(left("2027-01-28T12:00:00Z") == "6 weeks left")
        #expect(left("2026-12-30T12:00:00Z") == "13 days left")
        #expect(left("2026-12-31T12:00:00Z") == "2 weeks left")
        #expect(left("2026-12-18T12:00:00Z") == "1 day left")
        // Half a day either way rounds up (`Math.round`).
        #expect(left("2026-12-18T00:00:00Z") == "1 day left")
        #expect(left("2026-12-17T20:00:00Z") == "due today")
        #expect(left("2026-12-17T00:00:00Z") == "due today")
        #expect(left("2026-12-16T12:00:00Z") == "1 day over")
        #expect(left("2026-12-13T12:00:00Z") == "4 days over")
        // A date alone is UTC midnight, a date-time with no offset local, `24:00` the next midnight.
        #expect(left("2026-12-31") == "2 weeks left")
        #expect(left("2026-12-31T00:00") == "2 weeks left")
        #expect(left("2026-12-31T00:00:00+14:00") == "13 days left")
        #expect(left("2026-12-30T24:00:00Z") == "2 weeks left")
        // 04 §2.12.1: V8 reads its legacy form ("16 days over"); the record forms don't.
        #expect(left("2026-12-1") == "")
    }

    // MARK: goalWords, paceWords (§5.14)

    @Test func goalWordsVectors() {
        let gt = Self.gt
        let now = Self.NOW2
        #expect(gt.goalWords(Self.run, goal: .some(nil), now: now) == "No goal, just a record")
        #expect(gt.goalWords(Self.run, goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 200]),
                             now: now) == "Reach 20 km · in total · every week")
        #expect(gt.goalWords(Self.floss, goal: Self.goal(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3,
                                                                                       "rate": 80]]), now: now)
            == "Streak · 3 times a week · 80% forgiving")
        #expect(gt.goalWords(Self.reading, goal: Self.goal(["type": "limit", "targetValue": 7200, "cadence": ["frequency": "daily"]]),
                             now: now) == "Under 2h a day")
        // `now` pinned in 2026: the bench compares with the real clock's year (§5.14's note).
        #expect(gt.goalWords(Self.run, goal: Self.goal(["type": "reach", "aggregation": "latest", "targetValue": 650,
                                                        "direction": "decrease", "deadline": Self.iso("2026-10-31")]), now: now)
            == "Down to 65 km · latest · by Oct 31")
    }

    /// One of what a source counts reads singular, a unit typed by hand as typed.
    @Test func goalWordsOfOne() {
        let connected: JSONObject = ["name": "Posts", "inputMethod": "value", "unit": "posts", "scale": 0,
                                     "connection": ["collection": "app.bsky.feed.post", "metric": "count"]]
        func words(_ value: JSONObject, _ goal: JSONObject) -> String {
            Self.gt.goalWords(TrackerRef(uri: "at://did:plc:me/to.atpota.tracker.number/p", rkey: "p",
                                         collection: "to.atpota.tracker.number", value: value), goal: Self.goal(goal), now: Self.NOW2)
        }
        #expect(words(connected, ["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 1])
            == "Reach 1 post · in total · every week")
        #expect(words(connected, ["type": "range", "min": 1, "max": 1000]) == "Between 1 post and 1,000 posts")
        var typed = connected
        typed["connection"] = nil
        #expect(words(typed, ["type": "limit", "targetValue": 1]) == "Under 1 posts a day")
    }

    @Test func goalWordsOfTheTrackersOwnGoal() {
        let gt = Self.gt
        #expect(gt.goalWords(Self.run, goal: nil, now: Self.NOW2) == "Reach 20 km · in total")
        #expect(gt.goalWords(Self.floss, goal: nil, now: Self.NOW2) == "Streak · every day")
        #expect(gt.goalWords(Self.coffee, goal: nil, now: Self.NOW2) == "Under 2 a day")
        #expect(gt.goalWords(Self.sleep, goal: nil, now: Self.NOW2) == "Between 7 h and 9 h")
        #expect(gt.goalWords(Self.reading, goal: nil, now: Self.NOW2) == "Reach 30m · in total")
        #expect(gt.goalWords(Self.meals, goal: nil, now: Self.NOW2) == "No goal, just a record")
    }

    @Test func goalWordsOddShapes() {
        let gt = Self.gt
        func words(_ sub: String, _ v: JSONObject) -> String { gt.goalWords(Self.record(sub, v), goal: nil, now: Self.NOW) }
        #expect(words("time", ["inputMethod": "clock", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 36000,
                                                                "period": "week"]]) == "Reach 10h · in total · every week")
        #expect(words("time", ["inputMethod": "clock", "goal": ["type": "range", "min": 1800, "max": 3960]])
            == "Between 30m and 1h 06m")
        #expect(words("number", ["inputMethod": "toggle", "goal": ["type": "streak", "cadence": ["frequency": "monthly",
                                                                                              "timesPerPeriod": 2]]])
            == "Streak · 2 times a month")
        #expect(words("number", ["inputMethod": "value", "unit": "h", "scale": 1,
                                 "goal": ["type": "reach", "aggregation": "mean", "targetValue": 75, "period": "rolling"]])
            == "Reach 7.5 h · on average · over a rolling window")
        #expect(words("dataset", ["fields": [["key": "weight", "type": "number", "unit": "kg", "scale": 1]],
                                  "goal": ["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest",
                                           "targetValue": 1005]]) == "Reach 100.5 kg · latest")
        // A string scale is no scale to `fromStored`.
        #expect(words("number", ["inputMethod": "value", "unit": "km", "scale": "1",
                                 "goal": ["type": "reach", "aggregation": "latest", "targetValue": 90]]) == "Reach 90 km · latest")
    }

    @Test func paceWordsVectors() {
        let gt = Self.gt
        #expect(gt.paceWords(Self.run, goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 200]))
            == "2.9 km a day")
        #expect(gt.paceWords(Self.record("list", ["inputMethod": "note"]),
                             goal: Self.goal(["type": "reach", "aggregation": "sum", "basis": "count", "targetValue": 30,
                                              "period": "week"])) == "4.3 items a day")
        #expect(gt.paceWords(Self.record("number", ["inputMethod": "value", "unit": "km", "scale": 1]),
                             goal: Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 1000, "period": "month"]))
            == "3.3 km a day")
        // No per-day reading: a daily period, a time tracker, nothing above 0, a mean, a rolling window.
        let km = Self.record("number", ["unit": "km"])
        #expect(gt.paceWords(km, goal: Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "day"])) == "")
        #expect(gt.paceWords(Self.record("time", [:]),
                             goal: Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week"])) == "")
        #expect(gt.paceWords(km, goal: Self.goal(["type": "reach", "aggregation": "sum", "targetValue": -5, "period": "week"])) == "")
        #expect(gt.paceWords(km, goal: Self.goal(["type": "reach", "aggregation": "mean", "targetValue": 200, "period": "week"])) == "")
        #expect(gt.paceWords(Self.record("number", [:]),
                             goal: Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "rolling"])) == "")
        #expect(gt.paceWords(km, goal: nil) == "")
    }

    // MARK: Measured goals (§5.14, P8.1)

    /// 5.8's `mRun`: Run measured, distance in metres at scale 3.
    static let mRun = record("number", [
        "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 20_000_000,
                 "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]],
    ])
    /// The fixture's Run as free text (km at scale 1), the same goal.
    static let fRun = record("number", [
        "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                 "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]],
    ])

    @Test(arguments: [
        (GoalTextTests.metric, "goal 20 km a week", "Reach 20 km · in total · every week", "2.86 km a day", "Number · an amount · km"),
        (GoalTextTests.imperial, "goal 12.43 mi a week", "Reach 12.43 mi · in total · every week", "1.78 mi a day", "Number · an amount · mi"),
    ])
    func measuredGoalWords(viewer: UnitsViewer, clause: String, words: String, pace: String, spec: String) {
        let gt = Self.text(viewer)
        #expect(gt.goalClause(Self.mRun, now: Self.NOW) == clause)
        #expect(gt.goalWords(Self.mRun, goal: nil, now: Self.NOW) == words)
        #expect(gt.paceWords(Self.mRun, goal: Self.mRun.goal) == pace)
        #expect(gt.specLine(Self.mRun, goal: false, now: Self.NOW) == spec)
    }

    @Test func freeTextGoalOnImperialIsUntouched() {
        let gt = Self.text(Self.imperial)
        #expect(gt.goalClause(Self.fRun, now: Self.NOW) == "goal 20 km a week")
        #expect(gt.paceWords(Self.fRun, goal: Self.fRun.goal) == "2.9 km a day")
        #expect(gt.specLine(Self.fRun, goal: false, now: Self.NOW) == "Number · an amount · km")
    }

    /// Lifts: reps (scale 0), weight (mass, g at 1), pages (free text at 2);
    /// totals volume (mass) and reps2 (no dimension).
    static let lifts = record("dataset", [
        "inputMethod": "form",
        "fields": [["key": "reps", "type": "number", "scale": 0],
                   ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
                   ["key": "pages", "type": "number", "unit": "pages", "scale": 2]],
        "rollups": [["key": "volume", "expr": "reps * weight", "dimension": "mass", "unit": "g"],
                    ["key": "reps2", "expr": "reps * 2"]],
    ])

    @Test(arguments: [(GoalTextTests.metric, "km", "kg", "100.0 kg a day", "Reach 100 kg · latest"),
                      (GoalTextTests.imperial, "mi", "lb", "220.5 lb a day", "Reach 220.5 lb · latest")])
    func measuredUnitsAndPace(viewer: UnitsViewer, distance: String, mass: String, pace: String, words: String) {
        let gt = Self.text(viewer)
        func unit(_ t: TrackerRef, _ g: JSONObject?) -> String { GoalText.goalUnit(t, g.map(Self.goal), viewer: viewer) }
        // A count goal on a measured amount prints the reader's unit, as the JS's `goalMeasure` reads it.
        let countRun = Self.record("number", ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
                                              "goal": ["type": "reach", "basis": "count", "targetValue": 20]])
        #expect(unit(countRun, ["type": "reach", "basis": "count", "targetValue": 20]) == distance)
        #expect(gt.goalWords(countRun, goal: nil, now: Self.NOW) == "Reach 20 \(distance)")
        #expect(["weight", "pages", "reps", "gone"].map { unit(Self.lifts, ["basis": "field", "key": .string($0)]) }
            == [mass, "pages", "", ""])
        #expect(["volume", "reps2", "gone"].map { unit(Self.lifts, ["basis": "rollup", "key": .string($0)]) } == [mass, "", ""])
        #expect(unit(Self.lifts, ["basis": "count"]) == "rows")
        #expect(gt.paceWords(Self.lifts, goal: Self.goal(["type": "reach", "aggregation": "sum", "basis": "field", "key": "weight",
                                                         "targetValue": 7_000_000, "period": "week"])) == pace)
        #expect(gt.paceWords(Self.lifts, goal: Self.goal(["type": "reach", "aggregation": "sum", "basis": "rollup", "key": "reps2",
                                                         "targetValue": 700, "period": "week"])) == "100 a day")
        #expect(gt.paceWords(Self.lifts, goal: Self.goal(["type": "reach", "aggregation": "sum", "basis": "field", "key": "pages",
                                                         "targetValue": 36500, "period": "year"])) == "1 pages a day")
        #expect(gt.goalWords(Self.lifts, goal: Self.goal(["type": "reach", "basis": "field", "key": "weight",
                                                         "aggregation": "latest", "targetValue": 1_000_000]), now: Self.NOW)
            == words)
    }

    @Test func goalUnitByKind() {
        func unit(_ t: TrackerRef) -> String { GoalText.goalUnit(t, nil, viewer: Self.metric) }
        #expect(unit(Self.record("list", [:])) == "items")
        #expect(unit(Self.record("game", [:])) == "games")
        #expect(unit(Self.record("time", ["unit": "h"])) == "")
        #expect(unit(Self.record("number", ["unit": "cups"])) == "cups")
        #expect(unit(Self.record("number", [:])) == "")
    }

    @Test func goalScaleOfReadsTheGoalsFigure() {
        let v = Self.lifts.tracker
        func scale(_ value: JSONObject, _ g: JSONObject?) -> Int {
            GoalText.goalScaleOf(Self.record("number", value).tracker, g.map(Self.goal))
        }
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "field", "key": "pages"])) == 2)
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "field", "key": "gone"])) == 0)
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "rollup", "key": "volume"])) == 0)
        #expect(scale(["scale": 3], ["basis": "count"]) == 0)
        #expect(scale(["scale": 3], nil) == 3)
        // An empty key is the tracker's own figure.
        #expect(scale(["scale": 2], ["basis": "field", "key": ""]) == 2)
        #expect(scale([:], nil) == 0)
        // JS returns the raw `"1"`, which every reader's `fromStored` reads as 0; 9 reads as 6.
        #expect(scale(["scale": "1"], nil) == 0)
        #expect(scale(["scale": 9], nil) == 6)
    }

    @Test func readTargetPutsTheUnitAfter() {
        #expect(GoalText.readTarget({ jsToFixed($0, 1) }, unit: "km", value: 8) == "8.0 km")
        #expect(GoalText.readTarget({ jsNumberString($0) }, unit: "", value: 3) == "3")
        #expect(GoalText.readTarget({ jsNumberString($0) }, unit: "km", value: nil) == "")
        #expect(GoalText.readTarget({ jsNumberString($0) }, unit: "km", value: 0) == "0 km")
    }

    // MARK: P9.2: a goal's span (§5.14, check-goal-pace)

    /// 5.8's `numberTracker(goal, over)`: Books, a whole count of books.
    static func books(_ goal: JSONObject?, _ over: JSONObject = [:]) -> TrackerRef {
        var v: JSONObject = ["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0,
                             "createdAt": "2025-06-01T10:00:00Z"]
        if let goal { v["goal"] = .object(goal) }
        return record("number", v.merging(over) { $1 })
    }

    static func booksGoal(_ over: JSONObject = [:], drop: [String] = []) -> JSONObject {
        var g: JSONObject = [
            "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
            "deadline": iso("2026-12-31"), "startDate": iso("2026-01-01"),
            "checkpoints": [["value": 10, "date": iso("2026-06-30")], ["value": 20, "name": "Almost there"]],
        ]
        g.merge(over) { $1 }
        for k in drop { g[k] = nil }
        return g
    }

    static func journalOf(_ goal: JSONObject) -> TrackerRef {
        record("list", ["name": "Sketches", "inputMethod": "note", "createdAt": "2026-10-20T10:00:00Z", "goal": .object(goal)])
    }

    static let kg = books(["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 750,
                           "deadline": stamp("2026-12-31")], ["unit": "kg", "scale": 1])
    static let journalFromNov = journalOf(["type": "reach", "basis": "count", "targetValue": 30, "countFrom": "start",
                                           "startDate": stamp("2026-11-01"), "deadline": stamp("2026-12-31")])

    @Test func goalClauseOfAPlan() {
        let gt = Self.gt
        func clause(_ t: TrackerRef) -> String? { gt.goalClause(t, now: Self.NOW) }
        #expect(clause(Self.books(Self.booksGoal())) == "goal 24 books in all by Dec 31")
        #expect(clause(Self.books(Self.booksGoal(drop: ["deadline"]))) == "goal 24 books in all")
        #expect(clause(Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30, "deadline": Self.iso("2026-12-31")]))
            == "goal 30 notes in all by Dec 31")
        // A total per period says its period, never its date.
        #expect(clause(Self.books(["type": "reach", "aggregation": "sum", "targetValue": 20, "scope": "current", "period": "week",
                                   "deadline": Self.iso("2026-12-31")])) == "goal 20 books a week")
        #expect(clause(Self.kg) == "goal 75 kg by Dec 31")
    }

    @Test func goalClauseCountingFromItsStart() {
        let gt = Self.gt
        func clause(_ t: TrackerRef) -> String? { gt.goalClause(t, now: Self.NOW) }
        #expect(clause(Self.books(Self.booksGoal(["countFrom": "start"]))) == "goal 24 books from Jan 1 to Dec 31")
        #expect(clause(Self.books(Self.booksGoal(["countFrom": "start"], drop: ["deadline"]))) == "goal 24 books since Jan 1")
        #expect(clause(Self.journalFromNov) == "goal 30 notes from Nov 1 to Dec 31")
        #expect(clause(Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30, "countFrom": "start",
                                       "startDate": Self.stamp("2026-11-01")])) == "goal 30 notes since Nov 1")
        #expect(gt.specLine(Self.journalFromNov, now: Self.NOW) == "List · a line · goal 30 notes from Nov 1 to Dec 31")
    }

    @Test func goalWordsOfAPlan() {
        let gt = Self.gt
        func words(_ t: TrackerRef) -> String { gt.goalWords(t, goal: nil, now: Self.NOW) }
        #expect(words(Self.books(Self.booksGoal())) == "Reach 24 books · in total · by Dec 31")
        #expect(words(Self.books(Self.booksGoal(["countFrom": "start"]))) == "Reach 24 books · in total · from Jan 1 · by Dec 31")
        #expect(words(Self.journalFromNov) == "Reach 30 items · from Nov 1 · by Dec 31")
        #expect(words(Self.kg) == "Down to 75 kg · latest · by Dec 31")
    }

    @Test func goalSpanVectors() {
        let gt = Self.gt
        let t = Self.books(nil)
        func span(_ g: JSONObject, now: Date? = nil) -> String {
            gt.goalSpan(t, Self.goal(g), agg: "sum", now: now ?? Self.NOW)
        }
        #expect(span(Self.booksGoal()) == "by Dec 31")
        #expect(span(Self.booksGoal(["countFrom": "start"])) == "from Jan 1 to Dec 31")
        #expect(span(Self.booksGoal(["countFrom": "start"], drop: ["deadline"])) == "since Jan 1")
        #expect(span(Self.booksGoal(drop: ["deadline"])) == "")
        #expect(span(Self.booksGoal(), now: Self.at("2027-01-05T12:00:00Z")) == "by Dec 31, 2026")
        #expect(span(Self.booksGoal(["scope": "current", "period": "week"])) == "")
        #expect(gt.goalSpan(t, nil, agg: "sum", now: Self.NOW) == "")
        // Gregorian before 1582 too (Node).
        #expect(span(Self.booksGoal(["deadline": "0050-06-15T12:00:00.000Z"])) == "by Jun 15, 50")
        #expect(span(Self.booksGoal(["deadline": "1582-10-09T12:00:00.000Z"])) == "by Oct 9, 1582")
    }

    /// A stored day that is none has no words, and is left out.
    @Test func aDayThatIsNone() {
        let none: JSONValue = "2026-13-45T12:00:00.000Z", odd = Self.booksGoal(["countFrom": "start", "startDate": none])
        func span(_ g: JSONObject) -> String { Self.gt.goalSpan(Self.books(nil), Self.goal(g), agg: "sum", now: Self.NOW) }
        #expect(span(odd) == "by Dec 31" && span(odd.merging(["deadline": none]) { $1 }) == "")
        #expect(span(Self.booksGoal(["countFrom": "start", "deadline": none])) == "since Jan 1")
        #expect(Self.gt.goalWords(Self.books(nil), goal: Self.goal(odd), now: Self.NOW) == "Reach 24 books · in total · by Dec 31")
        #expect(Self.gt.goalWords(Self.books(nil), goal: Self.goal(Self.booksGoal(["deadline": none])), now: Self.NOW) == "Reach 24 books · in total")
    }

    @Test func goalSpanReadsHowTheGoalAddsUp() {
        let gt = Self.gt
        let latest = Self.goal(["type": "reach", "aggregation": "latest", "targetValue": 5, "countFrom": "start",
                                "startDate": "2026-01-01T12:00:00.000Z", "deadline": "2026-12-31T12:00:00.000Z"])
        // nil reads the goal's own aggregation: a latest reading counts no start.
        #expect(gt.goalSpan(Self.books(nil), latest, agg: nil, now: Self.NOW) == "by Dec 31")
        #expect(gt.goalSpan(Self.books(nil), latest, agg: "sum", now: Self.NOW) == "from Jan 1 to Dec 31")
        // No start date: the tracker's `createdAt`.
        let made = Self.books(nil, ["createdAt": "2026-03-04T10:00:00Z"])
        #expect(gt.goalSpan(made, Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 5, "countFrom": "start"]),
                            agg: "sum", now: Self.NOW) == "since Mar 4")
    }

    // MARK: P9.2: counts in the tracker's nouns (§5.14)

    @Test func countNounsByKind() {
        func nouns(_ sub: String, _ v: JSONObject = [:]) -> [String] {
            let n = GoalText.countNouns(Self.record(sub, v))
            return [n.one, n.many]
        }
        #expect(nouns("list", ["inputMethod": "note"]) == ["note", "notes"])
        #expect(nouns("game") == ["match", "matches"])
        #expect(nouns("list", ["inputMethod": "choice"]) == ["pick", "picks"])
        #expect(nouns("list", ["inputMethod": "composer"]) == ["entry", "entries"])
        #expect(nouns("dataset", ["fields": []]) == ["row", "rows"])
        #expect(nouns("dataset", ["entryMode": "workout", "sport": "run"]) == ["run", "runs"])
        #expect(nouns("number", ["inputMethod": "value"]) == ["entry", "entries"])
        #expect(["ride", "swim", "walk", "hike", "row"].map { nouns("dataset", ["entryMode": "workout", "sport": .string($0)]) }
            == [["ride", "rides"], ["swim", "swims"], ["walk", "walks"], ["hike", "hikes"], ["row", "rows"]])
        // A sport the app doesn't know is a workout.
        #expect(nouns("dataset", ["entryMode": "workout", "sport": "skate"]) == ["workout", "workouts"])
        let none = GoalText.countNouns(nil)
        #expect([none.one, none.many] == ["entry", "entries"])
    }

    @Test func countTextFloorsAndPrints() {
        let notes = Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30, "deadline": Self.stamp("2026-12-31")])
        let games = Self.record("game", ["name": "Darts", "inputMethod": "scorecard",
                                         "goal": ["type": "reach", "basis": "count", "targetValue": 30]])
        func count(_ n: Double?, _ t: TrackerRef) -> String { GoalText.countText(n, t, locale: Self.en) }
        #expect(count(24, notes) == "24 notes")
        #expect(count(1, games) == "1 match")
        #expect(count(2.7, notes) == "2 notes")
        #expect(count(-3, notes) == "0 notes")
        #expect(count(1234, notes) == "1,234 notes")
        #expect(count(.nan, notes) == "0 notes")
        #expect(count(nil, games) == "0 matches")
        #expect(count(1.999, Self.record("list", ["inputMethod": "choice"])) == "1 pick")
        #expect(count(1e21, Self.record("number", [:])) == "1,000,000,000,000,000,000,000 entries")
    }

    // MARK: K2.2f's verify: the differential run's pins (Node 22, London)

    /// JS `toLowerCase` lowers a capital sigma that ends a word to a final
    /// one; Swift's `lowercased()` doesn't, so `specLine` printed "σασ".
    @Test(arguments: [
        ("ΣΑΣ", "σας"), ("ΟΔΟΣ", "οδος"), ("Α\u{0301}Σ.", "α\u{0301}ς."), ("ΑΣΑ", "ασα"), ("Σ", "σ"),
        ("İX", "i\u{0307}x"), ("ΑΣ'Σ", "ασ'ς"), ("Σ1", "σ1"), ("AΣ b", "aς b"), ("ΑΣ\u{0301}", "ας\u{0301}"),
        ("ẞ", "ß"), ("ǅ", "ǆ"), ("Weird", "weird"),
    ])
    func jsLowerCaseMatchesJS(_ s: String, _ want: String) {
        // Compared scalar by scalar: `==` on String is canonical equivalence.
        #expect(Array(GoalText.jsLowerCase(s).unicodeScalars) == Array(want.unicodeScalars))
    }

    /// A link's or a record's text may be any length, and lower-casing reads
    /// each letter once: a million of them took 17 s when it didn't.
    @Test func lowerCasingALongText() {
        let start = ContinuousClock.now
        #expect(GoalText.jsLowerCase(String(repeating: "Σ", count: 1_000_000)).utf8.count == 2_000_000)
        #expect(ContinuousClock.now - start < .seconds(8))
    }

    @Test func specLineLowersAnUnknownInputAsJSDoes() {
        let gt = Self.gt
        let game = gt.specLine(Self.record("game", ["inputMethod": "ΣΑΣ"]), now: Self.NOW)
        #expect(Array(game.unicodeScalars) == Array("Game · σας".unicodeScalars))
        let dotted = gt.specLine(Self.record("number", ["inputMethod": "İX", "unit": "u"]), now: Self.NOW)
        #expect(Array(dotted.unicodeScalars) == Array("Number · i\u{0307}x · u".unicodeScalars))
    }

    /// C-179: a word table's prototype key reads as a key it doesn't have.
    /// The JS prints the function ("goal every function toString() {
    /// [native code] }"); Swift prints what an unknown key gives
    /// ("fortnightly", Node's answers).
    @Test(arguments: ["fortnightly", "toString", "constructor", "__proto__", "hasOwnProperty"])
    func wordTablesReadOwnKeysOnly(_ key: String) {
        let gt = Self.gt
        let k = JSONValue.string(key)
        let streak = Self.record("number", ["inputMethod": "toggle", "goal": ["type": "streak", "cadence": ["frequency": k]]])
        #expect(gt.goalClause(streak, now: Self.NOW) == "goal every day")
        let reach = Self.record("number", ["inputMethod": "value", "unit": "km", "scale": 0,
                                           "goal": ["type": "reach", "aggregation": "sum", "targetValue": 200,
                                                    "cadence": ["frequency": k]]])
        #expect(gt.goalClause(reach, now: Self.NOW) == "goal 200 km a day")
        #expect(gt.paceWords(reach, goal: reach.goal) == "")
        let agg = Self.record("number", ["inputMethod": "value", "unit": "km", "scale": 0,
                                         "goal": ["type": "reach", "aggregation": k, "targetValue": 200,
                                                  "cadence": ["frequency": "weekly"]]])
        #expect(gt.goalWords(agg, goal: nil, now: Self.NOW) == "Reach 200 km")
        // An input no table names prints lowercased, as "fortnightly" does.
        #expect(gt.specLine(Self.record("number", ["inputMethod": k]), goal: false, now: Self.NOW)
            == "Number · \(key.lowercased())")
    }

    /// A deadline on either side of London's clock changes reads its local day.
    @Test(arguments: [
        ("2026-10-24T23:00:00.000Z", "by Oct 25"), ("2026-10-25T00:00:00.000Z", "by Oct 25"),
        ("2027-03-28T00:00:00.000Z", "by Mar 28, 2027"), ("2027-03-27T23:30:00.000Z", "by Mar 27, 2027"),
        ("2026-03-29T00:30:00+01:00", "by Mar 28"), ("2027-03-28T12:00:00.000Z", "by Mar 28, 2027"),
    ])
    func goalSpanAcrossTheClockChanges(_ deadline: String, _ want: String) {
        let g: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 10, "deadline": .string(deadline)]
        let t = Self.record("number", ["inputMethod": "value", "createdAt": "2026-06-01T10:00:00Z", "goal": .object(g)])
        #expect(Self.gt.goalSpan(t, Self.goal(g), agg: nil, now: Self.NOW) == want)
    }

    @Test func goalSpanCountingFromAStartItCantRead() {
        func span(_ v: JSONObject) -> String {
            let t = Self.record("number", v)
            return Self.gt.goalSpan(t, t.goal, agg: nil, now: Self.NOW)
        }
        let goal: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 10, "countFrom": "start"]
        // No startDate: the day it was made, local (00:30 BST on 10 October).
        #expect(span(["inputMethod": "value", "createdAt": "2026-10-09T23:30:00Z", "goal": .object(goal)]) == "since Oct 10")
        #expect(span(["inputMethod": "value", "createdAt": "junk", "goal": .object(goal)]) == "")
        var bad = goal
        bad["startDate"] = "2026-13-45"
        #expect(span(["inputMethod": "value", "createdAt": "2026-10-09T10:00:00Z", "goal": .object(bad)]) == "since Oct 9")
        // 04 §2.12.1: V8 reads its legacy "2026-12-1" ("since Dec 1"); Swift
        // reads no day there and falls back to the day it was made.
        bad["startDate"] = "2026-12-1"
        #expect(span(["inputMethod": "value", "createdAt": "2026-10-09T10:00:00Z", "goal": .object(bad)]) == "since Oct 9")
    }

    @Test func aWorkoutsMovingTimeTakesNoSpan() {
        let g: JSONObject = ["type": "reach", "aggregation": "sum", "basis": "field", "key": "moving",
                             "targetValue": 36000, "deadline": "2027-01-31T12:00:00.000Z"]
        let v: JSONObject = ["entryMode": "workout", "sport": "run", "goal": .object(g),
                             "fields": [["key": "moving", "type": "duration", "unit": "s", "scale": 0]]]
        let workout = Self.record("dataset", v)
        #expect(Self.gt.goalSpan(workout, workout.goal, agg: nil, now: Self.NOW) == "")
        #expect(Self.gt.goalClause(workout, now: Self.NOW) == "goal 36,000 in all")
        // A collection the app doesn't know has no substrate, so it reads as
        // the JS's tracker with none: still a workout.
        let unknown = Self.record("", v, collection: "x.y.z")
        #expect(Self.gt.goalSpan(unknown, unknown.goal, agg: nil, now: Self.NOW) == "")
    }
}
