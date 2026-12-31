// A project's steps (docs/ios/port/02-store.md vectors §5.8).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct MilestoneOpsTests {
    typealias V = StoreVectors
    static let run = V.uri("number", "run")
    static let sp = V.uri(in: V.personal, "number", "s1")

    private func ids(_ steps: [JSONValue]?) -> String? {
        steps.map { $0.compactMap { $0.objectValue?["id"]?.stringValue }.joined(separator: " ") }
    }

    private func orders(_ steps: [JSONValue]?) -> [JSONValue?]? {
        steps?.map { $0.objectValue?["order"] }
    }

    private func steps(_ list: [(String, JSONValue?)]) -> [JSONValue] {
        list.map { id, order in
            var step: JSONObject = ["id": .string(id)]
            step["order"] = order
            return .object(step)
        }
    }

    /// The other half of the chokepoint (`RecordBuilders`).
    @Test func aLinkedStepStoresNoDone() {
        let run = JSONValue.string(Self.run)
        #expect(RecordBuilders.stripLinkedDone([
            ["id": "a", "done": true, "doneAt": "x", "trackerUri": run], ["id": "b", "done": true, "doneAt": "y"],
        ]) == [["id": "a", "trackerUri": run], ["id": "b", "done": true, "doneAt": "y"]])
    }

    @Test func linksItMayKeep() {
        let sp = JSONValue.string(Self.sp), run = JSONValue.string(Self.run)
        #expect(MilestoneOps.keepReachableLinks([
            ["id": "a", "trackerUri": sp, "title": "S", "done": true], ["id": "b", "trackerUri": run],
        ], space: nil) == [["id": "a", "title": "S", "done": false], ["id": "b", "trackerUri": run]])
        let own: [JSONValue] = [["id": "a", "trackerUri": sp, "title": "S"]]
        #expect(MilestoneOps.keepReachableLinks(own, space: V.personal) == own)
        #expect(MilestoneOps.keepReachableLinks(own, space: V.group) == [["id": "a", "title": "S", "done": false]])
        let odd: [JSONValue] = [5, ["id": "a", "trackerUri": ""], .null]
        #expect(MilestoneOps.keepReachableLinks(odd, space: nil) == odd)
    }

    @Test func order() {
        func order(_ list: [(String, JSONValue?)]) -> String? { ids(MilestoneOps.stepsInOrder(steps(list))) }
        #expect(order([("A", 2), ("B", 0), ("C", 1)]) == "B C A")
        #expect(order([("x", nil), ("y", 0), ("z", nil)]) == "x y z")
        #expect(order([("x", 5), ("y", nil), ("z", .null)]) == "y z x")
        #expect(order([("x", 1), ("y", 1), ("z", 0)]) == "z x y")
        #expect(order([("x", "2"), ("y", "one"), ("z", "")]) == "y x z", "as `Number` reads them, else their place")
    }

    /// After the last one drawn, whatever the numbers are.
    @Test func theOrderOfOneAdded() {
        func next(_ list: [(String, JSONValue?)]) -> Int { MilestoneOps.nextOrder(steps(list)) }
        #expect(next([]) == 0 && next([("x", nil), ("y", nil)]) == 2 && next([("a", 0), ("b", 1)]) == 2)
        #expect(next([("a", 0), ("c", 2)]) == 3, "one taken out of the middle")
        #expect(next([("a", 7), ("b", nil)]) == 8 && next([("a", 2.5)]) == 3 && next([("a", -5)]) == 0)
        #expect(next([("a", 1e300)]) == 9_007_199_254_740_991 && next([("a", .int(.max))]) == 9_007_199_254_740_991)
    }

    @Test func moves() {
        let abc = steps([("A", 2), ("B", 0), ("C", 1)])
        let up = MilestoneOps.move(abc, id: "C", by: -1)
        #expect(ids(up) == "C B A" && orders(up) == [0, 1, 2])
        let first = MilestoneOps.move(abc, id: "A", to: 0)
        #expect(ids(first) == "A B C" && orders(first) == [0, 1, 2])
        #expect(MilestoneOps.move(abc, id: "B", by: -1) == nil && MilestoneOps.move(abc, id: "A", by: 1) == nil)
        #expect(MilestoneOps.move(abc, id: "Z", by: 1) == nil && MilestoneOps.move(abc, id: "Z", to: 1) == nil)
        #expect(ids(MilestoneOps.move(abc, id: "B", to: 99)) == "C A B", "past the end is the end")
        #expect(MilestoneOps.move(abc, id: "B", to: -5) == nil, "there already")
        #expect(MilestoneOps.move([], id: "A", to: 0) == nil)
    }

    @Test func reorder() {
        let abc = steps([("A", 2), ("B", 0), ("C", 1)])
        let out = MilestoneOps.reorder(abc, ids: ["A"])
        #expect(ids(out) == "A B C" && orders(out) == [0, 1, 2])
        #expect(ids(MilestoneOps.reorder(abc, ids: ["gone", "C", "C", "A"])) == "C A B")
        #expect(ids(MilestoneOps.reorder(abc, ids: [])) == "B C A")
        // Two steps under one id: naming it would drop one, so nothing is written.
        #expect(MilestoneOps.reorder(steps([("A", 0), ("A", 1)]), ids: ["A"]) == nil)
    }

    /// A removed step's Undo (`useProjectSteps#remove`): back where it was drawn.
    @Test func findAndRestore() throws {
        let abc = steps([("A", 2), ("B", 0), ("C", 1)])
        let found = try #require(MilestoneOps.find(abc, id: "C"))
        #expect(found.index == 1 && found.step.objectValue?["id"] == "C")
        #expect(MilestoneOps.find(abc, id: "Z") == nil && MilestoneOps.find([], id: "A") == nil)
        let back = MilestoneOps.restore(steps([("A", 1), ("B", 0)]), found.step, at: found.index)
        #expect(ids(back) == "B C A" && orders(back) == [0, 1, 2])
        #expect(MilestoneOps.restore(abc, found.step, at: 0) == nil, "there already")
        #expect(ids(MilestoneOps.restore(steps([("A", 0)]), found.step, at: 7)) == "A C", "the end of a shorter list")
        #expect(ids(MilestoneOps.restore([], found.step, at: 3)) == "C")
    }

    @Test func percent() {
        func row(_ weight: JSONValue?, done: Bool = false, indeterminate: Bool = false) -> MilestoneStatus {
            var raw: JSONObject = ["id": "m"]
            raw["weight"] = weight
            return MilestoneStatus(milestone: Milestone(raw: raw), done: done, linked: false, indeterminate: indeterminate)
        }
        #expect(MilestoneOps.projectPercent([row(1, done: true), row(2), row(1, indeterminate: true)])
            == ProjectPercent(percent: 0.25, indeterminate: true, done: 1, total: 4))
        #expect(MilestoneOps.projectPercent([]) == ProjectPercent(percent: 0, indeterminate: false, done: 0, total: 0))
        #expect(MilestoneOps.projectPercent([row(nil, done: true), row(0), row("3", done: true), row(-2)])
            == ProjectPercent(percent: 4.0 / 6, indeterminate: false, done: 4, total: 6), "a weight not above 0 is 1")
    }
}
