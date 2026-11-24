// services/bskyService.js (03 §2.8.5, §2.7, §3.8): public Bluesky actor
// lookups, read from the public Bluesky AppView with no sign-in.
//
// `ActorSummary` came first (unit 2w): the value type 06's feed items and
// Bluesky suggestions take, with its reading of a Bluesky actor. Unit 3f
// added the rest: `BskyProfile`, `OrderedProfiles` and `BskyService`.
//
// Nothing here throws, as nothing in the JS does: no answer is an empty
// one. Where the JS throws a TypeError reading an answer (a list of actors
// that is no list, a `null` actor), the port reads it as the JS's catch
// does, and hands `URLError(.badServerResponse)` to an `onError`, as
// `TrackerService` and `ConnectionService` do.
//
// What a Swift value cannot hold, and so reads otherwise:
// - an actor whose `did` is missing, "" or not text: the search leaves it
//   out (the JS lists it, with `did: undefined` for a missing one), and
//   so does `getProfiles` for a profile whose `did` is missing or not
//   text (the JS keys it under that value, which no caller ever asks
//   for). Bluesky's lexicon requires a `did`.
// - a `handle`, `displayName`, `avatar` or `description` that is not
//   text reads as "", where the JS hands on a truthy one as it is.

import Foundation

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

/// A Bluesky profile as `getProfiles` reads one: the actor and their bio.
/// `description` is the Bluesky bio, which a profile with no custom record
/// of the app's own falls back to (`EffectiveProfile`). Each text is ""
/// when the account has none.
public struct BskyProfile: Sendable, Equatable, Codable {
    public var did: String
    public var handle: String
    public var displayName: String
    public var avatar: String
    public var description: String

    public init(did: String, handle: String, displayName: String = "", avatar: String = "", description: String = "") {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
        self.description = description
    }

    /// `{ did, handle, displayName: displayName || '', avatar: avatar || '',
    /// description: description || '' }` of a profile whose `did` is the
    /// text given. A field that is not text reads as "".
    init(did: String, row: JSONObject) {
        self.init(did: did, handle: row["handle"]?.stringValue ?? "", displayName: row["displayName"]?.stringValue ?? "",
                  avatar: row["avatar"]?.stringValue ?? "", description: row["description"]?.stringValue ?? "")
    }

    /// Decodes the profile object itself, as `getProfiles` reads one
    /// (`init(did:row:)`): Bluesky leaves `displayName`, `avatar` and
    /// `description` out for an account that has none, and each reads as
    /// "", as does one that is not text (00 §6.4 pitfall 5).
    ///
    /// - Throws: `DecodingError.dataCorrupted` for a profile whose `did` is
    ///   missing or not text.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let row = try container.decode(JSONObject.self)
        guard let did = row["did"]?.stringValue else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "A profile has no did.")
        }
        self.init(did: did, row: row)
    }
}

/// `getProfiles`' answer, the JS `Map` of DID to profile: the DIDs in the
/// order the answers listed them, and each one's profile. A DID listed
/// again keeps its first place and takes the later profile, as `Map#set`
/// does.
///
/// DIDs are told apart by their code units, as the `Map`'s keys are, not by
/// Swift's canonical equivalence (a `JSStringMap`); so there is no
/// `[String: BskyProfile]` here (03 §3.8 had `byDid`; Build corrections):
/// look a DID up with the subscript. Two are equal when they list the same
/// DIDs, by code unit, in the same order, with equal profiles.
public struct OrderedProfiles: Sendable, Equatable {
    private var map = JSStringMap<BskyProfile>()

    public init() {}

    /// The DIDs, in the order they were first set.
    public var order: [String] { map.keys }

    public subscript(did: String) -> BskyProfile? {
        map[did]
    }

    /// The profiles in `order`.
    public var profiles: [BskyProfile] { map.values }

    public var count: Int { map.count }
    public var isEmpty: Bool { map.count == 0 }

    /// `Map#set(did, profile)`.
    public mutating func set(_ profile: BskyProfile, for did: String) {
        map.set(did, profile)
    }

    public static func == (a: OrderedProfiles, b: OrderedProfiles) -> Bool {
        a.order.elementsEqual(b.order, by: JSText.utf8Equal) && a.profiles == b.profiles
    }
}

