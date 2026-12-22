// GoalPace: `src/utils/goalPace.js` (docs/ios/port/04-utils-core.md §1.19,
// §2.21, §3.12; vectors §5.20, from check-goal-pace.mjs). Europe/London,
// en_US, a metric viewer. Every expected value is the bench's own or Node
// 22's from the web module (TZ=Europe/London); the rows marked Node come
// from K2.2e's differential run. The suite builds its own figure
// formatters (§5.20's `testFig`), so it waits on neither TrackerPage nor
// Readings.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GoalPaceTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let en = Locale(identifier: "en_US")
    static let viewer = UnitsViewer(system: .metric, did: "did:plc:me")
    static let dates = Dates(cal: london, words: DateWords(locale: en, cal: london))

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: london)! }

    /// Thursday 17 December 2026, noon in London.
    static let NOW = at("2026-12-17T12:00:00Z")
    static let LATER = at("2027-01-05T12:00:00Z")
    static let JAN3 = at("2027-01-03T12:00:00Z")
    static let SEP = at("2026-09-15T12:00:00Z")

    /// `dateToIso(day)`: the day's local midnight.
    static func iso(_ day: String) -> JSONValue { .string(dates.dateToIso(day)!) }
    /// `dayStamp(day)`: the day's noon UTC.
    static func stamp(_ day: String) -> JSONValue { .string(Dates.dayStamp(day)!) }

    static func record(_ substrate: String, _ value: JSONObject, rkey: String = "t1") -> TrackerRef {
        TrackerRef(uri: "at://did:plc:me/to.atpota.tracker.\(substrate)/\(rkey)", rkey: rkey,
                   collection: "to.atpota.tracker.\(substrate)", value: value)
    }

    /// `numberTracker(goal, over)`: Books, a whole count of books.
    static func books(_ goal: JSONObject?, _ over: JSONObject = [:]) -> TrackerRef {
        var v: JSONObject = ["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0,
                             "createdAt": "2025-06-01T10:00:00Z"]
        if let goal { v["goal"] = .object(goal) }
        return record("number", v.merging(over) { $1 })
    }

    static func day(_ date: String, _ value: Double) -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(date)", rkey: "e", collection: "to.atpota.tracker.entry",
                 value: ["date": .string(date), "value": JSONValue.safeInt(value).map(JSONValue.int) ?? .double(value)])
    }

    /// 3 before the plan's start, then 2 a month to August and 1 a month after: 23 by 10 Dec.
    static let BOOK_DAYS: [EntryRef] = [day("2025-09-01", 3)]
        + (1 ... 12).map { m in day("2026-\(m < 10 ? "0" : "")\(m)-10", m <= 8 ? 2 : 1) }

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

    static let T = books(booksGoal())

    static func weight(_ goal: JSONObject) -> TrackerRef {
        books(goal, ["name": "Weight", "unit": "kg", "scale": 1])
    }

    static let weightGoal: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "decrease",
                                         "targetValue": 750, "deadline": iso("2026-12-31"),
                                         "startDate": iso("2026-10-01")]
    static let READS = [day("2026-09-28", 820), day("2026-10-15", 800), day("2026-11-15", 790), day("2026-12-15", 780)]

    static func journalOf(_ goal: JSONObject) -> TrackerRef {
        record("list", ["name": "Sketches", "inputMethod": "note", "createdAt": "2026-10-20T10:00:00Z",
                        "goal": .object(goal)], rkey: "j")
    }

    static let NOTES = ["2026-10-25", "2026-10-28", "2026-11-02", "2026-11-05", "2026-12-01"].map { day($0, 1) }

    static func clockOf(_ goal: JSONObject) -> TrackerRef {
        record("time", ["name": "Practice", "inputMethod": "clock", "createdAt": "2026-01-01T10:00:00Z",
                        "goal": .object(goal)], rkey: "c")
    }

    static let SESSIONS: [EntryRef] = [("2026-03-01", 3600), ("2026-06-30", 1800), ("2026-07-01", 1800),
                                       ("2026-07-01", 600), ("2026-12-01", 3600)].map { d, s in
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(d)", rkey: "e", collection: "to.atpota.tracker.entry",
                 value: ["date": .string(d), "value": .int(s), "startedAt": .string("\(d)T10:00:00Z")])
    }

    /// The entries dated on or before `d`.
    static func upTo(_ list: [EntryRef], _ d: String) -> [EntryRef] {
        list.filter { !Analytics.precedes(d, $0.value["date"]?.stringValue ?? "") }
    }

    static func plan(_ t: TrackerRef, _ entries: [EntryRef]?, _ now: Date = NOW) -> GoalPace.Plan? {
        GoalPace.goalPlan(t, entries: entries, now: now, cal: london, viewer: viewer)
    }

    static func along(_ plan: GoalPace.Plan?) -> GoalPace.PaceAlong? {
        if case .along(let p)? = plan?.pace { return p }
        return nil
    }

    // MARK: The test formatters (§5.20)

    static func testFig(unit: String = "", places: Int = 0, whole: Bool = false,
                        counted: (one: String, many: String)? = nil) -> GoalFigureFormatter {
        GoalFigureFormatter(text: { n, o in
            let p = o.places.map { Swift.max($0, whole ? 0 : places) } ?? places
            let k = pow(10, Double(Swift.min(Swift.max(p, 0), 3)))
            let real = n.isNaN ? 0 : jsRound(abs(n) * k) / k
            var digits: String
            if o.places != nil || counted != nil {
                digits = JSFormat.formatNum(real, locale: en)
            } else {
                digits = places > 0 ? jsToFixed(real, Swift.min(places, 3)) : JSFormat.formatNum(real, locale: en)
                // `fmtShort`: /\.?0+$/ off a text that holds a `.`.
                if o.trim, digits.contains(".") {
                    while digits.hasSuffix("0") { digits.removeLast() }
                    if digits.hasSuffix(".") { digits.removeLast() }
                }
            }
            if o.bare { return digits }
            let noun = counted.map { real == 1 ? $0.one : $0.many } ?? unit
            return noun.isEmpty ? digits : "\(digits) \(noun)"
        }, amount: { $0.isNaN ? 0 : abs($0) })
    }

    static let fb = testFig(unit: "books", places: 0, whole: true)
    static let fk = testFig(unit: "kg", places: 1, whole: false)
    static let fn = testFig(counted: ("note", "notes"))
    static let fm = testFig(counted: ("match", "matches"))

    /// The bench's own lambdas: `km` (places 0 by default) and `kmc` (1).
    static func kmFig(_ defaultPlaces: Int) -> GoalFigureFormatter {
        GoalFigureFormatter(text: { n, o in
            let k = pow(10, Double(o.places ?? defaultPlaces))
            return "\(jsNumberString(jsRound(n * k) / k)) km"
        })
    }

    static let km = kmFig(0)
    static let kmc = kmFig(1)

    // MARK: Constants and the formatters

    @Test func constantsAndFormatters() {
        #expect(GoalPace.maxCheckpoints == 12)
        #expect(GoalPace.goalFigureKeys == ["targetValue", "min", "max", "startValue"])
        #expect([Self.fb(1), Self.fb(22.857), Self.fb(2.449, places: 1), Self.fb(24, trim: true), Self.fb(7, bare: true)]
            == ["1 books", "23 books", "2.4 books", "24 books", "7"])
        #expect([Self.fk(1.86), Self.fk(2), Self.fk(77.28), Self.fk(0.2, places: 1), Self.fk(75, trim: true)]
            == ["1.9 kg", "2.0 kg", "77.3 kg", "0.2 kg", "75 kg"])
        #expect([Self.fn(1), Self.fn(9), Self.fn(13), Self.fm(1)] == ["1 note", "9 notes", "13 notes", "1 match"])
        #expect(Self.fk.amount(-3.2) == 3.2)
        #expect(Self.km.amount(-3.2) == -3.2)
    }

    // MARK: Which goals build (group 82)

    @Test func whichGoalsBuild() {
        let b = { (goal: JSONObject, over: JSONObject) in Self.books(goal, over) }
        #expect(GoalPace.buildsOverTime(b(["type": "reach", "aggregation": "sum", "targetValue": 24], [:])))
        #expect(GoalPace.buildsOverTime(b(["type": "reach", "aggregation": "latest", "targetValue": 70], [:])))
        #expect(GoalPace.buildsOverTime(b(["type": "reach", "aggregation": "latest", "direction": "decrease",
                                           "targetValue": 70, "cadence": ["frequency": "daily"]], [:])))
        let journal = Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30])
        #expect(GoalPace.buildsOverTime(journal))
        for goal: JSONObject in [
            ["type": "reach", "aggregation": "sum", "targetValue": 24, "scope": "current", "period": "week"],
            ["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": ["frequency": "daily"]],
            ["type": "reach", "aggregation": "mean", "targetValue": 7, "scope": "current", "period": "week"],
            ["type": "streak", "cadence": ["frequency": "daily"]],
            ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]],
        ] {
            #expect(!GoalPace.buildsOverTime(b(goal, [:])))
        }
        #expect(!GoalPace.buildsOverTime(b(["type": "reach", "aggregation": "latest", "targetValue": 8],
                                           ["inputMethod": "counter"])))
        let ride = Self.record("dataset", [
            "entryMode": "workout", "sport": "ride",
            "fields": [["key": "moving", "label": "Moving time", "type": "duration", "unit": "s"]],
            "goal": ["type": "reach", "basis": "field", "key": "moving", "aggregation": "sum", "targetValue": 360000],
        ])
        #expect(!GoalPace.buildsOverTime(ride))
        #expect(!GoalPace.buildsOverTime(Self.record("project", ["goal": ["type": "reach", "aggregation": "sum"]])))
        #expect(!GoalPace.buildsOverTime(nil))

        #expect(!GoalPace.hasPlan(journal, cal: Self.london))
        let withCp = Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30,
                                     "checkpoints": [["value": 10]]])
        #expect(GoalPace.hasPlan(withCp, cal: Self.london))
        #expect(!GoalPace.hasPlan(b(["type": "reach", "aggregation": "sum", "targetValue": 24, "scope": "current",
                                     "period": "week", "deadline": Self.iso("2026-12-31")], [:]), cal: Self.london))
    }

    // MARK: The plan (group 105)

    static let booksPace = GoalPace.PaceAlong(state: .on, expected: 22.858695652173914, shown: 22, behindBy: 0,
                                              remaining: 1, daysLeft: 15, elapsed: 351, span: 365, projected: 23)

    @Test func thePlan() throws {
        let plan = try #require(Self.plan(Self.T, Self.BOOK_DAYS))
        let expected = GoalPace.Plan(
            agg: "sum", whole: true, direction: "increase", current: 23, target: 24, met: false, noReading: false,
            startDay: "2026-01-01", originDay: "2026-01-01", baseline: 3, countFrom: nil, deadlineDay: "2026-12-31",
            reachedOn: nil, end: GoalPace.PlanEnd(day: "2026-12-31", value: 24), pace: .along(Self.booksPace),
            points: [.init(x: 0, y: 3), .init(x: 181, y: 10), .init(x: 365, y: 24)], t: 350,
            checkpoints: [
                .init(value: 10, date: "2026-06-30", name: "", state: .reached, reachedOn: "2026-04-10"),
                .init(value: 20, date: nil, name: "Almost there", state: .reached, reachedOn: "2026-09-10"),
            ])
        #expect(plan == expected)
        #expect(plan.pace?.state == "on")
        #expect(GoalPace.paceMark(plan) == 0.9166666666666666)
        #expect(GoalPace.paceRows(plan, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en)
            == [.init(title: "To get there", value: "1 books in 15 days")])
        #expect(!GoalPace.canStartAgain(plan))
        #expect(GoalPace.paceShort(plan, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en) == "on pace")
        #expect(GoalPace.paceLine(plan, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en)
            == "On pace for Dec 31.")
        #expect(GoalPace.paceNote(plan, fig: Self.fb, toGo: "1 books to go", now: Self.NOW, cal: Self.london,
                                  locale: Self.en) == "1 books to go, on pace for Dec 31.")
        #expect(GoalPace.endText(plan, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en) == "Dec 31")

        let plain = try #require(Self.plan(Self.books(Self.booksGoal(drop: ["startDate", "checkpoints"])), Self.BOOK_DAYS))
        #expect([plain.startDay] == ["2025-06-01"])
        #expect(plain.baseline == 0)
        #expect(plain.points.count == 2)
        #expect(GoalPace.planStartDay(Self.books(Self.booksGoal(["startDate": Self.iso("2027-02-01")])), days: [],
                                      now: Self.NOW, cal: Self.london) == "2026-12-17")
    }

    // MARK: Behind (group 131) and the projection (group 150)

    @Test func behind() throws {
        let plan = try #require(Self.plan(Self.T, Array(Self.BOOK_DAYS[0 ..< 9])))
        #expect(plan.current == 19)
        #expect(plan.pace == .along(.init(state: .behind, expected: 22.858695652173914, shown: 22, behindBy: 3,
                                          remaining: 5, daysLeft: 15, elapsed: 351, span: 365, projected: 19)))
        #expect(GoalPace.paceNote(plan, fig: Self.fb, toGo: "5 books to go", now: Self.NOW, cal: Self.london,
                                  locale: Self.en) == "5 books to go, 3 books behind the pace for Dec 31.")
        #expect(GoalPace.paceLine(plan, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en)
            == "3 books behind the pace for Dec 31.")

        let line: [GoalPace.PlanPoint] = [.init(x: 0, y: 0), .init(x: 10, y: 10)]
        func pace(_ current: Double, whole: Bool = false) -> GoalPace.PaceAlong {
            GoalPace.paceAlong(points: line, t: 5, current: current, baseline: 0, target: 10, whole: whole,
                               cal: Self.london)
        }
        #expect(pace(5, whole: true) == .init(state: .on, expected: 5, shown: 5, behindBy: 0, remaining: 5,
                                              daysLeft: 5, elapsed: 6, span: 10, projected: 8))
        #expect(pace(4.99) == .init(state: .on, expected: 5, shown: 5, behindBy: 0, remaining: 5.01, daysLeft: 5,
                                    elapsed: 6, span: 10, projected: 8.316666666666666))
        #expect(pace(4.9) == .init(state: .behind, expected: 5, shown: 5, behindBy: 0.09999999999999964,
                                   remaining: 5.1, daysLeft: 5, elapsed: 6, span: 10, projected: 8.166666666666668))
    }

    @Test func theProjectionWaits() {
        func projected(_ points: [GoalPace.PlanPoint], _ t: Int, _ target: Double) -> Double? {
            GoalPace.paceAlong(points: points, t: t, current: 1, baseline: 0, target: target, cal: Self.london).projected
        }
        let year: [GoalPace.PlanPoint] = [.init(x: 0, y: 0), .init(x: 365, y: 24)]
        let short: [GoalPace.PlanPoint] = [.init(x: 0, y: 0), .init(x: 20, y: 10)]
        #expect(projected(year, 5, 24) == nil)
        #expect(projected(year, 13, 24) == 26.07142857142857)
        #expect(projected(short, 1, 10) == nil)
        #expect(projected(short, 2, 10) == 6.666666666666666)
    }

    // MARK: rateWords (group 159)

    @Test func rateWords() {
        func r(_ rem: Double, _ days: Double, _ fig: GoalFigureFormatter = Self.km, reading: Bool = false) -> String {
            GoalPace.rateWords(rem, daysLeft: days, fig: fig, reading: reading)
        }
        #expect([r(48, 20), r(6, 20), r(5, 120)] == ["2.4 km a day", "2.1 km a week", "1.3 km a month"])
        #expect([r(1, 15), r(1, 20), r(1, 35), r(1, 60), r(4, 185)]
            == ["1 km in 15 days", "1 km in 20 days", "1 km in 5 weeks", "1 km in 9 weeks", "4 km in 6 months"])
        #expect([r(3, 1), r(0, 10)] == ["3 km today", ""])
        #expect([r(3, 15, reading: true), r(3, 5, reading: true)] == ["1.4 km a week", "0.6 km a day"])
        #expect([r(7, 7, Self.fb), r(1, 7, Self.fb), r(10, 1.5, Self.fb), r(61, 61, Self.fb), r(2, 61, Self.fb),
                 r(.nan, 10, Self.fb)]
            == ["1 books a day", "1 books a week", "6.7 books a day", "1 books a day", "2 books in 2 months", ""])
        #expect(r(0.04, 10, Self.fk, reading: true) == "0.0 kg in 10 days")
    }

    // MARK: Past and met (group 175)

    @Test func pastAndMet() throws {
        let plan = try #require(Self.plan(Self.T, Self.BOOK_DAYS, Self.LATER))
        #expect(plan.pace == .past(short: 1))
        #expect(plan.t == 369)
        #expect(plan.checkpoints.map(\.state) == [.reached, .reached])
        let words = (Self.fb, Self.LATER, Self.london, Self.en)
        #expect(GoalPace.paceNote(plan, fig: words.0, toGo: "1 books to go", now: words.1, cal: words.2, locale: words.3)
            == "1 books to go, past Dec 31, 2026.")
        #expect(GoalPace.paceLine(plan, fig: words.0, now: words.1, cal: words.2, locale: words.3)
            == "1 books to go, past Dec 31, 2026.")
        #expect(GoalPace.paceShort(plan, fig: words.0, now: words.1, cal: words.2, locale: words.3)
            == "1 books to go, past Dec 31, 2026")
        #expect(GoalPace.paceShort(plan, fig: words.0, now: words.1, cal: words.2, locale: words.3, carriesFigure: true)
            == "past Dec 31, 2026")
        #expect(GoalPace.paceRows(plan, fig: words.0, now: words.1, cal: words.2, locale: words.3) == [])
        #expect(GoalPace.canStartAgain(plan))

        let done = try #require(Self.plan(Self.T, Self.BOOK_DAYS + [Self.day("2026-12-14", 2)]))
        #expect(done.met)
        #expect(done.current == 25)
        #expect(done.pace == .met)
        #expect(done.reachedOn == "2026-12-14")
        #expect(GoalPace.paceNote(done, fig: Self.fb, toGo: "Goal reached", now: Self.NOW, cal: Self.london,
                                  locale: Self.en) == nil)
        #expect(GoalPace.paceRows(done, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en)
            == [.init(title: "Reached", value: "Dec 14")])
        #expect(GoalPace.paceMark(done) == nil)
        #expect(GoalPace.canStartAgain(done))
    }

    // MARK: Checkpoints (group 194)

    static let J = journalOf([
        "type": "reach", "basis": "count", "targetValue": 30, "deadline": iso("2026-12-31"),
        "startDate": iso("2026-11-01"),
        "checkpoints": [["value": 25], ["value": 20, "date": iso("2026-12-15")], ["value": 10, "date": iso("2026-11-30")],
                        ["value": 30]],
    ])
    static let NOTES12 = (1 ... 8).map { day("2026-11-\($0 * 3 < 10 ? "0" : "")\($0 * 3)", 1) }
        + ["2026-12-02", "2026-12-04", "2026-12-08", "2026-12-16"].map { day($0, 1) }

    @Test func checkpoints() throws {
        let plan = try #require(Self.plan(Self.T, Self.BOOK_DAYS))
        #expect(GoalPace.checkpointRow(plan, plan.checkpoints[0], fig: Self.fb, now: Self.NOW, cal: Self.london,
                                       locale: Self.en)
            == .init(title: "10 books by Jun 30", subtitle: "", value: "Reached Apr 10"))
        #expect(GoalPace.checkpointRow(plan, plan.checkpoints[1], fig: Self.fb, now: Self.NOW, cal: Self.london,
                                       locale: Self.en)
            == .init(title: "Almost there", subtitle: "20 books", value: "Reached Sep 10"))

        let jp = try #require(Self.plan(Self.J, Self.NOTES12))
        #expect(jp.current == 12)
        #expect(jp.baseline == 0)
        #expect([jp.startDay, jp.originDay] == ["2026-11-01", "2026-11-01"])
        #expect(jp.t == 46)
        #expect(jp.pace == .along(.init(state: .on, expected: 12.1875, shown: 12, behindBy: 0, remaining: 18,
                                        daysLeft: 15, elapsed: 47, span: 61, projected: 15)))
        #expect(jp.checkpoints == [
            .init(value: 10, date: "2026-11-30", state: .reached, reachedOn: "2026-12-04"),
            .init(value: 20, date: "2026-12-15", state: .missed, short: 9),
            .init(value: 25, date: nil, state: .next, toGo: 13),
        ])
        #expect(jp.points == [.init(x: 0, y: 0), .init(x: 30, y: 8), .init(x: 45, y: 11), .init(x: 61, y: 30)])
        #expect(GoalPace.checkpointRow(jp, jp.checkpoints[1], fig: Self.fn, now: Self.NOW, cal: Self.london,
                                       locale: Self.en).value == "Missed by 9 notes")
        #expect(GoalPace.checkpointRow(jp, jp.checkpoints[2], fig: Self.fn, now: Self.NOW, cal: Self.london,
                                       locale: Self.en).value == "13 notes to go")

        let fewer = Self.NOTES12.filter { $0.value["date"]?.stringValue != "2026-12-16" }
        let fp = try #require(Self.plan(Self.J, fewer))
        let fpa = try #require(Self.along(fp))
        #expect([fpa.state] == [.behind])
        #expect([fpa.behindBy, fpa.remaining, fpa.projected] == [1, 19, 14])
        #expect(GoalPace.paceLine(fp, fig: Self.fn, now: Self.NOW, cal: Self.london, locale: Self.en)
            == "1 note behind the pace for Dec 31.")

        let early = Array(Self.NOTES12[0 ..< 8]) + [Self.day("2026-11-28", 1), Self.day("2026-11-29", 1)]
            + Array(Self.NOTES12[8...])
        #expect(Self.plan(Self.J, early)?.points[1] == .init(x: 30, y: 10))

        var undatedGoal = try #require(Self.J.goal).raw
        undatedGoal["deadline"] = nil
        let undated = Self.journalOf(undatedGoal)
        let up = try #require(Self.plan(undated, Self.NOTES12))
        #expect(up.end?.day == "2026-12-15")
        #expect(up.pace == nil)
        #expect(up.checkpoints.map(\.date) == ["2026-11-30", "2026-12-15", nil])
        #expect(up.checkpoints.map(\.state) == [.reached, .missed, .next])

        let dec10 = Self.at("2026-12-10T12:00:00Z")
        let ahead = try #require(Self.plan(undated, Self.NOTES12, dec10))
        let endIndex = try #require(ahead.end?.checkpoint)
        #expect(ahead.checkpoints[endIndex].value == 20)
        #expect(GoalPace.endText(ahead, fig: Self.fn, now: dec10, cal: Self.london, locale: Self.en)
            == "20 notes by Dec 15")
    }

    // MARK: A reading coming down (group 258)

    @Test func aReadingComingDown() throws {
        let w = Self.weight(Self.weightGoal)
        let plan = try #require(Self.plan(w, Self.READS))
        let pace = GoalPace.PaceAlong(state: .behind, expected: 76.1413043478261, shown: 76.1413043478261,
                                      behindBy: 1.8586956521739069, remaining: 3, daysLeft: 15, elapsed: 78, span: 92,
                                      projected: 77.28205128205128)
        #expect(plan == GoalPace.Plan(
            agg: "latest", whole: false, direction: "decrease", current: 78, target: 75, met: false, noReading: false,
            startDay: "2026-10-01", originDay: "2026-10-01", baseline: 82, deadlineDay: "2026-12-31",
            end: .init(day: "2026-12-31", value: 75), pace: .along(pace),
            points: [.init(x: 0, y: 82), .init(x: 92, y: 75)], t: 77, checkpoints: []))
        #expect(GoalPace.paceNote(plan, fig: Self.fk, toGo: "3 kg to lose", now: Self.NOW, cal: Self.london,
                                  locale: Self.en) == "3 kg to lose, 1.9 kg behind the pace for Dec 31.")
        #expect(GoalPace.paceRows(plan, fig: Self.fk, now: Self.NOW, cal: Self.london, locale: Self.en)
            == [.init(title: "At this rate", value: "77.3 kg by Dec 31"), .init(title: "To get there", value: "1.4 kg a week")])
        #expect(GoalPace.paceMark(plan) == nil)

        var named = Self.weightGoal
        named["startValue"] = 850
        #expect(Self.plan(Self.weight(named), Self.READS)?.baseline == 85)
        let late = try #require(Self.plan(w, Array(Self.READS[1...])))
        #expect(late.originDay == "2026-10-15")
        #expect(late.baseline == 80)

        let none = try #require(Self.plan(w, []))
        #expect(none == GoalPace.Plan(
            agg: "latest", whole: false, direction: "decrease", current: nil, target: 75, met: false, noReading: true,
            startDay: "2026-10-01", originDay: nil, baseline: nil, deadlineDay: "2026-12-31", end: nil, pace: nil,
            points: [], t: 0, checkpoints: []))
    }

    // MARK: A challenge's pace (groups 298 and 783)

    @Test func challengePace() {
        func w(_ current: Double, startDay: String? = "2026-12-01", endDay: String? = "2026-12-31",
               now: Date = Self.NOW, whole: Bool = false, reaches: String = "") -> String {
            GoalPace.challengePaceWords(current: current, target: 400, startDay: startDay, endDay: endDay, now: now,
                                        fig: Self.kmc, whole: whole, reaches: reaches, cal: Self.london)
        }
        #expect(w(300) == "On pace, 547.1 km at this rate.")
        #expect(w(150) == "Behind the pace, 16.7 km a day gets you there.")
        #expect(w(150, whole: true) == "Behind the pace, 16.7 km a day gets you there.")
        #expect(w(150, reaches: "400 km") == "Behind the pace, 16.7 km a day reaches 400 km.")
        #expect(w(390, now: Self.at("2026-12-31T12:00:00Z")) == "On pace, 10 km today gets you there.")
        #expect(w(210) == "On pace.")
        #expect(w(220) == "On pace, 401.2 km at this rate.")
        #expect(w(205) == "Behind the pace, 13 km a day gets you there.")
        #expect(w(400) == "")
        #expect(w(10, now: Self.at("2026-11-20T12:00:00Z")) == "")
        #expect(w(30, startDay: "2026-12-16") == "")
        #expect(w(.nan) == "")
        #expect(w(150, startDay: "2026-12-31", endDay: "2026-12-01") == "")
        #expect(w(150, now: Self.at("2027-01-02T12:00:00Z")) == "")
        #expect(w(150, startDay: nil) == "")
        #expect(w(150, endDay: "") == "")
        // C-237: a day that doesn't parse says nothing (JS: "… in NaN months …").
        #expect(w(150, endDay: "2026-12-31x") == "")
        #expect(w(150, startDay: "2026-12-1") == "")
        #expect(w(150, endDay: "2026-13-45") == "")
        #expect(w(150, startDay: "2026-00-01") == "")
        #expect(w(150, startDay: "2026-11-31") == "Behind the pace, 16.7 km a day gets you there.")
        // The pace along a challenge's line (300 km on the 17th).
        let p = GoalPace.paceAlong(points: [.init(x: 0, y: 0), .init(x: 31, y: 400)], t: 16, current: 300, baseline: 0,
                                   target: 400, today: "2026-12-17", cal: Self.london)
        #expect(p.projected == 547.0588235294117)
        #expect(p.reachDay == "2026-12-23")
        #expect(GoalPace.paceAlong(points: [.init(x: 0, y: 0), .init(x: 31, y: 400)], t: 16, current: 210, baseline: 0,
                                   target: 400, cal: Self.london).projected == 382.94117647058823)
    }

    // MARK: The figure movers and Save's checks (groups 363 and 371)

    @Test func figureMovers() throws {
        let g = Goal(raw: ["type": "reach", "aggregation": "sum", "targetValue": 240, "startValue": 10,
                           "checkpoints": [["value": 100, "name": "a"], ["value": 200]]])
        #expect(GoalPace.mapGoalFigures(g) { $0 } == g)
        #expect(GoalPace.mapGoalFigures(g) { _ in nil } == g)
        #expect(GoalPace.mapGoalFigures(nil) { $0 } == nil)
        let rescaled = try #require(GoalPace.mapGoalFigures(g) { $0 * 10 })
        #expect(rescaled.raw == ["type": "reach", "aggregation": "sum", "targetValue": 2400, "startValue": 100,
                                 "checkpoints": [["value": 1000, "name": "a"], ["value": 2000]]])

        let odd = Goal(raw: ["type": "reach", "targetValue": "24", "startValue": "x", "min": .null,
                             "checkpoints": [.null, ["value": "10"], ["value": "y"], ["value": 5, "date": "d"]]])
        #expect(GoalPace.mapGoalFigures(odd) { $0 * 2 }?.raw
            == ["type": "reach", "targetValue": 48, "startValue": "x", "min": .null,
                "checkpoints": [.null, ["value": 20], ["value": "y"], ["value": 10, "date": "d"]]])
        #expect(GoalPace.mapGoalFigures(odd) { $0 } == odd)
        #expect(GoalPace.mapGoalFigures(Goal(raw: ["targetValue": 5])) { _ in .nan }?.raw == ["targetValue": 5])
        #expect(GoalPace.mapGoalFigures(Goal(raw: ["targetValue": 5, "checkpoints": [["value": 1]]])) {
            $0 == 1 ? 3 : $0
        }?.raw == ["targetValue": 5, "checkpoints": [["value": 3]]])
        // A checkpoint's null value reads 0 (`Number(null)`), and moves.
        #expect(GoalPace.mapGoalFigures(Goal(raw: ["checkpoints": [["value": .null]]])) { $0 + 1 }?.raw
            == ["checkpoints": [["value": 1]]])

        func problem(_ g: JSONObject, startDay: String? = nil) -> String {
            GoalPace.checkpointProblem(Goal(raw: g), startDay: startDay, cal: Self.london)
        }
        #expect(problem(Self.booksGoal(["checkpoints": [["value": 30]]])) == "past")
        #expect(problem(Self.booksGoal(["checkpoints": [["value": 5, "date": Self.iso("2027-01-03")]]])) == "late")
        #expect(problem(Self.booksGoal()) == "")
        #expect(GoalPace.checkpointProblemCount(Goal(raw: ["type": "reach", "aggregation": "sum", "targetValue": 24,
                                                           "checkpoints": [["value": 30], ["value": 40], ["value": 3]]]),
                                                cal: Self.london) == 2)
        #expect(GoalPace.checkpointProblemCount(nil, cal: Self.london) == 0)
        #expect(problem(["type": "reach", "basis": "count", "direction": "decrease", "targetValue": 24,
                         "checkpoints": [["value": 30]]]) == "past")
        #expect(problem(["type": "limit", "checkpoints": [["value": 30]]]) == "")
        #expect(GoalPace.checkpointProblem(nil, cal: Self.london) == "")

        #expect(GoalPace.checkpointIssuesFor([.init(value: 78, date: "2026-11-01"), .init(value: 79, date: "2026-12-01"),
                                              .init(value: 70, date: ""), .init(value: nil, date: ""),
                                              .init(value: nil, date: "")], target: 70, down: true)
            == [.init(issue: ""), .init(issue: "order", prior: 78), .init(issue: "past"), .init(issue: ""),
                .init(issue: "")])
        #expect(GoalPace.checkpointIssuesFor([.init(value: 5, date: "2026-01-02"), .init(value: 5, date: "2026-01-03")],
                                             target: .nan)
            == [.init(issue: ""), .init(issue: "order", prior: 5)])

        let ordered = GoalPace.orderCheckpoints([["value": 5, "date": "2026-02-01"], ["value": 5],
                                                 ["value": 5, "date": "2026-01-01"], ["value": 2]])
        #expect(ordered == [["value": 2], ["value": 5, "date": "2026-01-01"], ["value": 5, "date": "2026-02-01"],
                            ["value": 5]])
        #expect(GoalPace.orderCheckpoints([["value": 5], ["value": 8]], direction: "decrease")
            == [["value": 8], ["value": 5]])
        #expect(GoalPace.checkpointsOf(Goal(raw: ["checkpoints": [.null, 5, ["value": "x"], ["value": .null], [:],
                                                                   ["value": "3"]]]))
            == [["value": .null], ["value": "3"]])
        #expect(GoalPace.checkpointsOf(nil) == [])
    }

    // MARK: Counting from the start (group 469)

    @Test func countingFromTheStart() throws {
        let plan = try #require(Self.plan(Self.books(Self.booksGoal(["countFrom": "start"])), Self.BOOK_DAYS))
        #expect(plan.countFrom == "2026-01-01")
        #expect(plan.startDay == "2026-01-01")
        #expect(plan.baseline == 0)
        #expect(plan.current == 20)
        #expect(plan.points == [.init(x: 0, y: 0), .init(x: 181, y: 10), .init(x: 365, y: 24)])
        #expect(Self.along(plan)?.state == .behind)
        #expect(Self.along(plan)?.behindBy == 2)

        let created = try #require(Self.plan(Self.books(Self.booksGoal(["countFrom": "start"],
                                                                        drop: ["startDate", "checkpoints"])),
                                             Self.BOOK_DAYS))
        #expect([created.countFrom, created.startDay] == ["2025-06-01", "2025-06-01"])
        #expect(created.baseline == 0)

        let jp = try #require(Self.plan(Self.journalOf(["type": "reach", "basis": "count", "targetValue": 10,
                                                        "countFrom": "start", "startDate": Self.stamp("2026-11-01"),
                                                        "deadline": Self.stamp("2026-12-31")]), Self.NOTES))
        #expect(jp.startDay == "2026-11-01")
        #expect([jp.baseline, jp.current] == [0, 3])
        let tp = try #require(Self.plan(Self.clockOf(["type": "reach", "aggregation": "sum", "targetValue": 36000,
                                                      "countFrom": "start", "startDate": Self.stamp("2026-07-01"),
                                                      "deadline": Self.stamp("2026-12-31")]), Self.SESSIONS))
        #expect(tp.startDay == "2026-07-01")
        #expect([tp.baseline, tp.current] == [0, 6000])
    }

    // MARK: Start again (groups 507, 551 and 791)

    static func restarted(_ t: TrackerRef, _ now: Date, countFrom: String? = nil) -> Goal? {
        GoalPace.restartedGoal(t, now: now, countFrom: countFrom, cal: london)
    }

    /// `[startDate, deadline, the first checkpoint's date]` as days.
    static func span(_ g: Goal?) -> [String] {
        guard let g else { return [] }
        var out = [g.raw["startDate"], g.raw["deadline"]].map { $0?.stringValue ?? "" }
        if case .array(let cps)? = g.raw["checkpoints"], let first = cps.first?.objectValue {
            out.append(first["date"]?.stringValue ?? "")
        }
        return out.map { String($0.prefix(10)) }
    }

    @Test func startAgainMovesThePlan() throws {
        let renewed = try #require(Self.restarted(Self.T, Self.JAN3))
        var expected = Self.booksGoal()
        expected["startDate"] = "2027-01-01T12:00:00.000Z"
        expected["deadline"] = "2027-12-31T12:00:00.000Z"
        expected["checkpoints"] = [["value": 10, "date": "2027-06-30T12:00:00.000Z"], ["value": 20, "name": "Almost there"]]
        #expect(renewed.raw == expected)
        for key in ["startDate", "deadline"] {
            let s = try #require(renewed.raw[key]?.stringValue)
            #expect(Dates.dayStamp(Self.dates.stampDay(s)) == s)
        }

        let older = Self.books(Self.booksGoal(["deadline": "2026-12-31T00:00:00.000Z",
                                               "startDate": "2026-01-01T00:00:00.000Z",
                                               "checkpoints": [["value": 10, "date": "2026-06-29T23:00:00.000Z"]]]))
        var olderExpected = expected
        olderExpected["checkpoints"] = [["value": 10, "date": "2027-06-30T12:00:00.000Z"]]
        #expect(Self.restarted(older, Self.JAN3)?.raw == olderExpected)

        #expect(Self.span(Self.restarted(Self.T, Self.at("2027-02-01T12:00:00Z"))).first == "2027-01-01")
        #expect(Self.span(Self.restarted(Self.T, Self.at("2027-02-10T12:00:00Z")))
            == ["2027-02-10", "2028-02-09", "2027-08-09"])
        #expect(Self.span(Self.restarted(Self.T, Self.NOW)) == ["2026-12-17", "2027-12-16", "2027-06-16"])

        let feb = Self.books(["type": "reach", "aggregation": "sum", "targetValue": 10, "startDate": Self.stamp("2026-02-01"),
                              "deadline": Self.stamp("2026-02-28"),
                              "checkpoints": [["value": 5, "date": Self.stamp("2026-02-14")]]])
        #expect(Self.span(Self.restarted(feb, Self.at("2026-03-02T12:00:00Z"))) == ["2026-03-01", "2026-03-31", "2026-03-14"])

        let spring = Self.books(Self.booksGoal(["deadline": Self.stamp("2026-03-15"),
                                                "checkpoints": [["value": 10, "date": Self.stamp("2026-02-10")]]]))
        #expect(Self.span(Self.restarted(spring, Self.at("2026-03-20T12:00:00Z")))
            == ["2026-03-16", "2026-05-28", "2026-04-25"])

        let jan = Self.books(["type": "reach", "aggregation": "sum", "targetValue": 10, "startDate": Self.stamp("2027-01-01"),
                              "deadline": Self.stamp("2027-01-31"),
                              "checkpoints": [["value": 8, "date": Self.stamp("2027-01-30")]]])
        let febJ = try #require(Self.restarted(jan, Self.at("2027-02-01T12:00:00Z")))
        #expect(Array(Self.span(febJ).dropFirst()) == ["2027-02-28", "2027-02-28"])
        #expect(GoalPace.checkpointProblem(febJ, startDay: "2027-02-01", cal: Self.london) == "")
        var marked = febJ.raw
        marked["checkpoints"] = [["value": 8, "date": Self.stamp("2027-03-02")]]
        #expect(GoalPace.checkpointProblem(Goal(raw: marked), startDay: "2027-02-01", cal: Self.london) != "")

        let week = Self.books(["type": "reach", "aggregation": "sum", "targetValue": 5, "deadline": Self.stamp("2026-12-05"),
                               "startDate": Self.stamp("2026-11-30")])
        #expect(Self.span(Self.restarted(week, Self.NOW)) == ["2026-12-17", "2026-12-22"])
    }

    @Test func startAgainWhatItCounts() throws {
        #expect(Self.restarted(Self.T, Self.JAN3, countFrom: "start")?.raw["countFrom"] == "start")
        #expect(Self.restarted(Self.books(Self.booksGoal(["countFrom": "start"])), Self.JAN3)?.raw["countFrom"] == "start")
        let notes = Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30,
                                    "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-11-01")])
        let n2 = try #require(Self.restarted(notes, Self.JAN3, countFrom: "start"))
        #expect(Self.span(n2) == ["2027-01-01", "2027-02-28"])
        #expect(n2.raw["countFrom"] == "start")
        let reading = Self.weight(["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 750,
                                   "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-10-01")])
        let w2 = try #require(Self.restarted(reading, Self.JAN3, countFrom: "start"))
        #expect(Self.span(w2) == ["2027-01-01", "2027-03-31"])
        #expect(w2.raw["countFrom"] == nil)
        for goal: JSONObject in [
            ["type": "reach", "aggregation": "sum", "targetValue": 24],
            ["type": "reach", "aggregation": "sum", "targetValue": 24, "scope": "current", "period": "week",
             "deadline": Self.stamp("2026-12-31")],
            ["type": "streak", "cadence": ["frequency": "daily"]],
        ] {
            #expect(Self.restarted(Self.books(goal), Self.JAN3) == nil)
        }

        let again = try #require(GoalPace.startAgainGoal(Self.T, now: Self.JAN3, cal: Self.london))
        var expected = Self.booksGoal()
        expected["startDate"] = "2027-01-01T12:00:00.000Z"
        expected["deadline"] = "2027-12-31T12:00:00.000Z"
        expected["checkpoints"] = [["value": 10, "date": "2027-06-30T12:00:00.000Z"], ["value": 20, "name": "Almost there"]]
        expected["countFrom"] = "start"
        #expect(again.raw == expected)
        #expect(GoalPace.startAgainWords(Self.T, now: Self.JAN3, cal: Self.london, locale: Self.en)
            == "Started again, it would run from Jan 1 to Dec 31.")

        let films = Self.books(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 12,
                                "deadline": Self.stamp("2026-12-07"), "startDate": Self.stamp("2026-09-08"),
                                "countFrom": "start"], ["name": "Films", "unit": "films"])
        let next = try #require(GoalPace.startAgainGoal(films, now: Self.NOW, cal: Self.london))
        #expect(Self.span(next) == ["2026-12-08", "2027-03-07"])
        #expect(next.raw["countFrom"] == "start")
        #expect(GoalPace.startAgainWords(films, now: Self.NOW, cal: Self.london, locale: Self.en)
            == "Started again, it would run from Dec 8 to Mar 7, 2027.")
        let journal7 = Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30,
                                       "deadline": Self.stamp("2026-12-07"), "startDate": Self.stamp("2026-11-01")])
        #expect(GoalPace.startAgainGoal(journal7, now: Self.NOW, cal: Self.london)?.raw["countFrom"] == "start")
        let reading7 = Self.weight(["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 750,
                                    "deadline": Self.stamp("2026-12-07"), "startDate": Self.stamp("2026-10-01")])
        let w7 = try #require(GoalPace.startAgainGoal(reading7, now: Self.NOW, cal: Self.london))
        #expect(Self.span(w7) == ["2026-12-08", "2027-02-13"])
        #expect(w7.raw["countFrom"] == nil)
        #expect(GoalPace.startAgainWords(Self.books(["type": "reach", "aggregation": "sum", "targetValue": 24]),
                                         now: Self.NOW, cal: Self.london, locale: Self.en) == "")
    }

    // MARK: canStartAgain (group 570)

    @Test func canStartAgain() {
        typealias Plan = GoalPace.Plan
        let running = GoalPace.PaceAlong(state: .on, expected: 0, shown: 0, behindBy: 0, remaining: 1, daysLeft: 1,
                                         elapsed: 1, span: 1)
        let plans: [Plan?] = [
            nil,
            Plan(agg: "sum", met: true, deadlineDay: nil),
            Plan(agg: "latest", met: false, deadlineDay: "2026-12-31", pace: .past(short: 1)),
            Plan(agg: "sum", met: true, deadlineDay: "2026-12-31", pace: .met),
            Plan(agg: "latest", met: true, deadlineDay: "2026-12-31", pace: .met),
            Plan(agg: "sum", met: false, deadlineDay: "2026-12-31", pace: .along(running)),
        ]
        #expect(plans.map(GoalPace.canStartAgain) == [false, false, true, true, false, false])
    }

    // MARK: The pace in a few words (group 602)

    @Test func paceShort() throws {
        func short(_ plan: GoalPace.Plan?, _ fig: GoalFigureFormatter = Self.fb, _ now: Date = Self.NOW,
                   carries: Bool = false) -> String {
            GoalPace.paceShort(plan, fig: fig, now: now, cal: Self.london, locale: Self.en, carriesFigure: carries)
        }
        let few = Array(Self.BOOK_DAYS[0 ..< 7])
        #expect(short(Self.plan(Self.T, Self.BOOK_DAYS)) == "on pace")
        #expect(short(Self.plan(Self.T, few)) == "7 books behind the pace")
        let past = Self.plan(Self.T, Self.BOOK_DAYS, Self.LATER)
        #expect(short(past, Self.fb, Self.LATER) == "1 books to go, past Dec 31, 2026")
        #expect(short(past, Self.fb, Self.LATER, carries: true) == "past Dec 31, 2026")
        #expect(short(Self.plan(Self.T, Self.BOOK_DAYS + [Self.day("2026-12-14", 2)])) == "")
        let undated = Self.books(Self.booksGoal(["checkpoints": [["value": 10, "date": Self.stamp("2026-06-30")]]],
                                                drop: ["deadline"]))
        #expect(short(Self.plan(undated, Self.BOOK_DAYS)) == "")
        #expect(short(nil) == "")
        let first = try #require(Self.plan(Self.books(Self.booksGoal(["startDate": Self.iso("2026-12-17")],
                                                                     drop: ["checkpoints"])), few))
        #expect(first.t == 0)
        #expect(short(first) == "")
        let behind3 = GoalPace.PaceAlong(state: .behind, expected: 0, shown: 0, behindBy: 3, remaining: 0, daysLeft: 1,
                                         elapsed: 1, span: 1)
        #expect(short(.init(whole: true, direction: "increase", end: .init(day: "2026-12-31", value: 24),
                            pace: .along(behind3), t: 0)) == "")
        let behindLittle = GoalPace.PaceAlong(state: .behind, expected: 0, shown: 0, behindBy: 0.01, remaining: 0,
                                              daysLeft: 1, elapsed: 1, span: 1)
        #expect(short(.init(whole: false, direction: "decrease", end: .init(day: "2026-12-31", value: 75),
                            pace: .along(behindLittle), t: 5), Self.fk) == "on pace")
        let wpast = Self.plan(Self.weight(Self.weightGoal), [Self.day("2026-09-28", 820), Self.day("2026-12-15", 762)],
                              Self.LATER)
        #expect(short(wpast, Self.fk, Self.LATER) == "1.2 kg to lose, past Dec 31, 2026")
    }

    // MARK: A missed checkpoint coming down (group 711)

    @Test func aMissedCheckpointComingDown() throws {
        func w(_ cps: JSONValue) -> TrackerRef {
            var g = Self.weightGoal
            g["checkpoints"] = cps
            return Self.weight(g)
        }
        let missed = w([["value": 770, "date": Self.stamp("2026-11-15")]])
        let plan = try #require(Self.plan(missed, Self.READS))
        #expect(plan.points == [.init(x: 0, y: 82), .init(x: 46, y: 79), .init(x: 92, y: 75)])
        #expect(plan.checkpoints.map { [$0.value, $0.short] } == [[77, 2]])
        #expect(plan.checkpoints.map(\.state) == [.missed])
        #expect(plan.pace == .along(.init(state: .behind, expected: 76.30434782608695, shown: 76.30434782608695,
                                          behindBy: 1.6956521739130466, remaining: 3, daysLeft: 15, elapsed: 78,
                                          span: 92, projected: 77.28205128205128)))
        #expect(GoalPace.checkpointRow(plan, plan.checkpoints[0], fig: Self.fk, now: Self.NOW, cal: Self.london,
                                       locale: Self.en)
            == .init(title: "77 kg by Nov 15", subtitle: "", value: "Missed by 2.0 kg"))

        let kept = try #require(Self.plan(w([["value": 800, "date": Self.stamp("2026-10-31")]]), Self.READS))
        #expect(kept.points == [.init(x: 0, y: 82), .init(x: 31, y: 80), .init(x: 92, y: 75)])
        #expect(kept.checkpoints.map(\.state) == [.reached])
        #expect(kept.checkpoints.map(\.reachedOn) == ["2026-10-15"])
    }

    // MARK: Dated checkpoints with no date (group 730)

    static func B(_ cps: JSONValue) -> TrackerRef {
        books(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
               "startDate": iso("2026-01-01"), "checkpoints": cps])
    }

    @Test func datedCheckpointsWithNoDate() throws {
        let t = Self.B([["value": 10, "date": Self.stamp("2026-06-30")], ["value": 22, "date": Self.stamp("2026-10-31")]])
        let seen = Self.upTo(Self.BOOK_DAYS, "2026-09-15")
        let plan = try #require(Self.plan(t, seen, Self.SEP))
        #expect(plan.deadlineDay == nil)
        #expect(plan.end == .init(day: "2026-10-31", value: 22, checkpoint: 1))
        #expect(plan.points == [.init(x: 0, y: 3), .init(x: 181, y: 10), .init(x: 304, y: 22)])
        #expect(plan.t == 257)
        #expect(plan.pace == .along(.init(state: .on, expected: 17.414634146341463, shown: 17, behindBy: 0, remaining: 2,
                                          daysLeft: 47, elapsed: 258, span: 304, projected: 23, reachDay: "2026-10-16")))
        #expect(GoalPace.endText(plan, fig: Self.fb, now: Self.SEP, cal: Self.london, locale: Self.en)
            == "22 books by Oct 31")
        #expect(GoalPace.paceShort(plan, fig: Self.fb, now: Self.SEP, cal: Self.london, locale: Self.en) == "on pace")
        #expect(GoalPace.paceRows(plan, fig: Self.fb, now: Self.SEP, cal: Self.london, locale: Self.en)
            == [.init(title: "At this rate", value: "22 books by Oct 16"),
                .init(title: "To get there", value: "1.3 books a month")])

        let named = Self.B([["value": 10, "date": Self.stamp("2026-06-30")],
                            ["value": 22, "date": Self.stamp("2026-10-31"), "name": "Most of the way"]])
        #expect(GoalPace.endText(Self.plan(named, seen, Self.SEP), fig: Self.fb, now: Self.SEP, cal: Self.london,
                                 locale: Self.en) == "Most of the way by Oct 31")

        let behind = try #require(Self.plan(t, Self.upTo(Self.BOOK_DAYS, "2026-06-30"), Self.SEP))
        #expect(behind.current == 15)
        #expect(Self.along(behind)?.state == .behind)
        #expect(Self.along(behind)?.behindBy == 2)
        #expect(GoalPace.paceLine(behind, fig: Self.fb, now: Self.SEP, cal: Self.london, locale: Self.en)
            == "2 books behind the pace for 22 books by Oct 31.")

        let nov = Self.at("2026-11-05T12:00:00Z")
        let gone = try #require(Self.plan(t, Self.upTo(Self.BOOK_DAYS, "2026-11-05"), nov))
        #expect(gone.pace == nil)
        #expect(gone.checkpoints == [
            .init(value: 10, date: "2026-06-30", state: .reached, reachedOn: "2026-04-10"),
            .init(value: 22, date: "2026-10-31", state: .missed, short: 1),
        ])
        #expect(Self.plan(t, seen + [Self.day("2026-09-15", 2)], Self.SEP)?.pace == nil)
    }

    // MARK: At this rate (group 764)

    @Test func atThisRate() throws {
        let slow = Self.books(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                               "deadline": Self.iso("2026-12-31"), "startDate": Self.iso("2026-01-01")])
        let burst = (4 ... 17).map { Self.day("2026-12-\($0 < 10 ? "0" : "")\($0)", 1) }
        let sp = try #require(Self.plan(slow, burst))
        #expect(sp.pace == .along(.init(state: .behind, expected: 23.013698630136986, shown: 23, behindBy: 9,
                                        remaining: 10, daysLeft: 15, elapsed: 351, span: 365, projected: 14)))
        #expect(GoalPace.paceRows(sp, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en).first
            == .init(title: "At this rate", value: "14 books by Dec 31"))

        var frontGoal = try #require(slow.goal).raw
        frontGoal["checkpoints"] = [["value": 20, "date": Self.stamp("2026-03-31")]]
        let front = Self.books(frontGoal)
        let jun30 = Self.at("2026-06-30T12:00:00Z")
        let fp = try #require(Self.plan(front, [Self.day("2026-01-10", 20)], jun30))
        #expect(fp.points == [.init(x: 0, y: 0), .init(x: 90, y: 20), .init(x: 365, y: 24)])
        #expect(fp.t == 180)
        #expect(fp.pace == .along(.init(state: .behind, expected: 21.30909090909091, shown: 21, behindBy: 1, remaining: 4,
                                        daysLeft: 185, elapsed: 181, span: 365, projected: 40, reachDay: "2026-08-06")))
        #expect(GoalPace.paceRows(fp, fig: Self.fb, now: jun30, cal: Self.london, locale: Self.en)
            == [.init(title: "To get there", value: "4 books in 6 months")])
    }

    // MARK: The days and the words (computed; London)

    @Test func days() {
        let cal = Self.london
        #expect(GoalPace.daysFrom("2026-03-28", "2026-03-30", cal: cal) == 2)
        #expect(GoalPace.daysFrom("2026-10-24", "2026-10-26", cal: cal) == 2)
        #expect(GoalPace.daysFrom("2026-12-31", "2026-01-01", cal: cal) == -364)
        #expect(GoalPace.addDays("2026-03-28", 2, cal: cal) == "2026-03-30")
        #expect(GoalPace.addDays("2026-10-25", 1, cal: cal) == "2026-10-26")
        #expect(GoalPace.addDays("2026-03-01", -1, cal: cal) == "2026-02-28")
        #expect(GoalPace.addDays("2024-02-28", 1, cal: cal) == "2024-02-29")
        #expect(GoalPace.addDays("2026-12-31", 1, cal: cal) == "2027-01-01")
        // C-237: JS NaN and 'NaN-NaN-NaN'.
        #expect(GoalPace.daysFrom("2026-12-01", "2026-12-31x", cal: cal) == nil)
        #expect(GoalPace.daysFrom("2026-12-1", "2026-12-31", cal: cal) == nil)
        #expect(GoalPace.daysFrom("2026-12-01", "2026-13-45", cal: cal) == nil)
        #expect(GoalPace.addDays("2026-13-45", 1, cal: cal) == nil)
        // C-239's keys: V8 reads them (17, -273, 17), Swift doesn't.
        for k in ["2026-10-18(T00:00", "2026-(10-18", "2026-10-18\0"] {
            #expect(GoalPace.daysFrom("2026-10-01", k, cal: cal) == nil)
            #expect(GoalPace.addDays(k, 1, cal: cal) == nil)
        }
        // A day that rolls reads as the day it rolls to, in both runtimes.
        #expect(GoalPace.daysFrom("2026-02-01", "2026-02-30", cal: cal) == 29)
        #expect(GoalPace.daysFrom("2026-11-31", "2026-12-31", cal: cal) == 30)
        #expect(GoalPace.addDays("2026-02-30", 0, cal: cal) == "2026-03-02")
    }

    @Test func aDayThatDoesNotParse() throws {
        // C-237: a reading dated '2026-12-1' becomes the origin; the JS line
        // ends at NaN and prints "5.0 kg in NaN months".
        let plan = try #require(Self.plan(Self.weight(Self.weightGoal), [Self.day("2026-12-1", 800)]))
        #expect(plan.originDay == "2026-12-1")
        #expect(plan.points == [])
        #expect(plan.t == 0)
        #expect(plan.pace == nil)
        #expect(GoalPace.paceLine(plan, fig: Self.fk, now: Self.NOW, cal: Self.london, locale: Self.en) == "")
        #expect(GoalPace.paceRows(plan, fig: Self.fk, now: Self.NOW, cal: Self.london, locale: Self.en) == [])
        // A met plan reached on such a day: the JS's paceRows throws.
        let met = try #require(Self.plan(Self.T, Self.BOOK_DAYS + [Self.day("junk", 5)]))
        #expect(met.met)
        #expect(met.reachedOn == "junk")
        #expect(GoalPace.paceRows(met, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en) == [])
    }

    @Test func lineAtAndPaceAlong() {
        #expect(GoalPace.lineAt([], 3) == nil)
        let line: [GoalPace.PlanPoint] = [.init(x: 0, y: 3), .init(x: 10, y: 13)]
        #expect([GoalPace.lineAt(line, -1), GoalPace.lineAt(line, 4), GoalPace.lineAt(line, 12)] == [3, 7, 13])
        #expect(GoalPace.lineAt([.init(x: 0, y: 3), .init(x: 0, y: 8), .init(x: 10, y: 13)], 0) == 3)

        #expect(GoalPace.paceAlong(points: [.init(x: 0, y: 0), .init(x: 100, y: 100)], t: 49, current: 60, baseline: 0,
                                   target: 100, today: "2026-06-01", cal: Self.london)
            == .init(state: .on, expected: 49, shown: 49, behindBy: 0, remaining: 40, daysLeft: 51, elapsed: 50,
                     span: 100, projected: 120, reachDay: "2026-07-05"))
        #expect(GoalPace.paceAlong(points: [.init(x: 0, y: 10), .init(x: 10, y: 0)], t: 5, current: 5, baseline: 10,
                                   target: 0, direction: "decrease", whole: true, cal: Self.london)
            == .init(state: .on, expected: 5, shown: 5, behindBy: 0, remaining: 5, daysLeft: 5, elapsed: 6, span: 10,
                     projected: 2))
        #expect(GoalPace.paceAlong(points: [.init(x: 0, y: 3), .init(x: 181, y: 10), .init(x: 365, y: 24)], t: 350,
                                   current: 23, baseline: 3, target: 24, whole: true, today: "2026-12-17",
                                   cal: Self.london) == Self.booksPace)
    }

    @Test func dayAndWhenText() {
        func d(_ day: String?) -> String { GoalPace.dayText(day, now: Self.NOW, cal: Self.london, locale: Self.en) }
        func w(_ day: String?) -> String { GoalPace.whenText(day, now: Self.NOW, cal: Self.london, locale: Self.en) }
        #expect([d("2026-12-31"), d("2027-01-02"), d(""), d("junk"), d("2026-12-1"), d("2026-13-01"), d(nil)]
            == ["Dec 31", "Jan 2, 2027", "", "", "", "", ""])
        #expect([w("2026-12-17"), w("2026-12-16"), w("2026-12-15"), w("2025-12-16"), w(nil)]
            == ["today", "yesterday", "Dec 15", "Dec 16, 2025", ""])
        // Gregorian before 1582 too (Node).
        #expect([d("0050-06-15"), w("1582-10-14"), d("1500-02-28")] == ["Jun 15, 50", "Oct 14, 1582", "Feb 28, 1500"])
    }

    /// A plan in 1500 (Node): its rows' and checkpoints' days are Gregorian.
    @Test func aPlanBefore1582() throws {
        let t = Self.books(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                            "deadline": "1500-12-31T12:00:00.000Z", "startDate": "1500-01-01T12:00:00.000Z",
                            "checkpoints": [["value": 10, "date": "1500-03-01T12:00:00.000Z"]]])
        let now = Self.at("1500-06-01T12:00:00Z")
        func rows(_ p: GoalPace.Plan, _ now: Date) -> [String] {
            GoalPace.paceRows(p, fig: Self.fb, now: now, cal: Self.london, locale: Self.en).map(\.value)
        }
        let behind = try #require(Self.plan(t, [Self.day("1500-01-10", 2)], now))
        #expect(rows(behind, now).first == "4 books by Dec 31")
        #expect(rows(behind, Self.NOW).first == "4 books by Dec 31, 1500")
        #expect(GoalPace.paceLine(behind, fig: Self.fb, now: now, cal: Self.london, locale: Self.en)
            == "6 books behind the pace for Dec 31.")
        let met = try #require(Self.plan(t, [Self.day("1500-01-10", 2), Self.day("1500-05-20", 22)], now))
        #expect(rows(met, Self.NOW) == ["May 20, 1500"])
        let row = GoalPace.checkpointRow(met, met.checkpoints[0], fig: Self.fb, now: now, cal: Self.london, locale: Self.en)
        #expect(row.title == "10 books by Mar 1" && row.value == "Reached May 20")
    }

    @Test func startDayAndAggregations() {
        let bare = Self.record("number", ["unit": "books", "scale": 0,
                                          "goal": ["type": "reach", "aggregation": "sum", "targetValue": 24]])
        #expect(GoalPace.planStartDay(bare, days: [.init(date: "2026-02-02", value: 1)], now: Self.NOW, cal: Self.london)
            == "2026-02-02")
        #expect(GoalPace.planStartDay(bare, now: Self.NOW, cal: Self.london) == "2026-12-17")
        #expect(GoalPace.planStartDay(nil, now: Self.NOW, cal: Self.london) == "2026-12-17")

        let journal = Self.journalOf(["type": "reach", "basis": "count", "targetValue": 30])
        let w = Self.weight(Self.weightGoal)
        #expect([GoalPace.reachAggOf(journal), GoalPace.reachAggOf(w), GoalPace.reachAggOf(Self.books(["type": "reach"]))]
            == ["sum", "latest", "latest"])
        let clock = Self.clockOf(["type": "reach", "aggregation": "sum", "targetValue": 36000])
        #expect([GoalPace.countsWhole(Self.T), GoalPace.countsWhole(w), GoalPace.countsWhole(journal),
                 GoalPace.countsWhole(clock)] == [true, false, true, false])
        func pages(_ fields: JSONValue, _ goal: JSONObject) -> TrackerRef {
            Self.record("dataset", ["name": "Reading", "fields": fields, "goal": .object(goal)], rkey: "d")
        }
        let field: JSONObject = ["type": "reach", "basis": "field", "key": "pages", "aggregation": "sum",
                                 "targetValue": 500]
        #expect(GoalPace.countsWhole(pages([["key": "pages", "type": "number", "unit": "pages", "scale": 0]], field)))
        #expect(!GoalPace.countsWhole(pages([["key": "pages", "type": "number", "unit": "pages", "scale": 1]], field)))
        #expect(!GoalPace.countsWhole(pages([["key": "title", "type": "text"]], field)))
        #expect(!GoalPace.countsWhole(pages([["key": "pages", "type": "number", "scale": 0]],
                                            ["type": "reach", "basis": "rollup", "key": "pages", "targetValue": 5])))
        #expect(GoalPace.readsPerDay(Self.books(["type": "reach", "aggregation": "latest", "period": "day"])))
        #expect(!GoalPace.readsPerDay(Self.books(["type": "reach", "aggregation": "latest", "period": "day",
                                                  "direction": "decrease"])))
    }

    // MARK: Pinned from the differential run (Node 22, Europe/London)

    /// A checkpoint whose value isn't a number sorts by its date alone,
    /// and V8's sort keeps the rest where its comparator puts them.
    @Test func checkpointsThatAreNotNumbers() {
        let list: [JSONObject] = [["i": 0, "value": "x", "date": "2026-03-01"], ["i": 1, "value": 5],
                                  ["i": 2, "value": 3, "date": "2026-02-01"], ["i": 3, "value": "y"],
                                  ["i": 4, "value": 3], ["i": 5, "value": 3, "date": "2026-01-01"]]
        func ids(_ direction: String) -> [Int] {
            GoalPace.orderCheckpoints(list, direction: direction).map { Int(jsNumber($0["i"])) }
        }
        #expect(ids("increase") == [5, 2, 0, 4, 1, 3])
        #expect(ids("decrease") == [0, 1, 5, 2, 3, 4])
    }

    /// A deadline stamped on a day that doesn't exist reaches the plan as
    /// `2026-13-45` (its noon stamp passes `stampDay`): the JS line ends at
    /// NaN and its pace reads "behind" with NaN days left; Swift draws no
    /// line and says no pace (C-237). The checkpoints still read.
    @Test func aDeadlineOnNoDay() throws {
        let p = try #require(Self.plan(Self.books(Self.booksGoal(["deadline": "2026-13-45T12:00:00Z"])), Self.BOOK_DAYS))
        #expect(p.deadlineDay == "2026-13-45")
        #expect(p.end == .init(day: "2026-13-45", value: 24))
        #expect(p.points.isEmpty && p.t == 0 && p.pace == nil)
        #expect(p.checkpoints.map { [$0.state.rawValue, $0.reachedOn ?? "-"] }
            == [["reached", "2026-04-10"], ["reached", "2026-09-10"]])
        #expect(GoalPace.paceRows(p, fig: Self.fb, now: Self.NOW, cal: Self.london, locale: Self.en) == [])
    }

    /// A checkpoint stamped on a day that doesn't exist sorts after the
    /// deadline as text, so it shapes nothing (as in the JS); one on a day
    /// that rolls (30 Feb) reads as 2 March in both.
    @Test func aCheckpointOnNoDay() throws {
        let none = try #require(Self.plan(Self.books(Self.booksGoal([
            "checkpoints": [["value": 10, "date": "2026-13-45T12:00:00Z"], ["value": 20, "date": Self.iso("2026-09-30")]],
        ])), Self.BOOK_DAYS))
        #expect(none.points == [.init(x: 0, y: 3), .init(x: 273, y: 20), .init(x: 365, y: 24)])
        #expect(none.t == 350)
        #expect(Self.along(none) == .init(state: .on, expected: 23.347826086956523, shown: 23, behindBy: 0, remaining: 1,
                                          daysLeft: 15, elapsed: 351, span: 365, projected: 23, reachDay: nil))
        #expect(none.checkpoints.map { [$0.date ?? "-", $0.state.rawValue] }
            == [["2026-13-45", "reached"], ["2026-09-30", "reached"]])

        let rolls = try #require(Self.plan(Self.books(Self.booksGoal([
            "checkpoints": [["value": 10, "date": "2026-02-30T12:00:00Z"]],
        ])), Self.BOOK_DAYS))
        #expect(rolls.points == [.init(x: 0, y: 3), .init(x: 61, y: 7), .init(x: 365, y: 24)])
        #expect(Self.along(rolls)?.expected == 23.161184210526315)
    }

    /// A reading dated with a key V8 reads and Swift doesn't (C-239)
    /// becomes the origin: the JS draws `[(0, 80), (75, 75)]`, behind by 2;
    /// Swift meets it as C-237's key and draws no line.
    @Test func anOriginOnC239sKey() throws {
        for key in ["2026-10-18\0", "2026-10-18(T00:00"] {
            let p = try #require(Self.plan(Self.weight(Self.weightGoal),
                                           [Self.day(key, 800), Self.day("2026-11-15", 790), Self.day("2026-12-15", 780)]))
            #expect(p.originDay == key && p.baseline == 80)
            #expect(p.points.isEmpty && p.t == 0 && p.pace == nil)
        }
    }

    // MARK: Pinned by K2.2e's verification (Node 22; London unless named)

    /// An aggregation that isn't a string names no word (`['sum'] !==
    /// 'sum'`): `reachAggOf` and the plan's `agg` are `""`, so the goal
    /// counts everything though it asks to count from its start, and its
    /// figure reads as the latest (Node: current 1, behind by 22).
    @Test func anAggregationThatIsNotAString() throws {
        let t = Self.books(Self.booksGoal(["aggregation": ["sum"], "countFrom": "start"], drop: ["checkpoints"]))
        #expect(GoalPace.reachAggOf(t) == "")
        #expect(GoalPace.buildsOverTime(t))
        let plan = try #require(Self.plan(t, Self.BOOK_DAYS))
        #expect(plan.agg == "")
        #expect(plan.countFrom == nil)
        #expect(plan.current == 1 && plan.baseline == 3 && plan.whole)
        #expect(plan.points == [.init(x: 0, y: 3), .init(x: 365, y: 24)])
        #expect(plan.pace == .along(.init(state: .behind, expected: 23.136986301369863, shown: 23, behindBy: 22,
                                          remaining: 23, daysLeft: 15, elapsed: 351, span: 365, projected: 0)))
        #expect(!GoalPace.canStartAgain(plan))
        // Start again writes no countFrom of its own; the goal's stays.
        let again = try #require(GoalPace.startAgainGoal(t, now: Self.NOW, cal: Self.london))
        #expect(Self.span(again) == ["2026-12-17", "2027-12-16"])
        #expect(again.raw["countFrom"] == "start")
        #expect(again.raw["aggregation"] == ["sum"])
    }

    /// Before the year 1000 the JS's `dayKey` doesn't pad the year, so
    /// today's key (`100-06-01`) doesn't parse: the JS's `t` is NaN, and a
    /// string compare calls the plan past. Swift draws no line and says no
    /// pace (C-237). The start's eve, `99-12-31` as text, sorts after
    /// every day, so the baseline counts them all, in both.
    @Test func aTodayThatDoesNotParse() throws {
        let t = Self.books(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                            "deadline": "0100-12-31T12:00:00.000Z", "startDate": "0100-01-01T12:00:00.000Z"])
        let p = try #require(Self.plan(t, [Self.day("0100-02-10", 2), Self.day("0100-03-10", 2)],
                                       Self.at("0100-06-01T12:00:00Z")))
        #expect([p.startDay, p.originDay, p.deadlineDay] == ["0100-01-01", "0100-01-01", "0100-12-31"])
        #expect(p.end == .init(day: "0100-12-31", value: 24))
        #expect(p.baseline == 4 && p.current == 4)
        #expect(p.points.isEmpty && p.t == 0 && p.pace == nil)
        // No pace, so no `past`: Start again is not offered (C-237), where
        // the JS's `past` offers it.
        #expect(!GoalPace.canStartAgain(p))
    }

    /// A By when `stampDay` reads as a local day in a year that isn't four
    /// digits, and today in one (04 §5.20): no line and no pace. The JS has a
    /// line to NaN and `behind` for all but the year 10000's By when.
    @Test(arguments: [
        ("0050-06-15T11:00:00.000Z", "2026-12-17T12:00:00Z", "2026-01-01", "50-06-15", "50-06-15", 0.0),
        ("+010000-12-31T12:00:00.000Z", "2026-12-17T12:00:00Z", "2026-01-01", "10000-12-31", nil, 0),
        ("2026-12-31T12:00:00.000Z", "+010000-06-01T12:00:00Z", "10000-06-01", "2026-12-31", "2026-12-31", 4),
        ("2026-12-31T12:00:00.000Z", "-000005-06-01T12:00:00Z", "-5-06-01", "2026-12-31", "2026-12-31", 4),
    ] as [(String, String, String, String, String?, Double)])
    func aDayInAYearNotOfFourDigits(_ by: String, _ now: String, _ origin: String, _ deadline: String, _ end: String?,
                                    _ baseline: Double) throws {
        let t = Self.books(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                            "deadline": .string(by), "startDate": "2026-01-01T12:00:00.000Z"])
        let p = try #require(Self.plan(t, [Self.day("2026-02-10", 2), Self.day("2026-03-10", 2)], Self.at(now)))
        #expect(p.startDay == origin && p.originDay == origin && p.deadlineDay == deadline)
        #expect(p.end == end.map { .init(day: $0, value: 24) })
        #expect(p.baseline == baseline && p.current == 4)
        #expect(p.points.isEmpty && p.t == 0 && p.pace == nil)
        #expect(!GoalPace.canStartAgain(p))
    }

    /// Start again from a plan in the year 50: `new Date(50, m, 1)` is in
    /// 1950, so no date is a whole number of months on and each moves by
    /// days. Read in the year 51, today's key has no day stamp, so the
    /// JS's dates are `undefined`: Swift drops the keys.
    @Test func startAgainFromATwoDigitYear() {
        let t = Self.books(["type": "reach", "aggregation": "sum", "targetValue": 24,
                            "deadline": "0050-12-31T12:00:00.000Z", "startDate": "0050-01-01T12:00:00.000Z",
                            "checkpoints": [["value": 10, "date": "0050-06-30T12:00:00.000Z"]]])
        #expect(Self.span(Self.restarted(t, Self.NOW)) == ["2026-12-17", "2027-12-16", "2027-06-15"])
        #expect(Self.restarted(t, Self.at("0051-01-03T12:00:00Z"))?.raw
            == ["type": "reach", "aggregation": "sum", "targetValue": 24, "checkpoints": [["value": 10]]])
    }

    /// Havana skipped the midnight that began 1 April 2012 (V8 reads the
    /// key at 01:00): the day after a March plan, a month on, and a plan
    /// across it (Node, TZ=America/Havana).
    @Test func aMonthThatBeginsWithNoMidnight() throws {
        let havana = JSCalendar(timeZone: TimeZone(identifier: "America/Havana")!)
        func at(_ iso: String) -> Date { JSDate.parse(iso, cal: havana)! }
        func books(_ goal: JSONObject) -> TrackerRef {
            Self.books(goal, ["createdAt": "2012-01-01T10:00:00Z"])
        }
        #expect(GoalPace.daysFrom("2012-03-31", "2012-04-02", cal: havana) == 2)
        #expect(GoalPace.addDays("2012-03-31", 1, cal: havana) == "2012-04-01")
        #expect(GoalPace.addDays("2012-04-01", -1, cal: havana) == "2012-03-31")

        let march = books(["type": "reach", "aggregation": "sum", "targetValue": 10,
                           "startDate": "2012-03-01T12:00:00.000Z", "deadline": "2012-03-31T12:00:00.000Z",
                           "checkpoints": [["value": 5, "date": "2012-03-15T12:00:00.000Z"]]])
        #expect(GoalPace.restartedGoal(march, now: at("2012-04-02T12:00:00Z"), cal: havana)?.raw
            == ["type": "reach", "aggregation": "sum", "targetValue": 10, "startDate": "2012-04-01T12:00:00.000Z",
                "deadline": "2012-04-30T12:00:00.000Z",
                "checkpoints": [["value": 5, "date": "2012-04-15T12:00:00.000Z"]]])

        let spring = books(["type": "reach", "aggregation": "sum", "targetValue": 10,
                            "startDate": "2012-03-01T12:00:00.000Z", "deadline": "2012-04-30T12:00:00.000Z"])
        let plan = try #require(GoalPace.goalPlan(spring, entries: [Self.day("2012-03-05", 2), Self.day("2012-04-01", 3)],
                                                  now: at("2012-04-10T12:00:00Z"), cal: havana, viewer: Self.viewer))
        #expect(plan.points == [.init(x: 0, y: 0), .init(x: 61, y: 10)])
        #expect(plan.t == 40)
        #expect(plan.pace == .along(.init(state: .behind, expected: 6.557377049180328, shown: 6, behindBy: 1,
                                          remaining: 5, daysLeft: 21, elapsed: 41, span: 61, projected: 7)))
        #expect(Self.span(GoalPace.restartedGoal(spring, now: at("2012-05-03T12:00:00Z"), cal: havana))
            == ["2012-05-01", "2012-06-30"])
    }
}
