// The app's parts, built once and kept for the life of the process
// (docs/ios/port/00-conventions.md §3.15, C-41, C-127; 02-store.md §3.9, §3.10).
// An account change rebinds the same stores (`StoreSignOut.switchStores`), so
// no view ever holds one that is gone.
//
// `live()` runs from `TrackerApp.init`, before launch finishes: a tapped
// notification that opened the app is lost to a delegate set any later.

import Foundation
import Observation
import TrackerIntelligence
import TrackerIntents
import TrackerKit

@MainActor final class AppContainer {
    static let shared: AppContainer = {
        #if DEBUG
        if let fixture = PreviewFixture.launch {
            let container = preview(fixture)
            Task { await PreviewSheet.open(in: container) }
            Task { await PreviewFirstRun.replay(in: container) }
            Task { await PreviewHealth.link(in: container) }
            Task { await PreviewJourney.run(in: container) }
            return container
        }
        #endif
        return .live()
    }()

    let config: AppConfig
    let services: AppServices
    let auth: AuthSession
    let store: TrackerStore
    let spaces: SpaceStore
    let groups: AtGroupStore
    let sync: SyncStatus
    let toasts: ToastCenter
    let device: CheckinDeviceStore
    let notifications: NotificationStore
    let libraries: LibraryStore
    let onboarding: OnboardingState
    let compose: ComposeRequests
    let celebrations: CelebrationCenter
    let support: SupportModel
    /// The App Store's part of it.
    let appStore: AppStoreSupport
    let reminders: ReminderCenter
    let reminderSync: ReminderSync
    let badge: AppBadge
    let router: AppRouter
    let theme: ThemeController
    let loadErrors: LoadErrorCenter
    let signOut: StoreSignOut
    let hub: AccountChangeHub
    /// The deletion of the account you're in, once it has begun.
    let deletion: AccountDeletionModel
    let clocks: ClockActions
    /// A game's writes.
    let matches: MatchActions
    let social: SocialContext
    let leveling: LevelingModel
    /// What says a goal met, a level reached, a clock stopped twice.
    let watchers: AppWatchers
    /// Not one of the watchers: it says nothing, and needs no window.
    private let reached: ReachedRecorder
    /// The hardware keyboard's single keys.
    let shortcuts: ShortcutCenter
    /// Whose DID each handle a link named turned out to be.
    let actors: ActorDirectory
    let trackThisToo: TrackThisTooAction
    /// What answers Siri, Shortcuts and the system's other surfaces.
    let intentService: any TrackerIntentService
    let donations: IntentDonations
    let siriTip: SiriTipOffer
    /// What shows of the account outside the app; nil with nowhere to write it.
    let glance: GlanceSurfaces?
    /// The area a Focus has Home show.
    let focus = FocusArea()
    let clock: any StoreClock
    let kv: any KeyValueStore
    /// Where the pages it was at are kept.
    var placesKept: any KeyValueStore
    let imageSession: URLSession
    /// Apple Health, on a device that has it or not; nil in a sample account.
    let health: HealthEngine?
    /// Whose session this device had when the app was opened.
    private let savedDid: () -> String?
    /// What the on-device model can suggest.
    let intelligence: IntelligenceService

    private let inbox: IntentInbox?
    private var inboxWatch: DarwinObservation?
    private let connectivity: any ConnectivityProvider
    private var starting: Task<Void, Never>?
    /// Whether the account is read as it is bound (`start(reading:)`).
    private var isReading = false
    private var watches: [Task<Void, Never>] = []
    /// The session the stores were last told of.
    private var told: Account?
    private var notificationsReadAt: Date?