/// Reads of the public Bluesky AppView (`HostSettings.appViewURL()`, read
/// at every request), for the invite picker, the feed's names and
/// avatars, and profiles.
public struct BskyService: Sendable {
    /// `app.bsky.actor.getProfiles` takes at most 25 actors a call.
    static let profilesChunk = 25

    private let appView: PublicAppView

    public init(appView: PublicAppView) {
        self.appView = appView
    }

    /// bskyService.js#searchActorsTypeahead: the accounts matching what
    /// someone has typed, as the picker lists them.
    ///
    /// `query` is trimmed of JS whitespace; nothing is asked for an empty
    /// one, and `onError` is not called. Otherwise one GET of
    /// `app.bsky.actor.searchActorsTypeahead?q=&limit=`. Every failure
    /// answers `[]` and calls `onError` once with what went wrong:
    /// `HTTPStatusError(status, "HTTP <status>")` for an answer that is
    /// not 2xx, the transport's error when there was none,
    /// `JSONSyntaxError` for a body that is not JSON, and
    /// `URLError(.badServerResponse)` for one the JS cannot read (an
    /// `actors` that is no list, or holds a `null`). An answer with no
    /// `actors` is `[]` and no error.
    public func searchActorsTypeahead(_ query: String?, limit: Int = 8, onError: ReadErrorHandler? = nil) async -> [ActorSummary] {
        let q = JSText.trim(query ?? "")
        guard !q.isEmpty else { return [] }
        do {
            let answer = try await appView.get("app.bsky.actor.searchActorsTypeahead", [("q", .string(q)), ("limit", .int(limit))])
            guard let data = answer.json else {
                onError?(HTTPStatusError(status: answer.status, message: "HTTP \(answer.status)"))
                return []
            }
            return try Self.searchActors(data)
        } catch {
            onError?(error)
            return []
        }
    }

    /// `(data?.actors || []).map(...)`: the actors of a search's answer.
    ///
    /// - Throws: `URLError(.badServerResponse)` where the JS throws a
    ///   TypeError: `actors` truthy and no list (`.map` is no function),
    ///   or a `null` in it (`a.did`).
    static func searchActors(_ data: JSONValue) throws -> [ActorSummary] {
        let actors = data.objectValue?["actors"]
        guard jsTruthy(actors) else { return [] }
        guard let list = actors?.arrayValue else { throw URLError(.badServerResponse) }
        if list.contains(.null) { throw URLError(.badServerResponse) }
        return list.compactMap { $0.objectValue.flatMap(ActorSummary.init(row:)) }
    }

    /// bskyService.js#getProfiles: the profiles of `dids`, so a list can
    /// show real names and avatars without one request a row.
    ///
    /// The DIDs are taken once each (nil and "" left out, by code unit, in
    /// the order they first come) and asked for 25 at a time, one request
    /// after another (`getProfiles?actors=…&actors=…`). A request that
    /// fails, is not 2xx or answers what the JS cannot read is passed over
    /// and the next one still made; a `null` among a request's profiles
    /// ends that request's reading, keeping the profiles before it (the
    /// JS's `Map` already holds them when the TypeError comes). The
    /// AppView's address is read for each request, where the JS reads it
    /// once before the first; nothing changes it in between.
    public func getProfiles(_ dids: [String?]) async -> OrderedProfiles {
        var out = OrderedProfiles()
        let unique = jsUniqueTexts(dids)
        for start in stride(from: 0, to: unique.count, by: Self.profilesChunk) {
            let chunk = Array(unique[start..<min(start + Self.profilesChunk, unique.count)])
            guard let answer = try? await appView.getProfiles(rawQuery: PublicAppView.profilesQuery(actors: chunk)),
                  let data = answer.json
            else { continue }
            Self.readProfiles(data, into: &out)
        }
        return out
    }

    /// `for (const p of data?.profiles || []) out.set(p.did, …)`, up to
    /// where the JS throws. A `profiles` that is text is walked character
    /// by character, each one a profile with no `did`; an object, a number
    /// or `true` is not iterable, so the request adds nothing.
    static func readProfiles(_ data: JSONValue, into out: inout OrderedProfiles) {
        guard let list = data.objectValue?["profiles"]?.arrayValue else { return }
        for profile in list {
            if profile.isNull { return }
            guard let row = profile.objectValue, let did = row["did"]?.stringValue else { continue }
            out.set(BskyProfile(did: did, row: row), for: did)
        }
    }
}
