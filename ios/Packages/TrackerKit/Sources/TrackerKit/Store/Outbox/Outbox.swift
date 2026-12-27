// The durable offline write queue (docs/ios/port/02-store.md §2.3, §3.5,
// vectors §5.3; C-118, C-210; `src/state/outbox.js`): each op is one pending
// write to the host, and a newer op on a record replaces the older one, so ten
// quick taps are one write and the last one wins.
//
// The queue's truth is in memory on the main actor, changed in the order the
// calls were made, and written to its log before a call returns. An actor
// would not keep that order: two tasks' calls into one may arrive either way,
// and the older edit could win for good. One queue holds every account's ops,
// each naming its DID; what was never sent outlives signing out, and what was
// sent doesn't (C-103): the log holds private values in clear until it is
// written anew.
//
// A phone with no room left goes on queueing in memory (`isStored` false): a
// change that can still be sent isn't lost for want of a place to keep it, and
// one already sent doesn't hold up those behind it. What the log misses is
// written with the next line it takes.

import Foundation

@MainActor public final class Outbox {
    private var ops: [String: OutboxOp]
    /// How many of them are each account's: asked for after every write sent.
    private var counts: [String: Int]
    /// How many of those are past copies of Apple Health's and their parts.
    private var past: [String: Int] = [:]
    /// The accounts signed out of since this was made. One of their writes may
    /// still be on its way, and is gone from the log as soon as it lands.
    private var left: Set<String> = []
    /// The log couldn't be written anew when it had to be: the next change
    /// tries again.
    private var owesRewrite = false
    private let log: OutboxLog

    /// Reads what an earlier launch left. Throws when the log is there and
    /// can't be read (the phone not yet unlocked since it started): try again
    /// later, never go on without it.
    public init(log: OutboxLog) throws {
        self.log = log
        ops = try log.replay()
        counts = ops.values.reduce(into: [:]) { $0[$1.did, default: 0] += 1 }
        for op in ops.values where op.isPastCopy { past[op.did, default: 0] += pastOps(inRowOf: op) }
        log.compactIfNeeded(live: ops)
    }

    // MARK: Writing

    /// Whether the log has everything the queue does: false while the disk
    /// won't take it, when stopping the app would lose the newest changes.
    public var isStored: Bool { log.isStored }

    /// Nothing waits, whoever's it would be.
    var isEmpty: Bool { ops.isEmpty }

    /// Tries again to write what the log misses, over what it has if there is
    /// no room for more. → `isStored`.
    @discardableResult public func store() -> Bool { log.store(live: ops) }

    /// `countUnstored`: how many of an account's changes the log misses. They
    /// go when the app stops. A past copy isn't one: it is worked out again.
    public func unstored(for did: String) -> Int {
        isStored ? 0 : DrainOrder.split(log.unwritten.filter { $0.did == did && ops[$0.key]?.id == $0.id }).now.count
    }

    /// `addOp`: queues `op`, in place of any under its key. Throws, with
    /// nothing changed, when it can't be written as JSON.
    public func add(_ op: OutboxOp) throws {
        try log.append([.put(op)])
        keep(op)
        tidy()
    }

    /// `addOps`: queues every op of one enqueue as one: a crash keeps all of
    /// them or none. The last of two under one key stands.
    public func add(_ list: [OutboxOp]) throws {
        guard !list.isEmpty else { return }
        try log.append([.puts(list)])
        for op in list { keep(op) }
        tidy()
    }

    /// `deleteOp`: whatever is queued under `key`.
    public func delete(key: String) throws {
        guard let op = ops[key] else { return }
        try log.append([.del(key)])
        drop(key)
        tidy(after: [op])
    }

    /// `deleteOpIf`: only while the op under `key` is still `op`, the one the
    /// caller sent. A record edited again while its write was on its way has a
    /// newer op there, which stays. By id; two ops stored before ids existed
    /// go by `ts`.
    public func deleteIf(key: String, matching op: OutboxOp) throws {
        guard let live = ops[key] else { return }
        let same = live.id.isEmpty && op.id.isEmpty ? live.ts == op.ts : live.id == op.id
        if same { try delete(key: key) }
    }

