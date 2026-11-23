import Foundation
import Testing
import TrackerKit

/// The journal (02 §2.6): local writes a load in flight must keep. 02 §5.4's
/// computed case and its three "Also" lines, then every sequence of
/// `js-store-outbox-journal.json`, which ran trackerStore.js's own journal,
/// compared after every step.
@Suite struct LoadJournalTests {
    private static let me = "did:plc:me"
    private static let entry = "to.atpota.tracker.entry"

    private static func op(_ id: String?, ts: Int, rkey: String = "e1", n: Int = 0) -> OutboxOp {
        .put(did: me, collection: entry, rkey: rkey, record: ["$type": .string(entry), "n": .int(n)], ts: ts, id: id)
    }

    private static func pairs(_ writes: [LoadJournal.LocalWrite]) -> [String] {
        writes.map { "\($0.op.id ?? "-"):\($0.queued)" }
    }

    // MARK: 02 §5.4

    @Test func theSpecsComputedCase() {
        var journal = LoadJournal()
        let token = journal.beginLoad()
        let a = Self.op("A", ts: 100)
        journal.write(a)
        journal.flushed(a)
        #expect(journal.entries.map { [$0.op.key, "\($0.done.map(String.init) ?? "queued")"] } == [["did:plc:me::to.atpota.tracker.entry::e1", "1"]])
        #expect(Self.pairs(journal.localWrites(for: token, queued: [])) == ["A:false"])
        journal.endLoad(token)
        #expect(journal.entries.isEmpty)
        let token2 = journal.beginLoad()
        #expect(journal.localWrites(for: token2, queued: []).isEmpty)
        #expect(token == 1 && token2 == 2 && journal.writeClock == 1)
    }

    @Test func aQueuedOpIsKeptThoughTheJournalCopyIsOlder() {
        var journal = LoadJournal()
        journal.write(Self.op("Q", ts: 90))
        let token = journal.beginLoad()
        #expect(Self.pairs(journal.localWrites(for: token, queued: [Self.op("Q2", ts: 120)])) == ["Q2:true"])
    }

    @Test func aNewerJournalOpReplacesTheQueuedOneAndIsQueued() {
        var journal = LoadJournal()
        let token = journal.beginLoad()
        let newer = Self.op("N", ts: 130)
        journal.write(newer)
        journal.flushed(newer)
        #expect(Self.pairs(journal.localWrites(for: token, queued: [Self.op("Q2", ts: 120)])) == ["N:true"])
    }

    @Test func aDroppedOpIsForgottenEvenDuringALoad() {
        var journal = LoadJournal()
        let token = journal.beginLoad()
        let a = Self.op("A", ts: 100)
        journal.write(a)
        journal.flushed(a, dropped: true)
        #expect(journal.entries.isEmpty && journal.writeClock == 0)
        #expect(journal.localWrites(for: token, queued: []).isEmpty)
    }

    // MARK: Around it

    @Test func aFlushWithNoLoadForgetsTheOpAndTicksNothing() {
        var journal = LoadJournal()
        let a = Self.op("A", ts: 100)
        journal.write(a)
        journal.flushed(a)
        #expect(journal.entries.isEmpty && journal.writeClock == 0 && journal.loadsInFlight == 0)
    }

    @Test func aStaleFlushOrForgetDoesNothing() {
        var journal = LoadJournal()
        _ = journal.beginLoad()
        let a = Self.op("A", ts: 100)
        let b = Self.op("B", ts: 101)
        journal.write(a)
        journal.write(b)
        journal.flushed(a)
        journal.forget(a)
        #expect(journal.entries == [LoadJournal.Entry(op: b, done: nil)])
        journal.forget(b)
        #expect(journal.entries.isEmpty)
    }

