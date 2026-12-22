// Project: `src/utils/project.js` (docs/ios/port/04-utils-core.md §2.18.1,
// §3.8, vectors §5.17; check-tracker-models "project and kept" and
// check-timeprojgame's private-field groups). Europe/London.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ProjectTests {
    typealias B = BenchFixtures
    typealias P = ProjectFixtures
    static let model = ProjectModel(engine: B.engine, log: .silent)
    static let now = B.now

    static func rows(_ p: TrackerRef, _ trackers: [TrackerRef] = B.trackers,
                     _ entries: [String: [EntryRef]] = B.entries) -> [ResolvedMilestone] {
        model.resolveMilestones(p, trackers: trackers, entriesByTracker: entries, now: now)
    }
    static func project(_ steps: JSONValue...) -> TrackerRef {
        B.tracker("project", "p", ["milestones": .array(steps)])
    }

    // MARK: The steps worked out

    @Test func theKitchensSteps() {
        let ms = Self.rows(B.kitchen)
        #expect(ms.count == 4)
        #expect(ms.map(\.done) == [true, true, false, true])
        #expect(ms.map(\.linked) == [false, false, false, true])
        #expect(!ms[3].broken && !ms[3].indeterminate)
        #expect(ms[3].goalStatus?.met == true)
        #expect(ms[0].goalStatus == nil)
        #expect(Self.rows(B.kitchen, [], [:])[3].broken, "its tracker is gone")
        let open = B.tracker("number", "ng", ["name": "Open", "inputMethod": "value", "scale": 0])
        let linked = Self.project(["id": "x", "title": "X", "order": 0, "trackerUri": .string(open.uri)])
        #expect(Self.rows(linked, [open], [:])[0].broken && Self.rows(linked, [open], [open.uri: []])[0].broken,
                "a tracker with no goal, its entries loaded or not")
    }

    @Test func weighedProgress() {
        let p = Self.model.projectProgress(B.kitchen, trackers: B.trackers, entriesByTracker: B.entries, now: Self.now)
        #expect(p == ProjectProgress(percent: 0.75, indeterminate: false, done: 3, total: 4))
        let bare = TrackerRef(uri: "", rkey: "", collection: "", value: [:])
        #expect(Self.model.projectProgress(bare, trackers: [], entriesByTracker: [:], now: Self.now)
            == ProjectProgress(percent: 0, indeterminate: false, done: 0, total: 0))
        let weighed = Self.project(["id": "a", "done": true, "weight": 3], ["id": "b", "weight": 0], ["id": "c", "weight": "x"])
        #expect(Self.model.projectProgress(weighed, trackers: [], entriesByTracker: [:], now: Self.now)
            == ProjectProgress(percent: 0.6, indeterminate: false, done: 3, total: 5))
    }

    @Test func aLinkedStepsNote() {
        let ms = Self.rows(B.kitchen)
        #expect(ProjectModel.linkedNote(ms[0], trackers: B.trackers) == "")
        #expect(ProjectModel.linkedNote(ms[3], trackers: B.trackers) == "Linked to Water, 19 / 8 gl")
        #expect(ProjectModel.linkedNote(ms[3], trackers: []) == "Linked, but that tracker is gone")
        var broken = ms[3]
        broken.broken = true
        #expect(ProjectModel.linkedNote(broken, trackers: B.trackers) == "Linked, but that tracker has no goal")
    }

    @Test func theSpanTheRulerCovers() {
        let span = Self.model.projectSpan(B.kitchen, now: Self.now)
        #expect(span.start.map(ISOTime.string) == B.at(-100, 9) && span.end.map(ISOTime.string) == B.at(40, 9))
        let loose = Self.model.projectSpan(Self.project(["dueDate": .string(B.at(5, 9))], ["doneAt": .string(B.at(-5, 9))]),
                                           now: Self.now)
        #expect(loose.start.map(ISOTime.string) == B.at(-5, 9) && loose.end.map(ISOTime.string) == B.at(5, 9))
        let open = Self.model.projectSpan(Self.project(), now: Self.now)
        #expect(open.start == Self.now)
        #expect(open.end == Self.now.addingTimeInterval(30 * 86400))
    }

    // MARK: The order the page draws

    @Test func stepsInTheirOrder() {
        func ids(_ steps: [(String, JSONValue?)]) -> String {
            ProjectModel.stepsInOrder(steps) { $0.1 }.map(\.0).joined()
        }
        #expect(ids([("A", 2), ("B", 0), ("C", 1)]) == "BCA")
        #expect(ids([("x", nil), ("y", 0), ("z", nil)]) == "xyz")
        #expect(ids([("x", 5), ("y", nil), ("z", .null)]) == "yzx")
        #expect(ids([("x", 1), ("y", 1), ("z", 0)]) == "zxy")
    }

    // MARK: Without its trackers

    @Test func missingTrackersSaySo() {
        let heard = B.Heard()
        let model = ProjectModel(engine: B.engine, log: heard.sink)
        #expect(model.projectSteps(B.kitchen, ctx: nil, where: "x.y", now: Self.now) == (2, 4))
        #expect(heard.said == ["x.y: a project with linked steps needs { trackers, entriesByTracker }; "
                + "its linked steps read as not done"])
        #expect(model.projectSteps(B.kitchen, ctx: B.ctx, now: Self.now) == (3, 4))
        #expect(model.projectSteps(Self.project(["id": "a"]), ctx: nil, now: Self.now) == (0, 1))
        #expect(heard.said.count == 1, "with its trackers, or no linked step, nothing to say")
    }

    /// The JS warns once per caller: the sink the app passes on does.
    @Test func aSinkThatSaysItOnce() {
        let heard = B.Heard()
        let model = ProjectModel(engine: B.engine, log: heard.sink.once())
        for caller in ["a", "a", "b", "a"] { model.missingLinkCtx(B.kitchen, ctx: nil, where: caller) }
        #expect(heard.said.map { $0.prefix(2) } == ["a:", "b:"])
    }

    // MARK: Private parts (P8.3)

    @Test func whetherAGoalWaits() {
        func hold(_ t: TrackerRef, _ rows: [EntryRef]?, _ state: PartsState = PartsState()) -> PartsHold? {
            ProjectModel.goalPartsHold(t, entries: rows, partsState: state)
        }
        #expect(hold(P.ride, P.rows) == .loading)
        #expect(hold(P.ride, P.rows, P.off) == .unavailable)
        #expect(hold(P.ride, P.rows, P.read) == nil)
        #expect(hold(P.ride, P.joined) == nil, "a row carries its part")
        #expect(hold(P.ride, []) == nil && hold(P.ride, nil) == nil)
        #expect(hold(P.rideKm, P.rows) == nil, "a goal over a public column")
        #expect(hold(P.run, [B.entry(P.run, 0, ["value": 1])]) == nil)
        #expect(ProjectModel.goalPartsHold(nil, entries: P.rows) == nil)
    }

    @Test func aHeldStep() throws {
        func step(_ state: PartsState = PartsState()) -> ResolvedMilestone {
            Self.model.resolveMilestones(P.linked(P.ride.uri), trackers: [P.ride], entriesByTracker: [P.ride.uri: P.rows],
                                         now: P.now, partsState: state)[0]
        }
        let waiting = step()
        #expect(waiting.done == false && waiting.indeterminate && !waiting.broken && waiting.held == .loading)
        #expect(ProjectModel.linkedNote(waiting, trackers: [P.ride]) == "Linked, still loading")
        let off = step(P.off)
        #expect(off.held == .unavailable)
        #expect(ProjectModel.linkedNote(off, trackers: [P.ride])
            == "Linked to Ride, kept in your private space, which isn’t available here")
        let read = step(P.read)
        #expect(read.done && !read.indeterminate && read.held == nil)

        let number = Self.model.resolveMilestones(P.linked(P.run.uri), trackers: [P.run],
                                                  entriesByTracker: [P.run.uri: [B.entry(P.run, 0, ["value": 1])]], now: P.now)[0]
        #expect(number.held == nil && number.goalStatus != nil && number.linked)
        #expect(Set(number.milestone.raw.keys) == ["id", "title", "trackerUri"])

        let entries = [P.ride.uri: P.rows]
        func progress(_ state: PartsState) -> Bool {
            Self.model.projectProgress(P.linked(P.ride.uri), trackers: [P.ride], entriesByTracker: entries, now: P.now,
                                       partsState: state).indeterminate
        }
        #expect(progress(PartsState()) && !progress(P.read))
        func done(_ state: PartsState) -> Int {
            let ctx = ProjectContext(trackers: [P.ride], entriesByTracker: entries, partsState: state)
            return Self.model.projectSteps(P.linked(P.ride.uri), ctx: ctx, now: P.now).done
        }
        #expect(done(PartsState()) == 0 && done(P.read) == 1)
    }
}

