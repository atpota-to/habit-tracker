// Services/BskyService.swift (owner 03; docs/ios/port/03-services.md §3.8;
// `src/services/bskyService.js`): public account lookups, for the people a
// search finds and the names and pictures beside a DID. Read from the hosts
// `HostSettings` names, never through the BFF.

import Foundation
import Synchronization

/// Someone on Bluesky, as a search or a follow list names them. Every field is
/// a string: "" where the AppView has none.
public struct ActorSummary: Sendable, Equatable, Codable {
    public var did: String
    public var handle: String
    public var displayName: String
    public var avatar: String

    public init(did: String, handle: String = "", displayName: String = "", avatar: String = "") {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
    }
}

/// An account's public profile, as `getProfiles` gives it. Every field is a
/// string: "" where the AppView has none.
public struct BskyProfile: Sendable, Equatable, Codable {
    public var did: String
    public var handle: String
    public var displayName: String
    public var avatar: String
    /// The bio.
    public var description: String

    public init(did: String, handle: String = "", displayName: String = "", avatar: String = "", description: String = "") {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
        self.description = description
    }
}

/// Profiles by DID, in the order the AppView gave them.
public struct OrderedProfiles: Sendable, Equatable {
    public private(set) var order: [String]
    public private(set) var byDid: [String: BskyProfile]

    /// The last of two profiles with one DID, in the first one's place.
    public init(_ profiles: [BskyProfile] = []) {
        order = []
        byDid = [:]
        for profile in profiles { insert(profile) }
    }

    public subscript(did: String) -> BskyProfile? { byDid[did] }

    mutating func insert(_ profile: BskyProfile) {
        if byDid.updateValue(profile, forKey: profile.did) == nil { order.append(profile.did) }
    }
}

/// Lookups that need no sign-in.
public struct BskyService: Sendable {
    /// The most accounts `getProfiles` takes in one call.
    static let profilesPerCall = 25
    /// How long the first host of a search has to answer before the next is
    /// asked, and how long it is left alone once it hasn't: someone is typing,
    /// and the next letter must not wait as long again.
    static let searchWait: TimeInterval = 2
    static let searchRest: TimeInterval = 60

    /// Since when each host of a search has been left alone.
    private final class Resting: Sendable {
        private let since = Mutex<[String: Date]>([:])

        func begin(_ host: String, at now: Date) { since.withLock { $0[host] = now } }

        func holds(_ host: String, at now: Date) -> Bool {
            // A clock set back leaves nobody alone for longer.
            since.withLock { $0[host] }.map { (0..<BskyService.searchRest).contains(now.timeIntervalSince($0)) } ?? false
        }
    }

    private let appView: PublicAppView
    private let now: @Sendable () -> Date
    private let resting = Resting()

    public init(appView: PublicAppView, now: @escaping @Sendable () -> Date = { Date() }) {
        self.appView = appView
        self.now = now
    }

    /// People whose handle or name starts with what has been typed. The hosts
    /// are asked in turn (`HostSettings.peopleSearchHosts`): Bluesky only where
    /// the index before it doesn't answer, or finds nobody, since it can lack
    /// an account Bluesky has. `[]` for blank text, which asks nobody, and for
    /// a search no host answered, which `onError` hears, so a picker can tell
    /// "nobody matches" from "the search didn't answer".
    public func searchActorsTypeahead(_ query: String?, limit: Int = 8, onError: ReadErrorHandler? = nil) async
        -> [ActorSummary] {
        let q = JSText.trim(query ?? "")
        if q.isEmpty { return [] }
        let hosts = appView.peopleSearchHosts
        var answered = false, failure: (any Error)?
        for host in hosts {
            let isLast = host == hosts.last
            if !isLast, resting.holds(host, at: now()) { continue }
            do {
                let people = try await search(q, limit, at: host, timeout: isLast ? nil : Self.searchWait)
                if !people.isEmpty { return people }
                answered = true
            } catch {
                failure = error
                // A search nobody waits for any more says nothing of the host.
                if Task.isCancelled { break }
                if !isLast { resting.begin(host, at: now()) }
            }
        }
        if !answered, let failure { onError?(failure) }
        return []
    }

    private func search(_ q: String, _ limit: Int, at host: String, timeout: TimeInterval?) async throws -> [ActorSummary] {
        let answer = try await appView.get("app.bsky.actor.searchActorsTypeahead",
                                           [("q", .string(q)), ("limit", .int(limit))], at: host, timeout: timeout)
        guard (200..<300).contains(answer.status) else {
            throw HTTPStatusError(status: answer.status, message: "HTTP \(answer.status)")
        }
        return try Self.list("actors", in: answer.json).compactMap(ActorSummary.init(actor:))
    }

    /// The profiles of `dids`, 25 to a call, one call after another. A call
    /// that fails is left out: a screen has the handle its own rows carry.
    public func getProfiles(_ dids: [String?]) async -> OrderedProfiles {
        var out = OrderedProfiles()
        for chunk in SocialRows.chunks(SocialRows.unique(dids), of: Self.profilesPerCall) {
            guard let answer = try? await appView.getProfiles(rawQuery: PublicAppView.actorsQuery(chunk)),
                  (200..<300).contains(answer.status),
                  let profiles = try? Self.list("profiles", in: answer.json) else { continue }
            for profile in profiles {
                guard let actor = ActorSummary(actor: profile) else { continue }
                out.insert(BskyProfile(did: actor.did, handle: actor.handle, displayName: actor.displayName,
                                       avatar: actor.avatar, description: SocialRows.text(profile, "description") ?? ""))
            }
        }
        return out
    }

    /// `(data?.[key] || [])` as objects. A body that isn't JSON (nil), and one
    /// holding something else there, throw: that is no answer, not nobody.
    static func list(_ key: String, in json: JSONValue?) throws -> [JSONObject] {
        guard let json else { throw unreadable("The answer isn't JSON") }
        guard let value = json.objectValue?[key], jsTruthy(value) else { return [] }
        guard let list = value.arrayValue else { throw unreadable("\(key) is not a list") }
        return list.compactMap(\.objectValue)
    }

    private static func unreadable(_ why: String) -> DecodingError {
        .dataCorrupted(.init(codingPath: [], debugDescription: why))
    }
}

extension ActorSummary {
    /// An actor as any `app.bsky.actor` view spells one; nil without a DID.
    init?(actor: JSONObject) {
        guard let did = SocialRows.text(actor, "did") else { return nil }
        self.init(did: did, handle: SocialRows.text(actor, "handle") ?? "",
                  displayName: SocialRows.text(actor, "displayName") ?? "", avatar: SocialRows.text(actor, "avatar") ?? "")
    }
}
