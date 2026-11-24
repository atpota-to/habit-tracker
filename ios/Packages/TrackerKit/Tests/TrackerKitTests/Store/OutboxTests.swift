import Foundation
import Testing
import TrackerKit

/// The outbox (02 §1.17, §2.3, §3.5): its keys, coalescing, `deleteIf`, the
/// order the drain reads, and what a write that fails leaves. 02 §5.1's two
/// key rows and §5.3's cases 1 to 5, then every sequence of
/// `js-store-outbox.json` (outbox.js over an IndexedDB), each also read back
/// from the log it left.
@MainActor @Suite struct OutboxTests {
    private static let me = "did:plc:me"
    private static let entry = "to.atpota.tracker.entry"
    private static let timer = "to.atpota.tracker.timer"
    private static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"

    private static func outbox(_ storage: MemoryOutboxLog = MemoryOutboxLog()) throws -> Outbox {
        try Outbox(log: OutboxLog(storage: storage))
    }

    private static func put(_ rkey: String, id: String?, ts: Int, did: String = me, collection: String = entry,
                            space: String? = nil, n: Int = 0) -> OutboxOp {
        .put(did: did, collection: collection, rkey: rkey, record: ["$type": .string(collection), "n": .int(n)], space: space, ts: ts, id: id)
    }

    // MARK: 02 §5.1

