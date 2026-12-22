// The groups strip in Friends (docs/ios/port/13-screens-social-you.md §2.4;
// `src/hooks/useFriendsGroups.js`, `useHomeChallenges.js`): the challenges you
// can see, your private groups, and the one challenge it features.

import Foundation
import Observation

/// A group in Friends' strip.
public struct FriendsGroup: Sendable, Hashable, Identifiable {
    public var uri: String
    public var mine: Bool
    public var name: String
    /// nil for a group you don't own, whose host won't say, and until it does.
    public var members: Int?
    public var id: String { uri }

    public init(uri: String, mine: Bool, name: String, members: Int?) {
        self.uri = uri
        self.mine = mine
        self.name = name
        self.members = members
    }
}

@MainActor @Observable public final class FriendsGroupsModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private lazy var feature = FeaturedChallengeModel(cx) { [weak self] in self?.entries ?? [] }

    public init(_ cx: SocialContext) { self.cx = cx }

    private struct Challenges: Equatable { var did: String?, uris: [String] }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.map { Challenges(did: $0.cx.store.did, uris: $0.remote) } }) { [weak self] ask in
            guard let self, let ask else { return }
            for uri in ask.uris {
                Task { [caches = cx.caches] in await caches.remoteChallenges.readChallenge(uri, did: ask.did) }
            }
        }
        watch.follow({ [weak self] in self?.spaces ?? [] }) { [weak self] groups in
            guard let spaces = self?.cx.spaces else { return }
            for group in groups {
                if spaces.labelsBySpace[group.uri] == nil { Task { await spaces.loadLabel(group.uri) } }
                if group.mine, spaces.membersBySpace[group.uri] == nil { Task { await spaces.loadMembers(group.uri) } }
            }
        }
        feature.start()
    }

    public func stop() {
        watch.stop()
        feature.stop()
    }

    /// Those you joined in someone else's repo. A group's are its members' to
    /// read, which its page does.
    private var remote: [String] { ChallengeListModel.remote(cx.store).filter { !SpaceURI.isSpace($0) } }

    private var spaces: [SpaceStore.Group] { cx.spaces.supported ? cx.spaces.groups : [] }

    /// Running ones ending soonest, then those to come, then the ones that
    /// ended in the last week. One in someone else's repo is here once it has
    /// been read this session.
    public var entries: [ChallengeEntry] {
        let store = cx.store
        let remote = remote.compactMap { cx.caches.remoteChallenges.readThisSession($0, did: store.did) }
        return FriendsGroups.challengeEntries(challenges: store.challenges + remote, participations: store.participations, now: cx.clock.now(),
                                              cal: cx.clock.cal)
    }

    /// None where spaces don't work.
    public var groups: [FriendsGroup] {
        spaces.map { group in
            let name = (cx.spaces.labelsBySpace[group.uri] ?? nil) ?? ""
            return FriendsGroup(uri: group.uri, mine: group.mine, name: name.isEmpty ? "A private group" : name,
                                members: cx.spaces.membersBySpace[group.uri]?.count)
        }
    }

    /// nil until your own list is known.
    public var featured: ChallengeEntry? { feature.featured }
    public var own: OwnRecordsState { cx.store.ownRecords }
}
