// What a tracker writes down as reached (`src/utils/reached.js`, D-44;
// docs/ios/port/04-utils-core.md §2.22): check-reached.mjs's cases, its days and
// its answers, and `Leveling.checkinXp`. Europe/London.

import Foundation
import Testing
@testable import TrackerKit

private let cal = LevelingTests.london
private let engine = GoalEngine(cal: cal, viewer: UnitsViewer(system: .metric, did: "did:plc:me"))
private let today = "2026-06-10"

private func at(_ day: String, _ hour: Int = 12) -> Date { cal.addingDays(0, to: cal.parseLocal(day: day)!).addingTimeInterval(Double(hour) * 3600) }
private func iso(_ day: String) -> String { ISOTime.string(at(day)) }

/// A device: some trackers, their logs, and a look after each change.
private struct Device {
    var trackers: [TrackerRef]
    var entries: [String: [EntryRef]] = [:]
    var last: CompletionSnapshot?
    var today = "2026-06-10"
    private var n = 0

    init(_ trackers: TrackerRef...) {
        self.trackers = trackers
        look()
    }

    @discardableResult mutating func look() -> Int {
        let now = at(today)
        let next = Completions(engine: engine, project: ProjectModel(engine: engine, log: .silent), metrics: Metrics(cal: cal))
            .snapshot(trackers, entries, now: now, prev: last)
        let changes = Reached(engine: engine).changes(before: last, after: next, trackers: trackers, entries: entries, now: now)
        for c in changes { edit(c.uri, ["reached": .array(c.reached)]) }
        last = next
        return changes.count
    }

    mutating func edit(_ uri: String, _ patch: JSONObject) {
        for i in trackers.indices where trackers[i].uri == uri {
            for (key, value) in patch { trackers[i].value[key] = value }
        }
    }
    mutating func edit(_ patch: JSONObject) { edit(trackers[0].uri, patch) }

    @discardableResult mutating func log(_ value: JSONValue = 1, _ extra: JSONObject = [:], tracker i: Int = 0) -> EntryRef {
        n += 1
        let e = LevelingTests.entry("e\(n)", ["date": .string(today), "value": value, "createdAt": .string(iso(today))].merging(extra) { $1 })
        entries[trackers[i].uri, default: []].append(e)
        look()
        return e
    }

    mutating func drop(_ e: EntryRef) {
        entries[trackers[0].uri]?.removeAll { $0.rkey == e.rkey }
        look()
    }

    func said(_ i: Int = 0) -> [String] {
        Reached.of(trackers[i]).map { "\($0["kind"]?.stringValue ?? "") \(Int(jsNumber($0["value"])))" }
    }
}

private func tracker(_ value: JSONObject, _ substrate: String = "number", _ id: String = "t") -> TrackerRef {
    let base: JSONObject = ["name": "T", "createdAt": "2026-01-01T12:00:00.000Z"]
    return LevelingTests.tracker(substrate, id, base.merging(substrate == "number" ? ["inputMethod": "value"] : [:]) { $1 }.merging(value) { $1 })
}

