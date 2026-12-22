// The stamps on public writes, and a refusal's decision (docs/ios/port/
// 02-store.md vectors §5.29, §5.30).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct WriteLedgerTests {
    typealias V = StoreVectors
    typealias P = PartVersionsTests
    static let entryKey = "did:plc:me::to.atpota.tracker.entry::r1"

    /// An outbox the ledger stamps into, as the JS test keeps one map.
    private struct Queue {
        var ledger = WriteLedger()
        var queued: [String: OutboxOp] = [:]

        @discardableResult
        mutating func stamp(_ ops: [OutboxOp], _ starts: [String: PartStart] = [:]) -> [OutboxOp] {
            var ops = ops
            _ = ledger.stamp(&ops, queued: queued, starts: starts)
            for op in ops { queued[op.key] = op }
            return ops
        }
    }

    private func part(_ id: String, _ record: JSONObject?, ts: Int, rkey: String = "r1") -> OutboxOp {
        record.map { V.op(id, "entryPart", rkey, $0, space: V.personal, ts: ts) }
            ?? V.delete(id, "entryPart", rkey, space: V.personal, ts: ts)
    }

    // MARK: §5.29

    @Test func stamping() {
        var q = Queue()
        let p = P.p, host150 = P.put(0, p(150), host: true)

        let one = q.stamp([V.op("e1", "entry", "r1", ts: 1000), part("p1", p(160), ts: 1001)], ["p1": .hostHas(p(150))])
        #expect(one[0].since == 1000 && one[0].versions == nil)
        #expect(one[1].versions == [host150, P.put(1000, p(160))] && one[1].since == nil)

        let two = q.stamp([V.op("e2", "entry", "r1", ts: 1000), part("p2", p(170), ts: 1001)], ["p2": .hostHas(p(160))])
        #expect(two[0].since == 1000, "carried: e1 was queued here and never taken")
        #expect(two[1].versions == [host150, P.put(1000, p(170))])

        q.ledger.sent[Self.entryKey] = "e2"
        let three = q.stamp([V.op("e3", "entry", "r1", ts: 1000), part("p3", nil, ts: 1001)], ["p3": .hostHas(p(170))])
        #expect(three[0].since == 1001, "its own, after the last one given")
        #expect(three[1].versions == [host150, P.put(1000, p(170)), P.delete(1001)])

        q.ledger.landed.insert(WriteLedger.tagKey(Self.entryKey, 1000))
        let four = q.stamp([V.op("e4", "entry", "r1", ts: 1002), part("p4", p(180), ts: 1003)], ["p4": .hostHasNone])
        #expect(four[0].since == 1001)
        #expect(four[1].versions == [P.put(1000, p(170)), P.put(1001, p(180))])
        #expect(!q.ledger.mayHaveLanded(four[0]))
        q.ledger.ambiguous.insert("e4")
        #expect(q.ledger.mayHaveLanded(four[0]))
        #expect(q.ledger.mayHaveLanded(V.op("someone", "entry", "r1")), "not queued by this session")

        var old = V.op("old", "entry", "r2", ts: 500)
        old.since = 400
        q.queued[old.key] = old
        #expect(q.stamp([V.op("e5", "entry", "r2", ts: 2000)])[0].since == 2000)

        let x: JSONObject = ["members": ["x"]]
        let fp = q.stamp([V.op("fp1", "folderPart", "f", x, space: V.personal, ts: 3000)],
                         ["fp1": .hostHas(["members": []])])
        #expect(fp[0].versions == [P.put(0, x)], "written alone")
    }

    /// Ops that carry nothing: a space's own entry, a tracker, a like.
    @Test func whatIsStamped() {
        var q = Queue()
        let plain = [V.op("a", "entry", "x", space: V.personal, ts: 5), V.op("b", "number", "t", ts: 6),
                     V.op("c", "like", "l", ts: 7)]
        #expect(q.stamp(plain) == plain)
        #expect(plain.allSatisfy { !WriteLedger.isStamped($0) })
        #expect(q.ledger.queuedHere.isEmpty && q.ledger.lastSince == 0)
        for op in [V.op("a", "entry", "x"), V.op("a", "folder", "x"), part("a", nil, ts: 0),
                   V.op("a", "folderPart", "x", space: V.personal)] {
            #expect(WriteLedger.isStamped(op), "\(op.collection)")
        }
    }

    @Test func rowsStamped() {
        var ledger = WriteLedger()
        var ops = [V.op("e", "entry", "r1", ts: 1), part("p", nil, ts: 2), part("p2", nil, ts: 3, rkey: "r2"),
                   V.op("fp", "folderPart", "f", space: V.personal, ts: 4)]
        #expect(ledger.stamp(&ops, queued: [:]) == ["r1", "r2"])
        #expect(ops[1].versions == [P.delete(1)])
        #expect(ops[2].versions == [P.delete(0)], "no start: the writer doesn't know what the host has")
    }

    /// One enqueue writing a record twice carries the first one's stamp.
    @Test func twiceInOneEnqueue() {
        var ledger = WriteLedger()
        var ops = [V.op("a", "entry", "r1", ts: 10), V.op("b", "entry", "r1", ts: 11), V.op("c", "entry", "r2", ts: 11)]
        _ = ledger.stamp(&ops, queued: [:])
        #expect(ops.map(\.since) == [10, 10, 11])
        #expect(ledger.lastSince == 11)
    }

    @Test func aRequestThatLeft() {
        var q = Queue()
        q.stamp([V.op("e1", "entry", "r1", ts: 100)])
        q.ledger.tried[Self.entryKey] = "e1"
        #expect(q.stamp([V.op("e2", "entry", "r1", ts: 50)])[0].since == 101)
        #expect(q.stamp([V.op("e3", "entry", "r1", ts: 60)])[0].since == 101, "e2 never left")
    }

    /// A relaunch with the clock set back, and a private value waiting beside a
    /// write that may have landed: the new write is stamped after it, so its
    /// refusal doesn't take that value too.
    @Test(arguments: [true, false]) func theClockSetBack(entryStillQueued: Bool) throws {
        let p = P.p, wt: JSONObject = ["fields": [["key": "wt", "value": 70]]]
        var q = Queue()
        var old = V.op("e1", "entry", "r1", ts: 100)
        old.since = 100
        var oldPart = part("p1", p(160), ts: 101)
        oldPart.versions = [P.delete(0, host: true), P.put(100, p(160))]
        q.queued = [oldPart.key: oldPart]
        if entryStillQueued { q.queued[old.key] = old }

        let ops = q.stamp([V.op("e2", "entry", "r1", ts: 50), part("p2", wt, ts: 51)])
        #expect(ops[0].since == 101)
        #expect(ops[1].versions == [P.delete(0, host: true), P.put(100, p(160)), P.put(101, wt)])
        q.ledger.refusedSince.insert(WriteLedger.tagKey(Self.entryKey, 101))
        let outcome = q.ledger.refusedPartOp(live: ops[1], refused: ops[0], newId: "new")
        guard case .replace(let kept) = outcome else { Issue.record("\(outcome)"); return }
        #expect(kept.record == p(160), "the value that rode with the first")
    }

    @Test func signingOutKeepsTheLastStamp() {
        var ledger = WriteLedger()
        var ops = [V.op("e", "entry", "r1", ts: 1000)]
        _ = ledger.stamp(&ops, queued: [:])
        ledger.landed = ["x"]
        ledger.resetForSignOut()
        #expect(ledger.lastSince == 1000)
        #expect(ledger.queuedHere.isEmpty && ledger.landed.isEmpty)
        ops = [V.op("f", "entry", "r1", ts: 5)]
        _ = ledger.stamp(&ops, queued: [:])
        #expect(ops[0].since == 1001)
    }

    @Test func tags() {
        var ledger = WriteLedger()
        ledger.landed = ["k#1"]
        ledger.refusedSince = ["k#2"]
        #expect([0, 1, 2, 3].map { ledger.tagStatus(parentKey: "k", tag: $0) } == [.known, .known, .refused, .unsure])
    }

    // MARK: §5.30

    @Test func refusals() throws {
        let p = P.p
        func outcome(_ rkey: String, _ id: String, since: Int, live record: JSONObject?, _ versions: [PartVersion],
                     _ ledger: (inout WriteLedger) -> Void) -> RefusedPartOutcome {
            var it = WriteLedger()
            ledger(&it)
            var live = part("live-\(rkey)", record, ts: 5, rkey: rkey)
            live.versions = versions
            var op = V.op(id, "entry", rkey, ts: since)
            op.since = since
            return it.refusedPartOp(live: live, refused: op, newId: "new")
        }
        let host150 = P.put(0, p(150), host: true)
        #expect(outcome("a", "eA", since: 1000, live: p(160), [P.delete(0, host: true), P.put(1000, p(160))]) {
            $0.queuedHere = ["eA"]
        } == .dropLive, "a new row refused")
        #expect(outcome("b", "eB", since: 1000, live: p(160), [host150, P.put(1000, p(160))]) {
            $0.queuedHere = ["eB"]
        } == .dropLive, "the host's part stays")

        var back = part("new", p(150), ts: 5, rkey: "c")
        back.versions = [P.put(0, p(150))]
        #expect(outcome("c", "eC", since: 1001, live: nil, [P.put(1000, p(150)), P.delete(1001)]) {
            $0.queuedHere = ["eC"]
            $0.landed = ["did:plc:me::to.atpota.tracker.entry::c#1000"]
        } == .replace(back), "as it rode with the write that landed")

        #expect(outcome("d", "notHere", since: 1000, live: p(160), [host150, P.put(1000, p(160))]) { _ in } == .leave)
        #expect(outcome("e", "eE", since: 1000, live: p(160), [host150, P.put(1000, p(160))]) {
            $0.queuedHere = ["eE"]
            $0.ambiguous = ["eE"]
        } == .leave, "either may have landed")
        #expect(outcome("f", "eF", since: 2000, live: p(165), [P.put(0, p(165))]) { $0.queuedHere = ["eF"] } == .leave)
        #expect(outcome("g", "eG", since: 1000, live: nil, [P.put(0, p(165), host: true), P.delete(900)]) {
            $0.queuedHere = ["eG"]
        } == .dropLive, "the host's part stays")
    }
}
