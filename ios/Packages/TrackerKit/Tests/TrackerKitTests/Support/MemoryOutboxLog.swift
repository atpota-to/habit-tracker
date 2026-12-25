// An outbox's file kept in memory (docs/ios/port/00-conventions.md §4.6;
// 02-store.md §3.5), which a test can cut short, or make fail. A helper, not
// a suite.

import Foundation
@testable import TrackerKit

@MainActor final class MemoryOutboxLog: OutboxLogFile {
    struct Failure: Error {}

    /// nil: there is no file.
    var data: Data?
    /// The next reads or writes fail, as with the phone locked, or full.
    var failsReads = false
    var failsWrites = false
    private(set) var appends = 0
    private(set) var replaces = 0

    init(_ text: String? = nil) {
        data = text.map { Data($0.utf8) }
    }

    var text: String { String(decoding: data ?? Data(), as: UTF8.self) }

    var lines: [String] { text.split(separator: "\n").map(String.init) }

    func read() throws -> Data? {
        if failsReads { throw Failure() }
        return data
    }

    func append(_ more: Data) throws {
        if failsWrites { throw Failure() }
        appends += 1
        data = (data ?? Data()) + more
    }

    func replace(with new: Data) throws {
        // A full disk still lets a file be emptied.
        if failsWrites, !new.isEmpty { throw Failure() }
        replaces += 1
        data = new
    }

    /// An outbox over this file, as a launch opens it.
    func open() throws -> Outbox {
        try Outbox(log: OutboxLog(file: self))
    }
}
