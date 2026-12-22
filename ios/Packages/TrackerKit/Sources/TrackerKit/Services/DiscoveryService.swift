// Services/DiscoveryService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.9, §3.8; `src/services/discoveryService.js`): other people's public
// trackers, off the AppView's discovery view, for Discover and a profile's
// tiles.

import Foundation

/// One public tracker, as the discovery view gives it.
public struct DiscoveryRow: Sendable, Equatable, Codable {
    public var uri: String
    public var did: String
    public var handle: String?
    /// The tracker's substrate, as stored.
    public var kind: String?
    public var name: String?
    public var description: String?
    public var icon: String?
    public var unit: String?
    /// How many copies name this tracker as their source.
    public var saveCount: Int
    public var createdAt: String?
    /// The tracker's record, whole.
    public var record: JSONObject?

    public init(uri: String, did: String, handle: String? = nil, kind: String? = nil, name: String? = nil,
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

    private enum CodingKeys: String, CodingKey {
        case uri, did, handle, kind, name, description, icon, unit
        case saveCount = "save_count"
        case createdAt = "created_at"
        case record
    }
}

extension DiscoveryRow {
    /// The columns every read of the view asks for.
    static let view = PostgRESTQuery("trackerapp_tracker_discovery")
        .select("uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record")

    /// The view's row; nil for one that names no tracker.
    init?(row: JSONObject) {
        guard let uri = SocialRows.text(row, "uri") else { return nil }
        self.init(uri: uri, did: SocialRows.text(row, "did") ?? "", handle: SocialRows.text(row, "handle"),
                  kind: SocialRows.text(row, "kind"), name: SocialRows.text(row, "name"),
                  description: SocialRows.text(row, "description"), icon: SocialRows.text(row, "icon"),
                  unit: SocialRows.text(row, "unit"), saveCount: SocialRows.whole(row["save_count"]),
                  createdAt: SocialRows.text(row, "created_at"), record: row["record"]?.objectValue)
    }
}

/// How Discover orders its trackers.
public enum DiscoverySort: String, Sendable {
    /// The most copied first, then the newest.
    case popular
    /// The newest first.
    case recent
}

/// Reads of other people's public trackers. A read that fails throws its
/// `PostgRESTError`, so Discover can say it didn't load.
public struct DiscoveryService: Sendable {
    private let db: AppViewClient?

    public init(db: AppViewClient?) {
        self.db = db
    }

    /// Whether there is an AppView to ask.
    public var isConfigured: Bool { db != nil }

    /// Public trackers of one substrate, or `"all"`, with `search` anywhere in
    /// their names. `configured` is false, with nothing, when there is no
    /// AppView.
    public func loadDiscoverTrackers(kind: String = "all", search: String = "", sort: DiscoverySort = .popular,
                                     limit: Int = 60) async throws -> (configured: Bool, items: [DiscoveryRow]) {
        guard let db else { return (false, []) }
        var query = DiscoveryRow.view
        if !kind.isEmpty, kind != "all" { query = query.eq("kind", kind) }
        let term = JSText.trim(search)
        if !term.isEmpty { query = query.ilike("name", "%\(term)%") }
        if sort == .popular { query = query.order("save_count", ascending: false) }
        let answer = await db.execute(query.order("created_at", ascending: false).limit(limit))
        if let error = answer.error { throw error }
        return (true, answer.rows.compactMap(DiscoveryRow.init(row:)))
    }

    /// Who last made a copy of a tracker, newest first: rows of `did`,
    /// `handle` and `created_at`.
    public func loadTrackerSavers(_ uri: String?, limit: Int = 12) async throws -> [JSONObject] {
        guard let db, let uri, !uri.isEmpty else { return [] }
        let answer = await db.execute(PostgRESTQuery("trackerapp_tracker_records").select("did,handle,created_at")
            .eq("source_uri", uri).order("created_at", ascending: false).limit(limit))
        if let error = answer.error { throw error }
        return answer.rows
    }
}
