import Foundation
import Testing
@testable import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias G = JSGoalsFixture

/// utils/goalText.js (04 §2.10): the goal-words rows of 04 §5.14 (from
/// check-tracker-models), then every row of `js-goals-words.json`,
/// `js-goals-words-gb.json` and the words of `js-goals-accounts.json`, which
/// hold what the web's own functions answered.
@Suite struct GoalTextTests {
    private static let cal = JSCoreFixture.london
    private static let text = GoalText(cal: cal, locale: JSCoreFixture.enUS)
    /// `NOW`: Sunday 18 October 2026, 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)
    /// A deadline as the form writes one: local midnight of 31 October 2026.
    private static let deadline = ISOTime.string(cal.make(2026, 9, 31))

    /// The trackers of check-tracker-models' fixture, by record key.
    private static func models() throws -> [String: TrackerRef] {
        let fixture = try G.other("models-fixture")
        let account = try G.account(fixture["trackers"], fixture["entriesByTracker"])
        return Dictionary(uniqueKeysWithValues: account.trackers.map { ($0.rkey, $0) })
    }

    private static func goal(_ raw: JSONObject) -> Goal {
        Goal(raw: raw)
    }

    private static func tracker(_ substrate: String, _ value: JSONObject) -> TrackerRef {
        G.tracker(substrate, value)
    }

    // MARK: - 04 §5.14: goalLine

