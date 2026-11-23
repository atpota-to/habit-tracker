import Foundation

// The outbox's durable copy (02 §3.5, §3.6): what the web keeps in IndexedDB
// (`tracker-outbox-v2`), here an append-only log of JSON lines at
// `<root>/outbox/outbox.jsonl` (`StoreFiles.outboxLog`).
//
// One line per change, each one JSON object:
//
//     {"put":{"key":"did:plc:me::to.atpota.tracker.entry::e1","id":"…",…}}
//     {"del":"did:plc:me::to.atpota.tracker.entry::e1"}
//
// Replayed in order, the last line for a key wins. A line that is not one
// of these (the half a crash cut short, or anything else) is skipped. When
// there are more than twice as many lines as live ops, and 64 more, the
// file is rewritten with one put for each live op.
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
    /// How many lines the storage holds, a skipped one included. Compaction
    /// is due past `2 * live + 64`.
    private(set) var lineCount = 0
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
    /// A line that is not a put or a delete is skipped. Since a cut-short
    /// line would join the next one written, a log with one is rewritten
    /// with only the live ops, now if it can be, else before the next write.
    ///
    /// - Throws: what the storage throws when it cannot be read. A missing
    ///   log is an empty outbox.
    func replay() throws -> [OutboxKey: OutboxOp] {
        var live: [OutboxKey: OutboxOp] = [:]
        guard let data = try storage.read(), !data.isEmpty else {
            lineCount = 0
            return live
        }
        var lines = 0
        var skipped = false
        for line in data.split(separator: Self.newline, omittingEmptySubsequences: true) {
            lines += 1
            switch Self.parse(line) {
            case .put(let op)?: live[OutboxKey(op.key)] = op
            case .delete(let key)?: live[OutboxKey(key)] = nil
            case nil: skipped = true
            }
        }
        lineCount = lines
        if skipped || data.last != Self.newline {
            needsRewrite = true
            try? rewrite(Array(live.values))
        }
        return live
    }

    /// Writes `lines` at the end of the log. `liveCount` is how many ops
    /// the outbox holds once they are written, and `live` those ops;
    /// `before` is what it holds now. Each is asked for only when needed.
    ///
    /// Durable on return: the bytes are with the system, in one write. A log
    /// that may not end where a line does is rewritten whole from `live`
    /// instead. When the log is due for compaction afterwards it is
    /// compacted; a compaction that fails is tried again on a later write.
    ///
    /// - Throws: what the storage throws. The outbox then keeps what it had,
    ///   and the log is put back to `before`: at once where it can be, else
    ///   by the next write.
    func write(_ lines: [OutboxLogLine], liveCount: Int, live: () -> [OutboxOp], before: () -> [OutboxOp]) throws {
        guard !lines.isEmpty else { return }
        if needsRewrite {
            try rewrite(live())
            return
        }
        var bytes = Data()
        for line in lines { bytes.append(line.encoded) }
        do {
            try storage.append(bytes)
        } catch {
            needsRewrite = true
            try? rewrite(before())
            throw error
        }
        lineCount += lines.count
        if lineCount > 2 * liveCount + 64 { try? rewrite(live()) }
    }

    /// Replaces the log with one put for each of `ops`, oldest first.
    private func rewrite(_ ops: [OutboxOp]) throws {
        let sorted = ops.sorted { a, b in a.ts != b.ts ? a.ts < b.ts : OutboxKey.precedes(a.key, b.key) }
        var bytes = Data()
        for op in sorted { bytes.append(OutboxLogLine.put(op).encoded) }
        try storage.replace(with: bytes)
        lineCount = sorted.count
        needsRewrite = false
    }

    private static let newline = UInt8(ascii: "\n")

    private static func parse(_ line: Data.SubSequence) -> OutboxLogLine? {
        guard let object = (try? TrackerJSON.decode(Data(line)))?.objectValue, object.count == 1 else { return nil }
        if let put = object["put"]?.objectValue, let op = try? OutboxOp(json: put) { return .put(op) }
        if let key = object["del"]?.stringValue { return .delete(key) }
        return nil
    }
}

/// One line of the outbox log.
enum OutboxLogLine: Sendable, Hashable {
    /// `{"put": op}`: the op is queued under its key, replacing any before.
    case put(OutboxOp)
    /// `{"del": key}`: nothing is queued under the key.
    case delete(String)

    /// The line's bytes, with its line break.
    var encoded: Data {
        let object: JSONValue = switch self {
        case .put(let op): ["put": .object(op.json)]
        case .delete(let key): ["del": .string(key)]
        }
        // TrackerJSON.encode does not throw (its declared shape does), and
        // writes a line break inside a string as the escape `\n`, so a line
        // is one line.
        var bytes = (try? TrackerJSON.encode(object)) ?? Data()
        bytes.append(UInt8(ascii: "\n"))
        return bytes
    }
}

/// The outbox log's file: `outbox/outbox.jsonl` under the store's folder.
///
/// It makes its folder when it first writes, and keeps that folder out of
/// backups on Apple platforms (00 C-18). The file takes the container's
/// default protection, readable after the first unlock, which a background
/// flush needs.
public final class OutboxLogFile: OutboxLogStorage {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func read() throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return nil
        }
    }

    public func append(_ bytes: Data) throws {
        let manager = FileManager.default
        if !manager.fileExists(atPath: url.path) {
            try makeFolder()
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
        try makeFolder()
        let temporary = url.appendingPathExtension("tmp")
        try bytes.write(to: temporary)
        guard rename(temporary.path, url.path) == 0 else {
            let code = errno
            try? FileManager.default.removeItem(at: temporary)
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path, "errno": Int(code)])
        }
    }

    private func makeFolder() throws {
        let folder = url.deletingLastPathComponent()
        guard !FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A resource value Linux does not have (00 §6.3).
        #if !os(Linux)
        var marked = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? marked.setResourceValues(values)
        #endif
    }
}
