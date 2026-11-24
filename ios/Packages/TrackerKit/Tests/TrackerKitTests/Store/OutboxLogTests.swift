import Foundation
import Synchronization
import Testing
@testable import TrackerKit

/// The outbox log (02 §3.5): its lines, replay, compaction, and the file it
/// keeps (`OutboxLogFile`) in a real folder. 02 §5.3 case 6 first.
@MainActor @Suite struct OutboxLogTests {
    private static let me = "did:plc:me"
    private static let entry = "to.atpota.tracker.entry"

    private static func put(_ rkey: String, id: String, ts: Int) -> OutboxOp {
        .put(did: me, collection: entry, rkey: rkey, record: ["$type": .string(entry), "rkey": .string(rkey)], ts: ts, id: id)
    }

    private static func line(_ op: OutboxOp) throws -> String {
        String(decoding: try TrackerJSON.encode(["put": .object(op.json)]), as: UTF8.self)
    }

    private static func del(_ key: String) throws -> String {
        String(decoding: try TrackerJSON.encode(["del": .string(key)]), as: UTF8.self)
    }

    // MARK: 02 §5.3 case 6

    @Test func case6ReplayIgnoresATornLineAndCompactionKeepsTheLiveOps() throws {
        let k1 = Self.put("k1", id: "1", ts: 1)
        let k2 = Self.put("k2", id: "2", ts: 2)
        let full = try Self.line(k1) + "\n" + Self.line(k2) + "\n" + Self.del(k1.key) + "\n"
        let torn = String(try Self.line(Self.put("k3", id: "3", ts: 3)).prefix(25))
        let storage = MemoryOutboxLog(full + torn)
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        #expect(outbox.ops(for: Self.me) == [k2])
        // The torn line would join the next one written, so the log is
        // rewritten at once with exactly the live ops.
        #expect(storage.replaces == 1)
        #expect(storage.text == (try Self.line(k2)) + "\n")
        #expect(try Outbox(log: OutboxLog(storage: storage)).ops(for: Self.me) == [k2])
    }

    /// A whole line that lost only its line break is read; the log is
    /// mended at once, so the next line written does not join it.
    @Test func aLastLineWithNoLineBreakIsReadAndTheLogMended() throws {
        let k1 = Self.put("k1", id: "1", ts: 1)
        let k2 = Self.put("k2", id: "2", ts: 2)
        let storage = MemoryOutboxLog((try Self.line(k1)) + "\n" + (try Self.line(k2)))
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        #expect(outbox.ops(for: Self.me) == [k1, k2])
        let mended = try Self.line(k1) + "\n" + Self.line(k2) + "\n"
        #expect(storage.replaces == 1 && storage.text == mended)
        let k3 = Self.put("k3", id: "3", ts: 3)
        try outbox.add(k3)
        #expect(try Outbox(log: OutboxLog(storage: storage)).ops(for: Self.me) == [k1, k2, k3])
    }

