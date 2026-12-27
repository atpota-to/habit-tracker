// The session's caches behind two cards (docs/ios/port/13-screens-social-you.md
// §1.3): whom you follow on Bluesky, and who invited you, with what you
// answered.

import Foundation
import Observation

/// Your Bluesky follows, and which of them keep a public tracker here
/// (`useFriendsBluesky.js`): two reads a session, kept only when both answered.
@MainActor @Observable public final class BlueskySuggestionCache {
    /// `MAX_FOLLOWS`: Bluesky follows looked at.
    nonisolated static let maxFollows = 200
    /// `MAX_ASKED`: how many of them are asked about, the newest first.
    nonisolated static let maxAsked = 100

    public struct Read: Sendable {
        public var follows: [ActorSummary]
        public var trackersByDid: [String: [String]]

        public init(follows: [ActorSummary] = [], trackersByDid: [String: [String]] = [:]) {
            self.follows = follows
            self.trackersByDid = trackersByDid
        }
    }

    private var known: [String: Read] = [:]
    @ObservationIgnored private let reads = SharedReads<String, Read>()
    @ObservationIgnored private let friends: FriendsService

    init(_ friends: FriendsService) { self.friends = friends }

    public func read(of viewer: String) -> Read? { known[viewer] }

    /// - Parameter skipping: whom you follow here already, who need no asking.
    public func read(_ viewer: String, skipping: Set<String>) async -> Read {
        if let held = known[viewer] { return held }
        return await reads.value(for: viewer) { [self] in
            let (follows, answered) = await friends.loadBskyFollows(did: viewer, max: Self.maxFollows)
            let asked = follows.lazy.map(\.did).filter { $0 != viewer && !skipping.contains($0) }.prefix(Self.maxAsked)
            let names = await friends.loadPublicTrackerNames(Array(asked))
            let read = Read(follows: follows, trackersByDid: names.byDid.mapValues { $0.map(\.name) })
            if answered, names.answered { known[viewer] = read }
            return read
        }
    }
}

/// Who invited you and how you answered (`useReferralInvite.js`), by their
/// DID, so a step that goes and comes back shows the answer, never the
/// question again.
@MainActor @Observable public final class ReferralInviteCache {
    struct Answer: Sendable, Hashable {
        var answer: InviteAnswer
        var followed = false
        var offline = false
    }

    private var profiles: [String: BskyProfile] = [:]
    var answers: [String: Answer] = [:]
    @ObservationIgnored private let reads = SharedReads<String, Bool>()
    @ObservationIgnored private let bsky: BskyService

    init(_ bsky: BskyService) { self.bsky = bsky }

    public func profile(of did: String) -> BskyProfile? { profiles[did] }

    /// A miss isn't kept: it is asked again once the connection is back.
    public func readProfile(of did: String) async {
        guard profiles[did] == nil else { return }
        _ = await reads.value(for: did) { [self] in
            guard let found = await bsky.getProfiles([did])[did], !found.displayName.isEmpty || !found.handle.isEmpty else { return false }
            profiles[did] = found
            return true
        }
    }
}
