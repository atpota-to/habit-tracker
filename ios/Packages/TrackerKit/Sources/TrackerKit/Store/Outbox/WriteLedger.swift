// What this session knows of its own public writes (docs/ios/port/02-store.md
// §1.1, §2.26, §3.5, vectors §5.29, §5.30; D-26, D-27; C-118, C-119;
// `src/state/trackerStore.js#stampOps`, `#sinceFor`, `#tagStatus`,
// `#mayHaveLanded`, `#refusedPartOp`): the JS module's sets as one value the
// store owns, and the stamps it puts on the ops of an enqueue.
//
// A public entry or folder op carries `since`, the stamp of the oldest write
// it stands for that no pass has sent: its own, or the one of the op it
// replaces while that one is still only here. A part op carries `versions`
// tagged with the stamps of the writes it rode with. When a write is refused,
// the two say which private values rode with it and which must be kept.
//
// The store stamps, takes a pass's snapshot and decides a refusal each in one
// synchronous section on the main actor (C-118); nothing here suspends.

import Foundation

public struct WriteLedger: Sendable, Equatable {
    /// Op key → the id of the entry or folder op a pass last took for it: the
    /// pass sends what it read even if an edit replaces it meanwhile.
    public var sent: [String: String] = [:]
    /// Op key → the id of the entry or folder op whose request last left. A
    /// retried failure or a lost answer may have landed.
    public var tried: [String: String] = [:]
    /// The ids of the public entry and folder ops this session queued. One
    /// from before a relaunch may have been sent.
    public var queuedHere: Set<String> = []
    /// The ids of entry and folder ops whose request left and got no answer.
    public var ambiguous: Set<String> = []
    /// The tag keys of the writes this session saw land.
    public var landed: Set<String> = []
    /// The tag keys of the writes this session saw refused for good.
    public var refusedSince: Set<String> = []
    /// The last stamp given. Never reset, not even by signing out: stamps
    /// only ever grow.
    public private(set) var lastSince = 0

    public init() {}

    // MARK: Tags

    /// A write's name in `landed` and `refusedSince`: its op key and its stamp.
    public static func tagKey(_ parentKey: String, _ tag: Int) -> String {
        "\(parentKey)#\(tag)"
    }

    /// What became of the write of `parentKey` stamped `tag`. Tag 0 rode with
    /// nothing that can be refused.
    public func tagStatus(parentKey: String, tag: Int) -> TagStatus {
        if tag == 0 { return .known }
        let key = Self.tagKey(parentKey, tag)
        if landed.contains(key) { return .known }
        return refusedSince.contains(key) ? .refused : .unsure
    }

    /// Could the host have this op, whatever it answered? Yes when a request
    /// of it got no answer, and when this session didn't queue it.
    public func mayHaveLanded(_ op: OutboxOp) -> Bool {
        ambiguous.contains(op.id) || !queuedHere.contains(op.id)
    }

    /// The stamp of the oldest unsent write an op stands for.
    public static func sinceOf(_ op: OutboxOp) -> Int {
        op.since ?? op.ts
    }

    // MARK: Stamping

    /// A stamp of the op's own: its `ts`, made later than the last one given.
    public mutating func ownSince(_ op: OutboxOp) -> Int {
        lastSince = max(op.ts, lastSince + 1)
        return lastSince
    }

    /// The stamp for `op`, which replaces `prev` in the queue: `prev`'s while
    /// `prev` is this session's and no pass has taken it, else its own.
    public mutating func sinceFor(_ op: OutboxOp, prev: OutboxOp?) -> Int {
        guard let prev, prev.did == op.did, queuedHere.contains(prev.id), sent[op.key] != prev.id,
              tried[op.key] != prev.id else { return ownSince(op) }
        return Self.sinceOf(prev)
    }

    /// Does an op of this collection and space carry a stamp? A list with no
    /// such op needs no read of the queue.
    public static func isStamped(_ op: OutboxOp) -> Bool {
        partParent(op.collection) != nil || isPublicParent(op)
    }

