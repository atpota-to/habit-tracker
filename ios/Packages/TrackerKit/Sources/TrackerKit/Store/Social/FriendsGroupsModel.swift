// The groups strip in Friends (docs/ios/port/13-screens-social-you.md §2.4;
// `src/hooks/useFriendsGroups.js`, `useHomeChallenges.js`): the challenges you
// can see, your groups, and the one challenge it features.

import Foundation
import Observation

/// A group in Friends' strip: a private one, or an Atmosphere Group by the
/// space it keeps its trackers in.
public struct FriendsGroup: Sendable, Hashable, Identifiable {
    /// The space.
    public var uri: String
    public var mine: Bool
    public var name: String
    /// nil for a private group you don't own, whose host won't say, and until
    /// it is known.
    public var members: Int?
    /// The Atmosphere Group's DID; nil for a private group.
    public var did: String?
    /// The Atmosphere Group's picture (`AtGroupPictures`).
    public var avatarCid: String?
    /// What opens its page: a private group's space, an Atmosphere Group's
    /// handle or DID.
    public var ref: String
    public var id: String { uri }

    public init(uri: String, mine: Bool, name: String, members: Int?, did: String? = nil, avatarCid: String? = nil, ref: String? = nil) {
        self.uri = uri
        self.mine = mine
        self.name = name
        self.members = members
        self.did = did
        self.avatarCid = avatarCid
        self.ref = ref ?? uri
    }
}

@MainActor @Observable public final class FriendsGroupsModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private lazy var feature = FeaturedChallengeModel(cx) { [weak self] in self?.entries ?? [] }
    /// Less the ones a moderator hid, or whose maker isn't shown (web D-66).
    @ObservationIgnored private lazy var taken = TakenDownList(cx) { [weak self] in self?.remote ?? [] }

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
        // An Atmosphere Group's name and members are `AtGroupStore`'s to read.
        watch.follow({ [weak self] in self.map { me in me.spaces.filter { !me.cx.groups.isKnown($0.authority) } } ?? [] }) { [weak self] groups in
            guard let spaces = self?.cx.spaces else { return }
            for group in groups {
                if spaces.labelsBySpace[group.uri] == nil { Task { await spaces.loadLabel(group.uri) } }
                if group.mine, spaces.membersBySpace[group.uri] == nil { Task { await spaces.loadMembers(group.uri) } }
            }
        }
        watch.followMemberCounts(cx)
        feature.start()
        taken.start()
    }

    public func stop() {
        watch.stop()
        feature.stop()
        taken.stop()
    }

    /// Those you joined in someone else's repo. A group's are its members' to
    /// read, which its page does.
    private var remote: [String] { ChallengeListModel.remote(cx.store).filter { !SpaceURI.isSpace($0) } }

    private var spaces: [SpaceStore.Group] { cx.spaces.supported ? cx.spaces.groups : [] }

    /// Running ones ending soonest, then those to come, then the ones that
    /// ended in the last week. One in someone else's repo is here once it has
    /// been read this session.
    public var entries: [ChallengeEntry] {
        let store = cx.store, down = taken.down
        let remote = remote.filter { !down.contains($0) }.compactMap { cx.caches.remoteChallenges.readThisSession($0, did: store.did) }
        return FriendsGroups.challengeEntries(challenges: store.challenges + remote, participations: store.participations, now: cx.clock.now(),
                                              cal: cx.clock.cal)
    }

    /// None where spaces don't work. The web calls an Atmosphere Group "A
    /// private group" here (C-294).
    public var groups: [FriendsGroup] {
        spaces.map { group in
            let name = cx.spaces.groupName(group.uri, cx.groups)
            guard let did = cx.groups.group(ofSpace: group.uri) else {
                return FriendsGroup(uri: group.uri, mine: group.mine, name: name.isEmpty ? "A private group" : name,
                                    members: cx.spaces.membersBySpace[group.uri]?.count)
            }
            let entry = cx.groups.groups[did]
            return FriendsGroup(uri: group.uri, mine: group.mine, name: name.isEmpty ? AtGroupsList.nameless : name,
                                members: entry?.memberCount, did: did, avatarCid: entry?.profile?.avatarCid,
                                ref: entry?.handle ?? did)
        }
    }

    /// The one sentence about a space, when a group or its standings show; nil
    /// when none does. The web says the first of them of every group.
    public var spaceNote: String? {
        let groups = groups, theirOwn = Set(groups.filter { $0.did != nil }.map(\.uri)), spaces = entries.compactMap(\.space)
        if groups.contains(where: { $0.did == nil }) || spaces.contains(where: { !theirOwn.contains($0) }) {
            return "Private groups and their standings are in a private space."
        }
        return groups.isEmpty ? nil : AtGroupPage.note(member: true)
    }

    /// nil until your own list is known.
    public var featured: ChallengeEntry? { feature.featured }
    public var own: OwnRecordsState { cx.store.ownRecords }
}
