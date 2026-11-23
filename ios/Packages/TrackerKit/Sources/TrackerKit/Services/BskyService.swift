// services/bskyService.js (03 §2.8.5, §3.8): public Bluesky actor lookups.
//
// For now this file holds only `ActorSummary`, the value type 06's feed
// items and Bluesky suggestions take, with its reading of a Bluesky actor
// (unit 2w). K3.2 adds the rest: `BskyProfile`, `OrderedProfiles` and
// `BskyService`.

/// A Bluesky account as a search or a follow list gives it. `displayName`
/// and `avatar` (the avatar's address) are "" when the account has none.
///
/// As JSON it is the actor itself, under Bluesky's own keys, and reading is
/// lenient: see `init(row:)`.
public struct ActorSummary: Sendable, Equatable, Codable {
    public var did: String
    public var handle: String
    public var displayName: String
    public var avatar: String

    public init(did: String, handle: String, displayName: String = "", avatar: String = "") {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
    }

    /// An actor of `searchActorsTypeahead` or `getFollows`, as bskyService
    /// and friendsService map one: `handle || ''`, `displayName || ''`,
    /// `avatar || ''`. Nil for an actor with no `did`, which the follow
    /// list leaves out.
    ///
    /// A field that is not a string reads as missing.
    public init?(row: JSONObject) {
        guard let did = row["did"]?.stringValue, !did.isEmpty else { return nil }
        self.init(did: did, handle: row["handle"]?.stringValue ?? "", displayName: row["displayName"]?.stringValue ?? "",
                  avatar: row["avatar"]?.stringValue ?? "")
    }

    /// The four fields under their own names, an empty one kept as "".
    public var row: JSONObject {
        ["did": .string(did), "handle": .string(handle), "displayName": .string(displayName), "avatar": .string(avatar)]
    }

    /// Decodes the actor object itself, as one value, through `init(row:)`.
    ///
    /// - Throws: `DecodingError.dataCorrupted` for an actor with no `did`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let actor = Self(row: try container.decode(JSONObject.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "An actor has no did.")
        }
        self = actor
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(row)
    }
}
