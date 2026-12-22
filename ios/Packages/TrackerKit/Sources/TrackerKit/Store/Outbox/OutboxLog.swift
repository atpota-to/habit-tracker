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
// last line short: opening the log cuts such a tail off, so the next line
// never runs into it. A line in the middle that can't be read is skipped,
// never the whole log. The file is written anew with just the live ops when
// it has grown well past them.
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
}

@MainActor public final class OutboxLog {
    private let file: any OutboxLogFile
    /// The lines in the file now, dead ones and all.
    private(set) var lineCount = 0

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
        /// that can't be read is refused whole.
        init?(_ data: Data) {
            guard let o = (try? TrackerJSON.decode(data))?.objectValue else { return nil }
            if let op = o["put"]?.objectValue.flatMap(OutboxOp.init(json:)) {
                self = .put(op)
            } else if let items = o["puts"]?.arrayValue {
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

    /// The live ops, by key. Cuts a torn last line off the file. Throws when
    /// the file is there and can't be read: starting empty would lose every
    /// change waiting in it.
    func replay() throws -> [String: OutboxOp] {
        lineCount = 0
        guard let data = try file.read(), !data.isEmpty else { return [:] }
        let newline = UInt8(ascii: "\n")
        var ops: [String: OutboxOp] = [:]
        // Any line break ends a line, so only the bytes after the last one can
        // be a line cut short. One whole but for its break is kept.
        var lines = data.split(separator: newline, omittingEmptySubsequences: false)
        let tail = lines.removeLast()
        for line in lines where !line.isEmpty {
            lineCount += 1
            if let line = Line(Data(line)) { apply(line, to: &ops) }
        }
        guard !tail.isEmpty else { return ops }
        if let whole = Line(Data(tail)) {
            lineCount += 1
            apply(whole, to: &ops)
            try file.append(Data([newline]))
        } else {
            try file.replace(with: Data(data.dropLast(tail.count)))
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

    /// Adds the lines in one write.
    func append(_ lines: [Line]) throws {
        guard !lines.isEmpty else { return }
        try file.append(Self.bytes(lines))
        lineCount += lines.count
    }

    /// Writes the file anew, one line per live op, once the lines it holds
    /// are more than twice them and 64 more. A failure leaves it as it was:
    /// the log is as true long as short.
    func compactIfNeeded(live ops: [String: OutboxOp]) {
        guard lineCount > 2 * ops.count + 64 else { return }
        let lines = Outbox.ordered(ops.values).map(Line.put)
        guard let data = try? Self.bytes(lines), (try? file.replace(with: data)) != nil else { return }
        lineCount = lines.count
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
        // Written beside the file and renamed over it.
        try data.write(to: url, options: .atomic)
        try? handle?.close()
        handle = nil
        length = UInt64(data.count)
    }

    private func open() throws -> FileHandle {
        if let handle { return handle }
        let manager = FileManager.default
        if !manager.fileExists(atPath: url.path) {
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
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
