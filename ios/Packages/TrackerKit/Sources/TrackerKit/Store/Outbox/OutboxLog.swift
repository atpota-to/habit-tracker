import Foundation
import Synchronization

// The outbox's durable copy (02 §3.5, §3.6): what the web keeps in IndexedDB
// (`tracker-outbox-v2`), here an append-only log of JSON lines at
// `<root>/outbox/outbox.jsonl` (`StoreFiles.outboxLog`).
//
// One line per write to the outbox, each one JSON object. A write of one
// change is the change:
//
//     {"put":{"key":"did:plc:me::to.atpota.tracker.entry::e1","id":"…",…}}
//     {"del":"did:plc:me::to.atpota.tracker.entry::e1"}
//
// and a write of two or more (outbox.js#addOps, one IndexedDB transaction)
// is one line holding them all, made in order:
//
//     {"batch":[{"put":{…}},{"put":{…}},{"del":"…"}]}
//
// so that a batch the storage cut short is one torn line, skipped whole, and
// never comes back in part after a relaunch.
//
// Replayed in order, the last change for a key wins. A line that is not one
// of these (the half a crash cut short, or anything else; a batch with any
// change that is not a put or a delete) is skipped. When the log holds more
// than twice as many changes as live ops, and 64 more, the file is rewritten
// with one put line for each live op.
//
// The lines' bytes go through an `OutboxLogStorage`: the file here, or
// memory in the tests (`MemoryOutboxLog`).

/// Where the outbox log's bytes are kept.
///
/// Only the `OutboxLog` it is given to uses it, from the main actor.
public protocol OutboxLogStorage: AnyObject {
    /// Everything stored, or nil when nothing ever was (no file yet).
    func read() throws -> Data?
    /// Adds bytes at the end. When it throws, any part of them may have
    /// been written.
    func append(_ bytes: Data) throws
    /// Replaces everything with these bytes: all of them, or (when it
    /// throws) none.
    func replace(with bytes: Data) throws
}

/// The outbox log: the line format, its replay and its compaction, over a
/// storage.
///
/// Only an `Outbox` uses it, and an `Outbox` is on the main actor, which is
/// what makes the `@unchecked Sendable` hold (00 §6.2): nothing outside
/// this package can do more with a log than make one and hand it over.
/// Hand each log to one outbox: two over one storage would write over each
/// other.
public final class OutboxLog: @unchecked Sendable {
    private let storage: any OutboxLogStorage
    /// How many changes the storage holds: each put and delete, each of a
    /// batch's included, and one for each line skipped. Compaction is due
    /// past `2 * live + 64`, so a batch is compacted as the same changes one
    /// line each would be.
    private(set) var changeCount = 0
    /// True when the storage may not end where a line does (after a write
    /// that threw, or a replay that skipped a line or found no line break at
    /// the end) and the rewrite that should have mended it failed. The next
    /// write rewrites the whole log instead of appending.
    private(set) var needsRewrite = false

    /// A log in the file at `url` (`StoreFiles.outboxLog`).
    public convenience init(file url: URL) {
        self.init(storage: OutboxLogFile(url: url))
    }

    public init(storage: any OutboxLogStorage) {
        self.storage = storage
    }

    /// The live ops: every put not deleted after it, the last put of a key
    /// winning. Called once, when the outbox opens.
    ///
    /// A line that is not a put, a delete or a batch of them is skipped,
    /// a batch whole. Since a cut-short line would join the next one
    /// written, a log with one is rewritten with only the live ops, now if
    /// it can be, else before the next write.
    ///
    /// - Throws: what the storage throws when it cannot be read. A missing
    ///   log is an empty outbox.
    func replay() throws -> [OutboxKey: OutboxOp] {
        var live: [OutboxKey: OutboxOp] = [:]
        guard let data = try storage.read(), !data.isEmpty else {
            changeCount = 0
            return live
        }
        var changes = 0
        var skipped = false
        for line in data.split(separator: Self.newline, omittingEmptySubsequences: true) {
            guard let made = Self.parse(line) else {
                changes += 1
                skipped = true
                continue
            }
            changes += made.count
            OutboxLogChange.apply(made, to: &live)
        }
        changeCount = changes
        if skipped || data.last != Self.newline {
            needsRewrite = true
            try? rewrite(Array(live.values))
        }
        return live
    }

    /// Writes `changes` at the end of the log, as one line: the change
    /// itself when there is one, else a batch of them all. `liveCount` is
    /// how many ops the outbox holds once they are made, and `live` those
    /// ops; `before` is what it holds now. Each is asked for only when
    /// needed.
    ///
    /// Durable on return: the bytes are with the system, in one write. A log
    /// that may not end where a line does is rewritten whole from `live`
    /// instead. When the log is due for compaction afterwards it is
    /// compacted; a compaction that fails is tried again on a later write.
    ///
    /// - Throws: what the storage throws. The outbox then keeps what it had,
    ///   and the log is put back to `before`: at once where it can be, else
    ///   by the next write. Where it cannot be, the line the storage cut
    ///   short is skipped whole by the next replay, a batch's every change
    ///   with it.
    func write(_ changes: [OutboxLogChange], liveCount: Int, live: () -> [OutboxOp], before: () -> [OutboxOp]) throws {
        guard !changes.isEmpty else { return }
        if needsRewrite {
            try rewrite(live())
            return
        }
        do {
            try storage.append(OutboxLogChange.line(changes))
        } catch {
            needsRewrite = true
            try? rewrite(before())
            throw error
        }
        changeCount += changes.count
        if changeCount > 2 * liveCount + 64 { try? rewrite(live()) }
    }

