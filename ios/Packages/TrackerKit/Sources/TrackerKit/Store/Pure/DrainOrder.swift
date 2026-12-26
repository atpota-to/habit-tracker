// The order a pass sends its ops in (docs/ios/port/02-store.md §2.4, vectors
// §5.27; D-26, D-27; `src/state/trackerStore.js#partFollows`, `#drainOrder`):
// the outbox's, except that a private part never goes ahead of the public
// write it follows, whatever queued it and however old its op is. The drain
// stops at a failure it will retry, so a part is never sent while the write it
// follows is unsent.

import Foundation

public enum DrainOrder {
    /// The keys of the ops a part op follows: a row's part its entry and, for
    /// a put, the tracker it names in the same repo; an area's part its
    /// folder. Empty for any other op.
    public static func partFollows(_ op: OutboxOp) -> [String] {
        func key(_ collection: String, _ rkey: String) -> String {
            OutboxOp.key(did: op.did, collection: collection, rkey: rkey)
        }
        switch TrackerCollection(nsid: op.collection) {
        case .folderPart?: return [key(TrackerCollection.folder.nsid, op.rkey)]
        case .entryPart?:
            var keys = [key(TrackerCollection.entry.nsid, op.rkey)]
            if op.type == .put, let t = publicRecord(op.record?["tracker"]?.stringValue),
               JSText.utf8Equal(t.did, op.did), Substrate(collection: t.collection) != nil {
                keys.append(key(t.collection, t.rkey))
            }
            return keys
        default: return []
        }
    }

    /// `ops` with each part held back until the last op it follows, and right
    /// after it; parts waiting on one op keep their order, and everything else
    /// its place.
    public static func order(_ ops: [OutboxOp]) -> [OutboxOp] {
        let at = Dictionary(ops.enumerated().map { ($1.key, $0) }, uniquingKeysWith: { _, last in last })
        var waiting: [Int: [OutboxOp]] = [:]
        var out: [OutboxOp] = []
        out.reserveCapacity(ops.count)
        for (i, op) in ops.enumerated() {
            if let last = partFollows(op).compactMap({ at[$0] }).max(), last > i {
                waiting[last, default: []].append(op)
                continue
            }
            out.append(op)
            if let held = waiting[i] { out += held }
        }
        return out
    }

    /// What a pass sends, and the past copies of Apple Health's it leaves for
    /// the job that sends them one at a time (26-health-history.md §5.4). A
    /// copy's private part goes with it; every other op is `now`, in the order
    /// it was in, as the copies are in theirs.
    public static func split(_ ops: [OutboxOp]) -> (now: [OutboxOp], past: [OutboxOp]) {
        var copies: [String: OutboxOp] = [:]
        for op in ops where op.isPastCopy { copies[op.key] = op }
        guard !copies.isEmpty else { return (ops, []) }
        func isPast(_ op: OutboxOp) -> Bool {
            if op.isPastCopy { return true }
            guard op.collection == TrackerCollection.entryPart.nsid else { return false }
            return copies[OutboxOp.key(did: op.did, collection: TrackerCollection.entry.nsid, rkey: op.rkey)].map(op.isPart) == true
        }
        return (ops.filter { !isPast($0) }, ops.filter(isPast))
    }

    /// `/^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/`: a public record URI's three parts.
    private static func publicRecord(_ uri: String?) -> (did: String, collection: String, rkey: String)? {
        guard let uri, uri.utf8.starts(with: "at://".utf8) else { return nil }
        let parts = uri.utf8.dropFirst(5).split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
        guard parts.count == 3, !parts.contains(where: \.isEmpty) else { return nil }
        let text = parts.map { String(decoding: $0, as: UTF8.self) }
        return (text[0], text[1], text[2])
    }
}
