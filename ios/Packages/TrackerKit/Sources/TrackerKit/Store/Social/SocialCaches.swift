// What the social screens remember of other people for the session
// (docs/ios/port/13-screens-social-you.md §1.3, §20): the module caches of
// `useSupporters`, `useUserLevel`, `usePeopleActor`, `usePeopleStreak`,
// `useChallengeRecord`, `useGroupsChallenges`, `useChallengeBlocks`,
// `useUnliked`, `useFriendsBluesky`, `useReferralInvite`, `useChallengeNotes`,
// `useSpaceField`, `useFriendsFeed`'s edges and `useFriendsOccurrences`.
//
// They belong to the account that is signed in. `clear()` puts new ones in
// their place, so an answer still on its way lands in one nobody reads. Each is
// observable, which is what the web's version counters are for.

import Foundation
import Observation

@MainActor @Observable public final class SocialCaches {
    /// Up by one at each `clear()`: a model that asked before drops the answer.
    @ObservationIgnored public private(set) var generation = 0

    public private(set) var blockEdges: BlockEdgeCache
    /// Whether an owner follows you, for the cards' and threads' gates.
    public private(set) var edges: FollowEdgeCache
    public private(set) var supporters: SupporterCache
    public private(set) var userLevels: UserLevelReads
    public private(set) var handleToDid: HandleCache
    public private(set) var peopleStreaks: PeopleStreakCache
    public private(set) var occurrences: AuthorOccurrences
    public private(set) var remoteChallenges: RemoteChallenges
    public private(set) var groupChallenges: GroupChallenges
    public private(set) var unliked: UnlikedCache
    public private(set) var blueskySuggestions: BlueskySuggestionCache
    public private(set) var referralInvites: ReferralInviteCache
    public private(set) var challengeNotesKept: KeptNotes
    public private(set) var repliesKept: KeptReplies
    public private(set) var spaceFieldShare: SpaceFieldShare
    /// A moderator's queue and what they did since, in memory only (web D-61).
    public private(set) var moderator: ModeratorStore
    /// What the index said a moderator took down, kept ten minutes.
    public private(set) var moderated: ModeratedReads
    @ObservationIgnored public let reportDrafts: ReportDrafts

    @ObservationIgnored private let services: SocialServices
    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let timers: any StoreTimers

    public convenience init(services: SocialServices, kv: any KeyValueStore, clock: any StoreClock) {
        self.init(services: services, kv: kv, clock: clock, timers: SystemStoreTimers())
    }

    init(services: SocialServices, kv: any KeyValueStore, clock: any StoreClock, timers: any StoreTimers) {
        self.services = services
        self.kv = kv
        self.clock = clock
        self.timers = timers
        blockEdges = BlockEdgeCache(services.feed)
        edges = FollowEdgeCache(services.feed)
        supporters = SupporterCache(services, clock: clock)
        userLevels = UserLevelReads(services)
        handleToDid = HandleCache(services.identity)
        peopleStreaks = PeopleStreakCache(services.identity, clock: clock)
        occurrences = AuthorOccurrences(services.identity, clock: clock)
        let groups = GroupChallenges(services.spaces)
        groupChallenges = groups
        remoteChallenges = RemoteChallenges(services.identity, groups: groups, kv: kv)
        unliked = UnlikedCache()
        blueskySuggestions = BlueskySuggestionCache(services.friends)
        referralInvites = ReferralInviteCache(services.bsky)
        challengeNotesKept = KeptNotes(kv: kv)
        repliesKept = KeptReplies()
        spaceFieldShare = SpaceFieldShare(services.spaces, timers: timers)
        let moderated = ModeratedReads(service: services.moderation, clock: clock)
        self.moderated = moderated
        moderator = ModeratorStore(service: services.moderation, clock: clock) { [kv] in DeletionFlags(kv: kv).mayWrite($0) }
        reportDrafts = ReportDrafts(kv: kv)
    }

    /// The account changed or signed out. What is kept on the device by DID
    /// (the public challenges read, the notes posted) stays there for it, until
    /// it is signed out of here (`forget`).
    public func clear() {
        generation += 1
        remoteChallenges.close()
        let fresh = SocialCaches(services: services, kv: kv, clock: clock, timers: timers)
        blockEdges = fresh.blockEdges
        edges = fresh.edges
        supporters = fresh.supporters
        userLevels = fresh.userLevels
        handleToDid = fresh.handleToDid
        peopleStreaks = fresh.peopleStreaks
        occurrences = fresh.occurrences
        remoteChallenges = fresh.remoteChallenges
        groupChallenges = fresh.groupChallenges
        unliked = fresh.unliked
        blueskySuggestions = fresh.blueskySuggestions
        referralInvites = fresh.referralInvites
        challengeNotesKept = fresh.challengeNotesKept
        repliesKept = fresh.repliesKept
        spaceFieldShare = fresh.spaceFieldShare
        // An answer on its way to the queue left is for nobody now.
        moderator.reset()
        moderator = fresh.moderator
        moderated = fresh.moderated
        reportDrafts.removeAll()
        // The feed's own copy of people's levels goes with them.
        Task { [services] in await services.levelCache.removeAll() }
    }

    /// `did` was signed out of here, or taken off the list: what this device
    /// kept for it goes. A note it never sent is still in the outbox.
    public func forget(_ did: String) {
        remoteChallenges.forget(did)
        challengeNotesKept.forget(did)
    }
}

/// Reads under way, by what they ask for: whoever asks for the same thing
/// meanwhile waits for the one answer.
@MainActor final class SharedReads<Key: Hashable & Sendable, Value: Sendable> {
    private var reading: [Key: Task<Value, Never>] = [:]

    func isReading(_ key: Key) -> Bool { reading[key] != nil }

    /// `read` keeps what it learned before it returns, so nobody who waited
    /// finds the cache behind the answer.
    func value(for key: Key, _ read: @escaping @MainActor () async -> Value) async -> Value {
        if let task = reading[key] { return await task.value }
        let task = Task { @MainActor in
            let value = await read()
            reading[key] = nil
            return value
        }
        reading[key] = task
        return await task.value
    }
}
