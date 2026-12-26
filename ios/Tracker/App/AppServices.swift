// Everything that asks a server, built once over one transport
// (docs/ios/port/03-services.md §3): the backend, the public hosts and the
// AppView. Values and actors with nothing of any account in them, so an
// account change leaves them as they are; each read names whose it is.

import TrackerKit

struct AppServices {
    let config: AppConfig
    let transport: any HTTPTransport
    let client: BFFClient
    let hosts: HostSettings
    let identity: IdentityResolver
    /// Nil where the build names no AppView.
    let db: AppViewClient?
    let people: IdentityService
    let spaces: SpaceService
    let bsky: BskyService
    let levels: LevelingService
    /// The levels the feed's cards bring, kept for the other screens.
    let levelCache: UserLevelCache
    let feed: FeedService
    let notifications: NotificationService
    let friends: FriendsService
    let discovery: DiscoveryService
    let challenges: ChallengeService
    let referrals: ReferralService
    let supporters: SupporterService
    let reports: ReportService
    let connections: ConnectionService
    let images: ImageService
    let posts: PostService
    /// Where a book or a film to add is found.
    let catalog: CatalogService
    /// What this device keeps for itself: the scope Friends was left on.
    let kv: any KeyValueStore
    /// New records' keys.
    let ids: any IDSource
    private let spaceSupport: SpaceSupportCache
    private let clock: any StoreClock

    init(config: AppConfig, transport: any HTTPTransport, tokens: any SessionTokenStore, kv: any KeyValueStore,
         clock: any StoreClock, ids: any IDSource, isKnownOffline: @escaping @Sendable () -> Bool) {
        self.config = config
        self.transport = transport
        self.kv = kv
        client = BFFClient(config: config, transport: transport, tokens: tokens, kv: kv, isKnownOffline: isKnownOffline, clock: clock)
        hosts = HostSettings(kv: kv)
        identity = IdentityResolver(hosts: hosts, transport: transport)
        db = AppViewClient(config: config, transport: transport)
        let agent = client.agent, appView = PublicAppView(hosts: hosts, transport: transport)
        people = IdentityService(hosts: hosts, transport: transport)
        self.ids = ids
        self.clock = clock
        spaceSupport = SpaceSupportCache(kv: kv, now: { clock.now() })
        spaces = SpaceService(agent: agent, client: client, cache: spaceSupport, ids: ids, clock: clock)
        bsky = BskyService(appView: appView)
        levels = LevelingService(db: db)
        levelCache = UserLevelCache()
        feed = FeedService(db: db, bsky: bsky, levels: levels, levelCache: levelCache)
        notifications = NotificationService(db: db, feed: feed)
        friends = FriendsService(appView: appView, db: db)
        discovery = DiscoveryService(db: db)
        challenges = ChallengeService(db: db)
        referrals = ReferralService(db: db, kv: kv, webAppURL: config.webAppURL)
        supporters = SupporterService(config: config, transport: transport, db: db)
        reports = ReportService(config: config, transport: transport)
        connections = ConnectionService(agent: agent, clock: clock)
        images = ImageService(agent: agent, identity: identity, clock: clock)
        posts = PostService(agent: agent, transport: transport, ids: ids, clock: clock)
        catalog = CatalogService(transport: transport, config: config)
    }

    /// One account's spaces: every call goes as that one, whoever is signed in
    /// by the time it leaves (C-128).
    func spaces(of did: String) -> SpaceService {
        SpaceService(agent: client.agent(as: did), client: client, cache: spaceSupport, ids: ids, clock: clock)
    }

    /// What deletes one account's data, as that account.
    func deletion(
        of did: String, isOnline: @escaping @Sendable () async -> Bool, knownSpaces: @escaping @Sendable () async -> [String],
        sleep: (@Sendable (Duration) async throws -> Void)?
    ) -> AccountDeletionRunner.Parts {
        .live(did: did, client: client, people: people, spaces: spaces(of: did), flags: DeletionFlags(kv: kv),
              isOnline: isOnline, knownSpaces: knownSpaces, held: { await BackgroundTasks.finishing($0) },
              now: { [clock] in clock.now() }, sleep: sleep)
    }

    /// One account's pictures: every upload goes as that one, as above.
    func images(of did: String) -> ImageService {
        ImageService(agent: client.agent(as: did), identity: identity, clock: clock)
    }
}
