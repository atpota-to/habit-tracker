// The outbox on disk (docs/ios/port/02-store.md §3.5, vectors §5.3): one
// append-only file, `outbox/outbox.jsonl` (`StoreFiles.outboxLog`), one JSON
// object a line:
//
//   {"put": <op>}          one op, replacing any other under its key
//   {"puts": [<op>, …]}    one enqueue's ops in ONE line, so a batch (a row's
//                          entry and its part) is replayed whole or not at all,
//                          as IndexedDB's one transaction
//   {"del": "<key>"}       the op under that key is gone
//
// Replaying the lines in order gives the live ops. A crash can cut only the
// last line short: the next line then begins on a line of its own, never run
// into it, and opening the log writes nothing. A line that can't be read is
// skipped, never the whole log. The file is written anew with just the live
// ops when it has grown well past them, and when an account is signed out of:
// what it sent goes from the file with it.
//
// A line the file won't take (a full disk) waits here and goes in front of the
// next one, so the file only ever misses its newest lines and never has one
// out of its order. Until it does, the live ops are written over the lines
// already there, as far as they fit.
//
// An append returns once the line is the file's, which outlives this process;
// it is not forced to the disk, as the web's isn't. The log is on the main
// actor with the `Outbox` that owns it (02 §3.5 declares it `@unchecked
// Sendable`; the compiler checks this one): an append is short and never
// suspends (C-118).

import Foundation

/// The bytes under an `OutboxLog`: a file in the app, memory in a test.
@MainActor public protocol OutboxLogFile: AnyObject {
    /// Everything in it; nil when there is no file yet. Throws when there is
    /// one and it can't be read, which is never the same as empty.
    func read() throws -> Data?
    /// Adds `data` at the end, whole or not at all.
    func append(_ data: Data) throws
    /// Replaces everything in one step: a crash leaves the old or the new.
    func replace(with data: Data) throws
    /// Writes `data` where the file's own bytes are, and line breaks over the
    /// rest of them, so the file is as long as it was: a full disk takes that,
    /// when it takes no more bytes, no new file and no cut. Throws when `data`
    /// is longer than the file.
    func overwrite(with data: Data) throws
}

@MainActor public final class OutboxLog {
    private let file: any OutboxLogFile
    /// The lines in the file now, dead ones and all.
    private(set) var lineCount = 0
    /// The file ends inside a line, so the next one starts with a line break.
    private var endsMidLine = false
    /// The lines the file hasn't taken, oldest first, and how many they are.
    private var waiting = Data()
    private var waitingCount = 0

    public init(file: any OutboxLogFile) {
        self.file = file
    }

    /// The log at `url` (`StoreFiles.outboxLog`). Its folder is made with the
    /// first line if it isn't there.
    public convenience init(url: URL) {
        self.init(file: OutboxDiskFile(url: url))
    }

    /// One line of the log.
    enum Line {
        case put(OutboxOp), puts([OutboxOp]), del(String)

        var json: JSONObject {
            switch self {
            case .put(let op): ["put": .object(op.json)]
            case .puts(let ops): ["puts": .array(ops.map { .object($0.json) })]
            case .del(let key): ["del": .string(key)]
            }
        }

        /// nil when the bytes aren't a line of this log. A batch with an op
        /// that can't be read is refused whole; one for a space of the alpha's
        /// goes alone, since the public write queued with it still counts.
        init?(_ data: Data) {
            guard let o = (try? TrackerJSON.decodeKept(data))?.objectValue else { return nil }
            if let op = o["put"]?.objectValue.flatMap(OutboxOp.init(json:)) {
                self = .put(op)
            } else if let batch = o["puts"]?.arrayValue {
                let items = batch.filter { !($0.objectValue.map(OutboxOp.isForAnAlphaSpace) ?? false) }
                let ops = items.compactMap { $0.objectValue.flatMap(OutboxOp.init(json:)) }
                guard ops.count == items.count else { return nil }
                self = .puts(ops)
            } else if let key = o["del"]?.stringValue {
                self = .del(key)
            } else {
                return nil
            }
        }
    }

    // MARK: Reading

    /// The live ops, by key. Throws when the file is there and can't be read:
    /// starting empty would lose every change waiting in it.
    func replay() throws -> [String: OutboxOp] {
        lineCount = 0
        endsMidLine = false
        guard let data = try file.read(), let last = data.last else { return [:] }
        let newline = UInt8(ascii: "\n")
        endsMidLine = last != newline
        var ops: [String: OutboxOp] = [:]
        for line in data.split(separator: newline) {
            lineCount += 1
            if let line = Line(Data(line)) { apply(line, to: &ops) }
        }
        return ops
    }

    private func apply(_ line: Line, to ops: inout [String: OutboxOp]) {
        switch line {
        case .put(let op): ops[op.key] = op
        case .puts(let batch): for op in batch { ops[op.key] = op }
        case .del(let key): ops[key] = nil
        }
    }