private func total(_ target: Int, _ more: JSONObject = [:]) -> JSONValue {
    .object(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": .int(target)].merging(more) { $1 })
}

private func steps(_ done: JSONValue...) -> JSONValue {
    .array(done.enumerated().map { i, x in
        .object(["id": .string("s\(i)"), "title": .string("S\(i)")].merging(x.stringValue == nil ? ["done": x] : ["trackerUri": x]) { $1 })
    })
}

@Suite struct ReachedTests {
    @Test func aTotalIsWrittenOnce() {
        var d = Device(tracker(["goal": total(30), "scale": 1]))
        d.log(20)
        #expect(d.said() == [])
        d.log(10, ["date": "2026-06-09"])
        #expect(Reached.of(d.trackers[0]) == [["kind": "goal", "value": 30, "at": .string(iso(today))]])
        d.log(50)
        #expect(d.said() == ["goal 30"], "and not again")
    }

    @Test func nothingIsNewAtTheFirstLook() {
        var d = Device(tracker(["goal": total(1)]))
        d.last = nil
        d.entries = [d.trackers[0].uri: [LevelingTests.entry("a", ["date": .string(today), "value": 5])]]
        #expect(d.look() == 0 && d.said() == [])
    }

    @Test func anotherTargetOrPlanIsAnotherGoal() {
        let by: JSONObject = ["startDate": "2026-06-01T12:00:00.000Z", "deadline": "2026-06-30T12:00:00.000Z"]
        var d = Device(tracker(["goal": total(3, by)]))
        d.log(3)
        d.edit(["goal": total(5, by)])
        d.look()
        #expect(d.said() == ["goal 3"], "raising it takes nothing back")
        d.log(2, ["date": "2026-06-09"])
        #expect(d.said() == ["goal 3", "goal 5"])
        d.edit(["goal": .object(GoalPace.startAgainGoal(d.trackers[0], now: at(today), cal: cal)?.raw ?? [:])])
        d.look()
        d.today = "2026-06-20"
        d.log(5)
        #expect(d.said() == ["goal 3", "goal 5", "goal 5"], "started again")
        #expect(Reached.of(d.trackers[0]).map { String(($0["startDate"]?.stringValue ?? "").prefix(10)) } == ["2026-06-01", "2026-06-01", today])
    }

    @Test func metByEditingItIsNotReached() {
        var d = Device(tracker(["goal": total(10)]))
        d.log(4)
        for target in [4, 2] {
            d.edit(["goal": total(target)])
            #expect(d.look() == 0 && d.said() == [])
        }
    }

    @Test func everyCheckpointPassedAtOnce() {
        let start = "2026-01-01T12:00:00.000Z"
        let marks: JSONValue = [["value": 6, "name": "Spring"], ["value": 12, "date": "2026-06-30T12:00:00.000Z"], ["value": 18]]
        var d = Device(tracker(["goal": total(24, ["startDate": .string(start), "deadline": "2026-12-31T12:00:00.000Z", "checkpoints": marks]),
                                "inputMethod": "counter"]))
        d.log(13)
        #expect(d.said() == ["checkpoint 6", "checkpoint 12"])
        #expect(Reached.of(d.trackers[0]).first
            == ["kind": "checkpoint", "value": 6, "startDate": .string(start), "name": "Spring", "at": .string(iso(today))])
        d.today = "2026-06-11"
        d.log(11)
        #expect(d.said() == ["checkpoint 6", "checkpoint 12", "goal 24", "checkpoint 18"])
    }

    @Test func aFigureInAnotherScale() {
        var d = Device(tracker(["goal": total(20000, ["startDate": "2026-06-01T12:00:00.000Z", "deadline": "2026-07-01T12:00:00.000Z",
                                                      "checkpoints": [["value": 5500]]]), "scale": 3]))
        d.log(5500)
        #expect(d.said() == ["checkpoint 5500"])
    }

    @Test func takenBackTheSameDay() {
        var d = Device(tracker(["goal": total(3)]))
        d.drop(d.log(3))
        #expect(d.said() == [], "an Undo")
        let e = d.log(3)
        d.today = "2026-06-11"
        d.drop(e)
        #expect(d.said() == ["goal 3"], "the log deleted the next day")
        d.log(3)
        #expect(d.said() == ["goal 3"], "and reaching it again is the same goal")
    }

    @Test func theLogMustCount() {
        func reach(_ extra: JSONObject) -> Int {
            var d = Device(tracker(["goal": total(3)]))
            d.log(3, extra)
            return d.said().count
        }
        #expect(reach([:]) == 1)
        #expect(reach(["date": "2026-06-03"]) == 1 && reach(["date": "2026-06-02"]) == 0, "a week late, and more than a week")
        #expect(reach(["date": "2026-02-01", "backfill": true, "auto": true]) == 0 && reach(["backfill": true, "auto": true]) == 0)
        #expect(reach(["auto": true]) == 1, "another app’s own")
    }

    @Test func onlyAGoalThatBuildsUp() {
        let goals: [JSONValue] = [
            ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 1]],
            ["type": "reach", "aggregation": "mean", "direction": "increase", "targetValue": 1],
            total(1, ["scope": "current", "cadence": ["frequency": "weekly", "timesPerPeriod": 1]]),
            ["type": "range", "min": 0, "max": 9],
            ["type": "limit", "direction": "decrease", "targetValue": 9],
        ]
        for goal in goals {
            var d = Device(tracker(["goal": goal]))
            d.log(1)
            #expect(d.said() == [] && !Reached.canWrite(d.trackers[0]))
        }
        var water = Device(tracker(["goal": ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                                             "cadence": ["frequency": "daily", "timesPerPeriod": 1]], "inputMethod": "counter"]))
        water.log(8)
        #expect(water.said() == [], "eight glasses a day")
    }

    @Test func aReadingACountAndHours() {
        var weight = Device(tracker(["goal": ["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 700], "scale": 1]))
        weight.log(720, ["date": "2026-06-09"])
        weight.log(700)
        #expect(weight.said() == ["goal 700"])
        var pages = Device(tracker(["goal": total(2, ["basis": "count"]), "inputMethod": "note"], "list"))
        pages.log()
        pages.log()
        #expect(pages.said() == ["goal 2"])
        var hours = Device(tracker(["goal": total(7200), "inputMethod": "clock"], "time"))
        hours.log(3600)
        hours.log(3600)
        #expect(hours.said() == ["goal 7200"])
        var run = Device(tracker(["inputMethod": "form", "entryMode": "workout", "sport": "run",
                                  "fields": [["key": "moving", "label": "Moving time", "type": "duration", "unit": "s", "scale": 0]],
                                  "goal": total(3600, ["basis": "field", "key": "moving"])], "dataset"))
        run.log(.null, ["fields": [["key": "moving", "value": 3600]]])
        #expect(run.said() == ["goal 3600"], "a run’s moving time, which has no pace")
        #expect(!GoalPace.buildsOverTime(run.trackers[0], run.trackers[0].goal))
    }

    @Test func aProjectWithEveryStepDone() {
        var d = Device(tracker(["milestones": steps(true, false)], "project"))
        func now(_ milestones: JSONValue) -> [String] {
            d.edit(["milestones": milestones])
            d.look()
            return d.said()
        }
        #expect(now(steps(true, true)) == ["project 2"])
        #expect(now(steps(true, false)) == [], "a step unticked the same day")
        #expect(now(steps(true, true)) == ["project 2"])
        d.today = "2026-06-13"
        #expect(now(steps(true, true, false)) == ["project 2"], "a step added later")
        #expect(now(steps(true, true, true)) == ["project 2", "project 3"])
    }

    /// The tracker's record is public (D-26).
    @Test(arguments: [(nil, true), ("unlisted", true), ("private", false)] as [(String?, Bool)])
    func neverOneThatReadsAPrivateColumn(_ visibility: String?, _ isWritten: Bool) {
        var field: JSONObject = ["key": "kg", "label": "Weight", "type": "number", "scale": 0]
        if let visibility { field["visibility"] = .string(visibility) }
        let form = tracker(["inputMethod": "form", "fields": .array([.object(field)]), "goal": total(10, ["basis": "field", "key": "kg"])], "dataset", "form")
        var d = Device(form, tracker(["milestones": steps(true, .string(form.uri))], "project", "p"))
        d.log(.null, ["fields": [["key": "kg", "value": 10]]])
        #expect(d.said(0) == (isWritten ? ["goal 10"] : []) && d.said(1) == (isWritten ? ["project 2"] : []))
    }

    @Test func aFullListTakesNoMore() {
        let full = (0 ..< 500).map { i -> JSONValue in ["kind": "goal", "value": .int(100 + i), "at": "2026-01-01T12:00:00.000Z"] }
        var d = Device(tracker(["goal": total(3), "reached": .array(full)]))
        d.log(3)
        #expect(d.said().count == 500)
    }

    @Test func aChallengesTemplateNeverCarriesIt() {
        let t = tracker(["goal": total(3), "reached": [["kind": "goal", "value": 3, "at": "2026-01-01T12:00:00.000Z"]]])
        #expect(Challenge.templateFromTracker(t)["reached"] == nil)
    }

    // MARK: What a check-in earned

    @Test func aCheckinsXp() {
        let a = tracker(["goal": total(3)], "number", "a"), b = tracker([:], "number", "b")
        var d = Device(a, b)
        let early = d.log(1, tracker: 1)
        let began = "2026-06-10T18:00:00.000Z", evening = "2026-06-10T18:05:00.000Z"
        let e = d.log(3, ["createdAt": .string(evening)])
        d.edit(["reached": .array(Reached.of(d.trackers[0]).map { .object($0.merging(["at": .string(evening)]) { $1 }) })])
        let state = LevelingInput(trackers: d.trackers, entriesByTracker: d.entries), leveling = LevelingTests.leveling
        func earned(_ uris: Set<String>, _ rkeys: Set<String>, since: String? = began, until: String? = nil) -> Int {
            leveling.checkinXp(state, Leveling.CheckinAnswers(uris: uris, rkeys: rkeys, since: since, until: until))
        }
        #expect(earned([a.uri], [e.rkey]) == 110, "the day’s second tracker, and its goal")
        #expect(earned([a.uri, b.uri], [e.rkey, early.rkey]) == 110, "logged before it began")
        #expect(earned([], []) == 0)
        #expect(earned([a.uri], [e.rkey], until: "2026-06-10T18:01:00.000Z") == 110, "changed after it ended, still its own")
        #expect(earned([a.uri, b.uri], [e.rkey, early.rkey], since: nil) == 30, "with no start, its answers alone")

        var after = state
        let c = tracker([:], "number", "c")
        after.trackers.append(c)
        after.entriesByTracker = [a.uri: [e], b.uri: [], c.uri: [LevelingTests.entry("late", [
            "date": .string(today), "value": 1, "createdAt": "2026-06-10T21:00:00.000Z"])]]
        func morning(_ until: String?) -> Int {
            leveling.checkinXp(after, Leveling.CheckinAnswers(uris: [a.uri], rkeys: [e.rkey], since: began, until: until))
        }
        #expect(morning("2026-06-10T18:30:00.000Z") == 120 && morning(nil) == 110, "a log made after it takes nothing from it")
    }
}
