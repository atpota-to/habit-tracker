// services/discoveryService.js (03 §2.8.9, §3.8): the AppView's discovery
// view, public trackers other people have made.
//
// For now this file holds only `DiscoveryRow`, the value type 06's profile
// tiles and Discover take, with its reading of a row of the view (unit 2w).
// K3.2 adds the rest: `DiscoverySort` and `DiscoveryService`.

/// A row of `trackerapp_tracker_discovery`, as `loadDiscoverTrackers` and
/// `feedService.loadPublicTrackers` return it: a public tracker, with the
/// whole record so it can be copied.
///
/// `kind` is the tracker's substrate. The view always has a `uri` and a
/// `did`; a row built without one holds "", which every reader treats as
/// none, as the JS's `!row.uri` does.
///
/// As JSON it is the row itself, under the view's own column names
/// (`save_count`, `created_at`), and reading is lenient: see `init(row:)`.
public struct DiscoveryRow: Sendable, Equatable, Codable {
    public var uri: String
    public var did: String
    public var handle: String?
    public var kind: String?
    public var name: String?
    public var description: String?
    public var icon: String?
    public var unit: String?
    /// How many records name this tracker as the one they were copied from.
    public var saveCount: Int
    public var createdAt: String?
    public var record: JSONObject?

    public init(uri: String = "", did: String = "", handle: String? = nil, kind: String? = nil, name: String? = nil,
                description: String? = nil, icon: String? = nil, unit: String? = nil, saveCount: Int = 0,
                createdAt: String? = nil, record: JSONObject? = nil) {
        self.uri = uri
        self.did = did
        self.handle = handle
        self.kind = kind
        self.name = name
        self.description = description
        self.icon = icon
        self.unit = unit
        self.saveCount = saveCount
        self.createdAt = createdAt
        self.record = record
    }

    /// A row as the AppView answers it. A column that is missing, `null`
    /// or not the kind of value its column holds is nil ("" for `uri` and
    /// `did`, 0 for `save_count`).
    public init(row: JSONObject) {
        self.init(
            uri: row["uri"]?.stringValue ?? "",
            did: row["did"]?.stringValue ?? "",
            handle: row["handle"]?.stringValue,
            kind: row["kind"]?.stringValue,
            name: row["name"]?.stringValue,
            description: row["description"]?.stringValue,
            icon: row["icon"]?.stringValue,
            unit: row["unit"]?.stringValue,
            saveCount: row["save_count"]?.intValue ?? 0,
            createdAt: row["created_at"]?.stringValue,
            record: row["record"]?.objectValue)
    }

    /// The row under the view's column names, a column that is nil left out.
    public var row: JSONObject {
        var out: JSONObject = ["uri": .string(uri), "did": .string(did), "save_count": .int(saveCount)]
        out["handle"] = handle.map(JSONValue.string)
        out["kind"] = kind.map(JSONValue.string)
        out["name"] = name.map(JSONValue.string)
        out["description"] = description.map(JSONValue.string)
        out["icon"] = icon.map(JSONValue.string)
        out["unit"] = unit.map(JSONValue.string)
        out["created_at"] = createdAt.map(JSONValue.string)
        out["record"] = record.map(JSONValue.object)
        return out
    }

    /// Decodes the row object itself, as one value: a decoder set to rewrite
    /// keys leaves the keys of a dictionary it is asked for alone.
    public init(from decoder: any Decoder) throws {
        self.init(row: try decoder.singleValueContainer().decode(JSONObject.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(row)
    }
}