    /// Stamps every op of one enqueue, in place. `queued` is what is queued
    /// now, by key; `starts` what each part item's writer said the host has,
    /// by op id. Ops later in the list that share a key carry the earlier
    /// one's. → the rkeys of the row parts stamped: the store takes them off
    /// its dropped parts in the same section.
    public mutating func stamp(_ list: inout [OutboxOp], queued: [String: OutboxOp],
                               starts: [String: PartStart] = [:]) -> Set<String> {
        // The web's stamps grow only within one page: after a relaunch with the
        // clock set back, a new write could be stamped before one queued last
        // time, and its refusal would take the older one's private values.
        if list.contains(where: Self.isPublicParent) {
            lastSince = queued.values.reduce(lastSince) { max($0, Self.lastStamp(of: $1)) }
        }
        var queued = queued
        var parents: [String: OutboxOp] = [:]
        for i in list.indices where Self.isPublicParent(list[i]) {
            list[i].since = sinceFor(list[i], prev: queued[list[i].key])
            queuedHere.insert(list[i].id)
            queued[list[i].key] = list[i]
            parents[list[i].key] = list[i]
        }
        var rows: Set<String> = []
        for i in list.indices {
            let op = list[i]
            guard let parent = Self.partParent(op.collection) else { continue }
            if parent == .entry { rows.insert(op.rkey) }
            let parentKey = OutboxOp.key(did: op.did, collection: parent.nsid, rkey: op.rkey)
            let older: [PartVersion] = if let prev = queued[op.key], prev.did == op.did {
                PartVersions.versionsOf(prev)
            } else {
                starts[op.id].map { [PartVersions.hostVersion($0)] } ?? []
            }
            let own = PartVersions.versionOf(tag: parents[parentKey].map(Self.sinceOf) ?? 0, type: op.type,
                                             record: op.record)
            list[i].versions = PartVersions.pruneVersions(older + [own]) { tagStatus(parentKey: parentKey, tag: $0) }
            queued[op.key] = list[i]
        }
        return rows
    }

    /// The latest stamp an op in the queue carries; 0 when it carries none.
    private static func lastStamp(of op: OutboxOp) -> Int {
        if isPublicParent(op) { return sinceOf(op) }
        return op.versions?.map(\.tag).max() ?? 0
    }

    // MARK: A refusal

    /// What becomes of the live part op `live` now that `op`, its entry or
    /// folder write, was refused for good. A write that may have landed keeps
    /// the versions riding with it.
    public func refusedPartOp(live: OutboxOp, refused op: OutboxOp, newId: String) -> RefusedPartOutcome {
        let versions = PartVersions.versionsOf(live)
        let status: (Int) -> TagStatus = { tagStatus(parentKey: op.key, tag: $0) }
        let since = Self.sinceOf(op) + (mayHaveLanded(op) ? 1 : 0)
        guard let target = PartVersions.partDecision(versions, since: since, status: status,
                                                     collection: live.collection) else { return .dropLive }
        let removed = versions.contains { $0.tag >= since || status($0.tag) == .refused }
        var next = live
        next.id = newId
        switch target {
        case .delete:
            if !removed, live.type == .delete { return .leave }
            next.type = .delete
            next.record = nil
        case .put(let record):
            if !removed, live.type == .put, PartVersions.sameRecord(record, live.record) { return .leave }
            next.type = .put
            next.record = record
        }
        next.versions = [PartVersions.versionOf(tag: 0, type: next.type, record: next.record)]
        return .replace(next)
    }

    /// Signing out, or another account: everything known goes but the last
    /// stamp.
    public mutating func resetForSignOut() {
        let last = lastSince
        self = WriteLedger()
        lastSince = last
    }

    // MARK: Collections

    /// `PARENT_OF_PART`: the collection a part's record belongs to.
    private static func partParent(_ collection: String) -> TrackerCollection? {
        switch TrackerCollection(nsid: collection) {
        case .entryPart?: .entry
        case .folderPart?: .folder
        default: nil
        }
    }

    /// An entry or a folder bound for the public repo.
    private static func isPublicParent(_ op: OutboxOp) -> Bool {
        guard op.space?.isEmpty ?? true else { return false }
        let collection = TrackerCollection(nsid: op.collection)
        return collection == .entry || collection == .folder
    }
}
