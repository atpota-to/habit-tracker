// What a load sets going, over a host in memory (docs/ios/port/02-store.md
// §2.10 to §2.12, §2.20, §2.22, §2.26; `src/state/trackerStore.js#settleClock`,
// `#syncConnectedTracker`, `#resolvePendingReferrer`, `#mergeSpaceData`): two
// clocks become one, connected trackers are counted, an invite is offered, the
// spaces are folded in and what belongs to nothing is swept. 00 §4.6 names no
// suite for it.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct LoadSettlesTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    private func put(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject, space: String? = nil) {
        world.host.put(value, did: V.me, collection: collection.nsid, rkey: rkey, space: space)
    }

    private func onHost(_ collection: TrackerCollection, _ rkey: String, space: String? = nil) -> JSONObject? {
        world.host.record(did: V.me, collection: collection.nsid, rkey: rkey, space: space)?.value
    }

    private func useSpaces(_ on: Bool = true) {
        world.spaces.update {
            $0.status = on ? .ready : .unsupported
            $0.supported = on
            $0.reason = on ? nil : .pds
            $0.personal = on ? V.personal : nil
        }
    }

    // MARK: The clock

    private func timer(_ tracker: String, _ startedAt: String) -> JSONObject {
        ["$type": .string(TrackerCollection.timer.nsid), "tracker": .string(tracker), "startedAt": .string(startedAt)]
    }

    /// A private tracker's clock runs on this device only. Another device
    /// starts one later: that one runs, and this one's session ends there.
    @Test func twoClocks() async {
        useSpaces()
        put(.time, "read", ["name": "Read"])
        put(.time, "sit", ["name": "Sit", "visibility": "public"], space: V.personal)
        await world.signIn()
        let sit = V.uri(in: V.personal, "time", "sit")
        store.runningTimer = RunningClock(trackerUri: sit, startedAt: "2026-10-18T18:00:00.000Z", category: "Calm")
        put(.timer, "self", timer(V.uri("time", "read"), "2026-10-18T18:30:00.000Z"))
        await store.load()
        await world.settle()
        #expect(store.runningTimer?.trackerUri == V.uri("time", "read"))
        let session = store.entries(for: sit).first
        #expect(session?.value["value"] == 1800 && session?.value["choice"] == "Calm" && session?.space == V.personal)
        #expect(session?.value["date"] == "2026-10-18" && session?.value["endedAt"] == "2026-10-18T18:30:00.000Z")
        #expect(world.queued.map(\.collection) == [TrackerCollection.entry.nsid] && world.queued[0].space == V.personal)
    }

    /// The other one started first: this device's goes on, that one's session
    /// ends where this one began, and the public record goes.
    @Test func theLaterStartRuns() async {
        useSpaces()
        put(.time, "read", ["name": "Read"])
        put(.time, "sit", ["name": "Sit"], space: V.personal)
        await world.signIn()
        let sit = V.uri(in: V.personal, "time", "sit"), read = V.uri("time", "read")
        store.runningTimer = RunningClock(trackerUri: sit, startedAt: "2026-10-18T18:00:00.000Z")
        put(.timer, "self", timer(read, "2026-10-18T17:30:00.000Z"))
        await store.load()
        await world.flush()
        #expect(store.runningTimer?.trackerUri == sit && onHost(.timer, "self") == nil)
        #expect(store.entries(for: read).map { $0.value["value"] } == [1800] && store.entries(for: sit).isEmpty)
    }

    /// A public record of a private tracker's clock publishes the space: it
    /// goes, and the clock runs here.
    @Test func aClockThatLeaked() async {
        useSpaces()
        put(.time, "sit", ["name": "Sit"], space: V.personal)
        put(.timer, "self", timer(V.uri(in: V.personal, "time", "sit"), "2026-10-18T18:00:00.000Z"))
        await world.signIn()
        #expect(store.isLocalClock() && world.queuedKeys == ["delete timer/self"])
    }

    /// Nothing to keep of a clock whose tracker is gone or archived, or under a
    /// second.
    @Test func nothingToCommit() async {
        put(.time, "read", ["name": "Read"])
        put(.time, "old", ["name": "Old", "archivedAt": "2026-10-01T08:00:00.000Z"])
        await world.signIn()
        func commit(_ rkey: String, _ endedAt: String) {
            store.commitClock(RunningClock(trackerUri: V.uri("time", rkey), startedAt: "2026-10-18T18:00:00.000Z"), endedAt: endedAt)
        }
        commit("gone", "2026-10-18T19:00:00.000Z")
        commit("old", "2026-10-18T19:00:00.000Z")
        commit("read", "2026-10-18T18:00:00.999Z")
        #expect(world.queued.isEmpty && world.messages.isEmpty)
        commit("read", "2026-10-18T18:00:01.000Z")
        #expect(world.queued.map { $0.record?["value"] } == [1])
    }

    // MARK: A session

    @Test func addingASession() async {
        put(.time, "read", ["name": "Read"])
        await world.signIn()
        let read = store.trackers[0]
        // Half past midnight in London, the 18th still in UTC.
        let added = store.addTimeEntry(read, startedAt: "2026-10-17T23:30:00Z", endedAt: "2026-10-18T00:10:00.400Z",
                                       category: "  Fiction ", note: " \n")
        #expect(added.ok && world.queued.map(\.rkey) == [added.rkey])
        #expect(world.queued[0].record == [
            "$type": "app.ethogram.entry", "tracker": .string(read.uri), "trackerKind": "time", "date": "2026-10-18",
            "value": 2400, "startedAt": "2026-10-17T23:30:00.000Z", "endedAt": "2026-10-18T00:10:00.400Z",
            "visibility": "unlisted", "createdAt": "2026-10-18T19:20:00.000Z", "choice": "Fiction",
        ])
        #expect(store.entries(for: read.uri).map(\.rkey) == [added.rkey])
        // A length given stands over the times, and none is negative.
        store.addTimeEntry(read, startedAt: "2026-10-18T09:00:00Z", endedAt: "2026-10-18T10:00:00Z", note: "Long", durationSeconds: 90.5)
        store.addTimeEntry(read, startedAt: "2026-10-18T10:00:00Z", endedAt: "2026-10-18T09:00:00Z")
        #expect(store.entries(for: read.uri).map { $0.value["value"] } == [2400, 91, 0])
        #expect(store.entries(for: read.uri)[1].value["note"] == "Long")

        #expect(store.addTimeEntry(read, startedAt: "soon", endedAt: "2026-10-18T09:00:00Z") == OkResult(ok: false))
        #expect(store.addTimeEntry(V.row("number", "run"), startedAt: "2026-10-18T09:00:00Z", endedAt: "2026-10-18T09:00:00Z")
            == OkResult(ok: false))
    }

    // MARK: Connected trackers

    private func plays(_ days: [String]) {
        for (i, day) in days.enumerated() {
            world.host.put(["at": .string("\(day)T10:00:00.000Z")], did: V.me, collection: "app.test.play", rkey: "p\(i)")
        }
    }

    private func connect(_ rkey: String = "plays") {
        put(.number, rkey, ["name": "Plays", "inputMethod": "value", "visibility": "public",
                            "connection": ["collection": "app.test.play", "metric": "count", "dateField": "at",
                                           "connectedAt": "2026-10-16T08:00:00.000Z"]])
    }

    @Test func counting() async throws {
        connect()
        plays(["2026-10-15", "2026-10-16", "2026-10-16", "2026-10-18"])
        await world.signIn()
        let tracker = try #require(store.trackers.first)
        func days() -> [String: Int] {
            Dictionary(uniqueKeysWithValues: store.entries(for: tracker.uri).compactMap { row in
                row.value["date"]?.stringValue.map { ($0, row.value["value"]?.intValue ?? -1) }
            })
        }
        #expect(days() == ["2026-10-16": 2, "2026-10-18": 1] && world.queued.count == 2)
        let first = try #require(store.entries(for: tracker.uri).first)
        #expect(first.rkey == deterministicEntryRkey(trackerUri: tracker.uri, date: "2026-10-16"))
        #expect(first.value["auto"] == true && first.value["backfill"] == nil && first.value["visibility"] == "public"
            && first.value["createdAt"] == "2026-10-16T12:00:00.000Z" && first.value["trackerKind"] == "number")

        // One taken away at its source goes; one logged by hand stays.
        await world.flush()
        world.log(tracker, 9, on: "2026-10-17")
        world.host.remove(did: V.me, collection: "app.test.play", rkey: "p3")
        world.host.put(["at": "2026-10-17T10:00:00.000Z"], did: V.me, collection: "app.test.play", rkey: "p4")
        await store.refresh()
        await world.settle()
        #expect(days() == ["2026-10-16": 2, "2026-10-17": 9])
        #expect(await store.syncConnectedTracker(tracker) == ConnectionSyncResult(ok: true, capped: false, changed: 0))

        // The past, when asked.
        #expect(await store.syncConnectedTracker(tracker, history: true) == ConnectionSyncResult(ok: true, capped: false, changed: 1))
        #expect(days()["2026-10-15"] == 1 && store.entries(for: tracker.uri).first?.value["backfill"] == true)
        // Read already, and cut short: what it doesn't show isn't gone.
        #expect(await store.syncConnectedTracker(tracker, history: true, records: [], capped: true)
            == ConnectionSyncResult(ok: true, capped: true, changed: 0))
        #expect(await store.syncConnectedTracker(tracker, history: true, records: [])
            == ConnectionSyncResult(ok: true, capped: false, changed: 2))
        #expect(days() == ["2026-10-17": 9])
    }

    @Test func countingThatStops() async throws {
        connect()
        plays(["2026-10-17"])
        let gate = world.services.hold { $0.collection == "app.test.play" }
        await world.signIn()
        let tracker = try #require(store.trackers.first)
        #expect(gate.isWaiting)
        // Under way already.
        #expect(await store.syncConnectedTracker(tracker) == ConnectionSyncResult(ok: false))
        // Deleted while its source was read: nothing brings it back.
        world.delete(tracker)
        gate.open()
        await world.settle()
        #expect(store.entriesByTracker.values.allSatisfy(\.isEmpty) && world.queuedKeys == ["delete number/plays"])

        world.services.fail { $0.collection == "app.test.play" ? StoreWorld.error(502) : nil }
        store.trackers = [tracker]
        #expect(await store.syncConnectedTracker(tracker) == ConnectionSyncResult(ok: false) && store.syncing.isEmpty)
        #expect(await store.syncConnectedTracker(V.row("number", "run", ["inputMethod": "value"])) == ConnectionSyncResult(ok: false))
    }

    // MARK: An invite

    @Test(arguments: [("mira.test", "did:plc:mira"), ("did:plc:mira", "did:plc:mira"), ("me.test", nil), ("nobody.test", nil)]
        as [(String, String?)])
    func anInvite(_ ref: String, _ from: String?) async {
        let world = StoreWorld(handles: ["mira.test": "did:plc:mira", "me.test": V.me])
        world.device.kv.setString(ref, forKey: ReferralService.pendingRefKey)
        await world.signIn()
        #expect(world.store.pendingReferrer == from.map { PendingReferrer(did: $0, ref: ref) })
        #expect((world.device.kv.string(forKey: ReferralService.pendingRefKey) == nil) == (from == nil))
        #expect(world.queued.isEmpty)
        // Answered on another device since.
        world.host.put(["referrer": "did:plc:alex"], did: V.me, collection: TrackerCollection.referral.nsid, rkey: "self")
        world.device.kv.setString(ref, forKey: ReferralService.pendingRefKey)
        await world.store.load()
        await world.settle()
        #expect(world.store.pendingReferrer == nil && world.device.kv.string(forKey: ReferralService.pendingRefKey) == nil)
    }

    // MARK: The spaces

    private static let ride: JSONObject = ["name": "Ride", "fields": [["key": "km", "type": "number"],
                                                                      ["key": "hr", "type": "number", "visibility": "private"]]]

    private func part(_ rkey: String, of tracker: String) -> JSONObject {
        ["entry": .string(V.uri("entry", rkey)), "tracker": .string(tracker), "fields": [["key": "hr", "value": 150]]]
    }

    /// Spaces are found after the first load: it runs again, and brings the
    /// private trackers, and the private parts into their rows.
    @Test func spacesFound() async {
        put(.dataset, "ride", Self.ride)
        put(.entry, "r1", ["tracker": .string(V.uri("dataset", "ride")), "trackerKind": "dataset", "fields": [["key": "km", "value": 10]]])
        put(.number, "pulse", ["name": "Pulse"], space: V.personal)
        put(.entryPart, "r1", part("r1", of: V.uri("dataset", "ride")), space: V.personal)
        put(.folder, "body", ["name": "Body", "members": []])
        put(.folderPart, "body", ["folder": .string(V.uri("folder", "body")), "members": []], space: V.personal)
        await world.signIn()
        #expect(store.trackers.map(\.rkey) == ["ride"] && store.partsAt == nil && store.privatePartSpace == nil)
        #expect(store.partsState == PartsState(read: false, reachable: false))
        useSpaces()
        await world.settle()
        #expect(Set(store.trackers.map(\.rkey)) == ["ride", "pulse"] && store.partsAt == world.clock.now())
        #expect(store.partsState == PartsState(read: true, reachable: true) && store.privatePartSpace == V.personal)
        let row = store.entries(for: V.uri("dataset", "ride")).first
        #expect(row?.part != nil && row?.value["fields"]?.arrayValue?.count == 2)
        // Said again, it isn't news.
        world.services.forgetCalls()
        useSpaces()
        await world.settle()
        #expect(world.services.calls.isEmpty)
        // Gone again, and nothing private with them but what an area says it
        // can't show.
        useSpaces(false)
        await world.settle()
        #expect(store.trackers.map(\.rkey) == ["ride"] && store.entryParts.isEmpty && store.folderParts.map(\.rkey) == ["body"])
    }

    /// The parts of a tracker and of an area that are gone are deleted, once,
    /// and only by the second load to read everything and find them so.
    @Test func whatBelongsToNothing() async {
        useSpaces()
        put(.dataset, "ride", Self.ride)
        put(.entryPart, "kept", part("kept", of: V.uri("dataset", "ride")), space: V.personal)
        put(.entryPart, "gone", part("gone", of: V.uri("dataset", "gone")), space: V.personal)
        put(.folderPart, "gone", ["folder": .string(V.uri("folder", "gone")), "members": []], space: V.personal)
        world.services.fail { $0.reads(.follow) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(world.queued.isEmpty && store.entryParts.count == 2 && store.folderParts.count == 1)
        world.services.fail { $0.kind == .delete ? StoreWorld.error(400) : nil }
        await store.load()
        await world.settle()
        // Found so once: left out, and left alone.
        #expect(world.queued.isEmpty)
        #expect(store.entryParts.map(\.rkey) == ["kept"] && store.folderParts.isEmpty)
        await store.load()
        await world.settle()
        #expect(Set(world.queuedKeys) == ["delete entryPart/gone", "delete folderPart/gone"])
        #expect(store.entryParts.map(\.rkey) == ["kept"] && store.folderParts.isEmpty)
        // Turned down: not asked for again.
        await world.flush()
        await store.load()
        await world.settle()
        #expect(world.queued.isEmpty && world.messages.isEmpty && onHost(.entryPart, "gone", space: V.personal) != nil)
    }

    /// A form and an area made on another device while this one reads keep
    /// their private parts (web-faults AY; the web's `check-sync`): a load
    /// reads the parts after the trackers and folders they name.
    @Test func madeElsewhereWhileThisOneReads() async {
        useSpaces()
        put(.number, "pulse", ["name": "Pulse"], space: V.personal)
        await world.signIn()
        let lifts = V.uri("dataset", "lifts"), pulse = V.uri(in: V.personal, "number", "pulse")
        // Once the forms and the folders are read, and before the spaces are.
        let gate = world.services.hold { $0.reads(.follow) }
        let load = Task { await store.load() }
        await world.settle { gate.isWaiting }
        await world.settle()
        put(.dataset, "lifts", ["name": "Lifts", "fields": [["key": "reps", "type": "number"],
                                                            ["key": "weight", "type": "number", "visibility": "private"]]])
        put(.entry, "row", ["tracker": .string(lifts), "trackerKind": "dataset", "fields": [["key": "reps", "value": 5]]])
        put(.folder, "body", ["name": "Body", "members": []])
        put(.entryPart, "row", ["entry": .string(V.uri("entry", "row")), "tracker": .string(lifts),
                                "fields": [["key": "weight", "value": 80]]], space: V.personal)
        put(.folderPart, "body", ["folder": .string(V.uri("folder", "body")), "members": [.string(pulse)]], space: V.personal)
        gate.open()
        await load.value
        await world.settle()
        // Left out, and left alone.
        #expect(store.tracker(byUri: lifts) == nil && store.entryParts.isEmpty && store.folderParts.isEmpty && world.queued.isEmpty)
        #expect(onHost(.entryPart, "row", space: V.personal) != nil && onHost(.folderPart, "body", space: V.personal) != nil)
        // And there at the next.
        await store.load()
        await world.settle()
        let row = store.entries(for: lifts).first
        #expect(row?.part != nil && row?.value["fields"]?.arrayValue?.count == 2)
        #expect(store.folderParts.map(\.rkey) == ["body"] && world.queued.isEmpty)
        // Their form and folder deleted there: two loads later both are gone.
        world.host.remove(did: V.me, collection: TrackerCollection.dataset.nsid, rkey: "lifts")
        world.host.remove(did: V.me, collection: TrackerCollection.folder.nsid, rkey: "body")
        await store.load()
        await world.settle()
        #expect(world.queued.isEmpty && store.entryParts.isEmpty && store.folderParts.isEmpty)
        await store.load()
        await world.settle()
        #expect(Set(world.queuedKeys) == ["delete entryPart/row", "delete folderPart/body"])
        await world.flush()
        #expect(onHost(.entryPart, "row", space: V.personal) == nil && onHost(.folderPart, "body", space: V.personal) == nil)
    }

    /// An area deleted here may come back with its Undo, so its part stays.
    @Test func anAreaDeletedHere() async {
        useSpaces()
        put(.folderPart, "body", ["folder": .string(V.uri("folder", "body")), "members": []], space: V.personal)
        store.areasDeletedHere = []
        store.initialize(did: V.me, handle: nil)
        store.areasDeletedHere = ["body"]
        await world.settle()
        #expect(world.queued.isEmpty && store.folderParts.map(\.rkey) == ["body"])
    }

    /// A space that doesn't answer keeps what the store holds for it, twice;
    /// the third load in a row is believed.
    @Test func aSpaceThatFails() async {
        useSpaces()
        put(.number, "pulse", ["name": "Pulse"], space: V.personal)
        await world.signIn()
        let read = store.loadedAt
        world.services.fail { $0.space != nil ? StoreWorld.error(502) : nil }
        for load in 1 ... 3 {
            world.clock.advance(seconds: 60)
            await store.load()
            #expect(store.trackers.map(\.rkey) == (load < 3 ? ["pulse"] : []) && (store.loadedAt == read) == (load < 3))
        }
    }

    // MARK: What the drain does to the parts

    /// An entry refused for good takes the part written with it, and the row
    /// keeps the one its host has.
    @Test func aRefusedRow() async {
        useSpaces()
        let ride = V.uri("dataset", "ride")
        put(.dataset, "ride", Self.ride)
        await world.signIn()
        #expect(store.partsAt != nil)
        world.services.fail { $0.puts(.entry) ? StoreWorld.error(400) : nil }
        let row: JSONObject = ["tracker": .string(ride), "trackerKind": "dataset", "fields": [["key": "km", "value": 10]]]
        store.entryParts = [store.record(.entryPart, "r1", part("r1", of: ride), space: V.personal)]
        store.enqueueBatch([
            BatchItem(type: .put, collection: TrackerCollection.entry.nsid, rkey: "r1", record: row),
            BatchItem(type: .put, collection: TrackerCollection.entryPart.nsid, rkey: "r1", record: part("r1", of: ride),
                      space: V.personal, after: true),
        ])
        await world.flush()
        #expect(world.queued.isEmpty && store.entryParts.isEmpty && world.messages == [DrainLoadTests.dropped])
        #expect(!world.services.writes.contains { $0.puts(.entryPart) })
        #expect(onHost(.entry, "r1") == nil && onHost(.entryPart, "r1", space: V.personal) == nil)
    }

    /// The part of a row that landed still waits when the app is launched again
    /// with the clock set back: an edit of the row alone is stamped after it.
    @Test func theClockSetBack() async throws {
        useSpaces()
        let ride = V.uri("dataset", "ride")
        put(.dataset, "ride", Self.ride)
        await world.signIn()
        world.services.fail { $0.puts(.entryPart) ? StoreWorld.error(503) : nil }
        var row: JSONObject = ["tracker": .string(ride), "trackerKind": "dataset", "fields": [["key": "km", "value": 10]]]
        store.enqueueBatch([
            BatchItem(type: .put, collection: TrackerCollection.entry.nsid, rkey: "r1", record: row),
            BatchItem(type: .put, collection: TrackerCollection.entryPart.nsid, rkey: "r1", record: part("r1", of: ride),
                      space: V.personal, after: true),
        ])
        await world.flush()
        #expect(world.queuedKeys == ["put entryPart/r1"])
        let tag = try #require(world.queued[0].versions?.last?.tag)

        let next = StoreWorld(on: world.device, services: world.services, now: "2026-10-18T09:00:00.000Z", launch: 1)
        next.network.isOnline = false
        next.store.initialize(did: V.me, handle: nil)
        row["note"] = "Windy"
        next.store.enqueuePut(.entry, "r1", row)
        let edit = try #require(next.queued.first { $0.collection == TrackerCollection.entry.nsid })
        #expect(edit.since! > tag && edit.ts < tag)
    }

    // MARK: An occurrence

    /// Two devices answered one check-in: what is written holds both, and so
    /// does what is shown.
    @Test func anOccurrence() async {
        func answers(_ trackers: [String]) -> JSONObject {
            ["checkin": "evening", "date": "2026-10-18", "n": 1, "startedAt": "2026-10-18T18:00:00.000Z",
             "answered": .array(trackers.map { .string(V.uri("number", $0)) }), "skipped": [], "entries": [],
             "updatedAt": "2026-10-18T18:01:00.000Z"]
        }
        let rkey = "evening-2026-10-18-1"
        put(.checkin, rkey, answers(["run"]))
        await world.signIn()
        put(.checkin, rkey, answers(["run", "swim"]))
        let mine = answers(["run", "read"])
        store.checkinRecords = [store.record(.checkin, rkey, mine)]
        store.enqueueOccurrence(rkey, mine)
        #expect(world.queued.first?.base == answers(["run"]))
        await world.flush()
        let written = Set(onHost(.checkin, rkey)?["answered"]?.arrayValue ?? [])
        #expect(written == Set(["run", "swim", "read"].map { .string(V.uri("number", $0)) }))
        #expect(store.checkinRecords.first?.value == onHost(.checkin, rkey))
    }
}
