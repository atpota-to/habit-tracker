// One queued PDS write (02 §2.3, §3.5): the op trackerStore.js `enqueue`
// stores in the outbox, and outbox.js#opKey.

/// A put or a delete of one record, waiting for the drain.
///
/// Ops coalesce by `key`: a newer op on the same record replaces the older
/// one whole (last write wins), its `ts` included, so a record edited again
/// moves to the back of the drain's order. `id` tells the op the drain
/// wrote from a newer one that replaced it while the write was in flight
/// (`Outbox.deleteIf`).
///
/// The JS holds an op as a plain object; `json` is that object, and the
/// outbox log stores it.
public struct OutboxOp: Sendable, Hashable, Codable {
    public enum Kind: String, Sendable, Hashable, Codable {
        case put, delete
    }

    /// `OutboxOp.key(did:collection:rkey:space:)` of the op's own fields.
    public var key: String
    /// A unique id (trackerStore.js `newOpId`). Every op the store queues
    /// has one; nil is an op from before ids existed, which the outbox
    /// matches on `ts` (02 §2.3).
    public var id: String?
    public var did: String
    public var type: Kind
    public var collection: String
    public var rkey: String
    /// The record a put writes; nil for a delete.
    public var record: JSONObject?
    /// The bare space URI, for a record in a permissioned repo; nil for the
    /// public repo.
    public var space: String?
    /// `Date.now()` when the op was made: milliseconds since 1970. The
    /// drain writes ops oldest first.
    public var ts: Int
    /// An occurrence put's merge base: the PDS copy this device built the
    /// record from (02 §2.19). Absent on every other op, and absent is not
    /// the same as present: the store asks whether an op has one.
    public var base: JSONObject?

    public init(key: String, id: String?, did: String, type: Kind, collection: String, rkey: String,
                record: JSONObject? = nil, space: String? = nil, ts: Int, base: JSONObject? = nil) {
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
    }

    /// trackerStore.js `enqueuePut`'s op: a put of `record`, keyed by its
    /// own fields.
    public static func put(did: String, collection: String, rkey: String, record: JSONObject, space: String? = nil,
                           ts: Int, id: String? = nil, base: JSONObject? = nil) -> OutboxOp {
        let space = space.flatMap { $0.isEmpty ? nil : $0 }
        return OutboxOp(key: key(did: did, collection: collection, rkey: rkey, space: space), id: id, did: did, type: .put,
                        collection: collection, rkey: rkey, record: record, space: space, ts: ts, base: base)
    }

    /// trackerStore.js `enqueueDelete`'s op, keyed by its own fields.
    public static func delete(did: String, collection: String, rkey: String, space: String? = nil, ts: Int,
                              id: String? = nil) -> OutboxOp {
        let space = space.flatMap { $0.isEmpty ? nil : $0 }
        return OutboxOp(key: key(did: did, collection: collection, rkey: rkey, space: space), id: id, did: did, type: .delete,
                        collection: collection, rkey: rkey, space: space, ts: ts)
    }

    /// outbox.js#opKey: `did::collection::rkey`, or
    /// `did::space::collection::rkey` for a record in a space. A record in
    /// the public repo and one under the same collection and key in a space
    /// are two records with two keys.
    ///
    /// As in the JS, an empty `space` is none (`space ? … : …`).
    public static func key(did: String, collection: String, rkey: String, space: String? = nil) -> String {
        if let space, !space.isEmpty { return "\(did)::\(space)::\(collection)::\(rkey)" }
        return "\(did)::\(collection)::\(rkey)"
    }
}

// MARK: - As JSON

public extension OutboxOp {
    /// The op as the JS holds it: `key`, `did`, `type`, `collection`,
    /// `rkey`, `ts` and `space` (null in the public repo, as the store
    /// writes it), and `id`, `record` and `base` when they are there.
    var json: JSONObject {
        var object: JSONObject = [
            "key": .string(key), "did": .string(did), "type": .string(type.rawValue), "collection": .string(collection),
            "rkey": .string(rkey), "space": space.map(JSONValue.string) ?? .null, "ts": .int(ts),
        ]
        if let id { object["id"] = .string(id) }
        if let record { object["record"] = .object(record) }
        if let base { object["base"] = .object(base) }
        return object
    }

    /// Reads what `json` writes. `id`, `record`, `space` and `base` may be
    /// missing or null; an empty `space` is none. `ts` is a whole number
    /// however it is written (`5`, `5.0`).
    ///
    /// - Throws: `DecodingError.dataCorrupted` when a key that must be there
    ///   is missing, or a value is of the wrong kind.
    init(json object: JSONObject) throws {
        func text(_ name: String) throws -> String {
            guard let value = object[name]?.stringValue else { throw Self.corrupt("`\(name)` is not a string.") }
            return value
        }
        func optional<T>(_ name: String, _ read: (JSONValue) -> T?) throws -> T? {
            guard let value = object[name], !value.isNull else { return nil }
            guard let read = read(value) else { throw Self.corrupt("`\(name)` is of the wrong kind.") }
            return read
        }
        guard let type = object["type"]?.stringValue.flatMap(Kind.init(rawValue:)) else {
            throw Self.corrupt("`type` is neither put nor delete.")
        }
        guard let ts = object["ts"]?.intValue else { throw Self.corrupt("`ts` is not a whole number.") }
        let space = try optional("space") { $0.stringValue }
        self.init(key: try text("key"), id: try optional("id") { $0.stringValue }, did: try text("did"), type: type,
                  collection: try text("collection"), rkey: try text("rkey"), record: try optional("record") { $0.objectValue },
                  space: space.flatMap { $0.isEmpty ? nil : $0 }, ts: ts, base: try optional("base") { $0.objectValue })
    }

    /// Writes `json`, as one value, so no key strategy of the encoder
    /// touches a key.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }

    /// Reads what `encode(to:)` writes, as `init(json:)` does.
    init(from decoder: any Decoder) throws {
        let object = try decoder.singleValueContainer().decode(JSONObject.self)
        do {
            try self.init(json: object)
        } catch let DecodingError.dataCorrupted(context) {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: context.debugDescription))
        }
    }

    private static func corrupt(_ why: String) -> DecodingError {
        DecodingError.dataCorrupted(DecodingError.Context(codingPath: [], debugDescription: "An outbox op: \(why)"))
    }
}

// MARK: - Keys as the outbox compares them

/// A key as IndexedDB tells keys apart: by code unit. A Swift `String`
/// would make two canonically equivalent spellings one key.
struct OutboxKey: Hashable, Sendable {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    static func == (a: OutboxKey, b: OutboxKey) -> Bool {
        a.text.utf8.elementsEqual(b.text.utf8)
    }

    func hash(into hasher: inout Hasher) {
        for byte in text.utf8 { hasher.combine(byte) }
    }

    /// IndexedDB's order of two string keys, the JS `<`: by UTF-16 code
    /// unit.
    static func precedes(_ a: String, _ b: String) -> Bool {
        a.utf16.lexicographicallyPrecedes(b.utf16)
    }
}