    /// What `live()` and `preview(_:)` differ by.
    struct Parts {
        var config: AppConfig
        var transport: any HTTPTransport
        var tokens: any SessionTokenStore
        var web: any WebAuthenticator
        var kv: any KeyValueStore
        var clock: any StoreClock
        var ids: any IDSource
        var connectivity: any ConnectivityProvider
        var isKnownOffline: @Sendable () -> Bool
        var outbox: Outbox
        var snapshots: SnapshotCache
        /// Whose repo is read and written; nil is the account's own host.
        var storeServices: (any StoreServices)?
        /// What pictures are read through.
        var images = ImageSession.shared
        /// Apple Health; none for a sample account.
        var health: HealthEngine?
        /// The on-device model.
        var intelligence: any IntelligenceModel = SystemIntelligence(log: .system("intelligence"))
        /// Where the reminders are kept.
        var notifications: any NotificationSystem = SystemNotifications()
        /// The App Group's files, for the widgets and the intents outside the
        /// app; without them the app goes without both.
        var files: StoreFiles?
        /// What else shows the account outside the app.
        var glance = GlanceSystem()
        /// The widgets' file, where it isn't among `files`.
        var widgetSnapshot: URL?
        /// A deletion's waits between its tries, where they aren't the real ones.
        var deletionSleep: (@Sendable (Duration) async throws -> Void)?
    }

