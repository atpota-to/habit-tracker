// Lenses: typed, lenient views over a record's raw JSON (00 §3.2, 01 §4.3).
//
// The raw object is the only storage, and the typed properties are computed
// from it. So a key this app does not know, a value of an enum case it does
// not have, a value of the wrong kind (`"scale": "2"`), a key inside a
// nested object and an explicit `null` all survive any read, edit and write
// that does not set that very key. And the JS reads straight across:
//
//   { ...cur.value, ...fields }     merged(with:)
//   delete record.x / x: undefined  write(key, nil), remove(key)
//   record.x !== undefined          has(key)
//   x?.y ?? null                    an optional getter

/// A lexicon object: a struct holding one raw JSON object, with computed
/// properties over it.
///
/// A conforming struct declares `raw` and `init(raw:)` and nothing else
/// stored. A property is one line each way:
///
///     public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
///     public var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
///
/// `Hashable` is synthesized over `raw`. `Codable` is the pair below, in this
/// extension and not in each struct, on purpose: a struct with no pair of
/// its own would have `Codable` synthesized over its stored property, and
/// would encode as `{"raw":{…}}`. The pair here is found first, so no lens
/// writes one (00 §6.4 pitfall 34).
public protocol LexiconObject: JSONConvertible, Codable, Hashable, Sendable {
    /// The object as it was read, unknown keys included.
    var raw: JSONObject { get set }
    init(raw: JSONObject)
}

public extension LexiconObject {
    /// An object with no keys.
    init() {
        self.init(raw: [:])
    }

    /// nil unless `json` is an object.
    init?(json: JSONValue) {
        guard let object = json.objectValue else { return nil }
        self.init(raw: object)
    }

    var json: JSONValue {
        .object(raw)
    }

    /// Decodes the raw object itself.
    ///
    /// The object is asked for as one value, not through `JSONObject`'s own
    /// initializer: a `JSONDecoder` set to rewrite keys (`convertFromSnakeCase`)
    /// leaves the keys of a dictionary it is asked for alone, and rewrites
    /// those of one that takes a keyed container. A record's keys are never
    /// the coder's to change.
    init(from decoder: any Decoder) throws {
        self.init(raw: try decoder.singleValueContainer().decode(JSONObject.self))
    }

    /// Encodes the raw object itself, as one value, for the same reason.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(raw)
    }

    /// The value of `key` as a `T`, or nil when the key is missing or holds
    /// something that is not a `T`. A `null` is no `T`, except where `T` is
    /// `JSONValue` itself, which reads whatever is there.
    ///
    /// Named `read` and `write`, not `get` and `set`, so that an accessor's
    /// body reads unambiguously: `get { read("unit") }`.
    func read<T: JSONConvertible>(_ key: String, as type: T.Type = T.self) -> T? {
        raw[key].flatMap { T(json: $0) }
    }

    /// Sets `key`, or removes it when `value` is nil: the JS `undefined` and
    /// `delete`. It never writes a JSON `null`.
    mutating func write<T: JSONConvertible>(_ key: String, _ value: T?) {
        if let value {
            raw[key] = value.json
        } else {
            raw.removeValue(forKey: key)
        }
    }

    /// Whether the key is there at all, whatever it holds: JS
    /// `x.key !== undefined`. True for a `null`.
    func has(_ key: String) -> Bool {
        raw[key] != nil
    }

    mutating func remove(_ key: String) {
        raw.removeValue(forKey: key)
    }

    /// JS `{ ...raw, ...patch }`, with the keys the patch removes taken
    /// out. Shallow: a value of the patch replaces the old one whole, a
    /// nested object included.
    func merged(with patch: RecordPatch) -> Self {
        Self(raw: patch.applied(to: raw))
    }
}

/// A record lens with one collection of its own: every record but a
/// tracker, whose collection is its substrate's.
public protocol LexiconRecord: LexiconObject {
    static var collection: TrackerCollection { get }
}

public extension LexiconRecord {
    /// `$type` as the record holds it: its collection's NSID. Writers set
    /// it through `stampType()`.
    var lexType: String? {
        get { read("$type") }
        set { write("$type", newValue) }
    }

    /// Sets `$type` to the record's NSID. A writer calls it last, after
    /// every other change, as the JS stamps `$type` after its spread so
    /// that no patch can override it (01 §3.8).
    mutating func stampType() {
        raw["$type"] = .string(Self.collection.nsid)
    }
}
