// Completions: `src/utils/completions.js` (docs/ios/port/04-utils-core.md
// §2.18.3, §3.8, vectors §5.17; check-tracker-models "completions" and
// check-timeprojgame's private-field, checkpoint and signature groups).
// Europe/London; the floss streak is dated from the bench's day, since the
// moment is passed in.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CompletionsTests {
    typealias B = BenchFixtures
    typealias P = ProjectFixtures
    typealias G = GoalPaceTests
    static let c = Completions(engine: B.engine, project: ProjectModel(engine: B.engine, log: .silent),
                               metrics: Metrics(cal: B.london))

    static func snap(_ trackers: [TrackerRef], _ entries: [String: [EntryRef]], now: Date = B.now,
                     _ state: PartsState = PartsState(), prev: CompletionSnapshot? = nil) -> CompletionSnapshot {
        c.snapshot(trackers, entries, now: now, partsState: state, prev: prev)
    }

    // MARK: Goals, projects and streaks

    @Test func nothingIsNew() {
        let s = Self.snap(B.trackers, B.entries)
        #expect(Completions.events(prev: nil, next: s, trackers: B.trackers).isEmpty)
        #expect(Completions.events(prev: s, next: s, trackers: B.trackers).isEmpty)
        #expect(s.met[B.old.uri] == nil, "archived trackers are skipped")
        #expect(s.streaks[B.floss.uri] == 0)
        #expect(Set(s.streaks.keys) == [B.floss.uri], "yes-or-no streaks are watched")
        #expect(s.order == B.trackers.dropLast(2).map(\.uri))
    }

    @Test func aGoalMetFinishesTheProject() {
        var kitchen = B.kitchen
        kitchen.value["milestones"] = .array(kitchen.value["milestones"]!.arrayValue!.map { m in
            guard var step = m.objectValue, step["trackerUri"] == nil else { return m }
            step["done"] = true
            return .object(step)
        })
        let trackers = B.trackers.filter { $0.uri != B.kitchen.uri } + [kitchen]
        func with(_ glasses: Int) -> CompletionSnapshot {
            Self.snap(trackers, B.entries.merging([B.water.uri: [B.e(B.water, 0, glasses)]]) { $1 })
        }
        let events = Completions.events(prev: with(3), next: with(8), trackers: trackers)
        #expect(events == [CompletionEvent(kind: .goal, uri: B.water.uri), CompletionEvent(kind: .project, uri: kitchen.uri)])
    }

    @Test func aStreaksMilestone() {
        let two = [B.e(B.floss, -2, 1), B.e(B.floss, -1, 1)]
        let a = Self.snap([B.floss], [B.floss.uri: two])
        let b = Self.snap([B.floss], [B.floss.uri: two + [B.e(B.floss, 0, 1)]])
        #expect(Completions.events(prev: a, next: b, trackers: [B.floss]).contains {
            $0 == CompletionEvent(kind: .streak, uri: B.floss.uri, milestone: 3)
        })
    }

    /// `rebaseOnLoad` (check-timeprojgame, "what a load brings in is never a
    /// completion").
    @Test func whatALoadBringsInIsNoCompletion() {
        func with(_ glasses: Int) -> CompletionSnapshot { Self.snap([B.water], [B.water.uri: [B.e(B.water, 0, glasses)]]) }
        func events(_ prev: CompletionSnapshot, _ next: CompletionSnapshot) -> Int { Completions.events(prev: prev, next: next, trackers: [B.water]).count }
        let cold = with(3), loaded = with(8)
        #expect(cold.met[B.water.uri] == false && loaded.met[B.water.uri] == true && events(cold, loaded) == 1)
        let base = Completions.rebaseOnLoad(cold, before: cold, after: loaded)
        #expect(base.met[B.water.uri] == true && events(base, loaded) == 0, "the load's own changes become the baseline")
        #expect(Completions.rebaseOnLoad(nil, before: nil, after: loaded) == loaded && Completions.rebaseOnLoad(cold, before: nil, after: loaded) == loaded)
        // Done here before a load that left it alone: still said when a hold ends.
        let held = Completions.rebaseOnLoad(cold, before: loaded, after: loaded)
        #expect(held == cold && events(held, loaded) == 1)
        // A load that takes a goal back.
        let back = Completions.rebaseOnLoad(loaded, before: loaded, after: cold)
        #expect(back.met[B.water.uri] == false && events(back, cold) == 0)
        // A tracker the load took away, and one it brought.
        let gone = Completions.rebaseOnLoad(loaded, before: loaded, after: CompletionSnapshot())
        #expect(gone.met.isEmpty && gone.goals.isEmpty && gone.order.isEmpty)
        let brought = Completions.rebaseOnLoad(CompletionSnapshot(), before: CompletionSnapshot(), after: loaded)
        #expect(brought == loaded)
    }

    /// A streak and a checkpoint a load moved are the baseline too, together
    /// with the rest of that tracker.
    @Test func aLoadMovesStreaksAndCheckpoints() {
        func at(_ streak: Int, _ reached: Bool) -> CompletionSnapshot {
            CompletionSnapshot(order: ["a", "b"], met: ["a": false, "b": false], streaks: ["a": streak],
                               checkpoints: ["b": [CheckpointMark(key: "15|", reached: reached, name: "Halfway")]], goals: ["b": "g"])
        }
        let out = Completions.rebaseOnLoad(at(0, false), before: at(0, false), after: at(7, true))
        #expect(out == at(7, true))
        #expect(Completions.rebaseOnLoad(at(0, false), before: at(7, true), after: at(7, true)) == at(0, false))
    }

    @Test func firstSeenComplete() {
        let fresh = Self.snap([B.water], [B.water.uri: [B.e(B.water, 0, 8)]])
        #expect(fresh.met[B.water.uri] == true)
        #expect(Completions.events(prev: CompletionSnapshot(), next: fresh, trackers: [B.water]).isEmpty)
    }

    // MARK: Private parts (P8.3)

    @Test func aHeldGoalIsNeither() {
        let met = [P.ride.uri: [P.rows[1]]]
        let ride = P.ride.uri, project = P.linked(ride)
        let a = Self.snap([P.ride], met, now: P.now)
        #expect(a.met[ride] == nil, "held with nothing before it: left out")
        let b = Self.snap([P.ride], met, now: P.now, P.read, prev: a)
        #expect(b.met[ride] == true)
        #expect(Completions.events(prev: a, next: b, trackers: [P.ride]).isEmpty)
        #expect(Self.snap([P.ride], met, now: P.now, prev: b).met[ride] == true, "held again: as the snapshot before")
        let pa = Self.snap([P.ride, project], met, now: P.now)
        #expect(pa.met[project.uri] == nil)
        let pb = Self.snap([P.ride, project], met, now: P.now, P.read, prev: pa)
        #expect(pb.met[project.uri] == true)
        #expect(Completions.events(prev: pa, next: pb, trackers: [P.ride, project]).isEmpty)
        #expect(Self.snap([P.rideKm], [ride: P.rows], now: P.now).met[ride] == true, "a goal over a public column")
    }

    // MARK: Checkpoints (D-30)

    static let goal: JSONObject = [
        "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
        "deadline": G.stamp("2026-12-31"), "startDate": G.stamp("2026-01-01"),
        "checkpoints": [["value": 10, "date": G.stamp("2026-06-30")], ["value": 15, "name": "Halfway"],
                        ["value": 20, "name": "Almost there"]],
    ]
    static func books(_ g: JSONObject = goal, _ over: JSONObject = [:]) -> TrackerRef {
        let v: JSONObject = ["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0,
                             "createdAt": "2025-06-01T10:00:00Z", "goal": .object(g)]
        return P.record("at://did:plc:me/app.ethogram.number/books", v.merging(over) { $1 })
    }
    static func day(_ date: String, _ value: Int) -> EntryRef { GoalEngineTests.e(date, .int(value)) }
    static let feb = [day("2026-02-01", 8)]
    static let uri = books().uri
    static func books(_ t: TrackerRef, _ entries: [EntryRef], _ prev: CompletionSnapshot? = nil) -> CompletionSnapshot {
        snap([t], [uri: entries], now: G.NOW, prev: prev)
    }
    static func mark(_ key: String, _ reached: Bool, _ name: String) -> CheckpointMark {
        CheckpointMark(key: key, reached: reached, name: name)
    }
    static func events(_ a: CompletionSnapshot?, _ b: CompletionSnapshot, _ t: TrackerRef = books()) -> [CompletionEvent] {
        Completions.events(prev: a, next: b, trackers: [t])
    }

    @Test func whereEachCheckpointStands() {
        let a = Self.books(Self.books(), Self.feb)
        #expect(a.met[Self.uri] == false)
        #expect(a.checkpoints[Self.uri] == [Self.mark("10|2026-06-30", false, ""), Self.mark("15|", false, "Halfway"),
                                            Self.mark("20|", false, "Almost there")])
        let late = Self.books(Self.books(), Self.feb + [Self.day("2026-12-16", 3)], a)
        #expect(late.checkpoints[Self.uri]?.map(\.reached) == [true, false, false])
        #expect(Completions.checkpointKey(value: 12, date: "2026-06-30") == "12|2026-06-30")
        #expect(Completions.checkpointKey(value: 12, date: nil) == "12|")
        #expect(Completions.checkpointKey(value: 12.5, date: nil) == "12.5|")
        func held(_ g: JSONObject, _ over: JSONObject = [:]) -> Int {
            Self.books(Self.books(g, over), Self.feb).checkpoints.count
        }
        #expect(held(Self.goal.filter { $0.key != "checkpoints" }) == 0)
        let alone: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 24, "checkpoints": [["value": 10]]]
        #expect(held(alone) == 1)
        #expect(held(alone.merging(["period": "week", "scope": "current"]) { $1 }) == 0)
        #expect(held(Self.goal, ["archivedAt": "2026-12-01T00:00:00Z"]) == 0)
    }

    @Test func aCheckpointReached() {
        let a = Self.books(Self.books(), Self.feb)
        func with(_ more: Int, _ prev: CompletionSnapshot? = nil) -> CompletionSnapshot {
            Self.books(Self.books(), Self.feb + [Self.day("2026-12-16", more)], prev ?? a)
        }
        let one = with(3)
        #expect(Self.events(a, one) == [CompletionEvent(kind: .checkpoint, uri: Self.uri, key: "10|2026-06-30", name: "")])
        #expect(Self.events(one, with(3, one)).isEmpty)
        #expect(Self.events(a, with(13)) == [CompletionEvent(kind: .checkpoint, uri: Self.uri, key: "20|", name: "Almost there")],
                "a log passing three: the furthest only")
        #expect(Self.events(a, with(20)) == [CompletionEvent(kind: .goal, uri: Self.uri)], "one that meets the goal: the goal alone")
        #expect(Self.events(nil, one).isEmpty)
    }

    @Test func anEditIsNeverACompletion() {
        func goal(_ checkpoints: [JSONValue]) -> JSONObject { Self.goal.merging(["checkpoints": .array(checkpoints)]) { $1 } }
        let own = Self.goal["checkpoints"]!.arrayValue!
        let a = Self.books(Self.books(), Self.feb)
        let added = Self.books(goal(own + [["value": 5]]))
        let e = Self.books(added, Self.feb, a)
        #expect(e.checkpoints[Self.uri]?.first == Self.mark("5|", true, ""))
        #expect(Self.events(a, e, added).isEmpty)
        let moved = Self.books(goal([["value": 6, "date": G.stamp("2026-06-30")]] + own.dropFirst()))
        #expect(Self.events(a, Self.books(moved, Self.feb, a), moved).isEmpty)
    }

    @Test func startAgainAndItsUndo() throws {
        let all = Self.feb + [Self.day("2026-03-01", 20)]
        let metAll = Self.books(Self.books(), all)
        let next = try #require(GoalPace.startAgainGoal(Self.books(), now: G.NOW, cal: B.london))
        #expect(next.raw == [
            "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
            "deadline": "2027-12-16T12:00:00.000Z", "startDate": "2026-12-17T12:00:00.000Z",
            "checkpoints": [["value": 10, "date": "2027-06-16T12:00:00.000Z"], ["value": 15, "name": "Halfway"],
                            ["value": 20, "name": "Almost there"]],
            "countFrom": "start",
        ])
        let again = Self.books(next.raw)
        let s1 = Self.books(again, all, metAll)
        #expect(s1.met[Self.uri] == false && Self.events(metAll, s1, again).isEmpty)
        let s2 = Self.books(Self.books(), all, s1)
        #expect(s2.met[Self.uri] == true && Self.events(s1, s2).isEmpty, "Undo: met again, nothing said")
        let before = Self.books(Self.books(), Self.feb)
        let low = Self.books(Self.goal.filter { $0.key != "checkpoints" }.merging(["targetValue": 8]) { $1 })
        let s3 = Self.books(low, Self.feb, before)
        #expect(s3.met[Self.uri] == true && Self.events(before, s3, low).isEmpty)
        let s4 = Self.books(again, all, s1)
        let s5 = Self.books(again, all + [Self.day("2026-12-17", 16)], s4)
        #expect(Self.events(s4, s5, again) == [CompletionEvent(kind: .checkpoint, uri: Self.uri, key: "15|", name: "Halfway")],
                "a log after the edit: said as before")
    }

    @Test func aGoalsShape() {
        let a = Goal(raw: ["b": 1, "a": [["d": 2, "c": 3]]]), b = Goal(raw: ["a": [["c": 3, "d": 2]], "b": 1])
        #expect(Completions.goalSignature(a) == #"{"a":[{"c":3,"d":2}],"b":1}"#)
        #expect(Completions.goalSignature(b) == Completions.goalSignature(a))
        #expect(Completions.goalSignature(Goal(raw: Self.goal))
            != Completions.goalSignature(Goal(raw: Self.goal.merging(["targetValue": 25]) { $1 })))
    }

    @Test func aHeldGoalKeepsItsCheckpoints() {
        let ride = P.record("at://did:plc:me/app.ethogram.dataset/ride", [
            "name": "Ride", "createdAt": "2026-01-01T10:00:00Z",
            "fields": [["key": "km", "label": "Distance", "type": "number", "scale": 0, "visibility": "private"]],
            "goal": ["type": "reach", "basis": "field", "key": "km", "aggregation": "sum", "targetValue": 1000,
                     "deadline": G.stamp("2026-12-31"), "startDate": G.stamp("2026-01-01"),
                     "checkpoints": [["value": 500, "name": "Halfway"]]],
        ])
        func at(_ rows: [EntryRef], _ prev: CompletionSnapshot?, _ state: PartsState = PartsState()) -> CompletionSnapshot {
            Self.snap([ride], [ride.uri: rows], now: G.NOW, state, prev: prev)
        }
        let rides = [P.row("a", [["key": "km", "value": 300]], "2026-03-01")]
        let more = rides + [P.row("b", [["key": "km", "value": 300]], "2026-12-16")]
        let held = at(rides, nil)
        #expect(held.checkpoints[ride.uri] == nil)
        let read = at(rides, held, P.read)
        #expect(read.checkpoints[ride.uri] == [Self.mark("500|", false, "Halfway")])
        let heldAgain = at(more, read)
        #expect(heldAgain.checkpoints[ride.uri] == read.checkpoints[ride.uri])
        #expect(Self.events(read, heldAgain, ride).isEmpty)
        #expect(Self.events(heldAgain, at(more, heldAgain, P.read), ride)
            == [CompletionEvent(kind: .checkpoint, uri: ride.uri, key: "500|", name: "Halfway")])
    }

    // MARK: The words

    @Test func titles() {
        func title(_ kind: CompletionKind, _ milestone: Int? = nil, name: String? = nil) -> String {
            Completions.title(CompletionEvent(kind: kind, uri: "", milestone: milestone, name: name))
        }
        #expect(title(.checkpoint, name: "Halfway") == "Halfway reached")
        #expect(title(.checkpoint, name: "") == "Checkpoint reached" && title(.checkpoint) == "Checkpoint reached")
        #expect(title(.goal) == "Goal reached" && title(.project) == "Project complete")
        #expect(title(.streak, 7) == "7-day streak")
        #expect(Completions.title(nil) == "Goal reached")
    }
}