    init(_ parts: Parts) {
        config = parts.config
        kv = parts.kv
        placesKept = parts.kv
        clock = parts.clock
        connectivity = parts.connectivity
        imageSession = parts.images
        health = parts.health
        intelligence = IntelligenceService(model: parts.intelligence)
        services = AppServices(config: parts.config, transport: parts.transport, tokens: parts.tokens, kv: parts.kv,
                               clock: parts.clock, ids: parts.ids, isKnownOffline: parts.isKnownOffline)
        let services = services, tokens = parts.tokens
        savedDid = { tokens.activeDid() }

        // The leaf stores.
        sync = SyncStatus()
        toasts = ToastCenter()
        spaces = SpaceStore(kv: parts.kv, toasts: toasts, ids: parts.ids) { services.spaces(of: $0) }
        device = CheckinDeviceStore(kv: parts.kv, clock: parts.clock)
        compose = ComposeRequests()
        celebrations = CelebrationCenter()
        onboarding = OnboardingState()
        loadErrors = LoadErrorCenter()
        theme = ThemeController(kv: parts.kv)
        support = SupportModel(service: services.supporters, connectivity: parts.connectivity,
                               sessionToken: { await services.client.settledToken(as: $0) })
        appStore = AppStoreSupport(model: support, toasts: toasts)
        let store = TrackerStore(services: parts.storeServices ?? LiveStoreServices(
                                     client: services.client, spaces: services.spaces, identity: services.identity,
                                     db: services.db, transport: parts.transport, ids: parts.ids, clock: parts.clock),
                                 outbox: parts.outbox, snapshots: parts.snapshots, kv: parts.kv, sync: sync, toasts: toasts,
                                 spaces: spaces, device: device, shares: ShareLedger(kv: parts.kv), compose: compose,
                                 links: AppLinks(origin: parts.config.webAppURL?.absoluteString), clock: parts.clock,
                                 ids: parts.ids, connectivity: parts.connectivity, health: parts.health?.health, haptic: Haptics.fire)
        self.store = store
        let groups = AtGroupStore(kv: parts.kv, toasts: toasts, clock: parts.clock, spaces: spaces,
                                  mayWrite: { [weak store] in store?.mayWrite($0) ?? false }) { services.groups(of: $0) }
        self.groups = groups
        let notifications = NotificationStore(kv: parts.kv, connectivity: parts.connectivity, clock: parts.clock,
                                              isConfigured: services.db != nil) { [weak store] did in
            // Whom the account has blocked, as far as this device knows.
            let own = store?.ownBlockRead() ?? (blockedDids: [], localOutgoing: false)
            return await services.notifications.loadNotificationsResult(did: did, blockedDids: own.blockedDids,
                                                                        localOutgoing: own.localOutgoing)
        }
        self.notifications = notifications
        groups.onChange { [weak groups, weak notifications] in notifications?.setGroupRows(groups?.noticeRows ?? []) }
        libraries = LibraryStore(environment: .live(store: store, client: services.client))

        let memory = ClockMemory(store: parts.kv)
        clocks = ClockActions(store: store, toasts: toasts, clock: parts.clock, memory: memory)
        matches = MatchActions(store: store, toasts: toasts, clock: parts.clock)
        actors = ActorDirectory { try await services.identity.resolveHandleToDid($0) }

        // The session, and what changing it does.
        signOut = StoreSignOut(store: store, spaces: spaces, groups: groups, device: device, notifications: notifications, toasts: toasts,
                               compose: compose, celebrations: celebrations, onboarding: onboarding, libraries: libraries)
        auth = AuthSession(client: services.client, web: parts.web, kv: parts.kv, coordinator: signOut, clock: parts.clock)
        groups.signIn = { [weak auth] group, did in await auth?.signInAsGroup(group, as: did) ?? .cancelled }
        deletion = AccountDeletionModel(auth: auth) { [connectivity = parts.connectivity, sleep = parts.deletionSleep, spaces] did in
            services.deletion(of: did, isOnline: { await connectivity.isOnline }, knownSpaces: { await store.spacesKnown(of: did, spaces) }, sleep: sleep)
        }

        // Other people's things.
        let socialServices = SocialServices(services)
        social = SocialContext(
            store: store, spaces: spaces, groups: groups, sync: sync, toasts: toasts, appView: AppViewTrust(configured: services.db != nil),
            caches: SocialCaches(services: socialServices, kv: parts.kv, clock: parts.clock), services: socialServices, clock: parts.clock,
            me: { [weak auth] in
                auth?.session.map { ProfileSessionLite(handle: $0.handle, displayName: $0.displayName, avatar: $0.avatar) }
            })

        // The shell.
        let router = AppRouter(overlays: OverlayCenter())
        self.router = router
        trackThisToo = TrackThisTooAction(store: store, toasts: toasts, overlays: router.overlays) { [weak router] in router?.openTracker($0) }
        reminders = ReminderCenter(system: parts.notifications) { [weak router] in router?.open(address: $0) }
        reminderSync = ReminderSync(center: reminders, store: store, device: device, clock: parts.clock)
        badge = AppBadge(system: parts.notifications, notifications: notifications)
        let leveling = LevelingModel(social)
        self.leveling = leveling
        watchers = AppWatchers(store: store, celebrations: celebrations, toasts: toasts, router: router, leveling: leveling,
                               limits: LimitsWatcher(social, support: support), clock: parts.clock)
        reached = ReachedRecorder(store)
        shortcuts = ShortcutCenter()

        // Outside the app.
        let siriTip = SiriTipOffer(kv: parts.kv)
        self.siriTip = siriTip
        let donations = IntentDonations(store, donate: parts.glance.donate)
        donations.didTick = { if parts.glance.offersTips { siriTip.ticked() } }
        self.donations = donations
        let inbox = parts.files.map { IntentInbox(file: CoordinatedInboxFile(url: $0.intentInbox), store: store, log: .system("intents")) }
        self.inbox = inbox
        let social = social
        glance = parts.files.map { GlanceSurfaces(social, clock: parts.clock, file: parts.widgetSnapshot ?? $0.widgetSnapshot, system: parts.glance) }
        clocks.didStart = { [weak glance] tracker, category in
            donations.startedClock(tracker, category: category)
            Task { await glance?.clockChanged() }
        }
        clocks.didStop = { [weak glance] in
            donations.stoppedClock()
            Task { await glance?.clockChanged() }
        }
        let launch = Launch(), share = ShareActions(config: parts.config, toasts: toasts)
        intentService = IntentServiceAdapter(IntentServiceAdapter.Parts(
            store: store, social: social, notifications: notifications, links: AppLinks(origin: parts.config.webAppURL?.absoluteString),
            clock: parts.clock, session: { [weak auth] in auth?.session.map { ShareSession(did: $0.did, handle: $0.handle) } },
            donations: donations, invite: { [weak auth] in share.inviteLink(auth?.session) }, memory: memory, start: { await launch.run() },
            logged: { [weak glance] in glance?.flush() }))

        hub = AccountChangeHub()
        if let inbox { hub[.intentInbox] = InboxAccountHandler(inbox, donations) }
        hub[.glance] = glance
        let isAlone: @MainActor (String) async -> Bool = { [client = services.client] did in
            await client.accounts().allSatisfy { $0.entry.did == did }
        }
        hub[.shell] = ShellAccountHandler(router: router, watchers: watchers, images: imageSession, files: parts.files, isAlone: isAlone) {
            [weak self] in self?.placesKept ?? parts.kv
        }
        hub[.reminders] = reminderSync
        hub[.health] = HealthAccountHandler(store, parts.health?.sync, isAlone: isAlone)
        hub[.intelligence] = IntelligenceAccountHandler(intelligence)
        hub[.support] = SupportAccountHandler(support, appStore)
        hub[.social] = SocialAccountHandler(social)
        hub.attach(to: signOut)

        let reminders = reminders, auth = auth
        device.removeReminders = { await reminders.removeAll() }
        router.me = { [weak auth] in auth?.session.map { RouteParser.Me(did: $0.did, handle: $0.handle) } }
        router.groupNamed = { [weak groups] in groups?.did(named: $0) }
        auth.openPath = { [weak router] in router?.open(address: $0) }
        compose.setHandler { [weak router] in router?.overlays.openCompose($0) }
        router.overlays.refuses = { [toasts] payload in
            guard let refusal = ComposerState.refusal(payload) else { return false }
            if let words = refusal.words { toasts.push(words) }
            return true
        }
        shortcuts.isFlowUp = { [weak router] in router?.flow != nil }
        shortcuts.isOn = { [weak device] in device?.keyboardShortcuts ?? true }
        sync.set(online: parts.connectivity.isOnline)
        launch.start = { [weak self] in await self?.start() }
        health?.attach(to: self)
    }

