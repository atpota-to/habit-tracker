// trackerStore.js's journal (02 §1.1, §2.6): local writes against a load in
// flight.
//
// A load replaces the store's slices with what the PDS returned, and its
// reads take a while: a record written here in that window could vanish
// until the next load, because the read of its collection may have left
// before the write reached the PDS. So every op is journaled when it is
// queued, and when the reads land, every op still in the outbox plus every
// journaled op that was still unflushed at some point after the load began
// is laid back over the result (`LocalOverlay`). `writeClock` ticks on every
// flush made while a load runs, so an op flushed at or before a load's mark
// was on the PDS before the load began, and its reads saw it.

/// The journal: every op as it was queued, the loads in flight, and the
/// clock that orders the two. The store holds one and changes it on the
/// main actor; the JS names are kept (`journalWrite` is `write`, …).
public struct LoadJournal: Sendable {
    /// One journaled op.
    public struct Entry: Sendable, Hashable {
        public var op: OutboxOp
        /// `writeClock` when the drain wrote the op while a load ran; nil
        /// while it is queued (the JS `Infinity`).
        public var done: Int?

        public init(op: OutboxOp, done: Int?) {
            self.op = op
            self.done = done
        }
    }

    /// An op a load must keep: `queued` while it has not reached the PDS.
    public struct LocalWrite: Sendable, Hashable {
        public var op: OutboxOp
        public var queued: Bool

        public init(op: OutboxOp, queued: Bool) {
            self.op = op
            self.queued = queued
        }
    }

    /// `writeClock`: ticks once for each op the drain writes while a load
    /// is in flight.
    public private(set) var writeClock = 0
    /// `_loadToken`: the last token `beginLoad` gave.
    private var loadToken = 0
    /// `activeLoads`: each load in flight, by token, to `writeClock` at its
    /// start (its mark).
    private var activeLoads: [Int: Int] = [:]
    /// `journal`: by op key, in the order the keys were first journaled, as
    /// a JS `Map` keeps them (a key journaled again keeps its place).
    private var journal = OrderedOpMap<Entry>()

    public init() {}

    /// The journal's entries, in the JS `Map`'s order.
    public var entries: [Entry] {
        journal.values
    }

    /// `journal.get(key)`.
    public func entry(forKey key: String) -> Entry? {
        journal[key]
    }

    /// `activeLoads.size`: how many loads are in flight.
    public var loadsInFlight: Int {
        activeLoads.count
    }

    /// `journalWrite(op)`: `op` is queued. Called before the op is stored,
    /// so a load landing meanwhile keeps it.
    public mutating func write(_ op: OutboxOp) {
        journal.set(op.key, Entry(op: op, done: nil))
    }

    /// `journalFlushed(op, dropped)`: the drain wrote `op`, or (`dropped`)
    /// the server refused it for good.
    ///
    /// Nothing happens when a newer op replaced it under its key: that one
    /// is still queued. A refused op is forgotten even while a load runs:
    /// the reload after the drain shows what the PDS kept. A written one is
    /// stamped with the next `writeClock` while a load runs, and forgotten
    /// when none does.
    public mutating func flushed(_ op: OutboxOp, dropped: Bool = false) {
        guard let entry = journal[op.key], Self.sameID(entry.op.id, op.id) else { return }
        if dropped || activeLoads.isEmpty {
            journal.remove(op.key)
        } else {
            writeClock += 1
            let done = writeClock
            journal.update(op.key) { $0.done = done }
        }
    }

    /// `journalForget(op)`: `op` never reached the outbox, so it will never
    /// sync and no load may lay it over what the PDS says.
    public mutating func forget(_ op: OutboxOp) {
        guard let entry = journal[op.key], Self.sameID(entry.op.id, op.id) else { return }
        journal.remove(op.key)
    }

    /// `beginLoad()`: a load starts. Its token, for `localWrites` and
    /// `endLoad`.
    public mutating func beginLoad() -> Int {
        loadToken += 1
        activeLoads[loadToken] = writeClock
        return loadToken
    }