    @Test func aLineThatIsNoPutOrDeleteIsSkipped() throws {
        let k1 = Self.put("k1", id: "1", ts: 1)
        let junk = ["not json", "{}", #"{"put":{"key":"x"}}"#, #"{"del":5}"#, #"{"put":{},"del":"x"}"#, "[]", "", #"{"other":"x"}"#]
        let storage = MemoryOutboxLog(junk.joined(separator: "\n") + "\n" + (try Self.line(k1)) + "\n")
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        #expect(outbox.ops(for: Self.me) == [k1])
        #expect(storage.lines == [try Self.line(k1)])
    }

    @Test func aCleanLogIsNotRewrittenOnOpening() throws {
        let k1 = Self.put("k1", id: "1", ts: 1)
        let storage = MemoryOutboxLog((try Self.line(k1)) + "\n" + (try Self.line(k1)) + "\n")
        _ = try Outbox(log: OutboxLog(storage: storage))
        #expect(storage.replaces == 0 && storage.lines.count == 2)
        // An empty log and a missing one are an empty outbox.
        #expect(try Outbox(log: OutboxLog(storage: MemoryOutboxLog(""))).count(for: Self.me) == 0)
        #expect(try Outbox(log: OutboxLog(storage: MemoryOutboxLog())).count(for: Self.me) == 0)
    }

    @Test func aTornLogThatCannotBeRewrittenOnOpeningIsRewrittenByTheFirstWrite() throws {
        let k1 = Self.put("k1", id: "1", ts: 1)
        let storage = MemoryOutboxLog((try Self.line(k1)) + "\n{\"put\":{\"ke")
        storage.failReplaces = true
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        #expect(outbox.ops(for: Self.me) == [k1] && storage.replaces == 0)
        storage.failReplaces = false
        let k2 = Self.put("k2", id: "2", ts: 2)
        try outbox.add(k2)
        #expect(storage.replaces == 1 && storage.appends == 0)
        #expect(storage.lines == [try Self.line(k1), try Self.line(k2)])
    }

    @Test func eachChangeIsOneLine() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        let k1 = Self.put("k1", id: "1", ts: 1)
        try outbox.add(k1)
        try outbox.deleteIf(key: k1.key, matching: k1)
        #expect(storage.lines == [try Self.line(k1), try Self.del(k1.key)])
        // A record's line breaks are escaped, so a line stays one line.
        let note = OutboxOp.put(did: Self.me, collection: Self.entry, rkey: "n", record: ["note": "two\nlines\u{2028}"], ts: 2, id: "n")
        try outbox.add(note)
        #expect(storage.lines.count == 3)
        #expect(try Outbox(log: OutboxLog(storage: storage)).ops(for: Self.me) == [note])
    }