/// check-timeprojgame's projects, and its private-field trackers.
enum ProjectFixtures {
    typealias B = BenchFixtures
    static let now = JSDate.parse("2026-10-08T12:00:00", cal: B.london)!
    static let read = PartsState(read: true, reachable: true)
    static let off = PartsState(read: false, reachable: false)

    static func record(_ uri: String, _ value: JSONObject) -> TrackerRef {
        let parts = uri.split(separator: "/").map(String.init)
        return TrackerRef(uri: uri, rkey: parts.last ?? "", collection: parts.dropLast().last ?? "", value: value)
    }
    static func rideGoal(_ goal: JSONObject) -> TrackerRef {
        record("at://did:plc:me/to.atpota.tracker.dataset/ride", [
            "name": "Ride",
            "fields": [["key": "km", "label": "Distance", "type": "number"],
                       ["key": "hr", "label": "Heart rate", "type": "number", "visibility": "private"]],
            "goal": .object(goal),
        ])
    }
    static let ride = rideGoal(["type": "reach", "basis": "field", "key": "hr", "aggregation": "mean",
                                "direction": "decrease", "targetValue": 140])
    static let rideKm = rideGoal(["type": "reach", "basis": "field", "key": "km", "aggregation": "sum", "targetValue": 5])
    static let run = record("at://did:plc:me/to.atpota.tracker.number/run", [
        "name": "Run", "inputMethod": "value", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 1],
    ])
    static func row(_ rkey: String, _ fields: JSONValue, _ day: String) -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.entry",
                 value: ["tracker": .string(ride.uri), "trackerKind": "dataset", "date": .string(day), "fields": fields,
                         "createdAt": .string("\(day)T08:00:00.000Z")])
    }
    static let rows = [row("r1", [["key": "km", "value": 10]], "2026-10-05"),
                       row("r3", [["key": "km", "value": 8], ["key": "hr", "value": 120]], "2026-10-07")]
    static let joined: [EntryRef] = {
        var whole = row("r1", [["key": "km", "value": 10], ["key": "hr", "value": 150]], "2026-10-05")
        whole.part = JoinedPart(uri: "", rkey: "r1", space: nil, value: ["fields": [["key": "hr", "value": 150]]],
                             entryFields: [["key": "km", "value": 10]])
        return [whole, rows[1]]
    }()
    static func linked(_ uri: String) -> TrackerRef {
        record("at://did:plc:me/to.atpota.tracker.project/p",
               ["milestones": [["id": "m", "title": "x", "trackerUri": .string(uri)]]])
    }
}
