// state/outbox.js (02 §1.17, §2.3, §3.5): the durable queue of PDS writes
// not yet made, for every account on the device.
//
// The web keeps it in IndexedDB, whose transactions run in the order they
// are asked for. That order is the coalescing contract: the op stored last
// under a key is the newest edit. Calls into an actor from separate tasks
// are not ordered, so the queue lives on the main actor, changes inside the
// call, and is on disk (`OutboxLog`) before the call returns.

/// The queued writes, by op key (`did::collection::rkey`, or
/// `did::space::collection::rkey` in a space).
///
/// Each change is written to the log first and made in memory only once
/// the log has it, so a change that throws leaves the outbox as it was, as
/// an aborted IndexedDB transaction does.
///
/// The queue is the device's, filtered by DID: an account's ops survive its
/// sign-out and drain the next time it signs in.
@MainActor public final class Outbox {
    private let log: OutboxLog
    private var ops: [OutboxKey: OutboxOp]

    /// Opens the outbox: replays the log into memory.
    ///
    /// - Throws: what the log's storage throws when it cannot be read. A log
    ///   that is not there yet is an empty outbox.
    public init(log: OutboxLog) throws {
        self.log = log
        ops = try log.replay()
    }

    /// outbox.js#addOp: queues `op`, replacing whatever was queued under its
    /// key, a delete by a put and a put by a delete included.
    public func add(_ op: OutboxOp) throws {
        try commit([.put(op)])
    }

    /// outbox.js#addOps: queues every op in one write to the log, the later
    /// of two under one key winning. None is nothing.
    public func add(_ ops: [OutboxOp]) throws {
        try commit(ops.map(OutboxLogLine.put))
    }

    /// outbox.js#deleteOp: takes whatever is queued under `key` out.
    public func delete(key: String) throws {
        guard ops[OutboxKey(key)] != nil else { return }
        try commit([.delete(key)])
    }

    /// outbox.js#deleteOpIf: takes the op under `key` out only when it is
    /// still `op`, the one the drain wrote. A newer op that replaced it
    /// while the write was in flight stays.
    ///
    /// "Still `op`": when either has an `id`, the ids are the same; when
    /// neither has (ops from before ids), the `ts` is.
    public func deleteIf(key: String, matching op: OutboxOp) throws {
        guard let current = ops[OutboxKey(key)], Self.same(current, op) else { return }
        try commit([.delete(key)])
    }

    /// outbox.js#getOps: the account's ops, oldest `ts` first; of two with
    /// one `ts`, the key first in IndexedDB's order (by code unit).
    public func ops(for did: String) -> [OutboxOp] {
        ops.values
            .filter { $0.did.utf8.elementsEqual(did.utf8) }
            .sorted { a, b in a.ts != b.ts ? a.ts < b.ts : OutboxKey.precedes(a.key, b.key) }
    }

    /// outbox.js#getOp: the op queued under `key`, if any.
    public func op(forKey key: String) -> OutboxOp? {
        ops[OutboxKey(key)]
    }

    /// outbox.js#countOps: how many ops the account has queued.
    public func count(for did: String) -> Int {
        ops.values.reduce(0) { $0 + ($1.did.utf8.elementsEqual(did.utf8) ? 1 : 0) }
    }

    /// `same = (op?.id != null || cur.id != null) ? cur.id === op?.id : cur.ts === op?.ts`.
    private static func same(_ current: OutboxOp, _ op: OutboxOp) -> Bool {
        guard current.id != nil || op.id != nil else { return current.ts == op.ts }
        guard let a = current.id, let b = op.id else { return false }
        return a.utf8.elementsEqual(b.utf8)
    }

    /// Writes `lines` to the log, then makes them in memory.
    private func commit(_ lines: [OutboxLogLine]) throws {
        guard !lines.isEmpty else { return }
        let live = {
            var next = self.ops
            Self.apply(lines, to: &next)
            return Array(next.values)
        }
        try log.write(lines, liveCount: count(after: lines), live: live, before: { Array(ops.values) })
        Self.apply(lines, to: &ops)
    }

    private static func apply(_ lines: [OutboxLogLine], to ops: inout [OutboxKey: OutboxOp]) {
        for line in lines {
            switch line {
            case .put(let op): ops[OutboxKey(op.key)] = op
            case .delete(let key): ops[OutboxKey(key)] = nil
            }
        }
    }

    /// How many ops the queue holds with `lines` made, without making them.
    private func count(after lines: [OutboxLogLine]) -> Int {
        var present: [OutboxKey: Bool] = [:]
        for line in lines {
            switch line {
            case .put(let op): present[OutboxKey(op.key)] = true
            case .delete(let key): present[OutboxKey(key)] = false
            }
        }
        var count = ops.count
        for (key, there) in present where there != (ops[key] != nil) {
            count += there ? 1 : -1
        }
        return count
    }
}
