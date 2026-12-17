// The lens protocols (docs/ios/port/00-conventions.md §3.2; 01-model.md §4.3).
// A record value is stored as its raw JSON object and read through a lens: a
// struct holding `raw` with computed, typed properties over it. Keys the port
// doesn't know, unknown enum strings, mistyped values and explicit nulls all
// survive a read-modify-write that doesn't set that key.
//
// The `Codable` pass-through lives here, once, not in each lens: these
// implementations take precedence over synthesis, so a lens encodes as its
// raw object (`{"name":…}`, never `{"raw":{…}}`) and decodes real JSON.
//
// Lens property pattern (one line each; a required key gets the JS fallback):
//     public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
//     public var name: String  { get { read("name") ?? "" } set { write("name", newValue) } }
// Swift names equal JSON keys except `description → descriptionText`,
// `entry → entryConfig`, `$type → lexType`, `presetId → legacyPresetId`.
// Datetimes are `String?`, parsed on demand with `JSDate.parse`.

import Foundation

/// A typed, lenient view over one raw JSON object.
public protocol LexiconObject: JSONConvertible, Codable, Hashable, Sendable {
    /// The storage: the object exactly as read, unknown keys included.
    var raw: JSONObject { get set }
    init(raw: JSONObject)
}

public extension LexiconObject {
    /// An empty object (`{}`).
    init() { self.init(raw: [:]) }

    /// `.object` only.
    init?(json: JSONValue) {
        guard let o = json.objectValue else { return nil }
        self.init(raw: o)
    }

    var json: JSONValue { .object(raw) }

    /// The one `Codable` pass-through: decodes the JSON object as `raw`.
    init(from decoder: any Decoder) throws {
        self.init(raw: try JSONObject(from: decoder))
    }

    /// Encodes `raw` as the JSON object.
    func encode(to encoder: any Encoder) throws {
        try raw.encode(to: encoder)
    }

    /// The value at `key` as `T`; nil when absent or of another type. Named
    /// `read` (not `get`) so accessor bodies stay unambiguous.
    func read<T: JSONConvertible>(_ key: String, as _: T.Type = T.self) -> T? {
        raw[key].flatMap(T.init(json:))
    }

    /// Sets `key`; nil removes it (JS `undefined` / `delete`). Never writes
    /// JSON `null` (write `.null` through `raw` where the JS stores one).
    mutating func write<T: JSONConvertible>(_ key: String, _ value: T?) {
        if let value { raw[key] = value.json } else { raw.removeValue(forKey: key) }
    }

    /// JS `x.key !== undefined`: true for a key holding `null`.
    func has(_ key: String) -> Bool { raw[key] != nil }

    /// JS `delete x.key`.
    mutating func remove(_ key: String) { raw.removeValue(forKey: key) }

    /// JS `{ ...raw, ...patch }`: shallow; a set value replaces the key whole,
    /// a removal deletes it.
    func merged(with patch: RecordPatch) -> Self {
        Self(raw: patch.applied(to: raw))
    }
}

/// A record lens with a fixed collection (all but `TrackerValue`, whose
/// collection is its substrate's).
public protocol LexiconRecord: LexiconObject {
    static var collection: TrackerCollection { get }
}

public extension LexiconRecord {
    /// Writers call this last, after every other mutation (the JS stamps
    /// `$type` after the spread).
    mutating func stampType() { raw["$type"] = .string(Self.collection.nsid) }
}
