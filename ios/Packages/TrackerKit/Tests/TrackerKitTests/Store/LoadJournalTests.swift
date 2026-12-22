// Local writes against a load in flight (docs/ios/port/02-store.md vectors
// §5.4).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LoadJournalTests {
    typealias V = StoreVectors
    static let key = "did:plc:me::to.atpota.tracker.entry::e1"

    private func ids(_ writes: LocalWrites) -> [String] {
        writes.all.map { "\($0.op.id) \($0.queued)" }
    }

    @Test func aWriteSentDuringALoad() {
        var journal = LoadJournal()
        let a = V.op("A", "entry", "e1", ts: 100)
        let load = journal.beginLoad()
        journal.write(a)
        journal.flushed(a)
        #expect(journal.contents.map(\.key) == [Self.key] && journal.contents.map(\.done) == [1])
        #expect(ids(journal.localWrites(for: load, queued: [])) == ["A false"], "its reads may have missed it")
        journal.endLoad(load)
        #expect(journal.contents.isEmpty)
        let next = journal.beginLoad()
        #expect(journal.localWrites(for: next, queued: []).isEmpty)
    }

    /// Two loads at once: the later one began after the write landed.
    @Test func twoLoads() {
        var journal = LoadJournal()
        let a = V.op("A", "entry", "e1", ts: 1), b = V.op("B", "entry", "e2", ts: 2)
        let first = journal.beginLoad()
        journal.write(a)
        journal.flushed(a)
        let second = journal.beginLoad()
        journal.write(b)
        journal.flushed(b)
        #expect(ids(journal.localWrites(for: first, queued: [])) == ["A false", "B false"])
        #expect(ids(journal.localWrites(for: second, queued: [])) == ["B false"])
        journal.endLoad(first)
        #expect(journal.contents.map(\.done) == [2], "A was seen by the load still out")
        journal.endLoad(second)
        #expect(journal.contents.isEmpty)
    }

    @Test func theNewerOfTheTwo() {
        var journal = LoadJournal()
        let load = journal.beginLoad()
        let old = V.op("old", "entry", "e1", ts: 100), new = V.op("new", "entry", "e1", ts: 200)
        #expect(ids(journal.localWrites(for: load, queued: [old])) == ["old true"], "from another session")
        journal.write(old)
        #expect(ids(journal.localWrites(for: load, queued: [new])) == ["new true"], "the journal's copy is older")
        journal.write(new)
        #expect(ids(journal.localWrites(for: load, queued: [old])) == ["new true"], "the journal's is newer")
        journal.flushed(new)
        #expect(ids(journal.localWrites(for: load, queued: [old])) == ["new true"], "still queued as far as anyone knows")
        #expect(ids(journal.localWrites(for: load, queued: [])) == ["new false"])
    }

    @Test func aRefusedWrite() {
        var journal = LoadJournal()
        let a = V.op("A", "entry", "e1", ts: 1), b = V.op("B", "entry", "e1", ts: 2)
        let load = journal.beginLoad()
        journal.write(a)
        journal.flushed(a, dropped: true)
        #expect(journal.contents.isEmpty && journal.writeClock == 0, "never laid back over what the host says")
        journal.write(a)
        journal.write(b)
        journal.flushed(a)
        #expect(journal.contents.map(\.done) == [nil], "the newer edit is still queued")
        journal.flushed(a, dropped: true)
        #expect(ids(journal.localWrites(for: load, queued: [])) == ["B true"])
    }

    @Test func withNoLoad() {
        var journal = LoadJournal()
        let a = V.op("A", "entry", "e1", ts: 1)
        journal.write(a)
        #expect(journal.contents.map(\.done) == [nil])
        journal.flushed(a)
        #expect(journal.contents.isEmpty && journal.writeClock == 0)
        journal.write(a)
        journal.forget(V.op("B", "entry", "e1", ts: 1))
        #expect(journal.contents.count == 1)
        journal.forget(a)
        #expect(journal.contents.isEmpty, "it was never queued")
    }

    /// A load that began before the write, and ends while it is queued.
    @Test func whatIsQueuedOutlivesTheLoad() {
        var journal = LoadJournal()
        let load = journal.beginLoad()
        let a = V.op("A", "entry", "e1", ts: 1)
        journal.write(a)
        journal.endLoad(load)
        #expect(journal.contents.map(\.done) == [nil])
        let next = journal.beginLoad()
        #expect(ids(journal.localWrites(for: next, queued: [a])) == ["A true"])
    }

    /// The queue's, then the journal's own, each key in its first place.
    @Test func order() {
        var journal = LoadJournal()
        let load = journal.beginLoad()
        for id in ["c", "b", "c", "a"] { journal.write(V.op(id, "entry", id, ts: 1)) }
        #expect(ids(journal.localWrites(for: load, queued: [V.op("a", "entry", "a", ts: 1), V.op("z", "entry", "z", ts: 1)]))
            == ["a true", "z true", "c true", "b true"])
        var writes = LocalWrites(queued: [V.op("a", "entry", "a"), V.op("b", "entry", "b"), V.op("c", "entry", "c")])
        let b = OutboxOp.key(did: V.me, collection: "to.atpota.tracker.entry", rkey: "b")
        writes[b] = nil
        #expect(ids(writes) == ["a true", "c true"])
        #expect(writes[OutboxOp.key(did: V.me, collection: "to.atpota.tracker.entry", rkey: "c")]?.op.id == "c")
        #expect(writes[b] == nil)
    }
}
