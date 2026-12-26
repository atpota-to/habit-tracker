// A project's steps through the store (docs/ios/port/02-store.md §2.14, vectors
// §5.8 and §5.31's `projectMilestoneStatus`): each change the whole project
// written again, in its own repo. The rules over the list are
// `MilestoneOpsTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ProjectStoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static let run = V.uri("number", "run")
    static let pulse = V.uri(in: V.personal, "number", "pulse")

    /// The project `reno`, with these steps, signed in and offline.
    private func open(_ steps: JSONValue, _ extra: JSONObject = [:], space: String? = nil) async -> RepoRecord {
        await world.signInThenOffline()
        world.openSpaces()
        let reno = V.row("project", "reno", space: space, extra.merging(["name": "Reno", "milestones": steps]) { _, new in new })
        store.trackers = [reno]
        return reno
    }

    private var steps: JSONValue? { store.trackers.first?.value["milestones"] }
    private var sent: JSONValue? { world.queued.last?.record?["milestones"] }
    private var ids: [String] { (steps?.arrayValue ?? []).compactMap { $0.objectValue?["id"]?.stringValue } }
    private var orders: [JSONValue?] { (steps?.arrayValue ?? []).map { $0.objectValue?["order"] } }

    @Test func ticked() async {
        let reno = await open([["id": "a", "title": "Paint", "done": false, "order": 0], ["id": "b", "title": "Tile", "trackerUri": .string(Self.run), "order": 1]])
        #expect(store.toggleMilestone(reno, id: "a") == OkResult(ok: true))
        #expect(steps == [["id": "a", "title": "Paint", "done": true, "doneAt": "2026-10-18T19:20:00.000Z", "order": 0],
                          ["id": "b", "title": "Tile", "trackerUri": .string(Self.run), "order": 1]])
        #expect(sent == steps && world.queued.count == 1 && world.queued[0].record?["updatedAt"] == "2026-10-18T19:20:00.000Z")
        // The copy the caller holds is the one before: the store's is unticked.
        #expect(store.toggleMilestone(reno, id: "a").ok)
        #expect(steps?.arrayValue?.first == ["id": "a", "title": "Paint", "done": false, "order": 0])
        #expect(world.haptics.felt == [.medium, .light] && world.queued.count == 1 && world.messages.isEmpty)

        #expect(store.toggleMilestone(reno, id: "b") == OkResult(ok: false, refusal: .linkedMilestone))
        #expect(world.messages == ["This milestone completes automatically from its linked tracker."])
        // Not one of its steps: written as it was, as the web does.
        #expect(store.toggleMilestone(reno, id: "gone").ok && ids == ["a", "b"] && world.haptics.felt == [.medium, .light, .light])
    }

    @Test func archived() async {
        let reno = await open([["id": "a", "done": false]], ["archivedAt": "2026-10-01T08:00:00.000Z"])
        #expect(store.toggleMilestone(reno, id: "a") == OkResult(ok: false, refusal: .archived))
        #expect(world.messages == [StoreRefusal.archived.message] && world.queued.isEmpty && world.haptics.felt.isEmpty)
    }

    @Test func added() async throws {
        let reno = await open([["id": "a", "title": "Paint", "order": 0]])
        store.addMilestone(reno, title: "Tile")
        #expect(store.addLinkedMilestone(reno, trackerUri: Self.run, title: "Run 50 km").ok)
        let made = (steps?.arrayValue ?? []).compactMap(\.objectValue)
        try #require(made.count == 3)
        #expect(ids[1].wholeMatch(of: /[2-7a-z]{13}/) != nil && ids[1] < ids[2])
        #expect(made[1] == ["id": .string(ids[1]), "title": "Tile", "done": false, "order": 1])
        #expect(made[2] == ["id": .string(ids[2]), "title": "Run 50 km", "trackerUri": .string(Self.run), "order": 2])
        #expect(!store.addLinkedMilestone(reno, trackerUri: "", title: "Nothing").ok && ids.count == 3 && sent == steps)
    }

    /// One taken out of the middle leaves a gap in the numbers: the next goes
    /// after the last drawn all the same.
    @Test func addedAfterOneTakenOut() async {
        let reno = await open([["id": "a", "order": 0], ["id": "b", "order": 1], ["id": "c", "order": 2]])
        store.removeMilestone(reno, id: "a")
        store.addMilestone(reno, title: "Tile")
        #expect(store.addLinkedMilestone(reno, trackerUri: Self.run, title: "Run").ok)
        let drawn = MilestoneOps.stepsInOrder(steps?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(drawn.map { $0["title"] ?? $0["id"] } == ["b", "c", "Tile", "Run"] && drawn.map { $0["order"] } == [1, 2, 3, 4])
    }

    /// A public project never names a tracker kept in a space, and says so; one
    /// in the space may.
    @Test func linked() async {
        let reno = await open([["id": "a", "title": "Paint", "done": true, "doneAt": "x"]])
        let refused = OkResult(ok: false, refusal: .leak(.milestone))
        #expect(store.addLinkedMilestone(reno, trackerUri: Self.pulse, title: "Pulse") == refused)
        #expect(store.relinkMilestone(reno, id: "a", trackerUri: Self.pulse) == refused)
        #expect(world.messages == [LeakRefusal.milestone.message, LeakRefusal.milestone.message] && world.queued.isEmpty)

        #expect(store.relinkMilestone(reno, id: "a", trackerUri: Self.run).ok)
        #expect(steps == [["id": "a", "title": "Paint", "trackerUri": .string(Self.run)]])
        #expect(store.relinkMilestone(reno, id: "a", trackerUri: nil).ok)
        #expect(steps == [["id": "a", "title": "Paint", "done": false]] && sent == steps)
    }

    @Test func linkedInASpace() async {
        let reno = await open([], space: V.personal)
        #expect(store.addLinkedMilestone(reno, trackerUri: Self.pulse, title: "Pulse").ok)
        #expect(steps?.arrayValue?.first?.objectValue?["trackerUri"] == .string(Self.pulse))
        #expect(world.queued.map(\.space) == [V.personal] && world.queuedKeys == ["put project/reno"])
    }

    @Test func renamedAndRemoved() async {
        let reno = await open([["id": "a", "title": "Paint"], ["id": "b", "title": "Tile"]])
        store.renameMilestone(reno, id: "a", title: "  Paint the hall ")
        #expect(steps == [["id": "a", "title": "Paint the hall"], ["id": "b", "title": "Tile"]])
        let queued = world.queued
        store.renameMilestone(reno, id: "a", title: "  ")
        #expect(world.queued == queued)
        store.removeMilestone(reno, id: "a")
        #expect(steps == [["id": "b", "title": "Tile"]] && sent == steps)
    }

    /// The slots are the steps as they are drawn, not as the record lists them.
    @Test func moved() async {
        let scrambled: JSONValue = [["id": "A", "order": 2], ["id": "B", "order": 0], ["id": "C", "order": 1]]
        let reno = await open(scrambled)
        store.moveMilestone(reno, id: "B", by: -1)
        #expect(world.queued.isEmpty, "the first step can't go up")
        store.moveMilestone(reno, id: "C", by: -1)
        #expect(ids == ["C", "B", "A"] && orders == [0, 1, 2])
        store.trackers = [reno]
        store.moveMilestone(reno, id: "A", to: 0)
        #expect(ids == ["A", "B", "C"] && orders == [0, 1, 2])
        store.trackers = [reno]
        store.reorderMilestones(reno, orderedIds: ["A"])
        #expect(ids == ["A", "B", "C"] && orders == [0, 1, 2] && sent == steps)
    }

    // MARK: How far it is

    /// A step over a private column says nothing until the parts are read.
    @Test func heldForItsParts() async throws {
        let reno = await open([["id": "a", "title": "Easy pulse", "trackerUri": .string(V.uri("dataset", "ride"))], ["id": "b", "done": true]])
        let ride = V.row("dataset", "ride", [
            "name": "Ride", "inputMethod": "form",
            "fields": [["key": "km", "type": "number"], ["key": "hr", "type": "number", "visibility": "private"]],
            "goal": ["type": "reach", "basis": "field", "key": "hr", "aggregation": "mean", "targetValue": 140],
        ])
        var rows = [150, 141].enumerated().map { i, _ in
            V.row("entry", "r\(i)", ["tracker": .string(ride.uri), "trackerKind": "dataset", "date": .string("2026-10-1\(i)"), "fields": [["key": "km", "value": 10]]])
        }
        store.trackers = [reno, ride]
        store.entriesByTracker = [ride.uri: rows]

        var status = try #require(store.projectMilestoneStatus(reno).first)
        #expect(!status.done && status.linked && !status.broken && status.indeterminate && status.held == .loading)
        #expect(store.partsState == PartsState(read: false, reachable: true))
        #expect(store.projectPercent(reno) == ProjectPercent(percent: 0.5, indeterminate: true, done: 1, total: 2))

        world.spaces.update { $0.status = .unsupported; $0.supported = false; $0.reason = .pds; $0.personal = nil }
        #expect(store.projectMilestoneStatus(reno).first?.held == .unavailable && store.partsState == PartsState(read: false, reachable: false))

        world.openSpaces()
        for (i, hr) in [150, 141].enumerated() { rows[i].value["fields"] = [["key": "km", "value": 10], ["key": "hr", "value": .int(hr)]] }
        store.entriesByTracker = [ride.uri: rows]
        store.partsAt = world.clock.now()
        status = try #require(store.projectMilestoneStatus(reno).first)
        #expect(status.done && !status.indeterminate && status.held == nil && status.goalStatus?.current == 145.5)
        #expect(store.projectPercent(reno).percent == 1)
    }

    /// Links that say nothing: a tracker deleted, a goal taken off, one whose
    /// entries aren't read yet.
    @Test func brokenLinks() async {
        let reno = await open([["id": "a", "trackerUri": .string(V.uri("number", "gone"))], ["id": "b", "trackerUri": .string(Self.run)],
                               ["id": "c", "trackerUri": .string(V.uri("number", "swim"))]])
        store.trackers = [reno, V.row("number", "run", ["name": "Run"]),
                          V.row("number", "swim", ["name": "Swim", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 5]])]
        store.entriesByTracker = [Self.run: []]
        let rows = store.projectMilestoneStatus(reno)
        #expect(rows.map(\.broken) == [true, true, false] && rows.map(\.indeterminate) == [false, false, true] && rows.allSatisfy { !$0.done && $0.linked })
        #expect(store.projectPercent(reno).indeterminate)
    }
}
