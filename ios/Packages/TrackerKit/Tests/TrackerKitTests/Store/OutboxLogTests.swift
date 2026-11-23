import Foundation
import Testing
import TrackerKit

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
        // A batch of new records counts them as live: 70 lines are not past
        // 2 * 70 + 64.
        let many = (1...70).map { Self.put("m\($0)", id: "m\($0)", ts: $0) }
        try first.add(many)
        #expect(storage.replaces == 0 && storage.lines.count == 70)
        storage.bytes = nil
        let outbox = try Outbox(log: OutboxLog(storage: storage))
        let ops = (1...40).map { Self.put("r\($0)", id: "\($0)", ts: $0) }
        try outbox.add(ops)
        // After k deletes: 40 + k lines, 40 - k live; past 2 * (40 - k) + 64 from k = 35.
        for op in ops.prefix(34) { try outbox.delete(key: op.key) }
        #expect(storage.replaces == 0 && storage.lines.count == 74)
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

    @Test func aFileThatCannotBeReadIsAnError() throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        // A folder where the file should be.
        let url = StoreFiles(root: root).outboxLog
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try Outbox(log: OutboxLog(file: url)) }
    }
}
