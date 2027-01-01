// What the social models read and write through (docs/ios/port/
// 13-screens-social-you.md §1.3, §20). The app builds one `SocialContext` over
// its stores and services and hands it to each screen's model.

import Foundation
import Synchronization

/// The services of other people's things, for the social caches and models.
/// Nothing in them belongs to an account but the groups' pictures, kept by
/// whose reading they were and cleared as that one leaves; a group is read
/// `spaces.of` the one in it.
public struct SocialServices: Sendable {
    public let feed: FeedService
    public let levels: LevelingService
    /// The one the feed keeps its cards' levels in.
    public let levelCache: UserLevelCache
    public let challenges: ChallengeService
    public let discovery: DiscoveryService
    public let friends: FriendsService
    public let bsky: BskyService
    public let referrals: ReferralService
    public let supporters: SupporterService
    /// What a moderator took down, and a moderator's own queue (web D-64).
    public let moderation: ModerationService
    public let spaces: SpaceService
    public let identity: IdentityResolver
    public let images: ImageService
    /// The groups' pictures, each read as the account that asks (C-293).
    public let groupPictures: AtGroupPictures
    /// The calls of an account signed in here, as that one (00 C-128).
    public let agent: @Sendable (_ did: String) -> any RepoAgent

    public init(feed: FeedService, levels: LevelingService, levelCache: UserLevelCache, challenges: ChallengeService,
                discovery: DiscoveryService, friends: FriendsService, bsky: BskyService, referrals: ReferralService,
                supporters: SupporterService, moderation: ModerationService, spaces: SpaceService, identity: IdentityResolver,
                images: ImageService, groupPictures: AtGroupPictures, agent: @escaping @Sendable (_ did: String) -> any RepoAgent) {
        self.feed = feed
        self.levels = levels
        self.levelCache = levelCache
        self.challenges = challenges
        self.discovery = discovery
        self.friends = friends
        self.bsky = bsky
        self.referrals = referrals
        self.supporters = supporters
        self.moderation = moderation
        self.spaces = spaces
        self.identity = identity
        self.images = images
        self.groupPictures = groupPictures
        self.agent = agent
    }
}

/// Everything a social model needs, built once.
@MainActor public struct SocialContext {
    public let store: TrackerStore
    public let spaces: SpaceStore
    public let groups: AtGroupStore
    public let sync: SyncStatus
    public let toasts: ToastCenter
    public let appView: AppViewTrust
    public let caches: SocialCaches
    public let services: SocialServices
    /// The signed-in account's own profile as its session has it: the handle,
    /// and what Bluesky says of it.
    public let me: @MainActor () -> ProfileSessionLite?
    public let clock: any StoreClock
    let timers: any StoreTimers

    public init(store: TrackerStore, spaces: SpaceStore, groups: AtGroupStore, sync: SyncStatus, toasts: ToastCenter, appView: AppViewTrust,
                caches: SocialCaches, services: SocialServices, clock: any StoreClock,
                me: @escaping @MainActor () -> ProfileSessionLite?) {
        self.init(store: store, spaces: spaces, groups: groups, sync: sync, toasts: toasts, appView: appView, caches: caches,
                  services: services, clock: clock, me: me, timers: SystemStoreTimers())
    }

    init(store: TrackerStore, spaces: SpaceStore, groups: AtGroupStore, sync: SyncStatus, toasts: ToastCenter, appView: AppViewTrust,
         caches: SocialCaches, services: SocialServices, clock: any StoreClock,
         me: @escaping @MainActor () -> ProfileSessionLite?, timers: any StoreTimers) {
        self.store = store
        self.spaces = spaces
        self.groups = groups
        self.sync = sync
        self.toasts = toasts
        self.appView = appView
        self.caches = caches
        self.services = services
        self.clock = clock
        self.me = me
        self.timers = timers
    }

    /// Row 8 of the account-change hub (00 C-129): what was read for the
    /// account left goes, and an answer still on its way to it is dropped.
    /// Call it at `leaving` for a switch and for a sign-out.
    public func accountLeft() {
        caches.clear()
        appView.reset()
    }

    /// An account was signed out of here, or taken off the list: what this
    /// device kept for it goes. For the one on screen, after `accountLeft()`,
    /// so that nothing on its way puts any of it back.
    public func forget(_ did: String) { caches.forget(did) }

    // MARK: Whose answer it is

    /// Who asked. Taken before a read is waited for; an answer is used only
    /// while it `holds`, so nothing read for one account lands under another.
    struct Ticket: Equatable, Sendable {
        let generation: Int
        let did: String?
    }

    var ticket: Ticket { Ticket(generation: caches.generation, did: store.did) }

    func holds(_ ticket: Ticket) -> Bool { ticket == self.ticket }
}

/// Whether a read said it failed. The services answer empty either way.
final class HeardError: Sendable {
    private let error = Mutex<(any Error)?>(nil)

    var failed: Bool { error.withLock { $0 != nil } }

    var note: ReadErrorHandler {
        { [self] problem in error.withLock { $0 = problem } }
    }
}
