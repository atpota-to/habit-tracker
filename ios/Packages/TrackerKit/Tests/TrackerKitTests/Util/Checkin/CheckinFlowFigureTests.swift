// CheckinFlow's figures: a measured amount, a workout's rows and a goal's
// pace on the card and in the summary (docs/ios/port/04-utils-core.md §5.4's
// Phase 8 and P9.2 tables, from `scripts/check-checkin-flow.mjs`; the rest of
// §5.4 is `CheckinFlowTests`). Europe/London.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinFlowFigureTests {
    typealias A = CheckinFlowTests
    typealias B = CheckinBench
    typealias F = CheckinFlow
    typealias W = WorkoutFixtures

    let TODAY = B.TODAY
    let a: CheckinFlowAccount
    let run, strength: TrackerRef
    /// Run measured: metres at three places, its presets unlabelled.
    let mRun: TrackerRef
    let mRunE: [EntryRef]
    /// An open distance (no goal, no picks) and its last entry, 5230 m.
    let mOpen: TrackerRef
    let openE = [A.entry("a", ["date": "2026-10-16", "value": 5_230_000, "trackerKind": "number"])]

    init() throws {
        a = try CheckinFlowAccount()
        run = try a.tracker("Run")
        strength = try a.tracker("Strength")
        mRun = Self.measured(run)
        mRunE = Self.metres(a.entries(run))
        mOpen = A.with(mRun, ["presets": [], "goal": nil, "prompt": ""])
    }

    static func scaled(_ v: JSONValue?, _ by: Int) -> JSONValue? { v?.intValue.map { .int($0 * by) } }

    /// 59 (5.9 km at one place) is 5,900,000 (5900 m at three).
    static func metres(_ entries: [EntryRef]) -> [EntryRef] {
        entries.map { e in
            var e = e
            e.value["value"] = scaled(e.value["value"], 100_000)
            return e
        }
    }

    static func measured(_ t: TrackerRef) -> TrackerRef {
        let presets = (t.value["presets"]?.arrayValue ?? []).map { p -> JSONValue in
            var p = p.objectValue ?? [:]
            p["label"] = nil
            p["value"] = scaled(p["value"], 100_000)
            return .object(p)
        }
        var goal = t.value["goal"]?.objectValue ?? [:]
        goal["targetValue"] = scaled(goal["targetValue"], 100_000)
        return A.with(t, ["dimension": "distance", "unit": "m", "scale": 3, "presets": .array(presets), "goal": .object(goal)])
    }

    // MARK: Units (P8.1)

    @Test func measuredQuestions() {
        let bare = A.with(mRun, ["prompt": ""]), pinned = A.with(bare, ["unitOverride": "mi"])
        let metric = A.owner(run), imperial = A.owner(run, .imperial)
        #expect(metric.question(bare) == "How many km today?" && imperial.question(bare) == "How many mi today?")
        #expect(metric.question(mRun) == "How far did you run?")
        #expect(metric.question(pinned) == "How many mi today?" && imperial.question(pinned) == "How many mi today?")
        // Anyone else reads the counterpart of a pin.
        #expect(A.flow(did: "did:plc:someone-else").question(pinned) == "How many km today?")
        #expect(imperial.question(A.with(run, ["prompt": ""])) == "How many km today?")
        #expect(metric.step(mRun) == 0.1 && imperial.step(mRun) == 0.1)
    }

    @Test func measuredPicks() {
        let metric = A.owner(run), imperial = A.owner(run, .imperial)
        #expect(metric.amountPicks(mRun, mRunE, date: TODAY) == [
            A.pick(5, "5 km", stored: 5_000_000), A.pick(5.9, "5.9 km", "reaches 20", stored: 5_900_000),
            A.pick(10, "10 km", stored: 10_000_000),
        ])
        #expect(imperial.amountPicks(mRun, mRunE, date: TODAY) == [
            A.pick(3.11, "3.11 mi", stored: 5_000_000), A.pick(3.67, "3.67 mi", "reaches 12.43", stored: 5_900_000),
            A.pick(6.21, "6.21 mi", stored: 10_000_000),
        ])
        // A free-text amount is the same on imperial, with nothing stored.
        #expect(imperial.amountPicks(run, a.entries(run), date: TODAY)
            == [A.pick(5, "5 km"), A.pick(5.9, "5.9 km", "reaches 20"), A.pick(10, "10 km")])
    }

    @Test func measuredStarts() {
        let metric = A.owner(run), imperial = A.owner(run, .imperial)
        #expect(metric.amountStart(mRun, mRunE, date: TODAY) == 5.9 && imperial.amountStart(mRun, mRunE, date: TODAY) == 3.67)
        #expect(metric.amountStart(mOpen, openE, date: TODAY) == 5.23)
        #expect(metric.amountSeed(mRun, mRunE, date: TODAY) == AmountSeed(display: 5.9, stored: 5_900_000))
        #expect(imperial.amountSeed(mRun, mRunE, date: TODAY) == AmountSeed(display: 3.67, stored: 5_900_000))
        #expect(imperial.amountSeed(mOpen, openE, date: TODAY) == AmountSeed(display: 3.25, stored: 5_230_000))
        #expect(imperial.amountSeed(run, a.entries(run), date: TODAY) == nil)
    }

    @Test func measuredHeaders() {
        let metric = A.owner(run), imperial = A.owner(run, .imperial)
        #expect(metric.cardMeta(mRun, kind: .amount, entries: mRunE, date: TODAY) == "This week: 14.10 of 20 km")
        #expect(imperial.cardMeta(mRun, kind: .amount, entries: mRunE, date: TODAY) == "This week: 8.76 of 12.43 mi")
        #expect(metric.cardMeta(mOpen, kind: .amount, entries: openE, date: TODAY) == nil)
        let daily = A.with(mOpen, ["goal": ["type": "reach", "aggregation": "latest", "targetValue": 5_000_000]])
        #expect(metric.cardMeta(daily, kind: .amount, entries: openE, date: TODAY) == "Goal 5 km")
    }

    /// Tonight's Run, measured and answered.
    @Test func aMeasuredAnswer() throws {
        let done = try CheckinFlowAccount("evening:done")
        let ran = try done.tracker("Run"), t = Self.measured(ran), entries = Self.metres(done.entries(ran))
        let mine = entries.filter { $0.value["date"] == .string(TODAY) }
        let answer = AnswerInput(entries: mine, allEntries: entries, date: TODAY, today: TODAY)
        let metric = A.owner(t).answerReading(t, kind: .amount, answer: answer)
        #expect(metric.value == "5.90 km" && metric.extra == "20.00 of 20 this week")
        let imperial = A.owner(t, .imperial).answerReading(t, kind: .amount, answer: answer)
        #expect(imperial.strip == "3.67 mi" && imperial.extra == "12.43 of 12.43 this week")
        #expect(A.owner(t).amountPicks(t, entries, date: TODAY)[1] == A.pick(5.9, "5.9 km", "reaches 20", stored: 5_900_000))
        #expect(A.owner(t).amountSeed(t, entries, date: TODAY) == AmountSeed(display: 5.9, stored: 5_900_000))
    }

    @Test func aMeasuredColumn() throws {
        // 800 (80 kg at one place) is 800,000 (80,000 g at one).
        let columns = (strength.value["fields"]?.arrayValue ?? []).map { f -> JSONValue in
            guard var f = f.objectValue, f["key"] == "weight" else { return f }
            (f["dimension"], f["unit"], f["scale"]) = ("mass", "g", 1)
            return .object(f)
        }
        let t = A.with(strength, ["fields": .array(columns)])
        let previous = try #require(F.lastSessionBefore(a.entries(strength), date: TODAY))
        let rows = previous.rows.map { e in
            var e = e
            e.value["fields"] = .array((e.value["fields"]?.arrayValue ?? []).map { f in
                guard var f = f.objectValue, f["key"] == "weight" else { return f }
                f["value"] = Self.scaled(f["value"], 1000)
                return .object(f)
            })
            return e
        }
        let metric = A.owner(t), imperial = A.owner(t, .imperial)
        #expect(metric.rowDetail(A.fields(t), rows[0], tracker: t) == "Squat · 5 × 5 · 80.0 kg")
        #expect(metric.sessionRows(t, rows).map(\.detail) == ["5 × 5 · 80.0 kg", "5 × 5 · 55.0 kg"])
        #expect(imperial.rowDetail(A.fields(t), rows[0], tracker: t) == "Squat · 5 × 5 · 176.4 lb")
        #expect(imperial.rowDetail(A.fields(strength), previous.rows[0]) == "Squat · 5 × 5 · 80 kg")
    }

    // MARK: Workouts (P8.5)

    let wRun = W.workout("run"), wSwim = W.workout("swim"), wRide = W.workout("ride")
    let tenK = A.row("3w1", "2026-10-15", ["distance": 10_200_000, "moving": 3130])
    let fiveK = A.row("3w2", "2026-10-15", ["distance": 5_000_000, "moving": 1500])

    @Test func aWorkoutsWords() throws {
        let us = A.flow()
        #expect(F.cardKind(wRun) == .workout)
        #expect(us.question(wRun) == "Did you run today?")
        #expect(us.question(wRun, kind: .workout, day: "yesterday") == "Did you run yesterday?")
        #expect(us.question(wSwim, kind: .workout, day: "Thursday") == "Did you swim on Thursday?")
        let own = A.with(wRun, ["prompt": "Out on the roads today?"])
        #expect(us.question(own) == "Out on the roads today?")
        #expect(us.question(own, kind: .workout, day: "yesterday") == "Out on the roads yesterday?")
        // New tracker's preview: a shape with no columns.
        let shape = A.made("dataset", ["name": "Running", "unit": "", "vocabulary": [], "entryMode": "workout", "sport": "run"])
        #expect(us.question(shape) == "Did you run today?")
        #expect(us.question(A.with(shape, ["name": "Rowing", "sport": "row"])) == "Did you row today?")
        #expect(us.question(A.with(shape, ["name": "Track", "sport": "skate"])) == "Did you work out today?")
        #expect(us.question(A.with(shape, ["name": "Track", "sport": nil])) == "Did you work out today?")
        #expect(F.noLabel(wRun) == "No run today")
        #expect(F.noLabel(wSwim, kind: .workout, day: "Thursday") == "No swim on Thursday")
        #expect(F.noLabel(wRide, kind: .workout, day: "yesterday") == "No ride yesterday")
        let skipped = AnswerInput(status: .skipped, date: "2026-10-17", today: TODAY)
        #expect(us.answerReading(wRun, kind: .workout, answer: skipped).value == "No run yesterday")
        #expect(F.footHint(.workout, wRun, rows: 2) == "Each run is saved on its own")
        #expect(F.footHint(.workout, wSwim, rows: 3) == "Each swim is saved on its own")
        #expect(F.footHint(.workout, wRun, rows: 1) == nil)
    }

    /// A form of lifts and a plain form keep their own words.
    @Test func otherForms() throws {
        let sets = A.with(wRun, ["fields": .array((wRun.value["fields"]?.arrayValue ?? [])
                                     + [["key": "sets", "label": "Sets", "type": "number"]])])
        #expect(F.isLiftForm(strength) && !F.isLiftForm(wRun) && !F.isLiftForm(sets))
        #expect(F.noLabel(strength) == "No training today")
        #expect(F.footHint(.workout, strength, rows: 2) == "Each lift is saved as its own row")
        let ride = try CheckinFlowAccount("metrics,private-fields").tracker("Ride")
        #expect(F.noLabel(ride) == "No ride today")
        #expect(F.footHint(.workout, ride, rows: 2) == "Each row is saved on its own")
        #expect(A.flow().question(A.with(ride, ["prompt": ""])) == "Ride today?")
    }

    @Test func aWorkoutsRows() {
        let metric = A.owner(wRun), imperial = A.owner(wRun, .imperial)
        func rows(_ flow: CheckinFlow, _ t: TrackerRef, _ entries: [EntryRef]) -> [[String]] {
            flow.sessionRows(t, entries).map { [$0.id, $0.name, $0.detail] }
        }
        #expect(rows(metric, wRun, [tenK, fiveK])
            == [["3w1", "Run", "10.2 km · 52:10 · 5:07 /km"], ["3w2", "Run 2", "5 km · 25:00 · 5:00 /km"]])
        let swim = A.row("3s", "2026-10-15", ["distance": 1_500_000, "moving": 1680])
        #expect(rows(metric, wSwim, [swim]).first?.last == "1,500 m · 28:00 · 1:52 /100 m")
        #expect(rows(imperial, wRun, [tenK]).first?.last == "6.34 mi · 52:10 · 8:14 /mi")
        #expect(rows(metric, strength, Array(a.entries(strength).prefix(1))).first?[1]
            == a.entries(strength).first?.value["fields"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)

        func read(_ t: TrackerRef, _ answer: AnswerInput) -> AnswerReading { metric.answerReading(t, kind: .workout, answer: answer) }
        #expect(read(wRun, AnswerInput(entries: [tenK])).value == "10.2 km · 52:10 · 5:07 /km")
        #expect(read(wRun, AnswerInput(entries: [tenK, fiveK])) == A.read("2 runs", "2 runs"))
        #expect(read(wRun, AnswerInput(entries: [tenK], previous: ("2026-10-15", [tenK]), date: TODAY, today: TODAY)).value
            == "Same as Thursday")
        let ridden = A.row("3r", TODAY, ["distance": 24_300_000, "moving": 3600])
        #expect(read(wRide, AnswerInput(entries: [ridden])).value == "24.3 km · 1:00:00 · 24.3 km/h")
    }

    /// The week so far, leaving out the card's own day and last week.
    @Test func aWeeklyDistance() {
        func weekly(_ t: TrackerRef, _ sport: String) -> TrackerRef {
            A.with(t, ["goal": .object(Workout.weeklyDistanceGoal(Workout.sportEntry(sport), system: .metric))])
        }
        let goal = weekly(wRun, "run")
        let week = [("2026-10-12", 10_200_000), ("2026-10-14", 7_100_000), (TODAY, 5_000_000), ("2026-10-11", 9_000_000)]
            .map { A.row($0, $0, ["distance": $1]) }
        let metric = A.owner(wRun), imperial = A.owner(wRun, .imperial)
        #expect(metric.cardMeta(goal, kind: .workout, entries: week, date: TODAY) == "This week: 17.3 of 20 km")
        #expect(imperial.cardMeta(goal, kind: .workout, entries: week, date: TODAY) == "This week: 10.75 of 12.43 mi")
        #expect(metric.cardMeta(wRun, kind: .workout, entries: week, date: TODAY) == nil)
        let kept = weekly(W.workout("run", fieldExtra: ["distance": ["visibility": "private"]]), "run")
        #expect(metric.cardMeta(kept, kind: .workout, entries: week, date: TODAY) == nil)
        #expect(metric.cardMeta(weekly(wSwim, "swim"), kind: .workout, entries: [A.row("s", "2026-10-13", ["distance": 3_500_000])],
                                date: TODAY) == "This week: 3,500 of 5,000 m")
        #expect(metric.cardMeta(strength, kind: .workout, entries: a.entries(strength), date: TODAY) == "2 of 3 this week")
    }

    // MARK: Pace (P9.2)

    /// Thursday 17 December 2026.
    static let P_TODAY = "2026-12-17"

    static func pday(_ date: String, _ value: Int) -> EntryRef { A.entry(date, ["date": .string(date), "value": .int(value)]) }
    static func stamp(_ day: String) -> JSONValue { .string(Dates.dayStamp(day)!) }
    static func month(_ m: Int, _ day: String) -> String { "2026-\(m < 10 ? "0" : "")\(m)-\(day)" }

    /// Three before the plan, then 2 a month to August and 1 a month after:
    /// 23 by 10 December.
    static let P_BOOKS = [pday("2025-09-01", 3)] + (1 ... 12).map { pday(month($0, "10"), $0 <= 8 ? 2 : 1) }

    static let booksGoal: JSONObject = [
        "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24, "deadline": stamp("2026-12-31"),
        "startDate": stamp("2026-01-01"),
        "checkpoints": [["value": 10, "date": stamp("2026-06-30")], ["value": 20, "name": "Almost there"]],
    ]

    static func number(_ goal: JSONObject, _ over: KeyValuePairs<String, JSONValue?> = [:]) -> TrackerRef {
        A.with(A.made("number", ["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0, "visibility": "public",
                                 "createdAt": "2025-06-01T10:00:00Z", "goal": .object(goal)]), over)
    }

    static func books(_ over: KeyValuePairs<String, JSONValue?> = [:]) -> TrackerRef {
        var goal = booksGoal
        for (key, value) in over { goal[key] = value }
        return number(goal)
    }

    static let pBooks = books()

    func meta(_ t: TrackerRef, _ entries: [EntryRef], _ date: String = P_TODAY, partsState: PartsState = PartsState()) -> String? {
        A.flow().cardMeta(t, kind: F.cardKind(t), entries: entries, date: date, partsState: partsState)
    }

    @Test func paceOnACard() {
        let (B, t) = (Self.P_BOOKS, Self.pBooks)
        #expect(F.cardKind(t) == .amount)
        #expect(meta(t, B) == "23 of 24 books, on pace")
        #expect(meta(t, Array(B.prefix(9))) == "19 of 24 books, 3 books behind the pace")
        // As of the day before the card's: answering doesn't move it.
        #expect(meta(t, B + [Self.pday(Self.P_TODAY, 1)]) == "23 of 24 books, on pace")
        #expect(meta(t, B, "2027-01-05") == "23 of 24 books, past Dec 31, 2026")
        #expect(meta(t, B + [Self.pday("2026-12-14", 2)]) == "25 of 24 books")
        #expect(meta(Self.books(["startDate": Self.stamp("2026-12-17"), "checkpoints": nil]), B) == "23 of 24 books")
        #expect(A.flow().cardMeta(t, kind: .project, entries: B, date: Self.P_TODAY) == nil)
        // A total in all with no plan is no day's target.
        #expect(meta(Self.books(["deadline": nil, "checkpoints": nil, "startDate": nil]), B) == nil)
        let pushups = Self.number(["type": "reach", "aggregation": "sum", "targetValue": 3000],
                                  ["inputMethod": "counter", "unit": "push-ups"])
        #expect(F.cardKind(pushups) == .count && meta(pushups, []) == nil)
    }

    @Test func paceOfAJournalAndAClock() {
        let days = (1 ... 8).map { "2026-11-\($0 * 3 < 10 ? "0" : "")\($0 * 3)" } + ["2026-12-02", "2026-12-04", "2026-12-08", "2026-12-16"]
        let notes = days.map { A.entry($0, ["date": .string($0), "value": 1, "note": "A sketch"]) }
        let sketches = A.made("list", [
            "name": "Sketches", "inputMethod": "note", "visibility": "public", "createdAt": "2026-10-20T10:00:00Z",
            "goal": ["type": "reach", "basis": "count", "targetValue": 30, "deadline": Self.stamp("2026-12-31"),
                     "startDate": Self.stamp("2026-11-01"),
                     "checkpoints": [["value": 25], ["value": 20, "date": Self.stamp("2026-12-15")],
                                     ["value": 10, "date": Self.stamp("2026-11-30")]]],
        ])
        #expect(meta(sketches, notes) == "12 of 30 notes, on pace")
        #expect(meta(sketches, Array(notes.dropLast())) == "11 of 30 notes, 1 note behind the pace")
        #expect(A.flow("en_GB").cardMeta(A.with(sketches, ["goal": nil]), kind: .note, entries: notes, date: Self.P_TODAY)
            == "Last note yesterday")

        let piano = A.made("time", [
            "name": "Piano", "inputMethod": "clock", "visibility": "public", "createdAt": "2026-01-01T10:00:00Z", "categories": [],
            "goal": ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 360_000,
                     "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-01-01")],
        ])
        let sessions = (1 ... 12).map {
            A.entry("s\($0)", ["date": .string(Self.month($0, "05")), "value": .int(7 * 3600), "trackerKind": "time"])
        }
        #expect(meta(piano, sessions) == "84h of 100h, 11h 53m behind the pace")
    }

    /// A goal over a private column says nothing until the parts are read,
    /// never a figure short.
    @Test func paceOverAPrivateColumn() {
        let form = A.made("dataset", [
            "name": "Push-ups", "inputMethod": "form", "visibility": "public", "createdAt": "2026-01-01T10:00:00Z",
            "fields": [["key": "reps", "label": "Reps", "type": "number", "scale": 0, "unit": "reps", "visibility": "private"]],
            "goal": ["type": "reach", "basis": "field", "key": "reps", "aggregation": "sum", "targetValue": 3000,
                     "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-01-01")],
        ])
        let rows = (1 ... 12).map { A.row("r\($0)", Self.month($0, "05"), ["reps": 200]) }
        let READ = PartsState(read: true, reachable: true)
        #expect(meta(form, rows) == nil)
        #expect(meta(form, rows, partsState: READ) == "2,400 of 3,000 reps, 476 reps behind the pace")
        let today = A.row("rt", Self.P_TODAY, ["reps": 50])
        var answer = AnswerInput(entries: [today], allEntries: rows + [today], date: Self.P_TODAY, today: Self.P_TODAY, pace: true)
        #expect(A.flow().answerReading(form, kind: .workout, answer: answer) == A.read("Row 1", "Row 1"))
        answer.partsState = READ
        #expect(A.flow().answerReading(form, kind: .workout, answer: answer).extra == "426 reps behind the pace")
    }

    @Test func paceInTheSummary() {
        let us = A.flow(), today = Self.pday(Self.P_TODAY, 1)
        func read(_ all: [EntryRef], pace: Bool = true, now: Date? = nil, status: AnswerStatus = .answered, _ t: TrackerRef = Self.pBooks)
            -> AnswerReading {
            us.answerReading(t, kind: .amount, answer: AnswerInput(status: status, entries: status == .answered ? [today] : [],
                                                                   allEntries: all, date: Self.P_TODAY, today: Self.P_TODAY,
                                                                   pace: pace, now: now))
        }
        let behind = Array(Self.P_BOOKS.prefix(9)) + [today]
        #expect(read(behind) == A.read("1 books", "1 books", "2 books behind the pace"))
        #expect(read(behind, pace: false) == A.read("1 books", "1 books"))
        #expect(read(behind, now: B.at(Self.P_TODAY, "21:00")).extra == "2 books behind the pace")
        #expect(read(Self.P_BOOKS + [today]).extra == nil)
        #expect(read([]).extra == nil)
        #expect(read(behind, status: .skipped) == A.read("no books today", "No books today"))
        let late = Self.pday("2027-01-05", 0)
        #expect(us.answerReading(Self.pBooks, kind: .amount, answer: AnswerInput(
            entries: [late], allEntries: Self.P_BOOKS + [late], date: "2027-01-05", today: "2027-01-05", pace: true))
            == A.read("0 books", "0 books", "1 books to go, past Dec 31, 2026"))
        #expect(read(behind, Self.books(["deadline": nil, "checkpoints": nil])).extra == nil)
    }

    /// A goal with no plan keeps its own words either way.
    @Test func noPlanNoPace() throws {
        let done = try CheckinFlowAccount("evening:done")
        let ran = try done.tracker("Run"), all = done.entries(ran), mine = all.filter { $0.value["date"] == .string(TODAY) }
        try #require(mine.count == 1)
        func read(_ pace: Bool) -> AnswerReading {
            A.flow().answerReading(ran, kind: .amount, answer: AnswerInput(entries: mine, allEntries: all, date: TODAY, today: TODAY,
                                                                           pace: pace))
        }
        #expect(read(true) == read(false) && read(true).extra == "20.0 of 20 this week")
    }

    /// A total in all, or over a week, a month or a year, is no day's target.
    @Test func aDaysTarget() {
        func target(_ goal: JSONObject, _ over: KeyValuePairs<String, JSONValue?> = [:]) -> Double? {
            F.dailyTarget(Self.number(goal, over))
        }
        func sum(_ n: Int, _ over: JSONObject = [:]) -> JSONObject {
            ["type": "reach", "aggregation": "sum", "targetValue": .int(n)].merging(over) { $1 }
        }
        #expect(F.dailyTarget(Self.pBooks) == nil && target(sum(24)) == nil)
        for period in ["month", "year", "week"] { #expect(target(sum(50, ["period": .string(period), "scope": "current"])) == nil) }
        #expect(target(sum(50, ["cadence": ["frequency": "monthly"]])) == nil)
        #expect(target(sum(55, ["period": "day", "scope": "current"]), ["scale": 1]) == 5.5)
        #expect(target(sum(5, ["cadence": ["frequency": "daily"]])) == 5)
        #expect(target(["type": "reach", "aggregation": "latest", "targetValue": 8], ["inputMethod": "counter"]) == 8)
        #expect(target(["type": "reach", "aggregation": "mean", "targetValue": 8]) == nil)
        #expect(target(["type": "streak", "cadence": ["frequency": "daily"]]) == nil)
    }
}