    /// `endLoad(token)`: a load is over. Every entry the loads still in
    /// flight have all seen (stamped at or before the lowest mark, or at or
    /// before `writeClock` when none is in flight) is forgotten; a queued
    /// one never is.
    public mutating func endLoad(_ token: Int) {
        activeLoads[token] = nil
        let floor = activeLoads.values.min() ?? writeClock
        for entry in journal.values {
            if let done = entry.done, done <= floor { journal.remove(entry.op.key) }
        }
    }

    /// `localWritesFor(token, queuedOps)`: the local writes the load
    /// `token` must keep, in the JS `Map`'s order: first each queued op
    /// (`queued`, the outbox's `ops(for:)`), then each journaled op not yet
    /// on the PDS when the load began, where it is not older than the queued
    /// op under its key. Such an op is `queued` when it is still queued or
    /// replaces one that is.
    ///
    /// Synchronous, with the outbox read passed in, so the load can take it
    /// and lay it over with nothing in between.
    public func localWrites(for token: Int, queued: [OutboxOp]) -> [LocalWrite] {
        let mark = activeLoads[token] ?? writeClock
        var out = OrderedOpMap<LocalWrite>()
        for op in queued { out.set(op.key, LocalWrite(op: op, queued: true)) }
        for entry in journal.values {
            if let done = entry.done, done <= mark { continue }
            let current = out[entry.op.key]
            if current.map({ entry.op.ts >= $0.op.ts }) ?? true {
                out.set(entry.op.key, LocalWrite(op: entry.op, queued: current != nil || entry.done == nil))
            }
        }
        return out.values
    }

    /// `occurrenceFlushed`'s `j.op = { ...j.op, record }`: the journaled op
    /// under `key` now carries `record`, what the drain wrote after merging.
    public mutating func setRecord(_ record: JSONObject, forKey key: String) {
        journal.update(key) { $0.op.record = record }
    }

    /// What `resetTrackers` clears: the journal and the loads in flight.
    /// `writeClock` and the token count go on, as in the JS.
    public mutating func reset() {
        journal.removeAll()
        activeLoads.removeAll()
    }

    /// `j.op.id !== op.id`, negated: two ids the same by code unit, or both
    /// missing.
    private static func sameID(_ a: String?, _ b: String?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): a.utf8.elementsEqual(b.utf8)
        default: false
        }
    }
}

/// A JS `Map` keyed by op keys: the keys told apart by code unit, kept in
/// the order they were first set; a key set again keeps its place, and one
/// removed and set again goes to the end.
struct OrderedOpMap<Value> {
    private var slots: [(key: String, value: Value)?] = []
    private var index: [OutboxKey: Int] = [:]
    private var holes = 0

    subscript(key: String) -> Value? {
        index[OutboxKey(key)].flatMap { slots[$0]?.value }
    }

    /// The values, in order.
    var values: [Value] {
        slots.compactMap { $0?.value }
    }

    /// `map.set(key, value)`.
    mutating func set(_ key: String, _ value: Value) {
        if let at = index[OutboxKey(key)] {
            slots[at] = (key, value)
        } else {
            index[OutboxKey(key)] = slots.count
            slots.append((key, value))
        }
    }

    /// Changes the value under `key` in place; nothing when there is none.
    mutating func update(_ key: String, _ change: (inout Value) -> Void) {
        guard let at = index[OutboxKey(key)], var slot = slots[at] else { return }
        change(&slot.value)
        slots[at] = slot
    }

    /// `map.delete(key)`.
    mutating func remove(_ key: String) {
        guard let at = index.removeValue(forKey: OutboxKey(key)) else { return }
        slots[at] = nil
        holes += 1
        if holes > 32, holes * 2 > slots.count { closeHoles() }
    }

    mutating func removeAll() {
        slots.removeAll()
        index.removeAll()
        holes = 0
    }

    private mutating func closeHoles() {
        slots = slots.filter { $0 != nil }
        index.removeAll(keepingCapacity: true)
        for (at, slot) in slots.enumerated() {
            if let slot { index[OutboxKey(slot.key)] = at }
        }
        holes = 0
    }
}

extension OrderedOpMap: Sendable where Value: Sendable {}