    @Test func theKeysOfTheSpec() {
        #expect(OutboxOp.key(did: "did:plc:me", collection: "to.atpota.tracker.entry", rkey: "abc") == "did:plc:me::to.atpota.tracker.entry::abc")
        #expect(OutboxOp.key(did: Self.me, collection: Self.entry, rkey: "abc", space: "at://did:plc:me/space/to.atpota.tracker.personal/self")
            == "did:plc:me::at://did:plc:me/space/to.atpota.tracker.personal/self::to.atpota.tracker.entry::abc")
        // `space ? … : …`: an empty space is none.
        #expect(OutboxOp.key(did: Self.me, collection: Self.entry, rkey: "abc", space: "") == "did:plc:me::to.atpota.tracker.entry::abc")
    }

    @Test func theKeysAreOutboxJSs() throws {
        let fixture: JSStoreOutboxFixture.Outbox = try JSStoreOutboxFixture.load("js-store-outbox")
        var rows = Mismatches()
        for row in fixture.keys {
            let space = row.args.count > 3 ? row.args[3] : nil
            let key = OutboxOp.key(did: row.args[0] ?? "", collection: row.args[1] ?? "", rkey: row.args[2] ?? "", space: space)
            rows.checkText(key, row.key, "opKey\(row.args)")
        }
        rows.report("opKey")
        #expect(fixture.keys.count == 8)
    }

    @Test func anOpBuiltForAPutOrADeleteIsKeyedByItsFields() {
        let spaced = OutboxOp.put(did: Self.me, collection: Self.entry, rkey: "e1", record: [:], space: Self.personal, ts: 3, id: "A")
        #expect(spaced.key == OutboxOp.key(did: Self.me, collection: Self.entry, rkey: "e1", space: Self.personal))
        #expect(spaced.type == .put && spaced.record == [:] && spaced.space == Self.personal && spaced.base == nil)
        let gone = OutboxOp.delete(did: Self.me, collection: Self.timer, rkey: "self", space: "", ts: 4)
        #expect(gone.key == "did:plc:me::to.atpota.tracker.timer::self" && gone.space == nil && gone.record == nil && gone.id == nil)
    }

    // MARK: 02 §5.3 cases 1 to 5

    @Test func case1ANewerOpOnOneKeyReplacesTheOlder() throws {
        let outbox = try Self.outbox()
        try outbox.add(Self.put("abc", id: "A", ts: 1))
        try outbox.add(Self.put("abc", id: "B", ts: 2))
        #expect(outbox.ops(for: Self.me).map(\.id) == ["B"])
        #expect(outbox.count(for: Self.me) == 1)
    }

    @Test func case2DeleteIfLeavesTheOpThatReplacedTheOneDrained() throws {
        let outbox = try Self.outbox()
        let a = Self.put("abc", id: "A", ts: 1)
        let b = Self.put("abc", id: "B", ts: 2)
        try outbox.add(a)
        try outbox.add(b)
        try outbox.deleteIf(key: a.key, matching: a)
        #expect(outbox.op(forKey: a.key)?.id == "B")
        try outbox.deleteIf(key: a.key, matching: b)
        #expect(outbox.ops(for: Self.me).isEmpty)
    }

    @Test func case3OpsWithNoIdMatchOnTs() throws {
        let outbox = try Self.outbox()
        let legacy = Self.put("abc", id: nil, ts: 5)
        try outbox.add(legacy)
        try outbox.deleteIf(key: legacy.key, matching: Self.put("abc", id: nil, ts: 6))
        #expect(outbox.op(forKey: legacy.key) == legacy)
        // Either side with an id: the ids are compared, and nil is no match.
        try outbox.deleteIf(key: legacy.key, matching: Self.put("abc", id: "Z", ts: 5))
        #expect(outbox.op(forKey: legacy.key) == legacy)
        try outbox.deleteIf(key: legacy.key, matching: Self.put("abc", id: nil, ts: 5, n: 9))
        #expect(outbox.op(forKey: legacy.key) == nil)

        try outbox.add(Self.put("abc", id: "A", ts: 5))
        try outbox.deleteIf(key: legacy.key, matching: Self.put("abc", id: nil, ts: 5))
        #expect(outbox.op(forKey: legacy.key)?.id == "A")
    }

    @Test func case4OnlyTheAccountsOpsOldestFirstTiesByKey() throws {
        let outbox = try Self.outbox()
        try outbox.add(Self.put("x", id: "o1", ts: 1, did: "did:plc:other"))
        try outbox.add(Self.put("m2", id: "m1", ts: 3))
        try outbox.add(Self.put("m1", id: "m2", ts: 3))
        // A capital is before a small letter by code unit.
        try outbox.add(Self.put("Zm", id: "m3", ts: 3))
        try outbox.add(Self.put("m0", id: "m4", ts: 1))
        #expect(outbox.ops(for: Self.me).map(\.rkey) == ["m0", "Zm", "m1", "m2"])
        #expect(outbox.ops(for: "did:plc:other").map(\.id) == ["o1"])
        #expect(outbox.count(for: Self.me) == 4 && outbox.count(for: "did:plc:nobody") == 0)
    }

    @Test func tiesAreInUTF16Order() throws {
        let outbox = try Self.outbox()
        // U+FF5A is one UTF-16 unit, U+1F600 two that start below it: by
        // code point the emoji would come second.
        try outbox.add(Self.put("\u{FF5A}", id: "a", ts: 1))
        try outbox.add(Self.put("\u{1F600}", id: "b", ts: 1))
        #expect(outbox.ops(for: Self.me).map(\.id) == ["b", "a"])
    }

    @Test func case5AStartAndAStopOfTheClockNetToADelete() throws {
        let outbox = try Self.outbox()
        try outbox.add(.put(did: Self.me, collection: Self.timer, rkey: "self", record: ["startedAt": "2026-10-18T19:20:00.000Z"], ts: 10, id: "t1"))
        try outbox.add(.delete(did: Self.me, collection: Self.timer, rkey: "self", ts: 11, id: "t2"))
        let ops = outbox.ops(for: Self.me)
        #expect(ops.count == 1 && ops.first?.type == .delete && ops.first?.id == "t2")
    }

    @Test func aPutAfterADeleteNetsToThePutAndAPublicCopyIsAnotherRecord() throws {
        let outbox = try Self.outbox()
        try outbox.add(.delete(did: Self.me, collection: Self.entry, rkey: "abc", ts: 1, id: "d"))
        try outbox.add(Self.put("abc", id: "p", ts: 2))
        try outbox.add(Self.put("abc", id: "s", ts: 3, space: Self.personal))
        #expect(outbox.ops(for: Self.me).map(\.id) == ["p", "s"])
        try outbox.delete(key: OutboxOp.key(did: Self.me, collection: Self.entry, rkey: "abc", space: Self.personal))
        #expect(outbox.ops(for: Self.me).map(\.id) == ["p"])
    }

    @Test func oneBatchIsOneWriteAndTheLaterOfAKeyWins() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Self.outbox(storage)
        let batch = [Self.put("a", id: "1", ts: 1), Self.put("b", id: "2", ts: 1), Self.put("a", id: "3", ts: 2)]
        try outbox.add(batch)
        // One line, `{"batch": [...]}` of the three puts in order.
        let line = try TrackerJSON.encode(["batch": .array(batch.map { ["put": .object($0.json)] })])
        #expect(storage.appends == 1 && storage.lines == [String(decoding: line, as: UTF8.self)])
        #expect(outbox.ops(for: Self.me).map(\.id) == ["2", "3"])
        try outbox.add([OutboxOp]())
        #expect(storage.appends == 1)
        // Nothing to take out writes nothing.
        try outbox.delete(key: "did:plc:me::to.atpota.tracker.entry::none")
        try outbox.deleteIf(key: "did:plc:me::to.atpota.tracker.entry::none", matching: Self.put("none", id: "1", ts: 1))
        #expect(storage.appends == 1)
    }

    // MARK: A write that fails

    @Test func aWriteThatFailsLeavesTheOutboxAsItWas() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Self.outbox(storage)
        try outbox.add(Self.put("a", id: "1", ts: 1))
        storage.failAppends = true
        #expect(throws: MemoryOutboxLog.Failure.self) { try outbox.add(Self.put("b", id: "2", ts: 2)) }
        #expect(throws: MemoryOutboxLog.Failure.self) { try outbox.delete(key: Self.put("a", id: "1", ts: 1).key) }
        #expect(outbox.ops(for: Self.me).map(\.id) == ["1"])
        storage.failAppends = false
        #expect(try Self.outbox(storage).ops(for: Self.me) == outbox.ops(for: Self.me))
    }

    @Test func aTornWriteIsTakenBackAtOnce() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Self.outbox(storage)
        try outbox.add(Self.put("a", id: "1", ts: 1))
        storage.tearNextAppend = 30
        #expect(throws: MemoryOutboxLog.Failure.self) { try outbox.add(Self.put("b", id: "2", ts: 2)) }
        // The log was put back to what the outbox holds, which a reopened
        // outbox reads.
        #expect(storage.replaces == 1 && storage.lines.count == 1 && storage.text.hasSuffix("\n"))
        #expect(try Self.outbox(storage).ops(for: Self.me).map(\.id) == ["1"])
    }

    @Test func aTornWriteThatCannotBeTakenBackIsRewrittenByTheNextWrite() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Self.outbox(storage)
        try outbox.add(Self.put("a", id: "1", ts: 1))
        storage.tearNextAppend = 30
        storage.failReplaces = true
        #expect(throws: MemoryOutboxLog.Failure.self) { try outbox.add(Self.put("b", id: "2", ts: 2)) }
        #expect(!storage.text.hasSuffix("\n"))
        // While the rewrite still fails, nothing is queued.
        #expect(throws: MemoryOutboxLog.Failure.self) { try outbox.add(Self.put("c", id: "3", ts: 3)) }
        #expect(outbox.ops(for: Self.me).map(\.id) == ["1"])
        storage.failReplaces = false
        try outbox.add(Self.put("c", id: "3", ts: 3))
        #expect(storage.replaces == 1 && storage.lines.count == 2)
        #expect(try Self.outbox(storage).ops(for: Self.me).map(\.id) == ["1", "3"])
        try outbox.add(Self.put("d", id: "4", ts: 4))
        #expect(storage.replaces == 1 && storage.lines.count == 3)
    }

    @Test func anOutboxThatCannotBeReadDoesNotOpen() {
        let storage = MemoryOutboxLog()
        storage.failReads = true
        #expect(throws: MemoryOutboxLog.Failure.self) { try Self.outbox(storage) }
    }

    // MARK: outbox.js, step by step

    @Test func everyStepAnswersAsOutboxJSAnswers() throws {
        let fixture: JSStoreOutboxFixture.Outbox = try JSStoreOutboxFixture.load("js-store-outbox")
        let pool = try JSStoreOutboxFixture.ops(fixture.pool)
        var rows = Mismatches()
        // Each op of the pool is read and written back key for key.
        for (at, op) in pool.enumerated() { rows.check(op.json, fixture.pool[at], "pool[\(at)] read and written back") }
        var kinds: Set<String> = []
        for sequence in fixture.sequences {
            let storage = MemoryOutboxLog()
            let outbox = try Self.outbox(storage)
            for (n, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(n + 1) (\(step.do))"
                kinds.insert(step.do)
                switch step.do {
                case "add": try outbox.add(pool[try #require(step.op)])
                case "adds": try outbox.add(try #require(step.ops).map { pool[$0] })
                case "delete": try outbox.delete(key: try #require(step.key))
                case "deleteIf": try outbox.deleteIf(key: try #require(step.key), matching: pool[try #require(step.op)])
                case "get":
                    rows.check(outbox.op(forKey: try #require(step.key))?.json, step.answer?.intValue.map { fixture.pool[$0] }, at)
                case "ops":
                    let want = try #require(step.answer?.arrayValue).compactMap(\.intValue).map { fixture.pool[$0] }
                    rows.check(outbox.ops(for: try #require(step.did)).map(\.json), want, at)
                case "count":
                    rows.check(outbox.count(for: try #require(step.did)), try #require(step.answer?.intValue), at)
                default:
                    Issue.record("\(at): a step this test does not know")
                }
            }
            let reopened = try Self.outbox(storage)
            for (did, places) in sequence.end {
                let want = places.map { fixture.pool[$0] }
                rows.check(outbox.ops(for: did).map(\.json), want, "\(sequence.name): at the end, \(did)")
                rows.check(reopened.ops(for: did).map(\.json), want, "\(sequence.name): read back from its log, \(did)")
            }
        }
        rows.report("outbox.js")
        #expect(kinds == ["add", "adds", "delete", "deleteIf", "get", "ops", "count"])
        #expect(fixture.sequences.count >= 90)
    }
}
