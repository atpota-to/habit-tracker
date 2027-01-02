// Several counts of one source, and a count asked for while another runs
// (docs/ios/port/02-store.md §2.11; the web's `check-sync.mjs`, "a source is
// read once however many trackers count it" and "a count given while another
// runs is made when that one is over"). `SourceCounts` holds what waits.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct SharedSourceTests {
    typealias V = StoreVectors
    typealias Result = ConnectionSyncResult

    nonisolated static let posts = "app.bsky.feed.post", plays = "app.test.play", books = "buzz.bookhive.book"

    let world = StoreWorld(now: "2026-10-18T19:20:00.000Z")
    var store: TrackerStore { world.store }

    /// A tracker counting `collection` since 15 October, on the account's host.
    private func counter(_ rkey: String, _ collection: String, _ more: JSONObject = [:]) -> RepoRecord {
        let connection: JSONObject = ["collection": .string(collection), "connectedAt": "2026-10-15T10:00:00.000Z"]
        let row = V.row("number", rkey, ["name": .string(rkey), "inputMethod": "value", "scale": 0, "visibility": "public",
                                         "createdAt": "2026-10-15T10:00:00.000Z",
                                         "connection": .object(connection.merging(more) { _, new in new })])
        world.host.put(row.value, did: V.me, collection: row.collection, rkey: row.rkey)
        return row
    }

    private func put(_ collection: String, _ rkey: String, day: String, _ more: JSONObject = [:]) {
        world.host.put(["createdAt": .string("2026-10-\(day)T12:00:00.000Z")].merging(more) { _, new in new }, did: V.me, collection: collection, rkey: rkey)
    }

    private func days(_ tracker: RepoRecord) -> [String] {
        store.entries(for: tracker.uri).map { "\($0.value["date"]?.stringValue?.suffix(2) ?? "?") = \($0.value["value"]?.intValue ?? -1)" }
    }

    private func reads(of collection: String) -> Int {
        world.services.calls.count { $0.kind == .read && $0.collection == collection }
    }

    // MARK: One read of a source

    @Test func oneReadForEachSource() async {
        let all = counter("all", Self.posts), langs = counter("langs", Self.posts, ["metric": "distinct", "field": "lang"])
        let german = counter("german", Self.posts, ["filters": [["path": "lang", "op": "eq", "equals": "de"]]])
        let songs = counter("songs", Self.plays)
        put(Self.posts, "p1", day: "16", ["lang": "en"])
        put(Self.posts, "p2", day: "16", ["lang": "de"])
        put(Self.posts, "p3", day: "17", ["lang": "de"])
        put(Self.plays, "s1", day: "18")
        await world.signIn()
        await world.settle()
        #expect(days(all) == ["16 = 2", "17 = 1"] && days(langs) == ["16 = 2"] && days(german) == ["16 = 1", "17 = 1"])
        #expect(days(songs) == ["18 = 1"])
        #expect(reads(of: Self.posts) == 1 && reads(of: Self.plays) == 1)
        #expect(store.syncing.isEmpty)
    }

    /// One source that can't be read holds up no other, nor says it is empty.
    @Test func oneSourceFailing() async {
        let all = counter("all", Self.posts), more = counter("more", Self.posts), songs = counter("songs", Self.plays)
        put(Self.posts, "p1", day: "16")
        put(Self.plays, "s1", day: "18")
        await world.signIn()
        await world.settle()
        put(Self.posts, "p2", day: "17")
        put(Self.plays, "s2", day: "17")
        world.services.fail { $0.collection == Self.posts ? StoreWorld.error(502) : nil }
        await store.refresh()
        await world.settle()
        #expect(days(all) == ["16 = 1"] && days(more) == ["16 = 1"] && days(songs) == ["17 = 1", "18 = 1"])
        world.services.answer()
        await store.refresh()
        await world.settle()
        #expect(days(all) == ["16 = 1", "17 = 1"] && days(more) == days(all))
    }

    /// While a source is read, one tracker on it is told to count another, one
    /// is disconnected and one is deleted. The last still counts what was read.
    @Test func changedWhileItIsRead() async throws {
        let moved = counter("moved", Self.posts), stopped = counter("stopped", Self.posts), gone = counter("gone", Self.posts)
        let all = counter("all", Self.posts)
        put(Self.posts, "p1", day: "16")
        put(Self.plays, "s1", day: "18")
        let gate = world.services.hold { $0.collection == Self.posts }
        await world.signIn()
        await world.settle()
        #expect(gate.isWaiting && [moved, stopped, gone, all].allSatisfy { store.syncing.contains($0.uri) })
        await store.connectTracker(moved, connection: ConnectionConfig(raw: ["collection": .string(Self.plays), "metric": "count"]))
        store.disconnectTracker(stopped)
        await store.deleteTracker(gone)
        gate.open()
        await world.settle()
        #expect(days(moved) == ["18 = 1"], "counted again, from what it counts now")
        #expect(days(stopped).isEmpty && store.entriesByTracker[gone.uri] == nil && days(all) == ["16 = 1"])
        #expect(reads(of: Self.posts) == 1 && store.syncing.isEmpty)
    }

    @Test func signedOutWhileItIsRead() async {
        let all = counter("all", Self.posts)
        _ = counter("more", Self.posts)
        put(Self.posts, "p1", day: "16")
        let gate = world.services.hold { $0.collection == Self.posts }
        await world.signIn()
        await world.settle()
        #expect(gate.isWaiting)
        await world.signIn("did:plc:alex")
        gate.open()
        await world.settle()
        #expect(store.entriesByTracker[all.uri] == nil && world.queued.isEmpty && world.outbox.ops(for: "did:plc:alex").isEmpty)
        #expect(store.syncing.isEmpty)
    }

    // MARK: A count asked for while another runs

    private static func book(_ rkey: String, finished day: String?) -> JSONValue {
        var value: JSONObject = ["status": "buzz.bookhive.defs#reading"]
        if let day { value = ["status": "buzz.bookhive.defs#finished", "finishedAt": .string("2026-10-\(day)T12:00:00.000Z")] }
        return .object(["uri": .string("at://\(V.me)/\(books)/\(rkey)"), "cid": "bafy", "value": .object(value)])
    }

    private func shelf(_ rows: [JSONValue]) {
        for row in rows {
            guard let whole = row.objectValue, let value = whole["value"]?.objectValue, let uri = whole["uri"]?.stringValue else { continue }
            world.host.put(value, did: V.me, collection: Self.books, rkey: String(uri.split(separator: "/").last ?? ""))
        }
    }

    /// Books, with the load's own count of it held half way.
    private func counting(_ rows: [JSONValue]) async -> (RepoRecord, FakeStoreServices.Gate) {
        var connection = TrackerKit.Library.libraryConnection("books") ?? [:]
        connection["connectedAt"] = "2026-10-15T10:00:00.000Z"
        let tracker = counter("books", Self.books, connection)
        shelf(rows)
        let gate = world.services.hold { $0.collection == Self.books }
        await world.signIn()
        await world.settle()
        #expect(gate.isWaiting && store.syncing.contains(tracker.uri))
        return (tracker, gate)
    }

    /// A page read its books after the count's own read began: they are
    /// counted when that one is over, and by the newest.
    @Test func aNewerReadIsCountedAfter() async {
        let a = Self.book("a", finished: "16"), b = Self.book("b", finished: "17"), c = Self.book("c", finished: "18")
        let (tracker, gate) = await counting([a])
        world.clock.advance(seconds: 1)
        #expect(await store.syncLibraryCount(tracker, records: [a, b], began: world.clock.now()) == Result(ok: false))
        world.clock.advance(seconds: 1)
        #expect(await store.syncLibraryCount(tracker, records: [a, c], began: world.clock.now()) == Result(ok: false))
        #expect(days(tracker).isEmpty)
        // The load's read answers with what the shelf held when it began.
        gate.open()
        await world.settle()
        #expect(days(tracker) == ["16 = 1", "18 = 1"] && reads(of: Self.books) == 1 && store.syncing.isEmpty)
    }

    /// One that began before the count's own read is older than it.
    @Test func anOlderReadIsNot() async {
        let a = Self.book("a", finished: "16"), b = Self.book("b", finished: "17")
        let began = world.clock.now()
        world.clock.advance(seconds: 1)
        let (tracker, gate) = await counting([a, b])
        #expect(await store.syncLibraryCount(tracker, records: [a], began: began) == Result(ok: false))
        gate.open()
        await world.settle()
        #expect(days(tracker) == ["16 = 1", "17 = 1"])
    }

    /// Books saved while the count runs, over a shelf read long before: their
    /// days are counted after it, and what its own read found stays.
    @Test func aSaveIsCountedAfter() async {
        let a = Self.book("a", finished: "16"), reading = Self.book("b", finished: nil), read = Self.book("b", finished: "17")
        let more = Self.book("c", finished: nil), moreRead = Self.book("c", finished: "18"), elsewhere = Self.book("d", finished: "15")
        let (tracker, gate) = await counting([a, reading, more, elsewhere])
        world.clock.advance(seconds: 1)
        #expect(await store.syncLibraryCount(tracker, records: [a, read, more], before: [a, reading, more]) == Result(ok: false))
        #expect(await store.syncLibraryCount(tracker, records: [a, read, moreRead], before: [a, read, more]) == Result(ok: false))
        gate.open()
        await world.settle()
        #expect(days(tracker) == ["15 = 1", "16 = 1", "17 = 1", "18 = 1"], "both saves', and the one only the host had")
    }

    /// The shelf a save was made over may be hours old: only the days the save
    /// changed are counted from it.
    @Test func aSaveOverAnOldShelf() async {
        let a = Self.book("a", finished: "16"), elsewhere = Self.book("d", finished: "15")
        let reading = Self.book("b", finished: nil), read = Self.book("b", finished: "17")
        let (tracker, gate) = await counting([a, reading, elsewhere])
        gate.open()
        await world.settle()
        #expect(days(tracker) == ["15 = 1", "16 = 1"])
        #expect(await store.syncLibraryCount(tracker, records: [a, read], before: [a, reading]) == Result(ok: true, capped: false, changed: 1))
        #expect(days(tracker) == ["15 = 1", "16 = 1", "17 = 1"])
        // Taken off again: its day goes, and no other.
        #expect(await store.syncLibraryCount(tracker, records: [a, reading], before: [a, read]) == Result(ok: true, capped: false, changed: 1))
        #expect(days(tracker) == ["15 = 1", "16 = 1"])
    }

    /// Disconnected while one waits: nothing is counted after all.
    @Test func disconnectedWhileOneWaits() async {
        let a = Self.book("a", finished: "16"), b = Self.book("b", finished: "17")
        let (tracker, gate) = await counting([a])
        world.clock.advance(seconds: 1)
        _ = await store.syncLibraryCount(tracker, records: [a, b], began: world.clock.now())
        store.disconnectTracker(tracker)
        gate.open()
        await world.settle()
        #expect(days(tracker).isEmpty && store.syncing.isEmpty)
    }
}