    // MARK: Launch

    /// `start()`, for what is made before the container is whole.
    private final class Launch {
        var start: (() async -> Void)?

        func run() async { await start?() }
    }

    /// The real app. `temporary`: a test's own folder for the app's.
    static func live(temporary: URL = .temporaryDirectory) -> AppContainer {
        let log = LogSink.system("store")
        // Outside its App Group (a build signed without it) the app keeps its
        // own files, and only the widgets go without.
        let files = StoreFiles(container: SharedContainer.url() ?? URL.homeDirectory)
        do {
            // Before the outbox opens or a snapshot is written: a write cut
            // short last time leaves a file nothing else would clear away.
            try files.prepare()
        } catch {
            log(.error, "The store's folders weren't made: \(error)")
        }
        clearLeftovers(in: temporary)
        let network = NetworkMonitor(), clock = SystemStoreClock()
        let container = AppContainer(Parts(
            config: .infoPlist, transport: URLSessionTransport(), tokens: KeychainTokenStore(), web: ASWebAuthenticator(),
            kv: UserDefaultsKeyValueStore(suiteName: SharedContainer.groupID), clock: clock, ids: SystemIDSource(),
            connectivity: network, isKnownOffline: { network.isKnownOffline }, outbox: openOutbox(files, log),
            snapshots: SnapshotCache(files: files, log: log), health: .live(clock: clock), files: files, glance: .live))
        network.start { [weak container] in container?.connectionChanged(online: $0) }
        // From before launch finishes, so nothing the App Store hands over is
        // missed. A build with no backend has nobody to count a purchase for.
        if container.config.backendURL != nil { container.appStore.start() }
        return container
    }