    @Test func aKeyJournaledAgainKeepsItsPlace() {
        var journal = LoadJournal()
        journal.write(Self.op("A", ts: 1, rkey: "a"))
        journal.write(Self.op("B", ts: 1, rkey: "b"))
        journal.write(Self.op("A2", ts: 2, rkey: "a"))
        #expect(journal.entries.map(\.op.id) == ["A2", "B"])
        journal.forget(Self.op("A2", ts: 2, rkey: "a"))
        journal.write(Self.op("A3", ts: 3, rkey: "a"))
        #expect(journal.entries.map(\.op.id) == ["B", "A3"])
        let token = journal.beginLoad()
        // The queued ops first, in their order, then the journal's own.
        #expect(Self.pairs(journal.localWrites(for: token, queued: [Self.op("C", ts: 0, rkey: "c"), Self.op("A0", ts: 0, rkey: "a")]))
            == ["C:true", "A3:true", "B:true"])
    }

    @Test func theOldestLoadInFlightDecidesWhatIsForgotten() {
        var journal = LoadJournal()
        let first = journal.beginLoad()
        let a = Self.op("A", ts: 100)
        journal.write(a)
        journal.flushed(a)
        let second = journal.beginLoad()
        journal.endLoad(second)
        #expect(journal.entries.count == 1)
        #expect(Self.pairs(journal.localWrites(for: first, queued: [])) == ["A:false"])
        journal.endLoad(first)
        #expect(journal.entries.isEmpty && journal.loadsInFlight == 0)
    }

    /// `activeLoads.get(token) ?? writeClock`: a load not in flight (over,
    /// or never begun) keeps only what is queued or flushed after now.
    @Test func aTokenNotInFlightMarksNow() {
        var journal = LoadJournal()
        let token = journal.beginLoad()
        let a = Self.op("A", ts: 100, rkey: "a")
        let b = Self.op("B", ts: 100, rkey: "b")
        journal.write(a)
        journal.write(b)
        journal.flushed(a)
        #expect(Self.pairs(journal.localWrites(for: token, queued: [])) == ["A:false", "B:true"])
        #expect(Self.pairs(journal.localWrites(for: 99, queued: [])) == ["B:true"])
    }

    @Test func setRecordChangesOnlyTheRecord() {
        var journal = LoadJournal()
        let a = Self.op("A", ts: 100)
        journal.write(a)
        journal.setRecord(["merged": true], forKey: a.key)
        #expect(journal.entry(forKey: a.key)?.op.record == ["merged": true])
        #expect(journal.entry(forKey: a.key)?.op.id == "A" && journal.entry(forKey: a.key)?.done == nil)
        journal.setRecord(["x": 1], forKey: "did:plc:me::nothing::here")
        #expect(journal.entries.count == 1)
    }

    @Test func resetKeepsTheClockAndTheTokens() {
        var journal = LoadJournal()
        _ = journal.beginLoad()
        let a = Self.op("A", ts: 100)
        journal.write(a)
        journal.flushed(a)
        journal.reset()
        #expect(journal.entries.isEmpty && journal.loadsInFlight == 0 && journal.writeClock == 1)
        #expect(journal.beginLoad() == 2)
    }

    @Test func manyForgottenEntriesKeepTheOrder() {
        var journal = LoadJournal()
        for n in 0..<200 { journal.write(Self.op("o\(n)", ts: n, rkey: "r\(n)")) }
        for n in stride(from: 0, to: 200, by: 2) { journal.forget(Self.op("o\(n)", ts: n, rkey: "r\(n)")) }
        for n in stride(from: 1, to: 120, by: 2) { journal.forget(Self.op("o\(n)", ts: n, rkey: "r\(n)")) }
        journal.write(Self.op("again", ts: 0, rkey: "r0"))
        #expect(journal.entries.map(\.op.id) == stride(from: 121, to: 200, by: 2).map { "o\($0)" } + ["again"])
        #expect(journal.entry(forKey: Self.op(nil, ts: 0, rkey: "r150").key) == nil)
        #expect(journal.entry(forKey: Self.op(nil, ts: 0, rkey: "r151").key)?.op.id == "o151")
    }

    // MARK: trackerStore.js, step by step

    @Test func everyStepAsTheJSJournal() throws {
        let fixture: JSStoreOutboxFixture.Journal = try JSStoreOutboxFixture.load("js-store-outbox-journal")
        let pool = try JSStoreOutboxFixture.ops(fixture.pool)
        var rows = Mismatches()
        var kinds: Set<String> = []
        var kept = 0
        for sequence in fixture.sequences {
            var journal = LoadJournal()
            for (n, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(n + 1) (\(step.do))"
                kinds.insert(step.do)
                switch step.do {
                case "write": journal.write(pool[try #require(step.op)])
                case "flushed": journal.flushed(pool[try #require(step.op)], dropped: step.dropped ?? false)
                case "forget": journal.forget(pool[try #require(step.op)])
                case "begin": rows.check(journal.beginLoad(), try #require(step.answer?.intValue), at)
                case "end": journal.endLoad(try #require(step.token))
                case "local":
                    let got = journal.localWrites(for: try #require(step.token), queued: try #require(step.queued).map { pool[$0] })
                    let want = try #require(step.answer?.arrayValue).map { pair -> [JSONValue] in
                        guard let pair = pair.arrayValue, pair.count == 2, let place = pair[0].intValue else { return [] }
                        return [.object(fixture.pool[place]), pair[1]]
                    }
                    rows.check(got.map { [JSONValue.object($0.op.json), .bool($0.queued)] }, want, at)
                    kept += got.count
                case "reset": journal.reset()
                default: Issue.record("\(at): a step this test does not know")
                }
                let want = step.journal.map { pair -> [JSONValue] in
                    guard pair.count == 2, let place = pair[0].intValue else { return [] }
                    return [.object(fixture.pool[place]), pair[1]]
                }
                rows.check(journal.entries.map { [JSONValue.object($0.op.json), $0.done.map(JSONValue.int) ?? .null] }, want, "\(at): the journal")
                rows.check(journal.writeClock, step.clock, "\(at): writeClock")
            }
        }
        rows.report("the journal")
        #expect(kinds == ["write", "flushed", "forget", "begin", "end", "local", "reset"])
        #expect(kept > 100)
    }
}
