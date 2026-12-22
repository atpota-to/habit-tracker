// What the social models read and write through (docs/ios/port/
// 13-screens-social-you.md §1.3, §20). The app builds one `SocialContext` over
// its stores and services and hands it to each screen's model.

import Foundation
import Synchronization

/// The services of other people's things, for the social caches and models.
/// Nothing in them belongs to an account.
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
    public let spaces: SpaceService
    public let identity: IdentityResolver
    public let images: ImageService

    public init(feed: FeedService, levels: LevelingService, levelCache: UserLevelCache, challenges: ChallengeService,
                discovery: DiscoveryService, friends: FriendsService, bsky: BskyService, referrals: ReferralService,
                supporters: SupporterService, spaces: SpaceService, identity: IdentityResolver, images: ImageService) {
        self.feed = feed
        self.levels = levels
        self.levelCache = levelCache
        self.challenges = challenges
        self.discovery = discovery
        self.friends = friends
        self.bsky = bsky
        self.referrals = referrals
        self.supporters = supporters
        self.spaces = spaces
        self.identity = identity
        self.images = images
    }
}

/// Everything a social model needs, built once.
@MainActor public struct SocialContext {
    public let store: TrackerStore
    public let spaces: SpaceStore
    public let sync: SyncStatus
    public let toasts: ToastCenter
    public let appView: AppViewTrust
    public let caches: SocialCaches
    public let services: SocialServices
    public let clock: any StoreClock
    let timers: any StoreTimers

    public init(store: TrackerStore, spaces: SpaceStore, sync: SyncStatus, toasts: ToastCenter, appView: AppViewTrust,
                caches: SocialCaches, services: SocialServices, clock: any StoreClock) {
        self.init(store: store, spaces: spaces, sync: sync, toasts: toasts, appView: appView, caches: caches,
                  services: services, clock: clock, timers: SystemStoreTimers())
    }

    init(store: TrackerStore, spaces: SpaceStore, sync: SyncStatus, toasts: ToastCenter, appView: AppViewTrust,
         caches: SocialCaches, services: SocialServices, clock: any StoreClock, timers: any StoreTimers) {
        self.store = store
        self.spaces = spaces
        self.sync = sync
        self.toasts = toasts
        self.appView = appView
        self.caches = caches
        self.services = services
        self.clock = clock
        self.timers = timers
    }

    /// Row 8 of the account-change hub (00 C-129): what was read for the
    /// account left goes, and an answer still on its way to it is dropped.
    /// Call it at `leaving` for a switch and for a sign-out.
    public func accountLeft() {
        caches.clear()
        appView.reset()
    }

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
