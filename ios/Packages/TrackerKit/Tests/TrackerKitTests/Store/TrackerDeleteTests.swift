// A tracker deleted (docs/ios/port/02-store.md §2.15, vectors §5.32's
// `deleteTracker(ride)`; check-spaces "deleteTracker's blind deletes, never for
// Public routes"): its entries, their private parts, and wherever else it is
// listed, in one go.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct TrackerDeleteTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static let ride = V.uri("dataset", "ride")

    private func ride(_ extra: JSONObject = [:], hr: String = "private") -> RepoRecord {
        V.row("dataset", "ride", extra.merging(["name": "Ride", "inputMethod": "form", "fields": [
            ["key": "km", "label": "Distance", "type": "number"], ["key": "hr", "label": "Heart rate", "type": "number", "visibility": .string(hr)],
        ]]) { given, _ in given })
    }

    private func row(_ rkey: String, of tracker: String = ride, space: String? = nil) -> RepoRecord {
        V.row("entry", rkey, space: space, ["tracker": .string(tracker), "trackerKind": "dataset", "date": "2026-10-18", "fields": [["key": "km", "value": 60]]])
    }

    private func part(_ rkey: String, of tracker: String = ride) -> RepoRecord {
        V.row("entryPart", rkey, space: V.personal, ["entry": .string(V.uri("entry", rkey)), "tracker": .string(tracker),
                                                     "fields": [["key": "hr", "value": 142]], "createdAt": "2026-10-01T08:00:00.000Z"])
    }

    /// The deletes queued, each with its space's key.
    private var deletes: [String] {
        world.queued.filter { $0.type == .delete }.map { op in
            "\(op.collection.dropFirst(V.ns.count + 1))/\(op.rkey)\(op.space.map { " in \($0.split(separator: "/").last ?? "")" } ?? "")"
        }
    }

    /// Its rows and the parts held go, the one whose row is gone too.
    @Test func withItsParts() async {
        await world.signInThenOffline()
        world.openSpaces()
        store.trackers = [ride(), V.row("dataset", "lift")]
        store.entriesByTracker = [Self.ride: ["r1", "r2", "r3"].map { row($0) }, V.uri("dataset", "lift"): [row("l1", of: V.uri("dataset", "lift"))]]
        store.entryParts = [part("r1"), part("r9"), part("l1", of: V.uri("dataset", "lift"))]
        store.partsAt = world.clock.now()
        await store.deleteTracker(ride())
        #expect(Set(deletes) == ["dataset/ride", "entry/r1", "entry/r2", "entry/r3", "entryPart/r1 in self", "entryPart/r9 in self"])
        #expect(store.trackers.map(\.rkey) == ["lift"] && store.entriesByTracker.keys.sorted() == [V.uri("dataset", "lift")])
        #expect(store.entryParts.map(\.rkey) == ["l1"])
        // Each part goes after its row, whatever the order they were made in.
        let order = DrainOrder.order(world.queued).map { "\($0.collection.dropFirst(V.ns.count + 1))/\($0.rkey)" }
        #expect((order.firstIndex(of: "entryPart/r1") ?? 0) > (order.firstIndex(of: "entry/r1") ?? 99))
    }

    /// The parts unread, every row's goes unseen; never where it writes none.
    @Test func unseen() async {
        await world.signInThenOffline()
        world.openSpaces()
        func gone(_ tracker: RepoRecord) async -> [String] {
            let before = Set(deletes)
            store.trackers = [tracker]
            store.entriesByTracker = [tracker.uri: [row("\(before.count)", of: tracker.uri)]]
            await store.deleteTracker(tracker)
            return deletes.filter { !before.contains($0) && $0.hasPrefix("entryPart") }.map { String($0.dropFirst(10)) }
        }
        #expect(store.partsAt == nil)
        #expect(await gone(ride()).count == 1)
        #expect(await gone(ride(hr: "public")).isEmpty)
        #expect(await gone(ride(["entryMode": "workout", "sport": "ride", "routes": ["visibility": "private"]], hr: "public")).count == 1)
        #expect(await gone(ride(["entryMode": "workout", "sport": "ride", "routes": ["visibility": "public"]], hr: "public")).isEmpty)
        // One kept in a space holds its own private values.
        let inside = V.row("dataset", "in", space: V.personal, ride().value)
        #expect(await gone(inside).isEmpty && deletes.contains("dataset/in in self"))
        world.spaces.update { $0.status = .unsupported; $0.supported = false; $0.reason = .pds; $0.personal = nil }
        #expect(await gone(ride()).isEmpty)
    }

    /// Its clock, your areas, a group's list and the check-ins that ask for it.
    @Test func whereverItIsListed() async throws {
        await world.signIn()
        world.openSpaces()
        world.network.isOnline = false
        world.sync.set(online: false)
        let read = try #require(store.createTracker(.time, fields: ["name": "Read"])), run = try #require(store.createTracker(.number, fields: ["name": "Run"]))
        let body = try #require(store.createFolder(["name": "Body", "members": [.string(run.uri), .string(read.uri)]]))
        let step = try #require(store.createTracker(.project, fields: ["name": "Trip", "milestones": [["id": "a", "trackerUri": .string(read.uri)]]]))
        let board = try #require(store.createDashboard()), chart = try #require(store.createWidget(dashboardUri: board.uri, fields: ["tracker": .string(read.uri)]))
        store.joinChallenge(challengeUri: "at://did:plc:mira/\(V.ns).challenge/x", trackerUri: read.uri, substrate: "time")
        store.putCheckins([CheckinDef(raw: ["id": "morning", "name": "Morning", "trackers": [.string(run.uri)]]),
                           CheckinDef(raw: ["id": "evening", "name": "Evening", "trackers": [.string(read.uri), .string(run.uri)]])])
        store.runningTimer = RunningClock(trackerUri: read.uri, startedAt: "2026-10-18T19:00:00.000Z")

        await store.deleteTracker(read)
        #expect(store.trackers.map(\.uri) == [step.uri, run.uri] && store.runningTimer == nil && world.queuedKeys.contains("delete timer/self"))
        #expect(store.currentFolder(body.uri)?.value["members"] == [.string(run.uri)])
        #expect(store.checkinList.map(\.trackers) == [[run.uri], [run.uri]])
        // Left as they are: they say the tracker is gone, or drop it as drawn.
        #expect(store.projectMilestoneStatus(step).map(\.broken) == [true])
        #expect(store.widgets == [chart] && store.participations.count == 1)
    }

    /// One nobody's check-ins were read for: the tracker goes, and the check-ins
    /// aren't written from a guess.
    @Test func checkinsUnread() async {
        world.services.fail { $0.reads(.checkins) ? StoreWorld.error(502) : nil }
        await world.signIn()
        let run = world.create(.number, "run")
        await store.deleteTracker(run)
        #expect(store.trackers.isEmpty && !world.queuedKeys.contains { $0.hasPrefix("put checkins") })
    }
}