    @Test func goalLineWritesTheLocalDeadlineDay() {
        #expect(Self.deadline == "2026-10-31T00:00:00.000Z")
        #expect(Self.text.goalLine(Self.goal(["type": "reach", "targetValue": 5, "deadline": .string(Self.deadline)]), scale: 0)
            == "reach 5 by 2026-10-31")
        // In a zone ahead of Greenwich the instant is the day before in UTC, and the line still says the local day.
        let apia = JSCalendar(timeZone: TimeZone(identifier: "Pacific/Apia")!)
        let local = ISOTime.string(apia.make(2026, 9, 31))
        #expect(local == "2026-10-30T11:00:00.000Z")
        #expect(GoalText(cal: apia, locale: JSCoreFixture.enUS).goalLine(Self.goal(["type": "reach", "targetValue": 5, "deadline": .string(local)]))
            == "reach 5 by 2026-10-31")
    }

    @Test func goalLineForATimeGoal() throws {
        let reading = try #require(try Self.models()["reading"])
        #expect(Self.text.goalLine(reading.goal, scale: 0, substrate: .time) == "reach 30m sum")
        #expect(Self.text.goalLine(Self.goal(["type": "limit", "targetValue": 8100, "cadence": ["frequency": "daily"]]), scale: 0, substrate: .time)
            == "limit 2h 15m daily")
        // The durations the spec parser reads back (the bench round-trips these five).
        let want = [1800: "reach 30m sum per week", 3600: "reach 1h sum per week", 3960: "reach 1h 06m sum per week",
                    8100: "reach 2h 15m sum per week", 36000: "reach 10h sum per week"]
        for (secs, line) in want {
            let goal = Self.goal(["type": "reach", "targetValue": .int(secs), "aggregation": "sum", "period": "week", "scope": "current"])
            #expect(Self.text.goalLine(goal, scale: 0, substrate: .time) == line)
        }
    }

    @Test func goalLineInTheSpecGrammar() {
        let t = Self.text
        #expect(t.goalLine(nil) == "none")
        #expect(t.goalLine(Self.goal([:])) == "none")
        #expect(t.goalLine(Self.goal(["type": ""])) == "none")
        // A times sign, U+00D7.
        #expect(t.goalLine(Self.goal(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]]))
            == "streak weekly \u{D7}3 80%")
        #expect(t.goalLine(Self.goal(["type": "streak"])) == "streak daily")
        #expect(t.goalLine(Self.goal(["type": "reach", "targetValue": 200, "aggregation": "sum", "period": "week"]), scale: 1)
            == "reach 20 sum per week")
        #expect(t.goalLine(Self.goal(["type": "limit", "targetValue": 2, "cadence": ["frequency": "daily"]])) == "limit 2 daily")
        #expect(t.goalLine(Self.goal(["type": "range", "min": 70, "max": 90]), scale: 1) == "range 7-9")
        #expect(t.goalLine(Self.goal(["type": "reach", "basis": "field", "key": "weight", "targetValue": 1000, "direction": "decrease",
                                      "startValue": 1200, "period": "rolling", "rollingWindowDays": 3, "scope": "overall"]), scale: 1)
            == "reach field weight 100 down from 120 per 3d overall")
        #expect(t.goalLine(Self.goal(["type": "reach", "basis": "count", "targetValue": 10])) == "reach count 10")
        // Any other type is written as a reach.
        #expect(t.goalLine(Self.goal(["type": "weird", "targetValue": 3])) == "reach 3")
    }

    // MARK: - 04 §5.14: goalClause, specLine, runOut

    @Test func goalClauses() throws {
        let models = try Self.models()
        let t = Self.text
        #expect(t.goalClause(try #require(models["reading"])) == "goal 30m a day")
        #expect(t.goalClause(try #require(models["run"])) == "goal 20 km a week")
        var floss = try #require(models["floss"])
        floss.value["goal"] = ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]]
        #expect(t.goalClause(floss) == "goal 3 times a week")
        #expect(t.goalClause(try #require(models["coffee"])) == "goal under 2 a day")
        #expect(t.goalClause(try #require(models["sleep"])) == "goal 7 h to 9 h")
        // An open tracker has none.
        #expect(t.goalClause(try #require(models["mood"])) == nil)
    }

    @Test func goalClauseSpreadsASumOverItsPeriodOrItsCadence() {
        let t = Self.text
        func number(_ value: JSONObject) -> TrackerRef { Self.tracker("number", value) }
        #expect(t.goalClause(number(["unit": "km", "scale": 1, "goal": ["type": "reach", "aggregation": "sum", "targetValue": 4000]]))
            == "goal 400 km in all")
        #expect(t.goalClause(number(["goal": ["type": "reach", "aggregation": "mean", "targetValue": 4]])) == "goal 4 on average")
        #expect(t.goalClause(number(["goal": ["type": "streak", "cadence": ["frequency": "daily"]]])) == "goal every day")
        // No aggregation is a latest reading, which stands alone.
        #expect(t.goalClause(number(["unit": "kg", "scale": 1, "goal": ["type": "reach", "targetValue": 700]])) == "goal 70 kg")
        // A figure as short as it is true: no grouping from `toFixed`, and no trailing zeros.
        #expect(t.goalClause(number(["scale": 2, "goal": ["type": "reach", "targetValue": 12345]])) == "goal 123.45")
        #expect(t.goalClause(number(["scale": 2, "goal": ["type": "reach", "targetValue": 12300]])) == "goal 123")
    }

    @Test func specLines() throws {
        let models = try Self.models()
        let t = Self.text
        let reading: TrackerRef = try #require(models["reading"])
        let meals: TrackerRef = try #require(models["meals"])
        let run: TrackerRef = try #require(models["run"])
        #expect(t.specLine(reading, now: Self.now) == "Time \u{B7} a timer \u{B7} goal 30m a day")
        #expect(t.specLine(meals, now: Self.now) == "List \u{B7} pick a word \u{B7} Pasta, Curry, Soup and 2 more")
        #expect(t.specLine(run, goal: false, now: Self.now) == "Number \u{B7} an amount \u{B7} km")
        #expect(t.specLine(nil, now: Self.now) == "")
    }

    @Test func specLineOfEachKind() {
        let t = Self.text
        let kitchen = Self.tracker("project", ["targetDate": .string(ISOTime.string(Self.cal.make(2026, 10, 27, 9)))])
        #expect(Self.sameWords(t.specLine(kitchen, now: Self.now), "Project \u{B7} due Nov 27 \u{B7} 6 weeks left"))
        #expect(t.specLine(Self.tracker("number", ["inputMethod": "rating", "rating": ["min": 0, "max": 10]]), now: Self.now)
            == "Number \u{B7} a rating \u{B7} 0 to 10")
        #expect(t.specLine(Self.tracker("number", ["inputMethod": "rating"]), now: Self.now) == "Number \u{B7} a rating \u{B7} 1 to 5")
        #expect(t.specLine(Self.tracker("list", ["inputMethod": "choice", "vocabulary": ["Run", "Swim"]]), now: Self.now)
            == "List \u{B7} pick a word \u{B7} Run, Swim")
        // A record that is no tracker this app knows, and an input method it does not know.
        #expect(t.specLine(Self.tracker("hologram", ["inputMethod": "Slider"]), now: Self.now) == "Tracker \u{B7} slider")
        // `toLowerCase` writes a capital sigma that ends a word as the final form.
        #expect(t.specLine(Self.tracker("number", ["inputMethod": "\u{39F}\u{394}\u{39F}\u{3A3}"]), now: Self.now)
            == "Number \u{B7} \u{3BF}\u{3B4}\u{3BF}\u{3C2}")
    }

    @Test func runOutOfNothingAndOfADate() {
        let t = Self.text
        #expect(t.runOut("", now: Self.now) == "")
        #expect(t.runOut("x", now: Self.now) == "")
        #expect(t.runOut(nil, now: Self.now) == "")
        func at(_ m0: Int, _ d: Int, _ h: Int) -> String { ISOTime.string(Self.cal.make(2026, m0, d, h)) }
        #expect(t.runOut(at(9, 31, 9), now: Self.now) == "13 days left")
        #expect(t.runOut(at(10, 27, 9), now: Self.now) == "6 weeks left")
        #expect(t.runOut(at(9, 14, 9), now: Self.now) == "4 days over")
        #expect(t.runOut(at(9, 19, 9), now: Self.now) == "1 day left")
        #expect(t.runOut(at(9, 17, 21), now: Self.now) == "1 day over")
        #expect(t.runOut(ISOTime.string(Self.now), now: Self.now) == "due today")
        // A date with no offset is local time: this is the same moment as `now`.
        #expect(t.runOut("2026-10-18T20:20", now: Self.now) == "due today")
    }

    // MARK: - 04 §5.14: goalWords, paceWords

    @Test func goalWordsVectors() throws {
        let models = try Self.models()
        let t = Self.text
        let run = try #require(models["run"])
        let floss = try #require(models["floss"])
        let reading = try #require(models["reading"])
        // The JS `null`: no goal, written bare or held in a variable. A goal left out reads the tracker's own.
        #expect(t.goalWords(run, goal: nil) == "No goal, just a record")
        let none: Goal? = nil
        #expect(t.goalWords(run, goal: none) == "No goal, just a record")
        #expect(t.goalWords(run) == "Reach 20 km \u{B7} in total")
        #expect(t.goalWords(run, goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 200]))
            == "Reach 20 km \u{B7} in total \u{B7} every week")
        #expect(t.goalWords(floss, goal: Self.goal(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]]))
            == "Streak \u{B7} 3 times a week \u{B7} 80% forgiving")
        #expect(t.goalWords(reading, goal: Self.goal(["type": "limit", "targetValue": 7200, "cadence": ["frequency": "daily"]]))
            == "Under 2h a day")
        let dated = t.goalWords(run, goal: Self.goal(["type": "reach", "aggregation": "latest", "targetValue": 650, "direction": "decrease",
                                                      "deadline": .string(Self.deadline)]))
        #expect(Self.sameWords(dated, "Down to 65 km \u{B7} latest \u{B7} by Oct 31"), "\(dated)")
        #expect(t.paceWords(run, goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 200]))
            == "2.9 km a day")
    }

    /// The bench's `wordCases`: no phrase holds an em dash (spec §7).
    @Test func goalWordsHaveNoEmDash() throws {
        let models = try Self.models()
        // nil: the tracker's own goal. `.some(nil)`: the JS `null`, no goal.
        let own: Goal?? = nil
        let cases: [(String, Goal??)] = [
            ("run", own), ("run", .some(nil)),
            ("run", Self.goal(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 200])),
            ("run", Self.goal(["type": "reach", "aggregation": "latest", "targetValue": 650, "direction": "decrease", "deadline": .string(Self.deadline)])),
            ("water", own), ("floss", own),
            ("floss", Self.goal(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]])),
            ("sleep", own), ("coffee", own), ("reading", own),
            ("reading", Self.goal(["type": "limit", "targetValue": 7200, "cadence": ["frequency": "daily"]])),
            ("strength", Self.goal(["type": "reach", "basis": "field", "key": "weight", "targetValue": 1000])),
            ("garden", Self.goal(["type": "reach", "basis": "count", "targetValue": 10, "period": "month"])),
        ]
        for (name, goal) in cases {
            let tracker = try #require(models[name])
            let words = goal.map { Self.text.goalWords(tracker, goal: $0) } ?? Self.text.goalWords(tracker)
            #expect(!words.isEmpty)
            #expect(!words.contains("\u{2014}"), "\(name): \(words)")
        }
        #expect(Self.text.goalWords(try #require(models["strength"]), goal: Self.goal(["type": "reach", "basis": "field", "key": "weight", "targetValue": 1000]))
            == "Reach 100 kg")
        #expect(Self.text.goalWords(try #require(models["garden"]), goal: Self.goal(["type": "reach", "basis": "count", "targetValue": 10, "period": "month"]))
            == "Reach 10 items \u{B7} every month")
    }

    @Test func goalWordsOfEachKind() {
        let t = Self.text
        #expect(t.goalWords(Self.tracker("number", ["unit": "h", "scale": 1, "goal": ["type": "range", "min": 70, "max": 90]]))
            == "Between 7 h and 9 h")
        #expect(t.goalWords(Self.tracker("time", ["goal": ["type": "range", "min": 25200, "max": 32400]])) == "Between 7h and 9h")
        #expect(t.goalWords(Self.tracker("number", ["goal": ["type": "limit", "targetValue": 2, "cadence": ["frequency": "daily"]]]))
            == "Under 2 a day")
        #expect(t.goalWords(Self.tracker("number", ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]])) == "Streak \u{B7} every day")
        // A grouped number, in the locale's own way.
        let run = Self.tracker("number", ["unit": "km", "scale": 1])
        let far = Self.goal(["type": "reach", "aggregation": "sum", "targetValue": 12_345_678])
        #expect(t.goalWords(run, goal: far) == "Reach 1,234,567.8 km \u{B7} in total")
        #expect(GoalText(cal: Self.cal, locale: Locale(identifier: "de_DE")).goalWords(run, goal: far) == "Reach 1.234.567,8 km \u{B7} in total")
    }

    @Test func paceWordsOfEachKind() {
        let t = Self.text
        let run = Self.tracker("number", ["unit": "km", "scale": 1])
        #expect(t.paceWords(run, goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "month", "targetValue": 1000])) == "3.3 km a day")
        // A daily period, a duration, another aggregation and no goal have none.
        #expect(t.paceWords(run, goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "day", "targetValue": 1000])) == "")
        #expect(t.paceWords(Self.tracker("time", [:]), goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 36000])) == "")
        #expect(t.paceWords(run, goal: Self.goal(["type": "reach", "aggregation": "mean", "period": "week", "targetValue": 1000])) == "")
        #expect(t.paceWords(run, goal: nil) == "")
        #expect(t.paceWords(Self.tracker("list", [:]), goal: Self.goal(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 14]))
            == "2 items a day")
    }

    @Test func readTargets() {
        let fmt: (Double) -> String = { "<\(jsNumberString($0))>" }
        #expect(GoalText.readTarget(fmt, unit: "km", value: 8) == "<8> km")
        #expect(GoalText.readTarget(fmt, unit: "", value: 8) == "<8>")
        #expect(GoalText.readTarget(fmt, unit: "km", value: nil) == "")
        #expect(GoalText.readTarget(fmt, unit: "km", value: 0) == "<0> km")
    }

    // MARK: - Where the port differs from the JS, on purpose

    /// 00 I-28: `fmtShort` strips trailing zeros from a `toFixed` figure
    /// only. The JS also strips them from a number grouped with full stops
    /// (de-DE: `1.000` reads `1`).
    @Test func fmtShortLeavesAGroupedNumberWhole() {
        let german = Locale(identifier: "de_DE")
        #expect(GoalText.fmtShort(1000, digits: nil, locale: german) == "1.000")
        #expect(GoalText.fmtShort(1000, digits: nil, locale: JSCoreFixture.enUS) == "1,000")
        #expect(GoalText(cal: Self.cal, locale: german).goalClause(Self.tracker("number", ["goal": ["type": "reach", "targetValue": 20000]]))
            == "goal 20.000")
        // `toFixed` writes a full stop in every locale, and its zeros go.
        #expect(GoalText.fmtShort(20, digits: 1, locale: german) == "20")
        #expect(GoalText.fmtShort(20.5, digits: 2, locale: german) == "20.5")
        #expect(GoalText.fmtShort(1234.5, digits: 3, locale: JSCoreFixture.enUS) == "1234.5")
        #expect(GoalText.fmtShort(100, digits: 2, locale: JSCoreFixture.enUS) == "100")
        #expect(GoalText.fmtShort(0, digits: 3, locale: JSCoreFixture.enUS) == "0")
        #expect(GoalText.fmtShort(.nan, digits: 1, locale: JSCoreFixture.enUS) == "")
        #expect(GoalText.fmtShort(.infinity, digits: nil, locale: JSCoreFixture.enUS) == "")
    }

    @Test func whatTheJSThrowsOnOrFindsOnObjectPrototype() {
        let t = Self.text
        // A word that names a member of Object.prototype is in no table (the JS prints that member).
        #expect(t.specLine(Self.tracker("number", ["inputMethod": "constructor"]), now: Self.now) == "Number \u{B7} constructor")
        #expect(t.goalClause(Self.tracker("number", ["goal": ["type": "streak", "cadence": ["frequency": "toString"]]])) == "goal every day")
        // A vocabulary that is not a list (the JS throws) is passed over.
        #expect(t.specLine(Self.tracker("list", ["inputMethod": "choice", "vocabulary": "Run"]), now: Self.now) == "List \u{B7} pick a word")
        // A deadline that is not a string is no date: its text is printed.
        #expect(t.goalLine(Self.goal(["type": "reach", "targetValue": 5, "deadline": 20261031])) == "reach 5 by 20261031")
        #expect(t.goalWords(Self.tracker("number", [:]), goal: Self.goal(["type": "reach", "targetValue": 5, "deadline": true])) == "Reach 5 \u{B7} by true")
    }

    @Test func theScaleAndUnitAGoalReads() {
        let strength = Self.tracker("dataset", ["scale": 3, "unit": "x", "fields": [["key": "weight", "unit": "kg", "scale": 1], ["key": "reps"]]])
        let v = strength.tracker
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "field", "key": "weight"])) == 1)
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "field", "key": "gone"])) == 0)
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "count"])) == 0)
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "rollup", "key": "volume"])) == 0)
        // No basis, or a field with no key: the tracker's own.
        #expect(GoalText.goalScaleOf(v, Self.goal(["basis": "field"])) == 3)
        #expect(GoalText.goalScaleOf(v, nil) == 3)
        #expect(GoalText.goalUnit(strength, Self.goal(["basis": "field", "key": "weight"])) == "kg")
        #expect(GoalText.goalUnit(strength, Self.goal(["basis": "field", "key": "reps"])) == "")
        #expect(GoalText.goalUnit(strength, Self.goal(["basis": "field", "key": "gone"])) == "")
        #expect(GoalText.goalUnit(strength, Self.goal(["basis": "rollup", "key": "volume"])) == "")
        #expect(GoalText.goalUnit(strength, Self.goal(["basis": "count"])) == "rows")
        #expect(GoalText.goalUnit(strength, nil) == "rows")
        #expect(GoalText.goalUnit(Self.tracker("time", ["unit": "x"]), nil) == "")
        #expect(GoalText.goalUnit(Self.tracker("list", [:]), nil) == "items")
        #expect(GoalText.goalUnit(Self.tracker("game", [:]), nil) == "games")
        #expect(GoalText.goalUnit(Self.tracker("number", ["unit": "km"]), nil) == "km")
        #expect(GoalText.goalUnit(Self.tracker("project", [:]), nil) == "")
    }

    // MARK: - The web's own answers

    /// A row's words against the JS's, part by part (the parts of a line
    /// are joined by ` · `). Each part is the same text, code unit for code
    /// unit, except the words of a date (`due …`, `by …`), which are
    /// compared loosely: ICU versions differ in punctuation and spacing
    /// there (04 §2.0.3), and nowhere else on the line. So an amount on the
    /// same line still has to have the JS's decimal point and grouping.
    private static func sameWords(_ got: String?, _ want: String?) -> Bool {
        switch (got, want) {
        case (nil, nil): return true
        case let (got?, want?):
            if got.utf8.elementsEqual(want.utf8) { return true }
            let gotParts = parts(got)
            let wantParts = parts(want)
            guard gotParts.count == wantParts.count else { return false }
            return zip(gotParts, wantParts).allSatisfy { got, want in
                if got.elementsEqual(want) { return true }
                guard starts(want, with: "due ") || starts(want, with: "by ") else { return false }
                return JSCoreFixture.loose(text(got)) == JSCoreFixture.loose(text(want))
            }
        default: return false
        }
    }

    /// A line cut at each ` · ` (a space, U+00B7, a space), by code point.
    private static func parts(_ line: String) -> [[Unicode.Scalar]] {
        let separator: [Unicode.Scalar] = [" ", "\u{B7}", " "]
        var out: [[Unicode.Scalar]] = [[]]
        let scalars = Array(line.unicodeScalars)
        var index = 0
        while index < scalars.count {
            if scalars[index...].starts(with: separator) {
                out.append([])
                index += separator.count
            } else {
                out[out.count - 1].append(scalars[index])
                index += 1
            }
        }
        return out
    }

    private static func starts(_ part: [Unicode.Scalar], with prefix: String) -> Bool {
        part.starts(with: prefix.unicodeScalars)
    }

    private static func text(_ part: [Unicode.Scalar]) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: part)
        return String(view)
    }

    /// The comparison the fixture rows are held to is loose only where a
    /// date is worded: a wrong decimal point or grouping beside it fails.
    @Test func wordsAreComparedLooselyOnlyInTheWordsOfADate() {
        let dot = " \u{B7} "
        // The same line, and the punctuation and spaces ICU versions differ in.
        #expect(Self.sameWords("Reach 6.5 km\(dot)latest\(dot)by Oct 31", "Reach 6.5 km\(dot)latest\(dot)by Oct 31"))
        #expect(Self.sameWords("Reach 6.5 km\(dot)latest\(dot)by Oct. 31", "Reach 6.5 km\(dot)latest\(dot)by Oct 31"))
        #expect(Self.sameWords("Project\(dot)due Nov\u{A0}27\(dot)6 weeks left", "Project\(dot)due Nov 27\(dot)6 weeks left"))
        #expect(Self.sameWords(nil, nil))
        // An amount is never loosened, on a line with a date or without.
        #expect(!Self.sameWords("Reach 65 km\(dot)latest\(dot)by Oct 31", "Reach 6.5 km\(dot)latest\(dot)by Oct 31"))
        #expect(!Self.sameWords("Reach 1.234,5 km\(dot)in total\(dot)by Oct 31", "Reach 1,234.5 km\(dot)in total\(dot)by Oct 31"))
        #expect(!Self.sameWords("Project\(dot)due Nov 27\(dot)6 weeks left\(dot)goal 2,5 km a week",
                                "Project\(dot)due Nov 27\(dot)6 weeks left\(dot)goal 2.5 km a week"))
        #expect(!Self.sameWords("Reach 65 km\(dot)in total", "Reach 6.5 km\(dot)in total"))
        // Another date, a part more or fewer, and words against none.
        #expect(!Self.sameWords("Reach 5\(dot)by Oct 30", "Reach 5\(dot)by Oct 31"))
        #expect(!Self.sameWords("Reach 5", "Reach 5\(dot)by Oct 31"))
        #expect(!Self.sameWords("Reach 5\(dot)by Oct 31\(dot)x", "Reach 5\(dot)by Oct 31"))
        #expect(!Self.sameWords(nil, "") && !Self.sameWords("", nil))
        // A part that only holds `by ` further in is not the words of a date.
        #expect(!Self.sameWords("Stand by 1.5", "Stand by 15"))
    }

    private static func checkWords(_ m: inout Mismatches, _ got: String?, _ want: JSONValue?, _ row: @autoclosure () -> String) {
        let wanted = want?.stringValue
        m.check(sameWords(got, wanted) ? wanted : got, wanted, row())
    }

    private static func words(_ name: String, locale: Locale, whole: Bool) throws -> Mismatches {
        let fixture = try G.load(name)
        let t = GoalText(cal: cal, locale: locale)
        var m = Mismatches()

        for (index, row) in try F.rows(fixture["trackers"]).enumerated() {
            let tracker = G.tracker(try F.string(row["s"]), try F.object(row["v"]))
            let at = JSCoreFixture.date(ms: try F.int(row["now"]))
            let own = tracker.tracker.goal
            let name = "trackers[\(index)] \(tracker.value)"
            checkWords(&m, t.goalClause(tracker), row["clause"], "\(name) goalClause")
            checkWords(&m, t.specLine(tracker, now: at), row["spec"], "\(name) specLine")
            checkWords(&m, t.specLine(tracker, goal: false, now: at), row["bare"], "\(name) specLine without the goal")
            checkWords(&m, t.goalWords(tracker), row["words"], "\(name) goalWords")
            checkWords(&m, t.paceWords(tracker, goal: own), row["pace"], "\(name) paceWords")
            m.check(GoalText.goalScaleOf(tracker.tracker, own), try F.int(row["scaleOf"]), "\(name) goalScaleOf")
            m.checkText(GoalText.goalUnit(tracker, own), try F.string(row["unit"]), "\(name) the unit of goalMeasure")
        }
        for (index, row) in try F.rows(fixture["given"]).enumerated() {
            let tracker = G.tracker(try F.string(row["s"]), try F.object(row["v"]))
            let goal = row["g"]?.objectValue.map(Goal.init(raw:))
            let name = "given[\(index)] \(String(describing: row["g"])) on \(tracker.value)"
            checkWords(&m, t.goalWords(tracker, goal: goal), row["words"], "\(name) goalWords")
            checkWords(&m, t.paceWords(tracker, goal: goal), row["pace"], "\(name) paceWords")
            m.check(GoalText.goalScaleOf(tracker.tracker, goal), try F.int(row["scaleOf"]), "\(name) goalScaleOf")
            m.checkText(GoalText.goalUnit(tracker, goal), try F.string(row["unit"]), "\(name) the unit of goalMeasure")
        }
        guard whole else { return m }

        for (index, row) in try F.rows(fixture["lines"]).enumerated() {
            let goal = row["g"]?.objectValue.map(Goal.init(raw:))
            let line = t.goalLine(goal, scale: try F.int(row["scale"]), substrate: try F.bool(row["time"]) ? .time : nil)
            m.checkText(line, try F.string(row["line"]), "lines[\(index)] \(String(describing: row["g"]))")
        }
        for (index, row) in try F.lists(fixture["runOut"]).enumerated() {
            let got = t.runOut(row[0].stringValue, now: JSCoreFixture.date(ms: try F.int(row[1])))
            m.checkText(got, try F.string(row[2]), "runOut[\(index)] \(String(describing: row[0]))")
        }
        let inputWords = try F.object(fixture["inputWords"]).compactMapValues(\.stringValue)
        m.check(GoalText.inputWords, inputWords, "INPUT_WORDS")
        let fmt: (Double) -> String = { "<\(jsNumberString($0))>" }
        let read = [GoalText.readTarget(fmt, unit: "km", value: 8), GoalText.readTarget(fmt, unit: "", value: 8),
                    GoalText.readTarget(fmt, unit: "km", value: nil), GoalText.readTarget(fmt, unit: "km", value: 0)]
        m.check(read, try F.list(fixture["readTarget"]).compactMap(\.stringValue), "readTarget")
        return m
    }

    @Test func everyRowOfTheWordsFixture() throws {
        let m = try Self.words("js-goals-words", locale: JSCoreFixture.enUS, whole: true)
        m.report("goalText.js in en-US")
        G.note("goalText.js in en-US", m)
        #expect(m.checked > 1500, "the words fixture has lost rows (\(m.checked) checked)")
    }

    @Test func theWordsOfADateAndAGroupedNumberInBritishEnglish() throws {
        let m = try Self.words("js-goals-words-gb", locale: Locale(identifier: "en_GB"), whole: false)
        m.report("goalText.js in en-GB")
        G.note("goalText.js in en-GB", m)
        #expect(m.checked > 150, "the en-GB words fixture has lost rows (\(m.checked) checked)")
    }

    @Test func twoWholeAccounts() throws {
        let answers = try G.load("js-goals-accounts")
        var m = Mismatches()
        let models = try G.other("models-fixture")
        try Self.check(&m, "models", try G.account(models["trackers"], models["entriesByTracker"]).trackers, try F.object(answers["models"]))
        let preview = try F.object(try G.other("preview-london-2026-10-18T2020")["variants"])
        for (variant, answer) in try F.object(answers["preview"]) {
            let snapshot = try F.object(preview[variant]?.objectValue?["snapshot"])
            try Self.check(&m, "preview \(variant)", try G.account(snapshot["trackers"], snapshot["entriesByTracker"]).trackers, try F.object(answer))
        }
        m.report("goalText.js over whole accounts")
        #expect(m.checked > 250, "the accounts fixture has lost rows (\(m.checked) checked)")
    }

    private static func check(_ m: inout Mismatches, _ account: String, _ trackers: [TrackerRef], _ answers: JSONObject) throws {
        let now = JSCoreFixture.date(ms: try F.int(answers["now"]))
        let byURI = try F.object(answers["trackers"])
        for tracker in trackers {
            let want = try F.object(byURI[tracker.uri])
            let name = "\(account) \(tracker.tracker.name)"
            let own = tracker.tracker.goal
            let scale = GoalText.goalScaleOf(tracker.tracker, own)
            checkWords(&m, text.goalClause(tracker), want["clause"], "\(name) goalClause")
            checkWords(&m, text.specLine(tracker, now: now), want["spec"], "\(name) specLine")
            checkWords(&m, text.specLine(tracker, goal: false, now: now), want["bare"], "\(name) specLine without the goal")
            checkWords(&m, text.goalWords(tracker), want["words"], "\(name) goalWords")
            checkWords(&m, text.paceWords(tracker, goal: own), want["pace"], "\(name) paceWords")
            m.checkText(text.goalLine(own, scale: scale, substrate: tracker.substrate), try F.string(want["line"]), "\(name) goalLine")
            m.check(scale, try F.int(want["scaleOf"]), "\(name) goalScaleOf")
            m.checkText(GoalText.goalUnit(tracker, own), try F.string(want["unit"]), "\(name) the unit of goalMeasure")
        }
    }
}
