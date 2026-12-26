// Local writes against a load in flight (docs/ios/port/02-store.md §1.1,
// §2.6, vectors §5.4; `src/state/trackerStore.js#journalWrite`,
// `#journalFlushed`, `#journalForget`, `#beginLoad`, `#endLoad`,
// `#localWritesFor`).
//
// A load replaces the store's records with what the host returned, and its
// reads take a while: a record written here meanwhile could vanish until the
// next load, because the read of its collection may have left before the write
// arrived. So every op is journaled as it is queued, and when the reads land,
// every op still in the outbox and every journaled one that was still unsent
// at some point after the load began is laid back over them (`LocalOverlay`).
// `writeClock` ticks with each write sent, so an op sent at or before a load's
// mark was on the host before that load began, and its reads saw it.

import Foundation

/// A local write a load must keep: `queued` while it hasn't reached the host.
public struct LocalWrite: Sendable, Hashable {
    public var op: OutboxOp
    public var queued: Bool

    public init(op: OutboxOp, queued: Bool) {
        self.op = op
        self.queued = queued
    }
}

/// The local writes a load must keep, by op key, in the JS `Map`'s order (the
/// queue's, then the journal's): what breaks a tie between two ops of one
/// millisecond.
public struct LocalWrites: Sendable, Equatable {
    public private(set) var all: [LocalWrite] = []
    private var at: [String: Int] = [:]

    public init() {}

    /// Queued ops alone: what a painted snapshot is laid over with before any
    /// load (C-43).
    public init(queued ops: [OutboxOp]) {
        for op in ops { self[op.key] = LocalWrite(op: op, queued: true) }
    }

    public var isEmpty: Bool { all.isEmpty }

    public internal(set) subscript(key: String) -> LocalWrite? {
        get { at[key].map { all[$0] } }
        set {
            guard let newValue else {
                if let i = at.removeValue(forKey: key) {
                    all.remove(at: i)
                    at = at.mapValues { $0 > i ? $0 - 1 : $0 }
                }
                return
            }
            if let i = at[key] {
                all[i] = newValue
            } else {
                at[key] = all.count
                all.append(newValue)
            }
        }
    }
}

public struct LoadJournal: Sendable {
    /// A load in flight.
    public struct Token: Sendable, Hashable { fileprivate let id: Int }

    private struct Entry {
        var op: OutboxOp
        /// `writeClock` when it was sent; nil (the JS `Infinity`) while queued.
        var done: Int?
        /// Where its key stands in the journal: kept when a newer op takes it.
        var place: Int
    }

    /// Ticks on each journaled write sent while a load is in flight.
    public private(set) var writeClock = 0
    private var entries: [String: Entry] = [:]
    /// Loads in flight, each with the clock as it began.
    private var activeLoads: [Token: Int] = [:]
    private var lastToken = 0
    private var lastPlace = 0

    public init() {}

    // MARK: Writes

    /// The op is about to be queued: journaled first, so a load landing
    /// meanwhile still keeps it.
    public mutating func write(_ op: OutboxOp) {
        lastPlace += 1
        entries[op.key] = Entry(op: op, done: nil, place: entries[op.key]?.place ?? lastPlace)
    }

    /// The drain sent `op`, or (`dropped`) the host refused it for good. A
    /// refused write is never laid back over a load: the reload after the
    /// drain shows what the host kept. An op a newer one replaced is still
    /// queued, and stays.
    public mutating func flushed(_ op: OutboxOp, dropped: Bool = false) {
        guard entries[op.key]?.op.id == op.id else { return }
        if dropped || activeLoads.isEmpty {
            entries[op.key] = nil
        } else {
            writeClock += 1
            entries[op.key]?.done = writeClock
        }
    }

    /// An op that couldn't be queued will never be sent, so no load may keep
    /// laying it over what the host says.
    public mutating func forget(_ op: OutboxOp) {
        if entries[op.key]?.op.id == op.id { entries[op.key] = nil }
    }

    /// The newest op journaled for a record, sent or not.
    public func op(forKey key: String) -> OutboxOp? {
        entries[key]?.op
    }

    /// `op` went out as `record`, not as it was queued: an occurrence merged
    /// with the host's. A load that keeps it must lay that over.
    public mutating func rewrite(_ op: OutboxOp, record: JSONObject) {
        if entries[op.key]?.op.id == op.id { entries[op.key]?.op.record = record }
    }

    // MARK: Loads

    /// A load is in flight.
    public var isLoading: Bool { !activeLoads.isEmpty }

    public mutating func beginLoad() -> Token {
        lastToken += 1
        let token = Token(id: lastToken)
        activeLoads[token] = writeClock
        return token
    }

    /// Lets go of what every load still in flight has seen.
    public mutating func endLoad(_ token: Token) {
        activeLoads[token] = nil
        let floor = activeLoads.values.min() ?? writeClock
        entries = entries.filter { $0.value.done.map { $0 > floor } ?? true }
    }

    /// The writes the load of `token` must keep: every op queued now
    /// (`queued`, from any session), and every journaled one the load's reads
    /// may have missed, the newer of the two.
    public func localWrites(for token: Token, queued: [OutboxOp]) -> LocalWrites {
        let mark = activeLoads[token] ?? writeClock
        var out = LocalWrites(queued: queued)
        for (key, entry) in entries.sorted(by: { $0.value.place < $1.value.place }) {
            if let done = entry.done, done <= mark { continue }
            let current = out[key]
            if let current, entry.op.ts < current.op.ts { continue }
            out[key] = LocalWrite(op: entry.op, queued: current != nil || entry.done == nil)
        }
        return out
    }

    /// The keys journaled, in order, each with the clock when it was sent (nil
    /// while queued): for tests.
    var contents: [(key: String, done: Int?)] {
        entries.sorted { $0.value.place < $1.value.place }.map { ($0.key, $0.value.done) }
    }
}
