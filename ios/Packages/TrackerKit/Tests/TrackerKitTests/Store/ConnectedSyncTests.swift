// Trackers that count another app's records, over the store (docs/ios/port/
// 02-store.md §1.6, §2.11, vectors §5.20): what a sync writes, what it leaves,
// and the actions that connect one. The pure diff is `AutoEntryDiffTests`';
// the sync after a load is `LoadSettlesTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ConnectedSyncTests {
    typealias V = StoreVectors
    typealias Result = ConnectionSyncResult

    nonisolated static let posts = "app.bsky.feed.post"

    let world: StoreWorld
    var store: TrackerStore { world.store }

    init() {
        world = StoreWorld()
    }

    // MARK: §5.20's tracker

    private static let connection: JSONObject = ["collection": .string(posts), "connectedAt": "2026-10-15T10:00:00.000Z"]

    /// Counts posts since 15 October, with a day logged by hand (16 = 5), two
    /// counted since (15 = 2, 17 = 3) and one from before (14 = 1).
    private func counting(on world: StoreWorld, _ connection: JSONObject = connection) -> RepoRecord {
        let tracker = V.row("number", "posts", ["name": "Posts", "inputMethod": "value", "scale": 0, "visibility": "public",
                                               "connection": .object(connection)])
        func day(_ d: String, _ value: Int, auto: Bool) -> RepoRecord {
            var record: JSONObject = ["$type": .string(TrackerCollection.entry.nsid), "tracker": .string(tracker.uri),
                                      "trackerKind": "number", "date": .string("2026-10-\(d)"), "value": .int(value),
                                      "visibility": "public", "createdAt": .string("2026-10-\(d)T12:00:00.000Z")]
            if auto { record["auto"] = true }
            return V.row("entry", deterministicEntryRkey(trackerUri: tracker.uri, date: "2026-10-\(d)"), record)
        }
        world.store.trackers = [tracker]
        world.store.entriesByTracker[tracker.uri] =
            [day("14", 1, auto: true), day("15", 2, auto: true), day("16", 5, auto: false), day("17", 3, auto: true)]
        return tracker
    }

    /// That many posts on each day of October.
    private static func posts(_ days: [String: Int]) -> [JSONValue] {
        days.sorted { $0.key < $1.key }.flatMap { day, n in
            (0 ..< n).map { .object(["createdAt": .string("2026-10-\(day)T1\($0 % 10):00:00.000Z")]) }
        }
    }

    /// Puts them in the account's own repo, to be read.
    private func post(_ days: [String: Int], on world: StoreWorld) {
        for (i, record) in Self.posts(days).enumerated() {
            world.host.put(record.objectValue ?? [:], did: V.me, collection: Self.posts, rkey: "p\(i)")
        }
    }

    /// "17 = 7" for a day put (and what marks it), "- 14" for one deleted.
    private func written(_ world: StoreWorld, _ tracker: RepoRecord) -> [String] {
        world.queued.filter { $0.collection == TrackerCollection.entry.nsid }.map { op in
            guard let record = op.record else { return "- \(Self.day(of: op.rkey, tracker))" }
            let date = record["date"]?.stringValue ?? "", value = record["value"]?.intValue ?? -1
            #expect(op.rkey == deterministicEntryRkey(trackerUri: tracker.uri, date: date), "the day's own rkey")
            #expect(record["auto"] == true && record["createdAt"] == .string("\(date)T12:00:00.000Z")
                && record["trackerKind"] == "number" && record["tracker"] == .string(tracker.uri))
            return "\(date.dropFirst(5)) = \(value)\(record["backfill"] == true ? ", past" : "")"
        }.sorted()
    }

    /// The day an entry's rkey stands for.
    private static func day(of rkey: String, _ tracker: RepoRecord) -> String {
        for month in ["2026-10", "2026-11", "2026-12"] {
            for d in 1 ... 31 {
                let date = "\(month)-\(d < 10 ? "0" : "")\(d)"
                if deterministicEntryRkey(trackerUri: tracker.uri, date: date) == rkey { return String(date.dropFirst(5)) }
            }
        }
        return "?"
    }

    /// The days held, oldest first, as "12-03 = 2".
    private func days(_ world: StoreWorld, _ tracker: RepoRecord) -> [String] {
        world.store.entries(for: tracker.uri).map {
            "\($0.value["date"]?.stringValue?.dropFirst(5) ?? "?") = \($0.value["value"]?.intValue ?? -1)"
        }
    }

    // MARK: Forward and history

    @Test func forward() async {
        await world.signInThenOffline()
        let tracker = counting(on: world)
        post(["15": 2, "16": 4, "17": 7, "18": 1], on: world)
        #expect(await store.syncConnectedTracker(tracker) == Result(ok: true, capped: false, changed: 2))
        // 14 is from before it was connected, 16 was logged by hand.
        #expect(written(world, tracker) == ["10-17 = 7", "10-18 = 1"])
        #expect(days(world, tracker) == ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 7", "10-18 = 1"])
        #expect(world.sent(store.entries(for: tracker.uri).last)?["visibility"] == "public")
        #expect(world.messages.isEmpty && world.haptics.felt.isEmpty)

        // Nothing changed since, so nothing is written.
        #expect(await store.refreshConnection(tracker) == Result(ok: true, capped: false, changed: 0))
        #expect(world.queued.count == 2)
    }

    /// A play keeps its artists in a list. A tracker made before that list was
    /// read through was stored with `artistName`, which no play carries: it is
    /// read as the path it meant, and its record is left as it was (the web's
    /// check-sync, "a tracker stored with a play's old field counts its
    /// artists"; 05 §5.15).
    @Test func aPlaysOldField() async {
        for collection in ["fm.teal.alpha.feed.play", "fm.teal.feed.play"] {
            let world = StoreWorld()
            await world.signInThenOffline()
            let connection: JSONObject = ["collection": .string(collection), "metric": "distinct", "field": "artistName",
                                          "dateField": "playedTime", "connectedAt": "2026-09-01T08:00:00.000Z"]
            let tracker = V.row("number", "artists", ["name": "Artists", "inputMethod": "value", "scale": 0,
                                                      "visibility": "public", "connection": .object(connection)])
            world.store.trackers = [tracker]
            // The first from before it was connected, so the second is not new.
            let plays: [(String, [String])] = [("2026-08-20", ["Heilung"]), ("2026-09-02", ["Heilung"]),
                                               ("2026-09-03", ["Blood Orange", "Samantha Urbani"]), ("2026-10-17", ["Nick Drake"])]
            for (i, (day, names)) in plays.enumerated() {
                world.host.put(["trackName": "A song", "artists": .array(names.map { ["artistName": .string($0)] }),
                                "playedTime": .string("\(day)T10:00:00.000Z")],
                               did: V.me, collection: collection, rkey: "p\(i)")
            }
            #expect(await world.store.syncConnectedTracker(tracker) == Result(ok: true, capped: false, changed: 2))
            #expect(days(world, tracker) == ["09-03 = 2", "10-17 = 1"], "\(collection)")
            // Nothing wrote the tracker: its record says what it said.
            #expect(world.queued.allSatisfy { $0.collection == TrackerCollection.entry.nsid })
            #expect(world.store.trackers.first?.value["connection"]?.objectValue?["field"] == "artistName")
        }
    }

    @Test func history() async {
        await world.signInThenOffline()
        let tracker = counting(on: world)
        let records = Self.posts(["13": 1, "15": 2, "17": 7])
        #expect(await store.syncConnectedTracker(tracker, history: true, records: records) == Result(ok: true, capped: false, changed: 3))
        #expect(written(world, tracker) == ["- 10-14", "10-13 = 1, past", "10-17 = 7"])
        #expect(days(world, tracker) == ["10-13 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 7"])
    }

    /// A tracker suggested from another app starts with its last days: from
    /// that one on, the days before it as they were.
    @Test func fromADayOn() async throws {
        await world.signIn()
        let tracker = counting(on: world)
        post(["12": 3, "13": 4, "15": 2, "17": 7], on: world)
        #expect(await store.importPastFrom(tracker, "2026-10-13") == Result(ok: true, capped: false, changed: 3))
        #expect(days(world, tracker) == ["10-13 = 4", "10-15 = 2", "10-16 = 5", "10-17 = 7"])
        // Its whole past can still be brought in.
        let connection = store.currentTracker(tracker.uri)?.tracker.connection
        #expect(connection?.raw["backfilledAt"] == nil)
        #expect(ConnectionForm.pastFrom(connection, store.entries(for: tracker.uri)) == "2026-10-13")
        #expect(await store.importPastFrom(tracker, "2026-10-15") == Result(ok: true, capped: false, changed: 0))
        #expect(days(world, tracker).first == "10-13 = 4")
    }

    /// The newest first, as a host lists them.
    private static func newest(_ days: [String: Int]) -> [JSONValue] { posts(days).reversed() }

    /// Cut short, the read says nothing about the days it didn't reach.
    @Test func historyCutShort() async {
        await world.signInThenOffline()
        let tracker = counting(on: world)
        let records = Self.newest(["12": 10, "13": 1, "15": 2, "17": 7])
        #expect(await store.syncConnectedTracker(tracker, history: true, records: records, capped: true)
            == Result(ok: true, capped: true, changed: 2))
        #expect(written(world, tracker) == ["10-13 = 1, past", "10-17 = 7"])
        #expect(days(world, tracker) == ["10-13 = 1", "10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 7"])
    }

    /// A sync cut short takes no counted day away, and leaves the one it
    /// stopped in alone: it read only part of that one.
    @Test func forwardCutShort() async {
        await world.signInThenOffline()
        let tracker = counting(on: world)
        #expect(await store.syncConnectedTracker(tracker, records: Self.newest(["15": 10, "18": 1]), capped: true)
            == Result(ok: true, capped: true, changed: 1))
        #expect(written(world, tracker) == ["10-18 = 1"], "the 17th isn't there, and stays")
        #expect(await store.syncConnectedTracker(tracker, records: Self.newest(["15": 10, "17": 7, "18": 2]), capped: true)
            == Result(ok: true, capped: true, changed: 2))
        #expect(days(world, tracker) == ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 7", "10-18 = 2"])
        #expect(await store.syncConnectedTracker(tracker, records: Self.newest(["15": 2, "18": 2]))
            == Result(ok: true, capped: false, changed: 1))
        #expect(days(world, tracker) == ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-18 = 2"], "one that read it all does")
    }

    /// A first time counted once isn't counted again as it leaves the read.
    @Test func firstTimesCutShort() async {
        await world.signInThenOffline()
        let tracker = counting(on: world, Self.connection.merging(["metric": "distinct", "field": "artist"]) { _, new in new })
        func plays(_ day: String, _ artists: [String]) -> [JSONValue] {
            artists.map { .object(["createdAt": .string("2026-10-\(day)T12:00:00.000Z"), "artist": .string($0)]) }
        }
        // "B" was first heard on the 15th, and again since.
        let since = plays("18", ["B", "C"]) + plays("17", ["B", "D", "E", "F"])
        let whole = since + plays("15", ["B", "G"]) + plays("14", Array(repeating: "A", count: 10))
        #expect(await store.syncConnectedTracker(tracker, records: whole, capped: true) == Result(ok: true, capped: true, changed: 1))
        let held = ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 3", "10-18 = 1"]
        #expect(days(world, tracker) == held)
        // The read now stops after it: it looks new on the 17th.
        let cut = since + plays("15", Array(repeating: "G", count: 10))
        #expect(await store.syncConnectedTracker(tracker, records: cut, capped: true) == Result(ok: true, capped: true, changed: 0))
        #expect(days(world, tracker) == held)
    }

    /// Settings say that saving counts the days again, the new way: those it
    /// read whole are, and the day it stopped in and before are left.
    @Test func countedAnotherWayCutShort() async throws {
        await world.signIn()
        let tracker = counting(on: world, ["collection": .string(Self.posts), "connectedAt": "2026-10-01T10:00:00.000Z"])
        for i in 0 ..< ConnectionService.defaultMaxPages * ConnectionService.page + 100 {
            let day = i < 1000 ? "15" : i < 2500 ? "17" : "18"
            world.host.put(["createdAt": .string("2026-10-\(day)T12:00:00.000Z"), "lang": .string(i > 4000 ? "cy" : "en")],
                           did: V.me, collection: Self.posts, rkey: "p\(10_000 + i)")
        }
        await store.connectTracker(tracker, connection: ConnectionConfig(raw: [
            "collection": .string(Self.posts), "metric": "count", "filters": [["path": "lang", "op": "eq", "equals": "cy"]]]))
        #expect(days(world, tracker) == ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-18 = 99"])
        #expect(store.recounts.isEmpty)
    }

    /// Its source can't be read just then: the launch that can counts the days
    /// again, once.
    @Test func countedAnotherWayByALaterLaunch() async throws {
        await world.signIn()
        let tracker = counting(on: world, ["collection": .string(Self.posts), "connectedAt": "2026-10-01T10:00:00.000Z"])
        for row in [tracker] + store.entries(for: tracker.uri) {
            world.host.put(row.value, did: V.me, collection: row.collection, rkey: row.rkey)
        }
        for i in 0 ..< ConnectionService.defaultMaxPages * ConnectionService.page + 100 {
            let day = i < 1000 ? "15" : i < 2500 ? "17" : "18"
            world.host.put(["createdAt": .string("2026-10-\(day)T12:00:00.000Z"), "lang": .string(i > 4000 ? "cy" : "en")],
                           did: V.me, collection: Self.posts, rkey: "p\(10_000 + i)")
        }
        world.services.fail { $0.collection == Self.posts ? StoreWorld.error(502) : nil }
        await store.connectTracker(tracker, connection: ConnectionConfig(raw: [
            "collection": .string(Self.posts), "metric": "count", "filters": [["path": "lang", "op": "eq", "equals": "cy"]]]))
        await world.flush()
        store.persistNow()
        let before = ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 3"]
        #expect(days(world, tracker) == before && world.queued.isEmpty)
        func launch(_ n: Int) async -> StoreWorld {
            let next = StoreWorld(on: world.device, services: world.services, launch: n)
            await next.signIn()
            await next.settle { next.store.settledAt != nil }
            await next.settle()
            await next.flush()
            next.store.persistNow()
            return next
        }
        let blind = await launch(1)
        #expect(days(blind, tracker) == before, "it can't read it either")
        world.services.answer()
        #expect(await days(launch(2), tracker) == ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-18 = 99"])
        // Once is all: a day counted since isn't taken away by the next cut short.
        let kept = V.row("entry", deterministicEntryRkey(trackerUri: tracker.uri, date: "2026-10-17"),
                         ["tracker": .string(tracker.uri), "trackerKind": "number", "date": "2026-10-17", "value": 4, "auto": true,
                          "visibility": "public", "createdAt": "2026-10-17T12:00:00.000Z"])
        world.host.put(kept.value, did: V.me, collection: kept.collection, rkey: kept.rkey)
        #expect(await days(launch(3), tracker) == ["10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 4", "10-18 = 99"])
    }

    @Test func whatIsNotCounted() async {
        await world.signInThenOffline()
        let tracker = counting(on: world)
        let gate = world.services.hold { $0.collection == Self.posts }
        async let reading = store.syncConnectedTracker(tracker)
        await world.settle()
        #expect(gate.isWaiting && store.syncing.contains(tracker.uri))
        #expect(await store.refreshConnection(tracker) == Result(ok: false), "under way already")
        store.trackers = []
        gate.open()
        #expect(await reading == Result(ok: false), "deleted while its source was read")
        #expect(store.syncing.isEmpty)

        // Not a number tracker, not connected, not the store's.
        let connection: JSONValue = .object(Self.connection)
        for other in [V.row("list", "reading", ["connection": connection]), V.row("number", "run", ["inputMethod": "value"]),
                      V.row("number", "odd", ["connection": ["collection": ""]])] {
            store.trackers = [other]
            #expect(await store.syncConnectedTracker(other, records: []) == Result(ok: false), "\(other.uri)")
        }
        #expect(await store.syncConnectedTracker(tracker, records: []) == Result(ok: false))
        #expect(world.queued.isEmpty)
    }

    /// The account changed while the source was read: nothing of the old one's
    /// is written into the new one's.
    @Test func anotherAccount() async {
        await world.signIn()
        let tracker = counting(on: world)
        post(["18": 1], on: world)
        let gates = (0 ..< 2).map { _ in world.services.hold { $0.collection == Self.posts } }
        async let past = store.backfillWithFeedback(tracker)
        await world.settle()
        await world.signIn("did:plc:alex")
        gates.forEach { $0.open() }
        #expect(await past == Result(ok: false))
        await world.settle()
        #expect(world.outbox.ops(for: "did:plc:alex").isEmpty && world.queued.isEmpty && world.toasts.toasts.isEmpty)
    }

    // MARK: Changed while its source is read

    /// An import that lands after Disconnect keeps what it counted, and doesn't
    /// connect the tracker again.
    @Test func disconnectedMeanwhile() async throws {
        await world.signIn()
        let tracker = counting(on: world)
        post(["13": 1, "15": 2, "18": 1], on: world)
        let gate = world.services.hold { $0.collection == Self.posts }
        async let reading = store.backfillConnectedTracker(tracker)
        await world.settle()
        #expect(gate.isWaiting)
        store.disconnectTracker(tracker)
        gate.open()
        #expect(await reading == Result(ok: true, capped: false, changed: 2))
        await world.flush()
        #expect(store.currentTracker(tracker.uri)?.value["connection"] == nil)
        #expect(world.host.records(did: V.me, collection: TrackerCollection.number.nsid).first?.value["connection"] == nil)
        #expect(days(world, tracker) == ["10-13 = 1", "10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 3", "10-18 = 1"],
                "and takes none of the days counted before")
    }

    /// Connected to something else meanwhile: what was read is the old count,
    /// and the new one is made instead.
    @Test func connectedToAnotherMeanwhile() async throws {
        await world.signIn()
        let tracker = counting(on: world)
        store.entriesByTracker = [:]
        post(["16": 1, "18": 1], on: world)
        world.host.put(["createdAt": "2026-10-18T09:00:00.000Z"], did: V.me, collection: "app.test.play", rkey: "a")
        world.host.put(["createdAt": "2026-10-18T09:30:00.000Z"], did: V.me, collection: "app.test.play", rkey: "b")
        let gate = world.services.hold { $0.collection == Self.posts }
        async let reading = store.backfillConnectedTracker(tracker)
        await world.settle()
        await store.connectTracker(tracker, connection: ConnectionConfig(raw: ["collection": "app.test.play", "metric": "count"]))
        #expect(gate.isWaiting && days(world, tracker).isEmpty)
        gate.open()
        #expect(await reading == Result(ok: false))
        await world.settle()
        let held = try #require(store.currentTracker(tracker.uri)?.tracker.connection?.raw)
        #expect(held["collection"] == "app.test.play" && held["backfilledAt"] == nil)
        #expect(days(world, tracker) == ["10-18 = 2"])
    }

    /// What an import writes is worked out from the days as they are when it
    /// is queued: one logged by hand meanwhile is the owner's.
    @Test func loggedByHandMeanwhile() async throws {
        await world.signIn()
        let tracker = counting(on: world)
        post(["13": 1, "17": 1, "18": 4], on: world)
        let gate = world.services.hold { $0.collection == Self.posts }
        async let reading = store.backfillConnectedTracker(tracker)
        await world.settle()
        #expect(gate.isWaiting)
        store.disconnectTracker(tracker)
        let held = try #require(store.currentTracker(tracker.uri))
        #expect(store.logNumber(held, value: 7, date: "2026-10-18").ok && store.logNumber(held, value: 6, date: "2026-10-13").ok)
        gate.open()
        #expect(await reading == Result(ok: true, capped: false, changed: 1))
        await world.flush()
        let now = ["10-13 = 6", "10-14 = 1", "10-15 = 2", "10-16 = 5", "10-17 = 1", "10-18 = 7"]
        #expect(days(world, tracker) == now)
    }

    /// Deleted meanwhile, no day of it comes back.
    @Test func deletedMeanwhile() async {
        await world.signIn()
        let tracker = counting(on: world)
        post(["13": 1, "18": 4], on: world)
        let gate = world.services.hold { $0.collection == Self.posts }
        async let reading = store.backfillConnectedTracker(tracker)
        await world.settle()
        await store.deleteTracker(tracker)
        gate.open()
        #expect(await reading == Result(ok: false))
        await world.flush()
        #expect(store.entriesByTracker[tracker.uri] == nil && world.queued.isEmpty)
        #expect(world.host.records(did: V.me, collection: TrackerCollection.entry.nsid).isEmpty)
    }

    /// What was to be counted again goes with the connection, and the tracker.
    @Test func neverCountedAgain() async {
        await world.signIn()
        let tracker = counting(on: world)
        world.services.fail { $0.collection == Self.posts ? StoreWorld.error(502) : nil }
        for forget in [{ self.store.disconnectTracker(tracker) }, { await self.store.deleteTracker(tracker) }] as [() async -> Void] {
            await store.connectTracker(tracker, connection: ConnectionConfig(raw: Self.connection))
            await store.connectTracker(tracker, connection: ConnectionConfig(raw: ["collection": .string(Self.posts), "metric": "distinct", "field": "lang"]))
            #expect(store.snapshot.recount == [tracker.uri])
            await forget()
            #expect(store.snapshot.recount == [])
        }
    }

    // MARK: Archived

    /// An archived tracker isn't synced; back again, the next sync catches up,
    /// no day lost or twice.
    @Test func archived() async throws {
        await world.signIn()
        let tracker = V.row("number", "posts", ["name": "Posts", "inputMethod": "value", "scale": 0, "createdAt": "2026-10-01T12:00:00.000Z",
                                               "connection": .object(Self.connection)])
        world.host.put(tracker.value, did: V.me, collection: tracker.collection, rkey: tracker.rkey)
        post(["15": 3, "16": 1], on: world)
        await store.refresh()
        await world.settle()
        #expect(days(world, tracker) == ["10-15 = 3", "10-16 = 1"])
        store.toggleArchive(try #require(store.currentTracker(tracker.uri)))
        await world.flush()
        post(["15": 3, "16": 3, "17": 2], on: world)
        await store.refresh()
        await world.settle()
        #expect(days(world, tracker) == ["10-15 = 3", "10-16 = 1"])
        #expect(await store.backfillWithFeedback(tracker) == Result(ok: false))
        #expect(world.messages == ["This tracker is archived. Unarchive it to log."])
        #expect(store.currentTracker(tracker.uri)?.tracker.connection?.raw["backfilledAt"] == nil)

        store.toggleArchive(try #require(store.currentTracker(tracker.uri)))
        await store.refresh()
        await world.settle()
        #expect(days(world, tracker) == ["10-15 = 3", "10-16 = 3", "10-17 = 2"])
        await store.refresh()
        await world.settle()
        #expect(world.host.records(did: V.me, collection: TrackerCollection.entry.nsid).count == 3)
    }

    // MARK: Books and films (P10)

    /// A Books tracker and Bookhive's records, on 17 December.
    @MainActor private struct Library {
        let world = StoreWorld(now: "2026-12-17T12:00:00.000Z")
        let books: RepoRecord

        init(_ more: JSONObject = [:], signedIn: Bool = true) async {
            var connection = TrackerKit.Library.libraryConnection("books") ?? [:]
            connection["connectedAt"] = "2026-12-01T10:00:00.000Z"
            for (key, value) in more { connection[key] = value }
            books = V.row("number", "books", ["name": "Books", "inputMethod": "value", "scale": 0, "connection": .object(connection)])
            guard signedIn else { return }
            await world.signInThenOffline()
            world.store.trackers = [books]
        }

        static let a = row("a", ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-03T19:00:00.000Z"])
        static let b = row("b", ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-12-01T19:00:00.000Z"])
        static let c = row("c", ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-11-20T08:00:00.000Z"])
        /// Ten from before the rest: the day a read cut short stopped in.
        static let old = (0 ..< 10).map { row("old\($0)", ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-11-01T08:00:00.000Z"]) }
        static let d = row("d", ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-03T22:30:00.000Z"])

        static func row(_ rkey: String, _ value: JSONObject) -> JSONValue {
            .object(["uri": .string("at://did:plc:me/buzz.bookhive.book/\(rkey)"), "cid": "bafy", "value": .object(value)])
        }

        func sync(_ records: [JSONValue]?, capped: Bool = false) async -> Result {
            await world.store.syncLibraryCount(books, records: records, capped: capped)
        }
    }

    @Test func aLibraryCount() async {
        let l = await Library()
        #expect(await l.sync([Library.a, Library.b, Library.c, Library.d]) == Result(ok: true, capped: false, changed: 1))
        // `c` was finished before it was connected.
        #expect(written(l.world, l.books) == ["12-03 = 2"])
        #expect(await l.sync([Library.a, Library.b, Library.c, Library.d]) == Result(ok: true, capped: false, changed: 0))
        #expect(await l.sync([Library.b, Library.c, Library.d]) == Result(ok: true, capped: false, changed: 1))
        #expect(written(l.world, l.books) == ["12-03 = 1"])
        #expect(l.world.services.calls.allSatisfy { $0.collection != "buzz.bookhive.book" }, "read by its page already")
    }

    /// The rows' values are as good as the rows; what has neither counts
    /// nothing.
    @Test func aLibraryCountOfValues() async {
        let l = await Library()
        let values = [Library.a, Library.b, Library.c, Library.d].compactMap { $0.objectValue?["value"] }
        #expect(await l.sync(values) == Result(ok: true, capped: false, changed: 1) && days(l.world, l.books) == ["12-03 = 2"])

        let odd = await Library()
        let unnamed: JSONValue = ["value": ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-05T19:00:00.000Z"]]
        #expect(await odd.sync([.null, unnamed, Library.a]) == Result(ok: true, capped: false, changed: 1))
        #expect(days(odd.world, odd.books) == ["12-03 = 1"])
    }

    /// Its past brought in, each read is of the whole collection.
    @Test func aLibraryCountOfThePast() async {
        let l = await Library(["backfilledAt": "2026-12-02T10:00:00.000Z"])
        #expect(await l.sync([Library.a, Library.b, Library.c, Library.d] + Library.old, capped: true)
            == Result(ok: true, capped: true, changed: 2))
        #expect(written(l.world, l.books) == ["11-20 = 1, past", "12-03 = 2"])
        #expect(await l.sync([Library.a, Library.b] + Library.old, capped: true) == Result(ok: true, capped: true, changed: 1))
        #expect(days(l.world, l.books) == ["11-20 = 1", "12-03 = 1"], "a read cut short takes no day away")
        #expect(await l.sync([Library.a, Library.b]) == Result(ok: true, capped: false, changed: 1))
        #expect(days(l.world, l.books) == ["12-03 = 1"] && written(l.world, l.books).contains("- 11-20"))
    }

    @Test func aLibraryNotCounted() async {
        let l = await Library(), store = l.world.store
        #expect(await l.sync(nil) == Result(ok: false), "a read that failed says nothing")
        var archived = l.books
        archived.value["archivedAt"] = "2026-12-10T12:00:00.000Z"
        store.trackers = [archived]
        #expect(await l.sync([Library.a]) == Result(ok: false), "the store's, not the one passed")
        let list = V.row("list", "list", l.books.value)
        store.trackers = [list]
        #expect(await store.syncLibraryCount(list, records: [Library.a]) == Result(ok: false))
        #expect(await l.sync([Library.a]) == Result(ok: false), "not the store's")
        #expect(l.world.queued.isEmpty)

        let out = await Library(signedIn: false)
        #expect(await out.sync([]) == Result(ok: false))
    }

    /// `check-library.mjs`, "the count after a read": over whole rows every
    /// counted day would be taken away.
    @Test func recordValuesNeverWholeRows() {
        let rows = [Library.row("a", ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-10-07T19:00:00.000Z"]),
                    Library.row("b", ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-10-01T19:00:00.000Z"])]
        let books = ConnectionConfig(raw: TrackerKit.Library.libraryConnection("books") ?? [:])
        #expect(books == ConnectionTests.books
            && TrackerKit.Library.libraryConnection("films") == ConnectionTests.films.raw, "the connections the pure vectors read")
        for zone in ["America/Los_Angeles", "Europe/London"] {
            let cal = JSCalendar(timeZone: TimeZone(identifier: zone)!)
            let counted = Connections.deriveEntries(rows.compactMap { $0.objectValue?["value"] }, connection: books, cal: cal)
            #expect(counted.map(\.date) == ["2026-10-07"] && counted.map(\.value) == [1], "\(zone)")
            #expect(Connections.deriveEntries(rows, connection: books, cal: cal).isEmpty, "\(zone)")
        }
    }

    // MARK: Connecting

    /// Connected now, it counts from now; the same collection again keeps the
    /// day, and that its past was brought in.
    @Test func connecting() async throws {
        await world.signIn()
        let tracker = V.row("number", "posts", ["name": "Posts", "inputMethod": "counter", "scale": 0])
        store.trackers = [tracker]
        post(["17": 2, "18": 1], on: world)
        func held() throws -> JSONObject { try #require(store.currentTracker(tracker.uri)?.tracker.connection?.raw) }

        await store.connectTracker(tracker, connection: ConnectionConfig(raw: ["collection": .string(Self.posts), "metric": "count"]))
        #expect(try held() == ["collection": .string(Self.posts), "metric": "count", "connectedAt": "2026-10-18T19:20:00.000Z"])
        #expect(days(world, tracker) == ["10-18 = 1"])

        #expect(await store.backfillConnectedTracker(tracker) == Result(ok: true, capped: false, changed: 1))
        #expect(try held()["backfilledAt"] == "2026-10-18T19:20:00.000Z" && days(world, tracker) == ["10-17 = 2", "10-18 = 1"])

        // From the row the page holds, without its connection: the store's counts.
        world.clock.advance(seconds: 60)
        await store.connectTracker(tracker, connection: ConnectionConfig(raw: ["collection": .string(Self.posts), "metric": "count",
                                                                               "dateField": "createdAt"]))
        #expect(try held() == ["collection": .string(Self.posts), "metric": "count", "dateField": "createdAt",
                               "connectedAt": "2026-10-18T19:20:00.000Z", "backfilledAt": "2026-10-18T19:20:00.000Z"])

        // Another collection starts over.
        await store.connectTracker(tracker, connection: ConnectionConfig(raw: ["collection": "app.test.play", "metric": "count",
                                                                               "backfilledAt": "x"]))
        #expect(try held() == ["collection": "app.test.play", "metric": "count", "backfilledAt": "x",
                               "connectedAt": "2026-10-18T19:21:00.000Z"])

        // What was counted stays, and logs go by hand again.
        let counted = days(world, tracker)
        store.disconnectTracker(tracker)
        #expect(store.currentTracker(tracker.uri)?.value["connection"] == nil && days(world, tracker) == counted && !counted.isEmpty)
        await world.flush()
        #expect(world.host.records(did: V.me, collection: TrackerCollection.number.nsid).first?.value["connection"] == nil)
        #expect(store.logNumber(tracker, value: 1, date: "2026-10-16").ok)
    }

    // MARK: Bringing in the past

    @Test func bringingInThePast() async throws {
        await world.signIn()
        let tracker = counting(on: world, ["collection": .string(Self.posts), "connectedAt": "2026-10-18T10:00:00.000Z"])
        store.entriesByTracker = [:]
        post(["16": 1], on: world)
        #expect(await store.backfillWithFeedback(tracker) == Result(ok: true, capped: false, changed: 1))
        #expect(world.messages == ["Brought in 1 day."] && world.toasts.toasts[0].kind == .success)
        #expect(store.currentTracker(tracker.uri)?.tracker.connection?.raw["backfilledAt"] == "2026-10-18T19:20:00.000Z")

        await store.backfillWithFeedback(tracker)
        #expect(world.messages.last == "Nothing new to bring in.")

        post(["14": 1, "15": 1, "16": 1], on: world)
        await store.backfillWithFeedback(tracker)
        #expect(world.messages.last == "Brought in 2 days.")
    }

    @Test func aPastTooLong() async {
        await world.signIn()
        let tracker = counting(on: world, ["collection": .string(Self.posts), "connectedAt": "2026-10-18T10:00:00.000Z"])
        store.entriesByTracker = [:]
        // One more than a read goes to. The day it stops in isn't brought in.
        for i in 0 ... ConnectionService.defaultMaxPages * ConnectionService.page {
            let day = i < 1000 ? "09" : i < 2500 ? "10" : "11"
            world.host.put(["createdAt": .string("2026-10-\(day)T12:00:00.000Z")], did: V.me, collection: Self.posts, rkey: "p\(10_000 + i)")
        }
        #expect(await store.backfillWithFeedback(tracker).capped == true)
        #expect(world.messages == ["Brought in 2 days, from your latest records only."])
    }

    @Test func aPastNotRead() async {
        await world.signIn()
        let tracker = counting(on: world)
        world.services.fail { $0.collection == Self.posts ? StoreWorld.error(502) : nil }
        #expect(await store.backfillWithFeedback(tracker) == Result(ok: false))
        #expect(world.messages == ["Couldn’t bring in past history. Try again."] && world.toasts.toasts[0].kind == .error)
        world.network.isOnline = false
        #expect(await store.backfillWithFeedback(tracker) == Result(ok: false))
        #expect(world.messages.last == "Bringing in past history needs a connection. Try again when you’re back online.")
        #expect(store.currentTracker(tracker.uri)?.tracker.connection?.raw["backfilledAt"] == nil && world.queued.isEmpty)
    }

    // MARK: What the form asks

    @Test func previewing() async throws {
        await world.signIn()
        post(["15": 2, "18": 1], on: world)
        let preview = try #require(await store.previewConnection(ConnectionConfig(raw: ["collection": .string(Self.posts)])))
        #expect(preview.records == 3 && !preview.capped && preview.entries.map(\.date) == ["2026-10-15", "2026-10-18"]
            && preview.entries.map(\.value) == [2, 1])
        #expect(await store.previewConnection(ConnectionConfig(raw: [:])) == nil)
        #expect(await store.fetchRepoCollections() == [Self.posts])
        let fields = await store.fetchSampleFields(Self.posts)
        #expect(fields.count == 3 && fields.fields.map(\.path) == ["createdAt"])
        #expect(await store.fetchSampleFields("") == SampleFields())

        world.services.fail { _ in StoreWorld.error(502) }
        #expect(await store.previewConnection(ConnectionConfig(raw: ["collection": .string(Self.posts)])) == nil)
        #expect(await store.fetchRepoCollections() == nil)
        #expect(await store.fetchSampleFields(Self.posts).count == nil)
        #expect(world.messages.isEmpty && world.queued.isEmpty, "nothing is saved, nothing is said")
    }
}
