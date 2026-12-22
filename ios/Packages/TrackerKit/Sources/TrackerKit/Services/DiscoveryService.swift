// Other people's public trackers (docs/ios/port/03-services.md §3.8;
// `src/services/discoveryService.js`). So far the row the AppView's discovery
// view gives, which Discover and a profile's tiles read; 03 adds the reads to
// this file.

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
