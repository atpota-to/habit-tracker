// services/discoveryService.js (03 §2.8.9, §3.8): the AppView's discovery
// view, public trackers other people have made, each with how many times
// it was copied (`save_count`, the records that name it as their source).
//
// `DiscoveryRow` came first (unit 2w): the value type 06's profile tiles
// and Discover take, with its reading of a row of the view. Unit 3f added
// `DiscoverySort` and `DiscoveryService`.
//
// Unlike every other social read, these two throw a read that failed (the
// answer's `PostgRESTError`), as the JS does: Discover says it couldn't
// load from the throw. With no AppView (`db` nil, `supabase === null`)
// they answer their dark value without a request.
//
// Where the JS hands on an answer no caller can read (rows that are no
// list), the port throws `URLError(.badServerResponse)`, so Discover says
// it couldn't load where the web's screen would fail on it.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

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

/// The order Discover lists trackers in: the most copied first (newest
/// first among equals), or the newest first.
public enum DiscoverySort: String, Sendable {
    case popular, recent
}

public struct DiscoveryService: Sendable {
    /// `DISCOVERY_VIEW`: public, unarchived trackers with `save_count`.
    static let discoveryView = "trackerapp_tracker_discovery"
    /// `TRACKER_TABLE`.
    static let trackerTable = "trackerapp_tracker_records"
    /// The columns Discover reads: the row, with the whole record so it can
    /// be copied.
    static let columns = "uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record"

    private let db: AppViewClient?

    /// `db` nil is the dark AppView.
    public init(db: AppViewClient?) {
        self.db = db
    }

    /// `isDiscoveryConfigured()`: whether there is an AppView to read
    /// (`!!supabase`).
    public var isConfigured: Bool { db != nil }

    /// discoveryService.js#loadDiscoverTrackers: public trackers other
    /// people have made, at most `limit`.
    ///
    /// `(false, [])` with no request for no AppView. Otherwise one read of
    /// the discovery view: `kind=eq.<kind>` unless `kind` is "" or `all`
    /// (it is a substrate: `number`, `list`, ...), `name=ilike.%<search>%`
    /// when `search` trimmed of JS whitespace is not empty (nothing in it
    /// is escaped: `%` and `*` match anything), then `order=created_at.desc`
    /// for `.recent`, else `order=save_count.desc,created_at.desc`, and
    /// `limit`. Each row of the answer is an item, in order: a row that is
    /// no object is an empty `DiscoveryRow` (no `uri`, which every reader
    /// passes over), so the count is the JS's and Discover can tell a full
    /// page.
    ///
    /// - Throws: the read's `PostgRESTError` when it failed, and
    ///   `URLError(.badServerResponse)` for an answer that is truthy and no
    ///   list.
    public func loadDiscoverTrackers(kind: String = "all", search: String = "", sort: DiscoverySort = .popular,
                                     limit: Int = 60) async throws -> (configured: Bool, items: [DiscoveryRow]) {
        guard let db else { return (false, []) }
        var query = PostgRESTQuery(Self.discoveryView).select(Self.columns)
        if !kind.isEmpty, !JSText.utf8Equal(kind, "all") { query = query.eq("kind", kind) }
        let term = JSText.trim(search)
        if !term.isEmpty { query = query.ilike("name", "%" + term + "%") }
        switch sort {
        case .recent: query = query.order("created_at", ascending: false)
        case .popular: query = query.order("save_count", ascending: false).order("created_at", ascending: false)
        }
        let response = await db.execute(query.limit(limit))
        if let error = response.error { throw error }
        return (true, try Self.rows(response.data).map { $0.objectValue.map(DiscoveryRow.init(row:)) ?? DiscoveryRow() })
    }

    /// discoveryService.js#loadTrackerSavers: the latest people who copied
    /// the tracker at `uri`, newest first, at most `limit`, each row's
    /// `did`, `handle` and `created_at` as the AppView sent them.
    ///
    /// `[]` with no request for no AppView or no `uri`. A row that is no
    /// object is left out (nothing calls this yet; the JS keeps it).
    ///
    /// - Throws: as `loadDiscoverTrackers`.
    public func loadTrackerSavers(_ uri: String?, limit: Int = 12) async throws -> [JSONObject] {
        guard let db, let uri, !uri.isEmpty else { return [] }
        let query = PostgRESTQuery(Self.trackerTable).select("did,handle,created_at").eq("source_uri", uri)
            .order("created_at", ascending: false).limit(limit)
        let response = await db.execute(query)
        if let error = response.error { throw error }
        return try Self.rows(response.data).compactMap(\.objectValue)
    }

    /// `data || []`: the rows of an answer that is a list, none for one
    /// that is falsy (no body, JSON's `null`).
    ///
    /// - Throws: `URLError(.badServerResponse)` for anything else truthy,
    ///   which the JS hands on and its callers cannot read.
    static func rows(_ data: JSONValue?) throws -> [JSONValue] {
        guard jsTruthy(data), let data else { return [] }
        guard let rows = data.arrayValue else { throw URLError(.badServerResponse) }
        return rows
    }
}