    /// Takes out every op `isGone` says, as one write (one `{"del"}` line
    /// each): what a Health tracker's queue loses when its copying stops
    /// (C-210). The private parts go first, so a write cut short never leaves
    /// a part without the entry it was queued with.
    @discardableResult
    public func removeQueued(where isGone: (OutboxOp) throws -> Bool) throws -> [OutboxOp] {
        let gone = Self.ordered(try ops.values.filter(isGone))
        guard !gone.isEmpty else { return [] }
        let isPart: (OutboxOp) -> Bool = { TrackerCollection(nsid: $0.collection)?.isSpaceOnly == true }
        try log.append((gone.filter(isPart) + gone.filter { !isPart($0) }).map { .del($0.key) })
        for op in gone { drop(op.key) }
        tidy(after: gone)
        return gone
    }

    /// Writes the log anew when it has grown long, or at once when it holds
    /// what an account that left has sent.
    private func tidy(after gone: [OutboxOp] = []) {
        if owesRewrite || gone.contains(where: { left.contains($0.did) }) {
            owesRewrite = !log.compact(live: ops)
        } else {
            log.compactIfNeeded(live: ops)
        }
    }

    // MARK: An account leaving

    /// `did` was signed out of here, or taken off the list: nothing it has sent
    /// stays in the log. Its queued writes do, for when it signs in here again.
    ///
    /// - Returns: whether the log was written anew. False on a disk that takes
    ///   nothing: what was sent is still in it, and the next change tries again.
    @discardableResult public func forgetSent(of did: String) -> Bool {
        left.insert(did)
        owesRewrite = !log.compact(live: ops)
        return !owesRewrite
    }

    /// `did` is bound: its log is written anew only when it has grown long.
    public func isBack(_ did: String) {
        left.remove(did)
    }

    private func keep(_ op: OutboxOp) {
        drop(op.key)
        let before = pastOps(inRowOf: op)
        ops[op.key] = op
        counts[op.did, default: 0] += 1
        past[op.did, default: 0] += pastOps(inRowOf: op) - before
    }

    private func drop(_ key: String) {
        guard let op = ops[key] else { return }
        let before = pastOps(inRowOf: op)
        ops[key] = nil
        counts[op.did, default: 0] -= 1
        past[op.did, default: 0] += pastOps(inRowOf: op) - before
    }

    /// How many ops of the row `op` writes, an entry or its part, are a past
    /// copy: none, the entry alone, or both.
    private func pastOps(inRowOf op: OutboxOp) -> Int {
        let entry: OutboxOp?
        switch op.collection {
        case TrackerCollection.entry.nsid: entry = ops[op.key]
        case TrackerCollection.entryPart.nsid:
            entry = ops[OutboxOp.key(did: op.did, collection: TrackerCollection.entry.nsid, rkey: op.rkey)]
        default: return 0
        }
        guard let entry, entry.isPastCopy else { return 0 }
        let part = ops[OutboxOp.key(did: op.did, collection: TrackerCollection.entryPart.nsid, rkey: op.rkey,
                                    space: PartBackstop.personalSpace(of: op.did))]
        return part?.isPart(of: entry) == true ? 2 : 1
    }

    // MARK: Reading

    /// `getOps`: one account's ops, oldest first; two of the same millisecond
    /// by key.
    public func ops(for did: String) -> [OutboxOp] {
        Self.ordered(ops.values.filter { $0.did == did })
    }

    /// `getOp`: the one op queued for a record.
    public func op(forKey key: String) -> OutboxOp? {
        ops[key]
    }

    /// `countOps`.
    public func count(for did: String) -> Int {
        counts[did] ?? 0
    }

    /// Those that are somebody's change: all but past copies of Apple Health's
    /// and their parts (`DrainOrder.split`).
    public func pending(for did: String) -> Int {
        count(for: did) - (past[did] ?? 0)
    }

    static func ordered(_ ops: some Sequence<OutboxOp>) -> [OutboxOp] {
        ops.sorted { a, b in
            a.ts != b.ts ? a.ts < b.ts : a.key.utf16.lexicographicallyPrecedes(b.key.utf16)
        }
    }
}
