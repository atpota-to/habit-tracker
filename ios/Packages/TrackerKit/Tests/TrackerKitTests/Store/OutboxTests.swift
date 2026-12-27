// The write queue (docs/ios/port/02-store.md §2.3, vectors §5.1, §5.3; C-210;
// `src/state/outbox.js`). Its log is `OutboxLogTests`.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct OutboxTests {
    typealias V = StoreVectors
    let file = MemoryOutboxLog()

    // MARK: §5.1

    @Test func keys() {
        let entry = "to.atpota.tracker.entry"
        #expect(OutboxOp.key(did: V.me, collection: entry, rkey: "abc") == "did:plc:me::to.atpota.tracker.entry::abc")
        let inSpace = "did:plc:me::at://did:plc:me/space/to.atpota.tracker.personal/self::to.atpota.tracker.entry::abc"
        #expect(OutboxOp.key(did: V.me, collection: entry, rkey: "abc", space: V.personal) == inSpace)
        #expect(OutboxOp.key(did: V.me, collection: entry, rkey: "abc", space: "") == "did:plc:me::to.atpota.tracker.entry::abc")
        #expect(V.op("a", "entry", "abc", space: V.personal).key == inSpace)
    }

    @Test func rkeys() {
        let run = V.uri("number", "run1")
        #expect(deterministicEntryRkey(trackerUri: run, date: "2026-10-18") == "kgmfbjgx5aguv")
        #expect(deterministicEntryRkey(trackerUri: run, date: "2026-10-19") == "mdhxsybtwxgzp")
        #expect(deterministicEntryRkey(trackerUri: "at://did:plc:x/to.atpota.tracker.number/ü", date: "2028-02-29") == "vdtsmhirn5bgq")
        #expect(deterministicEntryRkey(trackerUri: V.uri(in: V.personal, "number", "r2"), date: "2026-01-01") == "s6rwcftgrefxj")
        let keyed = [
            "did:plc:me|did:plc:mira": "pwa34owuukxuk",
            "did:plc:me|at://did:plc:jonas/to.atpota.tracker.challenge/c1": "245u6jk25m7de",
            "did:plc:me|at://did:plc:mira/to.atpota.tracker.entry/e1": "xxysqsnacpkyu",
            "": "4oymiquy7qobj",
        ]
        let alphabet = Set("abcdefghijklmnopqrstuvwxyz234567")
        for (input, rkey) in keyed {
            #expect(deterministicRkey(input) == rkey)
            #expect(rkey.count == 13 && rkey.allSatisfy(alphabet.contains))
        }
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: 1) == "evening-2026-10-18-1")
    }

    @Test func whatItWrites() {
        #expect(V.op("a", "entry", "e1").uri == V.uri("entry", "e1"))
        #expect(V.op("a", "entry", "e1", space: V.group).uri == V.uri(in: V.group, "entry", "e1"))
    }

    // MARK: §5.3

    /// Each account's, whatever takes an op out or puts one in its place.
    @Test func howMany() throws {
        let outbox = try file.open(), other = "did:plc:b"
        func counts(_ outbox: Outbox) -> [Int] { [V.me, other, "did:plc:c"].map(outbox.count(for:)) }
        try outbox.add([V.op("1", "entry", "e1"), V.op("2", "entry", "e2"), V.op("3", "entry", "e1"), V.op("4", "entry", "e1", did: other)])
        #expect(counts(outbox) == [2, 1, 0])
        try outbox.add(V.delete("5", "entry", "e2"))
        #expect(try counts(outbox) == [2, 1, 0] && counts(file.open()) == [2, 1, 0])
        try outbox.delete(key: V.op("", "entry", "e2").key)
        try outbox.delete(key: V.op("", "entry", "gone").key)
        #expect(counts(outbox) == [1, 1, 0])
        file.failsWrites = true
        try outbox.add(V.op("6", "entry", "e6"))
        try outbox.delete(key: V.op("", "entry", "e6").key)
        #expect(counts(outbox) == [1, 1, 0])
        file.failsWrites = false
        try outbox.removeQueued { $0.did == other }
        #expect(try counts(outbox) == [1, 0, 0] && counts(file.open()) == [1, 0, 0])
    }

    /// The queues that couldn't be read once, when an account's data is
    /// deleted: what is another account's stays, even in one nobody can read.
    @Test func setAside() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SetAside-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let files = StoreFiles(root: root), other = "did:plc:b"
        try files.prepare()
        let both = files.setAsideOutbox(at: 1), mine = files.setAsideOutbox(at: 2), torn = files.setAsideOutbox(at: 3)
        func says(_ url: URL, _ did: String) -> Bool { (try? String(contentsOf: url, encoding: .utf8))?.contains(did) == true }
        try Outbox(log: OutboxLog(url: files.outboxLog)).add(V.op("0", "entry", "e0"))
        try Outbox(log: OutboxLog(url: both)).add([V.op("1", "entry", "e1"), V.op("2", "entry", "e2", did: other)])
        try Outbox(log: OutboxLog(url: mine)).add(V.op("3", "entry", "e3"))
        try Data("{\"put\"".utf8).write(to: torn)

        #expect(files.eraseSetAside(of: V.me, isAlone: false))
        #expect(!says(both, V.me) && says(both, other))
        #expect(!FileManager.default.fileExists(atPath: mine.path))
        #expect(says(torn, "put"))
        #expect(says(files.outboxLog, V.me), "the queue in use isn't one of them")

        #expect(files.eraseSetAside(of: other, isAlone: true))
        #expect(![both, mine, torn].contains { FileManager.default.fileExists(atPath: $0.path) })
        #expect(FileManager.default.fileExists(atPath: files.outboxLog.path))
    }

    /// The drain counts after every write it sends, so a long queue's count
    /// costs what a short one's does.
    @Test func howManyOfALongQueue() throws {
        func best(_ n: Int) throws -> Duration {
            let outbox = try MemoryOutboxLog().open()
            try outbox.add((0 ..< n).map { V.op("\($0)", "entry", "e\($0)") })
            return (0 ..< 5).map { _ in
                ContinuousClock().measure { for _ in 0 ..< 200 { _ = outbox.count(for: V.me) } }
            }.min() ?? .zero
        }
        #expect(try best(10_000) < best(10) * 100)
    }

    /// 1: a newer op takes the older one's place.
    @Test func theLastEditWins() throws {
        let outbox = try file.open()
        let a = V.op("A", "entry", "e1", ts: 1), b = V.op("B", "entry", "e1", ts: 2)
        try outbox.add(a)
        try outbox.add(b)
        #expect(outbox.ops(for: V.me) == [b])
        #expect(outbox.op(forKey: a.key) == b)
        #expect(outbox.count(for: V.me) == 1)
        #expect(try file.open().ops(for: V.me) == [b])
    }

    /// 2: only the op that was sent goes.
    @Test func deletesOnlyWhatWasSent() throws {
        let outbox = try file.open()
        let a = V.op("A", "entry", "e1", ts: 1), b = V.op("B", "entry", "e1", ts: 1)
        try outbox.add(a)
        try outbox.add(b)
        try outbox.deleteIf(key: a.key, matching: a)
        #expect(outbox.ops(for: V.me) == [b])
        try outbox.deleteIf(key: a.key, matching: b)
        #expect(outbox.ops(for: V.me).isEmpty)
        try outbox.deleteIf(key: a.key, matching: b)
        #expect(try file.open().count(for: V.me) == 0)
    }

    /// 3: an op stored before ids goes by its time.
    @Test func opsWithNoId() throws {
        func op(_ id: String, _ ts: Int) -> OutboxOp { V.op(id, "entry", "e1", ts: ts) }
        for (stored, sent, goes) in [
            (op("", 5), op("", 5), true), (op("", 5), op("", 6), false),
            (op("A", 5), op("", 5), false), (op("", 5), op("A", 5), false),
        ] {
            let outbox = try MemoryOutboxLog().open()
            try outbox.add(stored)
            try outbox.deleteIf(key: stored.key, matching: sent)
            #expect(outbox.ops(for: V.me).isEmpty == goes, "\(stored.id) \(sent.id) \(sent.ts)")
        }
    }

    /// 4: one account's, oldest first, a tie by key.
    @Test func order() throws {
        let outbox = try file.open()
        try outbox.add([
            V.op("1", "entry", "z", ts: 2), V.op("2", "entry", "b", ts: 1), V.op("3", "entry", "a", ts: 1),
            V.op("4", "entry", "a", ts: 0, did: "did:plc:other"),
        ])
        #expect(outbox.ops(for: V.me).map(\.id) == ["3", "2", "1"])
        #expect(outbox.count(for: V.me) == 3)
        #expect(outbox.ops(for: "did:plc:other").map(\.id) == ["4"])
        #expect(outbox.ops(for: "did:plc:none").isEmpty)
    }

    /// 5: a clock started and stopped before a sync is one delete.
    @Test func startAndStop() throws {
        let outbox = try file.open()
        try outbox.add(V.op("A", "timer", "self", ["tracker": "at://x"], ts: 1))
        try outbox.add(V.delete("B", "timer", "self", ts: 2))
        #expect(outbox.ops(for: V.me).map(\.type) == [.delete])
    }

    // MARK: What can fail

    /// A full disk: the queue goes on in memory, and the log catches up, in
    /// order, with the first line it takes.
    @Test func aWriteThatFailsWaits() throws {
        let outbox = try file.open()
        let a = V.op("A", "entry", "e1", ts: 1), b = V.op("B", "entry", "e1", ts: 2)
        let c = V.op("C", "entry", "e2", ts: 3), d = V.op("D", "timer", "self", ts: 4)
        try outbox.add(a)
        #expect(outbox.isStored)
        file.failsWrites = true
        try outbox.add(b)
        try outbox.add([c, d])
        try outbox.delete(key: d.key)
        #expect(try outbox.removeQueued { $0.id == "C" } == [c])
        #expect(outbox.ops(for: V.me) == [b] && !outbox.isStored && !outbox.store())
        #expect(try file.open().ops(for: V.me) == [a], "killed now, the log is as it was")
        file.failsWrites = false
        try outbox.add(c)
        #expect(try outbox.isStored && file.open().ops(for: V.me) == [b, c])
        file.failsWrites = true
        try outbox.delete(key: b.key)
        file.failsWrites = false
        #expect(try outbox.store() && file.open().ops(for: V.me) == [c])
        let appends = file.appends
        #expect(outbox.store() && file.appends == appends, "nothing waits")
    }

    /// How many of an account's changes would go with the app.
    @Test func whatTheLogMisses() throws {
        let outbox = try file.open()
        let a = V.op("A", "entry", "e1", ts: 1), b = V.op("B", "entry", "e1", ts: 2)
        let c = V.op("C", "entry", "e2", ts: 3), d = V.op("D", "timer", "self", ts: 4)
        try outbox.add(a)
        #expect(outbox.unstored(for: V.me) == 0)
        file.failsWrites = true
        try outbox.add([b, c, d])
        #expect(outbox.unstored(for: V.me) == 3 && outbox.unstored(for: "did:plc:b") == 0, "the newer one of a record too")
        try outbox.delete(key: d.key)
        #expect(outbox.unstored(for: V.me) == 2)
        file.failsWrites = false
        #expect(outbox.store() && outbox.unstored(for: V.me) == 0 && outbox.count(for: V.me) == 2)
        // Sent since, and only its removal is missing: nothing would be lost.
        file.failsWrites = true
        try outbox.delete(key: b.key)
        #expect(!outbox.isStored && outbox.unstored(for: V.me) == 0)
    }

    /// With no room for another line the queue is written over the log's own.
    /// The first version is in it, and the second has been sent: a launch must
    /// not send the first one over that.
    @Test func overItsOwnLines() throws {
        let outbox = try file.open()
        let a = V.op("A", "entry", "e1", ["note": "a long one"], ts: 1), b = V.op("B", "entry", "e1", ["note": "short"], ts: 2)
        let c = V.op("C", "entry", "e2", ts: 3)
        try outbox.add(a)
        file.isFull = true
        try outbox.add([b, c])
        #expect(!outbox.store() && file.lines.count == 1, "more than there is room for")
        try outbox.deleteIf(key: c.key, matching: c)
        let size = file.data?.count
        #expect(try outbox.store() && outbox.isStored && file.open().ops(for: V.me) == [b])
        try outbox.deleteIf(key: b.key, matching: b)
        #expect(try outbox.store() && file.open().ops(for: V.me).isEmpty && file.data?.count == size && file.lines.isEmpty)
        file.isFull = false
        try outbox.add(c)
        #expect(try outbox.isStored && file.open().ops(for: V.me) == [c])
    }

    /// A log cut down to its live ops has them all, the waiting ones too.
    @Test func waitingLinesAndCompaction() throws {
        let outbox = try file.open()
        file.failsWrites = true
        for i in 1 ... 80 { try outbox.add(V.op("t\(i)", "timer", "self", ts: i)) }
        file.failsWrites = false
        try outbox.add(V.op("last", "timer", "self", ts: 90))
        #expect(try file.lines.count == 1 && outbox.isStored && file.open().ops(for: V.me).map(\.id) == ["last"])
        try outbox.delete(key: V.op("", "timer", "self").key)
        #expect(try file.open().count(for: V.me) == 0)
    }

    /// Starting empty would lose every change waiting in it.
    @Test func aLogThatCantBeReadIsNotAnEmptyOne() throws {
        try file.open().add(V.op("A", "entry", "e1"))
        file.failsReads = true
        #expect(throws: MemoryOutboxLog.Failure.self) { try file.open() }
        file.failsReads = false
        #expect(try file.open().count(for: V.me) == 1)
    }

    @Test func nothingToDoWritesNothing() throws {
        let outbox = try file.open()
        try outbox.add([])
        try outbox.delete(key: "nope")
        #expect(try outbox.removeQueued { _ in true }.isEmpty)
        #expect(file.appends == 0 && file.data == nil)
    }

    // MARK: C-210

    @Test func whatHealthTakesBack() throws {
        let outbox = try file.open()
        func health(_ id: String, _ collection: String, _ rkey: String, space: String? = nil, ts: Int) -> OutboxOp {
            var op = V.op(id, collection, rkey, space: space, ts: ts)
            op.origin = "health"
            return op
        }
        let mine = V.op("4", "entry", "mine", ts: 4)
        try outbox.add([health("1", "entry", "w1", ts: 1), health("2", "entryPart", "w1", space: V.personal, ts: 2),
                        health("3", "entry", "w2", ts: 3), mine])
        #expect(try outbox.removeQueued { $0.origin == "health" }.map(\.id) == ["1", "2", "3"])
        #expect(outbox.ops(for: V.me) == [mine])
        #expect(file.appends == 2, "one write")
        let gone = file.lines.dropFirst().map { V.object($0)["del"]?.stringValue }
        #expect(gone == [V.op("", "entryPart", "w1", space: V.personal).key, V.op("", "entry", "w1").key,
                         V.op("", "entry", "w2").key], "one line an op, the parts first")
        #expect(try file.open().ops(for: V.me) == [mine])
        struct Stop: Error {}
        #expect(throws: Stop.self) { try outbox.removeQueued { _ in throw Stop() } }
        #expect(outbox.count(for: V.me) == 1)
    }
}