    /// Everything in the temporary folder is an earlier launch's, and the system
    /// clears it only when it needs the room. Some of it is a person's in clear:
    /// an export a share sheet took (`ExportFile`) or a save was asked about when
    /// the app was closed, and the whole account that each save given up left
    /// there before `FileSaver`. Whatever took one has its own copy by now.
    private static func clearLeftovers(in temporary: URL) {
        let manager = FileManager.default
        for url in (try? manager.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)) ?? [] {
            try? manager.removeItem(at: url)
        }
    }

    /// The queue of unsent writes. One that can't be read is set aside, never
    /// deleted: it is the only copy of what it holds.
    private static func openOutbox(_ files: StoreFiles, _ log: LogSink) -> Outbox {
        do {
            return try Outbox(log: OutboxLog(url: files.outboxLog))
        } catch CocoaError.fileReadNoPermission {
            // The system may start the app before the phone is first unlocked
            // since it was turned on, when nothing of the account's can be
            // read. Going on would send nothing and lose what is made next.
            fatalError("The phone hasn't been unlocked since it was turned on")
        } catch {
            log(.error, "The outbox didn't open: \(error)")
        }
        try? FileManager.default.moveItem(at: files.outboxLog, to: files.setAsideOutbox(at: Int(Date().timeIntervalSince1970)))
        do {
            return try Outbox(log: OutboxLog(url: files.outboxLog))
        } catch {
            // Nothing can be written here at all: this launch keeps its queue in a folder of its own.
            log(.error, "A new outbox didn't open either: \(error)")
            let temporary = URL.temporaryDirectory.appending(path: "outbox-\(UUID().uuidString).jsonl")
            guard let outbox = try? Outbox(log: OutboxLog(url: temporary)) else { fatalError("This device can't write a file: \(error)") }
            return outbox
        }
    }

    /// Checks the session, once, and binds the stores to it from then on
    /// (`useBoot`). The first scene calls it, and a turn in the background,
    /// which may have no scene.
    ///
    /// - Parameter reading: false where Apple Health started the app, and for
    ///   a scene that isn't in view: the account is painted as this phone kept
    ///   it, and read once the app comes into view or something else starts it
    ///   (02 §3.9).
    func start(reading: Bool = true) async {
        if reading { read() }
        if let starting { return await starting.value }
        // While the backend is asked about the session: whoever had one saved
        // is almost always who is bound, and with a copy to paint the app may
        // open on it before the answer (`LaunchAhead`).
        if let did = savedDid(), store.mayWrite(did) { Task { await store.readAhead(did: did) } }
        let task = Task {
            follow()
            await auth.start()
            await bind(Account(auth))
        }
        starting = task
        await task.value
    }

    /// The account is read as it is bound from now on, and one that was bound
    /// without that is read now.
    private func read() {
        isReading = true
        store.readIfUnread()
    }

    /// Whose session it is, as far as the stores care.
    private struct Account: Equatable {
        var isReady: Bool
        var did: String?
        var handle: String?

        @MainActor init(_ auth: AuthSession) {
            isReady = auth.isReady
            did = auth.isAuthenticated ? auth.session?.did : nil
            handle = auth.session?.handle
        }
    }

    private func follow() {
        let auth = auth
        reminderSync.follow()
        badge.follow()
        focus.follow()
        reached.follow()
        inboxWatch = InboxSignal.observe { [weak self] in Task { @MainActor in self?.drainInbox() } }
        let store = store
        watches.append(Task { [weak self] in
            // Again as a load reads trackers another couldn't: a request may wait for one.
            for await read in Observations({ store.did != nil && store.trackersReady ? store.trackerReads : nil }) where read != nil {
                self?.drainInbox()
            }
        })
        watches.append(Task { [weak self] in
            for await account in Observations({ Account(auth) }) { await self?.bind(account) }
        })
        watches.append(Task { [weak self] in
            var waiting: String?
            for await did in Observations({ auth.isAuthenticated && auth.needsSignIn ? auth.session?.did : nil }) {
                if let waiting, did == nil { self?.signedInAgain(waiting) }
                waiting = did
            }
        })
        for name in [NSLocale.currentLocaleDidChangeNotification, .NSSystemTimeZoneDidChange] {
            watches.append(Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) {
                    // The zone is read once and kept until it is told to forget it.
                    if name == .NSSystemTimeZoneDidChange { NSTimeZone.resetSystemTimeZone() }
                    self?.store.localeChanged()
                }
            })
        }
    }

    /// Binds the stores while nothing is bound. From one account to another
    /// they go only through `StoreSignOut.switchStores`, or the one left would
    /// miss its goodbye.
    private func bind(_ account: Account) async {
        guard account.isReady, account != told else { return }
        if store.did == nil, let did = account.did, store.mayWrite(did) {
            await store.readAhead(did: did)
            // Whose session it is may have changed while the file was read.
            let now = Account(auth)
            guard now == account else { return await bind(now) }
            guard account != told else { return }
        }
        told = account
        guard let did = account.did else {
            store.forgetReadAhead()
            support.signedOut()
            // A trip that came back refused: nobody is signed in, and the
            // stores are still the account's.
            if let left = store.did {
                Task { await letGo(of: left) }
            } else {
                reminderSync.bound(nil)
                drainInbox()
                glance?.follow()
            }
            return
        }
        guard store.did == nil || store.did == did else { return }
        support.accountChanged(to: did)
        Task { await appStore.refresh() }
        guard store.mayWrite(did) else {
            // Its deletion has begun: nothing of it is read or written here but
            // by the deletion itself, which asks before it goes on.
            signOut.hold(did)
            glance?.follow()
            return
        }
        store.initialize(did: did, handle: account.handle, reading: isReading)
        glance?.bound()
        glance?.follow()
        reminderSync.bound(did)
        notifications.initialize(did: did)
        spaces.start(did: did)
        groups.start(did: did)
        notificationsReadAt = clock.now()
    }

    /// The session of the account the stores hold ended, and nobody took its
    /// place. Someone may sign in while its parts are still being told: another
    /// account goes through `switchStores`, and the same one was found bound,
    /// so it is bound again here once they have let go.
    private func letGo(of left: String) async {
        guard store.did == left else { return }
        await signOut.sessionEnded()
        let now = Account(auth)
        guard now.did != nil else { return }
        told = nil
        await bind(now)
    }

    /// The account you're in was signed out of by its host, and is signed in
    /// again. The stores never let go of it, so what waited is sent and the
    /// account read again here, where the web's page loads afresh.
    private func signedInAgain(_ did: String) {
        guard auth.isAuthenticated, auth.session?.did == did, store.did == did else { return }
        signOut.spacesNeedRefresh()
        Task { await store.refresh() }
    }

    /// Does what a widget or an intent asked for while the app wasn't there
    /// to. Before anyone knows whose app it is, it waits.
    private func drainInbox() {
        guard told?.isReady == true, let inbox else { return }
        donations.withoutDonating { inbox.drain() }
        // A clock asked for there has been showing since. The store may have
        // refused it, and then nothing in it has changed.
        Task { await glance?.clockChanged() }
    }

    // MARK: The device

    /// The network came or went. The words change first, signed in or out; the
    /// store reads the account again only when one is bound.
    func connectionChanged(online: Bool) {
        sync.set(online: online)
        store.connectivityChanged(online: online)
        guard online else { return }
        auth.connectivityRestored()
        deletion.wake()
        Task { await appStore.refresh() }
        Task { await groups.recheck() }
    }

    /// The app is in front again. What was read less than a minute ago isn't
    /// read again.
    func becameActive() {
        store.localeChanged()
        store.reloadHealth()
        health?.observers.resume()
        auth.didBecomeActive()
        deletion.wake()
        focus.refresh()
        Task { await appStore.becameActive() }
        intelligence.refresh()
        guard store.did != nil else { return }
        drainInbox()
        glance?.becameActive()
        // Allowed or not in Settings meanwhile, and a day may have gone by.
        Task { await reminderSync.sync() }
        Task { await badge.sync() }
        store.foregroundResync()
        watchers.limits.cameBack()
        Task { await store.reconcileRecentDays() }
        Task { await groups.cameToFront() }
        let now = clock.now()
        if notificationsReadAt.map({ now.timeIntervalSince($0) >= 60 }) ?? true {
            notificationsReadAt = now
            Task { await notifications.refresh() }
        }
    }

    /// The app is going to the background, where it may be stopped.
    func enteredBackground() {
        store.persistNow()
        KeptPlaces.keep(router.placesNow, in: placesKept)
        glance?.enteredBackground()
        Task { await BackgroundTasks.scheduleRefresh() }
    }

    /// On screen, or about to be: where it was, if it was ended while it was
    /// away, and the account read, if it was started without that.
    func cameIntoView() {
        read()
        if let places = KeptPlaces.take(from: placesKept) { router.putBack(places) }
    }

    /// An address the app was handed: a universal link, a push's, a widget's.
    /// The invite in it is kept first (C-96), and a sign-in's own parameters
    /// are never read from it.
    func open(_ url: URL) {
        let url = CallbackQuery.stripped(url)
        _ = services.referrals.captureRef(from: url)
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
        // A shared link's own page (`/s`) names the page it is about.
        if path == "/s" || path == "/s/" {
            let query = FormURLEncoding.decodeForm(parts.percentEncodedQuery ?? "")
            router.open(address: AppLinks(origin: config.webAppURL?.absoluteString).shareDestination(query: query))
        } else {
            router.open(address: path + (parts.percentEncodedQuery.map { "?\($0)" } ?? ""))
        }
    }
}
