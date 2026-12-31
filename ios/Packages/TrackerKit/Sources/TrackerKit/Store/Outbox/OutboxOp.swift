// One pending write (docs/ios/port/02-store.md §2.3, §3.5; C-119, C-210;
// `src/state/outbox.js`, `src/state/trackerStore.js#enqueue`): a put or a
// delete of one record, waiting in the outbox for the host.
//
// The JSON is the web's op, key for key: `space` is written as null for the
// public repo, and `record`, `base`, `since`, `versions` and `origin` only
// when they are there, so an op without them reads and writes as the web's
// do. Reading is lenient where an older op is short of a field: no `id`
// reads as `""` (`Outbox.deleteIf` then goes by `ts`), no `ts` as 0.
//
// `ts`, `since` and a version's `tag` are `Int` where 02 writes `Int64`
// (00 C-2: epoch milliseconds are `Int`).

import Foundation

public struct OutboxOp: Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable { case put, delete }

    /// `OutboxOp.key(…)`: the op replaces any other under the same key, so
    /// the record's newest write is the one that goes.
    public var key: String
    /// Unique to the op, so the drain can tell the op it sent from a newer one
    /// that took its place. `""` on an op stored before ids existed.
    public var id: String
    public var did: String
    public var type: Kind
    public var collection: String
    public var rkey: String
    /// A put's record.
    public var record: JSONObject?
    /// The space it goes to; nil for the public repo.
    public var space: String?
    /// When it was queued, in epoch milliseconds: the drain's order.
    public var ts: Int
    /// A check-in occurrence's merge base: the record as this device last saw
    /// it on the host. The running clock's: the clocks this device knew of,
    /// and whether it only changes one (`enqueueTimer`). A Health pass's
    /// delete's: that it is of a copy, and of nothing else. Nothing else's.
    public var base: JSONObject?
    /// A public entry or folder op's: the stamp of the oldest write it stands
    /// for that no pass has sent (`WriteLedger`).
    public var since: Int?
    /// A private part op's: what the part was to be beside each public write
    /// it rode with, oldest first (`PartVersions`).
    public var versions: [PartVersion]?
    /// `"health"` on the Health pass's ops, else nil (C-210): what a Health
    /// tracker's re-check and purge act on. The one field the web has no
    /// counterpart for.
    public var origin: String?

    public init(key: String, id: String, did: String, type: Kind, collection: String, rkey: String,
                record: JSONObject? = nil, space: String? = nil, ts: Int, base: JSONObject? = nil, since: Int? = nil,
                versions: [PartVersion]? = nil, origin: String? = nil) {
        self.key = key
        self.id = id
        self.did = did
        self.type = type
        self.collection = collection
        self.rkey = rkey
        self.record = record
        self.space = space
        self.ts = ts
        self.base = base
        self.since = since
        self.versions = versions
        self.origin = origin
    }

    /// An op under the key its own fields make.
    public init(id: String, did: String, type: Kind, collection: String, rkey: String, record: JSONObject? = nil,
                space: String? = nil, ts: Int, base: JSONObject? = nil, origin: String? = nil) {
        self.init(key: OutboxOp.key(did: did, collection: collection, rkey: rkey, space: space), id: id, did: did,
                  type: type, collection: collection, rkey: rkey, record: record, space: space, ts: ts, base: base,
                  origin: origin)
    }

    /// `opKey`: one record's identity in the queue. The same collection and
    /// rkey in the public repo and in a space are two records.
    public static func key(did: String, collection: String, rkey: String, space: String? = nil) -> String {
        if let space, !space.isEmpty { return "\(did)::\(space)::\(collection)::\(rkey)" }
        return "\(did)::\(collection)::\(rkey)"
    }

    /// `opUri`: the record the op writes. nil when a space op can't name one.
    public var uri: String? {
        guard let space, !space.isEmpty else { return buildAtUri(did: did, collection: collection, rkey: rkey) }
        return SpaceURI.buildRecord(spaceUri: space, authorDid: did, collection: collection, rkey: rkey)
    }

    /// `origin` of what is copied from Apple Health.
    public static let healthOrigin = "health"

    /// A copy of a figure Apple Health had from before its tracker's copying
    /// began (docs/ios/port/26-health-history.md §5.4), or of a workout that
    /// reached this phone more than two days late: it goes between everything
    /// else, one at a time, and is no change of anybody's that waits. Its
    /// private part goes with it. A delete never is one: what someone wants
    /// gone doesn't wait.
    public var isPastCopy: Bool { isHealthCopy && record?["backfill"] == .bool(true) }

    /// An entry of what Apple Health says, as a pass or the job queued it. A
    /// copied session someone wrote a note on, a copy put back with Undo and a
    /// file's rows are `auto` too, and the person's own.
    var isHealthCopy: Bool { type == .put && origin == Self.healthOrigin && collection == TrackerCollection.entry.nsid }

    /// A copy that is always a new entry, never the next version of one: a past
    /// one, and any session or workout. Only a day's figure moves on.
    var isNewCopy: Bool {
        isPastCopy || isHealthCopy && record?["trackerKind"]?.stringValue != Substrate.number.rawValue
    }

    /// An entry's local day.
    var day: String? { record?["date"]?.stringValue }

    // MARK: JSON

    /// The op as the web stores it.
    public var json: JSONObject {
        var o: JSONObject = [
            "key": .string(key), "id": .string(id), "did": .string(did), "type": .string(type.rawValue),
            "collection": .string(collection), "rkey": .string(rkey), "space": space.map(JSONValue.string) ?? .null,
            "ts": .int(ts),
        ]
        o["record"] = record.map(JSONValue.object)
        o["base"] = base.map(JSONValue.object)
        o["since"] = since.map(JSONValue.int)
        o["versions"] = versions.map { .array($0.map { .object($0.json) }) }
        o["origin"] = origin.map(JSONValue.string)
        return o
    }

    /// Whether it writes to a space in the alpha's form, as an earlier build
    /// queued it: no host has that space any more.
    static func isForAnAlphaSpace(_ o: JSONObject) -> Bool {
        o["space"]?.stringValue.map { !$0.isEmpty && !SpaceURI.isSpace($0) } ?? false
    }

    /// nil when it isn't an op: no key, DID, collection or rkey, or neither a
    /// put nor a delete. Nor is one for a space in the alpha's form.
    public init?(json o: JSONObject) {
        guard let key = o["key"]?.stringValue, let did = o["did"]?.stringValue,
              let collection = o["collection"]?.stringValue, let rkey = o["rkey"]?.stringValue,
              let type = o["type"]?.stringValue.flatMap(Kind.init(rawValue:)), !Self.isForAnAlphaSpace(o) else { return nil }
        self.init(key: key, id: o["id"]?.stringValue ?? "", did: did, type: type, collection: collection, rkey: rkey,
                  record: o["record"]?.objectValue, space: o["space"]?.stringValue, ts: o["ts"]?.intValue ?? 0,
                  base: o["base"]?.objectValue, since: o["since"]?.intValue,
                  versions: o["versions"]?.arrayValue?.compactMap { $0.objectValue.flatMap(PartVersion.init(json:)) },
                  origin: o["origin"]?.stringValue)
    }

    public init(from decoder: any Decoder) throws {
        guard let op = OutboxOp(json: try JSONObject(from: decoder)) else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath,
                                                                    debugDescription: "Not an outbox op"))
        }
        self = op
    }

    public func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }
}