    /// Replaces the log with one put line for each of `ops`, oldest first.
    /// The replace is whole or nothing, so these need no batch.
    private func rewrite(_ ops: [OutboxOp]) throws {
        let sorted = ops.sorted { a, b in a.ts != b.ts ? a.ts < b.ts : OutboxKey.precedes(a.key, b.key) }
        var bytes = Data()
        for op in sorted { bytes.append(OutboxLogChange.line([.put(op)])) }
        try storage.replace(with: bytes)
        changeCount = sorted.count
        needsRewrite = false
    }

    private static let newline = UInt8(ascii: "\n")

    /// The changes a line makes, in order, or nil for a line that is none:
    /// a batch is all its changes or nil.
    private static func parse(_ line: Data.SubSequence) -> [OutboxLogChange]? {
        guard let value = try? TrackerJSON.decode(Data(line)) else { return nil }
        if let change = OutboxLogChange(json: value) { return [change] }
        guard let object = value.objectValue, object.count == 1, let batch = object["batch"]?.arrayValue, !batch.isEmpty else { return nil }
        var changes: [OutboxLogChange] = []
        changes.reserveCapacity(batch.count)
        for item in batch {
            guard let change = OutboxLogChange(json: item) else { return nil }
            changes.append(change)
        }
        return changes
    }
}

/// One change to the outbox, as the log writes it: a line of its own, or
/// one of a batch's.
enum OutboxLogChange: Sendable, Hashable {
    /// `{"put": op}`: the op is queued under its key, replacing any before.
    case put(OutboxOp)
    /// `{"del": key}`: nothing is queued under the key.
    case delete(String)

    var json: JSONValue {
        switch self {
        case .put(let op): ["put": .object(op.json)]
        case .delete(let key): ["del": .string(key)]
        }
    }

    /// Reads what `json` writes; nil for anything else.
    init?(json value: JSONValue) {
        guard let object = value.objectValue, object.count == 1 else { return nil }
        if let put = object["put"]?.objectValue, let op = try? OutboxOp(json: put) {
            self = .put(op)
        } else if let key = object["del"]?.stringValue {
            self = .delete(key)
        } else {
            return nil
        }
    }

    /// The line that writes `changes`, with its line break: the change
    /// itself when there is one, else `{"batch": [...]}` of them all.
    static func line(_ changes: [OutboxLogChange]) -> Data {
        let object: JSONValue = if changes.count == 1, let only = changes.first { only.json } else { ["batch": .array(changes.map(\.json))] }
        // TrackerJSON.encode does not throw (its declared shape does), and
        // writes a line break inside a string as the escape `\n`, so a line
        // is one line.
        var bytes = (try? TrackerJSON.encode(object)) ?? Data()
        bytes.append(UInt8(ascii: "\n"))
        return bytes
    }

    /// Makes `changes` in `ops`, in order.
    static func apply(_ changes: [OutboxLogChange], to ops: inout [OutboxKey: OutboxOp]) {
        for change in changes {
            switch change {
            case .put(let op): ops[OutboxKey(op.key)] = op
            case .delete(let key): ops[OutboxKey(key)] = nil
            }
        }
    }
}

/// The outbox log's file: `outbox/outbox.jsonl` under the store's folder.
///
/// It makes its folder whenever a write finds it missing, and keeps that
/// folder out of backups on Apple platforms (00 §2, C-18): the mark is set
/// when the folder is made and on the first write of each launch, whoever
/// made the folder, so a mark that failed is set again. The file takes the
/// container's default protection, readable after the first unlock, which a
/// background flush needs.
public final class OutboxLogFile: OutboxLogStorage, Sendable {
    public let url: URL
    /// Marks a folder excluded from backup (`StoreFolder.excludeFromBackup`;
    /// a test's, to see it called).
    private let exclude: @Sendable (URL) throws -> Void
    /// Whether this file has marked its folder yet.
    private let marked = Mutex(false)

    public convenience init(url: URL) {
        self.init(url: url, exclude: StoreFolder.excludeFromBackup)
    }

    init(url: URL, exclude: @escaping @Sendable (URL) throws -> Void) {
        self.url = url
        self.exclude = exclude
    }

    public func read() throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return nil
        }
    }

    public func append(_ bytes: Data) throws {
        try prepareFolder()
        let manager = FileManager.default
        if !manager.fileExists(atPath: url.path) {
            guard manager.createFile(atPath: url.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
            }
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: bytes)
    }

    /// Writes `outbox.jsonl.tmp` beside the log and renames it over the
    /// log, which replaces the file whole or not at all.
    public func replace(with bytes: Data) throws {
        try prepareFolder()
        let temporary = url.appendingPathExtension("tmp")
        try bytes.write(to: temporary)
        guard rename(temporary.path, url.path) == 0 else {
            let code = errno
            try? FileManager.default.removeItem(at: temporary)
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path, "errno": Int(code)])
        }
    }

    /// Makes the folder when it is missing, and marks it when it was made
    /// now or this file has not marked it yet. A mark that fails does not
    /// fail the write; the next launch's first write sets it again.
    private func prepareFolder() throws {
        let folder = url.deletingLastPathComponent()
        try marked.withLock { marked in
            let made = try StoreFolder.make(folder)
            guard made || !marked else { return }
            try? exclude(folder)
            marked = true
        }
    }
}