    @Test func theLogIsCompactedPastTwiceTheLiveOpsAnd64() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        let keep = Self.put("keep", id: "k", ts: 0)
        try outbox.add(keep)
        // One more live op, 65 more lines: 66 is not past 2 * 2 + 64 = 68.
        for n in 1...65 { try outbox.add(Self.put("edit", id: "e\(n)", ts: n)) }
        #expect(storage.replaces == 0 && storage.lines.count == 66)
        try outbox.add(Self.put("edit", id: "e66", ts: 66))
        try outbox.add(Self.put("edit", id: "e67", ts: 67))
        #expect(storage.replaces == 0 && storage.lines.count == 68)
        try outbox.add(Self.put("edit", id: "e68", ts: 68))
        #expect(storage.replaces == 1)
        let last = Self.put("edit", id: "e68", ts: 68)
        // One put for each live op, oldest first.
        #expect(storage.lines == [try Self.line(keep), try Self.line(last)])
        #expect(try Outbox(log: OutboxLog(storage: storage)).ops(for: Self.me) == [keep, last])
    }

    /// New records grow the live count the threshold is measured against,
    /// and deletes shrink it.
    @Test func theLiveCountFollowsEachWrite() throws {
        let storage = MemoryOutboxLog()
        let first = try Outbox(log: OutboxLog(storage: storage))
        // A batch of new records counts them as live: its 70 changes are
        // not past 2 * 70 + 64. A batch is one line.
        let many = (1...70).map { Self.put("m\($0)", id: "m\($0)", ts: $0) }
        try first.add(many)
        #expect(storage.replaces == 0 && storage.lines.count == 1)
        storage.bytes = nil
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        let ops = (1...40).map { Self.put("r\($0)", id: "\($0)", ts: $0) }
        try outbox.add(ops)
        // After k deletes: 40 + k changes on 1 + k lines, 40 - k live; past
        // 2 * (40 - k) + 64 from k = 35.
        for op in ops.prefix(34) { try outbox.delete(key: op.key) }
        #expect(storage.replaces == 0 && storage.lines.count == 35)
        try outbox.delete(key: ops[34].key)
        #expect(storage.replaces == 1 && storage.lines.count == 5)
        #expect(try Outbox(log: OutboxLog(storage: storage)).ops(for: Self.me) == Array(ops.suffix(5)))
    }

    @Test func aCompactionThatFailsKeepsTheLogAndIsTriedAgain() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        for n in 1...64 { try outbox.add(Self.put("edit", id: "e\(n)", ts: n)) }
        storage.failReplaces = true
        // 65 lines, 1 live: past 66? No. 67 lines: past.
        try outbox.add(Self.put("edit", id: "e65", ts: 65))
        try outbox.add(Self.put("edit", id: "e66", ts: 66))
        try outbox.add(Self.put("edit", id: "e67", ts: 67))
        #expect(storage.replaces == 0 && storage.lines.count == 67)
        #expect(outbox.op(forKey: Self.put("edit", id: "", ts: 0).key)?.id == "e67")
        storage.failReplaces = false
        try outbox.add(Self.put("edit", id: "e68", ts: 68))
        #expect(storage.replaces == 1 && storage.lines.count == 1)
    }

    // MARK: A batch

    /// outbox.js#addOps puts a batch in one IndexedDB transaction, so it
    /// lands whole or not at all. Here a full disk cuts the append short
    /// after the first op's worth of bytes, and the replace that would take
    /// it back needs room too and fails: the outbox says it failed and holds
    /// nothing, and so does the next launch over the same bytes
    /// (applyEngagementToAll's shape, a put for each tracker).
    @Test func aBatchTornAfterItsFirstOpAndNotTakenBackIsNothingAfterARelaunch() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        let batch = (1...3).map {
            OutboxOp.put(did: Self.me, collection: "to.atpota.tracker.number", rkey: "t\($0)", record: ["engagement": "nobody"], ts: 10, id: "p\($0)")
        }
        storage.tearNextAppend = (try Self.line(batch[0])).utf8.count + 1 + 20
        storage.failReplaces = true
        #expect(throws: MemoryOutboxLog.Failure.self) { try outbox.add(batch) }
        #expect(outbox.count(for: Self.me) == 0)
        #expect(try Outbox(log: OutboxLog(storage: storage)).count(for: Self.me) == 0)
    }

    /// Wherever the append stops, a relaunch finds the batch whole (every
    /// byte of it but the line break) or not at all, never a part.
    @Test func aBatchCutShortAnywhereReplaysWholeOrNotAtAll() throws {
        let first = Self.put("a", id: "1", ts: 1)
        let batch = [
            Self.put("b", id: "2", ts: 2), Self.put("a", id: "3", ts: 2),
            OutboxOp.delete(did: Self.me, collection: Self.entry, rkey: "c", ts: 2, id: "4"),
        ]
        let probe = MemoryOutboxLog()
        try Outbox(log: OutboxLog(storage: probe)).add(batch)
        let length = try #require(probe.bytes).count
        #expect(probe.lines.count == 1)
        var whole = 0
        for kept in 0..<length {
            let storage = MemoryOutboxLog()
            let outbox = try Outbox(log: OutboxLog(storage: storage))
            try outbox.add(first)
            storage.tearNextAppend = kept
            storage.failReplaces = true
            #expect(throws: MemoryOutboxLog.Failure.self) { try outbox.add(batch) }
            #expect(outbox.ops(for: Self.me) == [first])
            storage.failReplaces = false
            let ids = try Outbox(log: OutboxLog(storage: storage)).ops(for: Self.me).map(\.id)
            // The batch's "3" replaces "1" under one key; all are of one ts.
            if ids == ["3", "2", "4"] { whole += 1 } else { #expect(ids == ["1"], "kept \(kept) of \(length) bytes") }
        }
        // Only the batch with all its bytes but the line break is read.
        #expect(whole == 1)
    }

    @Test func aBatchLineIsMadeInOrderAndWholeOrNotAtAll() throws {
        let k1 = Self.put("k1", id: "1", ts: 1)
        let k2 = Self.put("k2", id: "2", ts: 2)
        let batch = #"{"batch":["# + (try Self.line(k1)) + "," + (try Self.del(k1.key)) + "," + (try Self.line(k2)) + "]}"
        let clean = MemoryOutboxLog(batch + "\n")
        #expect(try Outbox(log: OutboxLog(storage: clean)).ops(for: Self.me) == [k2])
        #expect(clean.replaces == 0)
        // A batch with one change that is not a put or a delete is skipped
        // whole, and so is an empty one, one nested in another, and one with
        // another key beside it; the log is mended.
        let bad = [
            #"{"batch":["# + (try Self.line(k1)) + #",{"del":5}]}"#,
            #"{"batch":[]}"#,
            #"{"batch":[{"batch":["# + (try Self.line(k1)) + "]}]}",
            #"{"batch":["# + (try Self.line(k1)) + #"],"del":"x"}"#,
            #"{"batch":"# + (try Self.line(k1)) + "}",
        ]
        for line in bad {
            let storage = MemoryOutboxLog(line + "\n" + (try Self.line(k2)) + "\n")
            #expect(try Outbox(log: OutboxLog(storage: storage)).ops(for: Self.me) == [k2], "\(line)")
            #expect(storage.lines == [try Self.line(k2)], "\(line)")
        }
        // A batch's del takes out what a line before it queued.
        let later = MemoryOutboxLog((try Self.line(k1)) + "\n" + #"{"batch":["# + (try Self.del(k1.key)) + "," + (try Self.line(k2)) + "]}\n")
        #expect(try Outbox(log: OutboxLog(storage: later)).ops(for: Self.me) == [k2])
    }

    /// Compaction counts changes, each of a batch's included, so a batch
    /// of many edits to one record is compacted as the same edits one by
    /// one would be.
    @Test func aBatchCountsEachOfItsChangesTowardCompaction() throws {
        let storage = MemoryOutboxLog()
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        // 66 changes, 1 live: not past 2 * 1 + 64.
        try outbox.add((1...66).map { Self.put("edit", id: "e\($0)", ts: $0) })
        #expect(storage.replaces == 0 && storage.lines.count == 1)
        // 67: past.
        try outbox.add(Self.put("edit", id: "e67", ts: 67))
        let last = try Self.line(Self.put("edit", id: "e67", ts: 67))
        #expect(storage.replaces == 1 && storage.lines == [last])
    }

    // MARK: The file

    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("trackerkit-tests-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func theFileIsMadeWithItsFolderAndReadBack() throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = StoreFiles(root: root).outboxLog
        #expect(try OutboxLogFile(url: url).read() == nil)
        let outbox = try Outbox(log: OutboxLog(file: url))
        let k1 = Self.put("k1", id: "1", ts: 1)
        let k2 = OutboxOp.delete(did: Self.me, collection: Self.entry, rkey: "k2", space: "at://did:plc:me/space/to.atpota.tracker.personal/self", ts: 2, id: "2")
        try outbox.add(k1)
        try outbox.add([k2])
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text == (try Self.line(k1)) + "\n" + (try Self.line(k2)) + "\n")
        #expect(try Outbox(log: OutboxLog(file: url)).ops(for: Self.me) == [k1, k2])
    }

    @Test func aCompactionReplacesTheFileWholeAndLeavesNoTemporaryFile() throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = StoreFiles(root: root).outboxLog
        let outbox = try Outbox(log: OutboxLog(file: url))
        for n in 1...67 { try outbox.add(Self.put("edit", id: "e\(n)", ts: n)) }
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text == (try Self.line(Self.put("edit", id: "e67", ts: 67))) + "\n")
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path) == ["outbox.jsonl"])
        try outbox.add(Self.put("next", id: "n", ts: 68))
        #expect(try Outbox(log: OutboxLog(file: url)).count(for: Self.me) == 2)
    }

    @Test func aTornFileIsMendedOnOpening() throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = StoreFiles(root: root).outboxLog
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let k1 = Self.put("k1", id: "1", ts: 1)
        try Data(((try Self.line(k1)) + "\n" + "{\"put\":{\"key\":\"did:pl").utf8).write(to: url)
        let outbox = try Outbox(log: OutboxLog(file: url))
        #expect(outbox.ops(for: Self.me) == [k1])
        #expect(try String(contentsOf: url, encoding: .utf8) == (try Self.line(k1)) + "\n")
        let k2 = Self.put("k2", id: "2", ts: 2)
        try outbox.add(k2)
        #expect(try Outbox(log: OutboxLog(file: url)).ops(for: Self.me) == [k1, k2])
    }

    /// 00 C-18: `outbox/` is kept out of backups. The mark is set on the
    /// first write of each launch whoever made the folder (here a launch
    /// before this one), not only when the write makes it; reading marks
    /// nothing.
    @Test func aFolderMadeBeforeIsMarkedOnTheFirstWriteOfEachLaunch() throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = StoreFiles(root: root).outboxLog
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let k1 = Self.put("k1", id: "1", ts: 1)
        try Data(((try Self.line(k1)) + "\n").utf8).write(to: url)
        let marks = BackupMarks()
        let outbox = try Outbox(log: OutboxLog(storage: OutboxLogFile(url: url, exclude: marks.exclude)))
        #expect(marks.tried.isEmpty)
        try outbox.add(Self.put("k2", id: "2", ts: 2))
        #expect(marks.tried == [folder])
        try outbox.add(Self.put("k3", id: "3", ts: 3))
        #expect(marks.tried == [folder])
        // The next launch marks it again.
        let next = try Outbox(log: OutboxLog(storage: OutboxLogFile(url: url, exclude: marks.exclude)))
        try next.add(Self.put("k4", id: "4", ts: 4))
        #expect(marks.tried == [folder, folder])
        #expect(next.count(for: Self.me) == 4)
    }

    /// A mark that fails does not fail the write, which a relaunch reads
    /// back; the next launch's first write marks the folder again.
    @Test func aMarkThatFailsDoesNotFailTheWriteAndIsTriedAgainNextLaunch() throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = StoreFiles(root: root).outboxLog
        let folder = url.deletingLastPathComponent()
        let marks = BackupMarks(failing: true)
        let outbox = try Outbox(log: OutboxLog(storage: OutboxLogFile(url: url, exclude: marks.exclude)))
        let k1 = Self.put("k1", id: "1", ts: 1)
        try outbox.add(k1)
        try outbox.add(Self.put("k2", id: "2", ts: 2))
        #expect(marks.tried == [folder] && marks.set.isEmpty)
        marks.failing = false
        let next = try Outbox(log: OutboxLog(storage: OutboxLogFile(url: url, exclude: marks.exclude)))
        #expect(next.count(for: Self.me) == 2)
        try next.delete(key: k1.key)
        #expect(marks.tried == [folder, folder] && marks.set == [folder])
    }

    /// The file's storage can be made off the main actor and handed to it
    /// (00 §6.2: public types declare `Sendable`).
    @Test func theFileCanBeHandedToTheMainActor() async throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = await Task.detached { OutboxLogFile(url: StoreFiles(root: root).outboxLog) }.value
        let outbox = try Outbox(log: OutboxLog(storage: file))
        try outbox.add(Self.put("k1", id: "1", ts: 1))
        #expect(try Outbox(log: OutboxLog(file: file.url)).count(for: Self.me) == 1)
    }

    @Test func aFileThatCannotBeReadIsAnError() throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        // A folder where the file should be.
        let url = StoreFiles(root: root).outboxLog
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try Outbox(log: OutboxLog(file: url)) }
    }
}

/// The backup mark (00 C-18) as a test sees it: each folder it was asked to
/// mark, and those it marked; it can be made to fail. `SnapshotCache`'s
/// tests use it too.
final class BackupMarks: Sendable {
    private struct State {
        var tried: [URL] = []
        var set: [URL] = []
        var failing: Bool
    }

    struct Failure: Error {}

    private let state: Mutex<State>

    init(failing: Bool = false) {
        state = Mutex(State(failing: failing))
    }

    /// Every folder it was asked to mark, in order.
    var tried: [URL] {
        state.withLock { $0.tried }
    }

    /// Every folder it marked, in order.
    var set: [URL] {
        state.withLock { $0.set }
    }

    var failing: Bool {
        get { state.withLock { $0.failing } }
        set { state.withLock { $0.failing = newValue } }
    }

    /// The mark to hand to a `SnapshotCache` or an `OutboxLogFile`.
    var exclude: @Sendable (URL) throws -> Void {
        { folder in
            try self.state.withLock { state in
                state.tried.append(folder)
                if state.failing { throw Failure() }
                state.set.append(folder)
            }
        }
    }
}