    // MARK: Writing

    /// Whether the file has every line.
    var isStored: Bool { waiting.isEmpty }

    /// The ops of the lines it hasn't taken.
    var unwritten: [OutboxOp] {
        var ops: [String: OutboxOp] = [:]
        for line in waiting.split(separator: UInt8(ascii: "\n")) {
            if let line = Line(Data(line)) { apply(line, to: &ops) }
        }
        return Array(ops.values)
    }

    /// Adds the lines in one write, behind any the file hasn't taken. Throws
    /// only for a line that can't be written as JSON, with nothing added.
    func append(_ lines: [Line]) throws {
        guard !lines.isEmpty else { return }
        waiting += try Self.bytes(lines)
        waitingCount += lines.count
        store()
    }

    /// Writes the lines the file hasn't taken. → whether it has them all now.
    @discardableResult func store() -> Bool {
        guard !waiting.isEmpty else { return true }
        do {
            try file.append(endsMidLine ? Data([UInt8(ascii: "\n")]) + waiting : waiting)
        } catch {
            return false
        }
        endsMidLine = false
        lineCount += waitingCount
        waiting = Data()
        waitingCount = 0
        return true
    }

    /// Writes the file anew, one line per live op, once the lines written are
    /// more than twice them and 64 more. A failure leaves it as it was: the
    /// log is as true long as short.
    func compactIfNeeded(live ops: [String: OutboxOp]) {
        if lineCount + waitingCount > 2 * ops.count + 64 { write(live: ops, file.replace) }
    }

    /// The same however few lines it holds, so that nothing of an op that is
    /// gone is left in it, with no room for a new file either. False when it
    /// couldn't be written.
    @discardableResult
    func compact(live ops: [String: OutboxOp]) -> Bool {
        guard lineCount + waitingCount > 0 else { return true }
        return write(live: ops, file.replace) || write(live: ops, file.overwrite)
    }

    /// `store`, or else, on a disk with no room, the live ops written over the
    /// lines there, when they fit. A launch would find those lines otherwise,
    /// and send older versions over the ones sent since. → whether the file
    /// has everything now.
    @discardableResult func store(live ops: [String: OutboxOp]) -> Bool {
        store() || write(live: ops, file.overwrite)
    }

    /// Has `put` write the live ops, one line each. → whether it did.
    @discardableResult private func write(live ops: [String: OutboxOp], _ put: (Data) throws -> Void) -> Bool {
        let lines = Outbox.ordered(ops.values).map(Line.put)
        guard let data = try? Self.bytes(lines), (try? put(data)) != nil else { return false }
        lineCount = lines.count
        endsMidLine = false
        waiting = Data()
        waitingCount = 0
        return true
    }

    private static func bytes(_ lines: [Line]) throws -> Data {
        var data = Data()
        for line in lines {
            data += try TrackerJSON.encode(.object(line.json))
            data.append(UInt8(ascii: "\n"))
        }
        return data
    }
}

/// An `OutboxLogFile` on disk, kept open between lines.
@MainActor final class OutboxDiskFile: OutboxLogFile {
    private let url: URL
    private var handle: FileHandle?
    /// The bytes known to be whole lines; nil before the file was read or
    /// opened. A write that fails half way (a full disk) leaves more: the next
    /// one goes over them.
    private var length: UInt64?

    init(url: URL) {
        self.url = url
    }

    func read() throws -> Data? {
        do {
            let data = try Data(contentsOf: url)
            length = UInt64(data.count)
            return data
        } catch where Self.isMissing(error) {
            length = 0
            return nil
        }
    }

    func append(_ data: Data) throws {
        let handle = try open()
        let end = try length ?? handle.seekToEnd()
        do {
            try handle.seek(toOffset: end)
            try handle.write(contentsOf: data)
        } catch {
            length = end
            try? handle.truncate(atOffset: end)
            throw error
        }
        length = end + UInt64(data.count)
    }

    func replace(with data: Data) throws {
        try StoreFiles.replace(url, with: data)
        try? handle?.close()
        handle = nil
        length = UInt64(data.count)
    }

    func overwrite(with data: Data) throws {
        let handle = try open()
        let end = try handle.seekToEnd()
        guard data.count <= end else { throw CocoaError(.fileWriteOutOfSpace) }
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: data + Data(repeating: UInt8(ascii: "\n"), count: Int(end) - data.count))
        length = end
    }

    private func open() throws -> FileHandle {
        if let handle { return handle }
        if !FileManager.default.fileExists(atPath: url.path) {
            try StoreFiles.replace(url, with: Data())
            length = 0
        }
        let opened = try FileHandle(forWritingTo: url)
        handle = opened
        return opened
    }

    private static func isMissing(_ error: any Error) -> Bool {
        (error as? CocoaError)?.code == .fileReadNoSuchFile || (error as? CocoaError)?.code == .fileNoSuchFile
    }
}
