import Foundation
import TrackerKit

/// The outbox log's bytes in memory, for the tests (00 §4.6): an
/// `OutboxLogStorage` a test can read, make fail, and tear the way a crash
/// in the middle of a write tears a file. Not a suite.
final class MemoryOutboxLog: OutboxLogStorage {
    /// What is stored; nil when nothing ever was.
    var bytes: Data?
    var failReads = false
    var failAppends = false
    var failReplaces = false
    /// The next append writes only this many of its bytes, then throws.
    var tearNextAppend: Int?
    private(set) var appends = 0
    private(set) var replaces = 0

    struct Failure: Error {}

    init(_ text: String? = nil) {
        bytes = text.map { Data($0.utf8) }
    }

    func read() throws -> Data? {
        if failReads { throw Failure() }
        return bytes
    }

    func append(_ data: Data) throws {
        if let kept = tearNextAppend {
            tearNextAppend = nil
            bytes = (bytes ?? Data()) + data.prefix(kept)
            throw Failure()
        }
        if failAppends { throw Failure() }
        bytes = (bytes ?? Data()) + data
        appends += 1
    }

    func replace(with data: Data) throws {
        if failReplaces { throw Failure() }
        bytes = data
        replaces += 1
    }

    /// The text stored.
    var text: String {
        String(decoding: bytes ?? Data(), as: UTF8.self)
    }

    /// Its lines, the empty ones left out.
    var lines: [String] {
        text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    }
}
