// The app's store (docs/ios/port/02-store.md §1.1 to §1.3, §3.4, §3.7;
// `src/state/trackerStore.js`): every record the account holds, changed here
// first, saved on this device, and sent to its host when there is a network.
//
// This file is the class: its state, what it is built from, and the two moves
// every action makes, change the state and `persist()`. The actions are its
// extensions, one file each (02 §3.1). An extension can't declare a stored
// property, so all of them are here.
//
// What the web keeps in module variables is instance state (§3.7). The main
// actor stands for its single thread: code with no `await` in it runs whole,
// and whatever resumes after one checks `generation` before it writes, since
// another account may be bound by then.

import Foundation
import Observation

@MainActor @Observable public final class TrackerStore {
    // MARK: What the screens read (§1.2)

    /// `ready` from a snapshot or a load that landed; `error` only from a load
    /// that failed with nothing painted.
    public internal(set) var status: LoadStatus = .idle
    /// Newest first.
    public internal(set) var trackers: [RepoRecord] = [] {
        didSet { countLimits() }
    }
    /// By tracker URI, each list in entry-time order. A tracker with nothing
    /// logged has no key or an empty list: read them alike. A form's rows are
    /// joined with their private parts.
    public internal(set) var entriesByTracker: [String: [RepoRecord]] = [:] {
        didSet { entriesRevision &+= 1 }
    }
    /// The private parts of this account's form rows, orphans included.
    public internal(set) var entryParts: [RepoRecord] = []
    /// When this session last read the row parts whole. Never saved: a cold
    /// start must not take the parts it painted for all there are.
    public internal(set) var partsAt: Date?
    /// The private parts of this account's areas.
    public internal(set) var folderParts: [RepoRecord] = []
    /// `partsAt`, for the areas' parts.
    public internal(set) var folderPartsAt: Date?
    public internal(set) var folders: [RepoRecord] = []
    public internal(set) var challenges: [RepoRecord] = []
    public internal(set) var participations: [RepoRecord] = [] {
        didSet { if room.limits != nil { countLimits() } }
    }
    /// This app's own records of whom you follow, and of whom you block: what
    /// XP, the export and Delete account count. A screen reads `graph`, which
    /// may count Bluesky's too.
    public internal(set) var follows: [RepoRecord] = [] {
        didSet { if follows != oldValue { countGraph() } }
    }
    public internal(set) var likes: [RepoRecord] = []
    public internal(set) var blocks: [RepoRecord] = [] {
        didSet { if blocks != oldValue { countGraph() } }
    }
    /// Who you follow and block here (D-36), worked out from the two above, the
    /// preferences' `bskyGraph` and `bsky`.
    public private(set) var graph = BskyGraph.People()
    /// What the preferences say of Bluesky's follows and blocks.
    public private(set) var graphSettings = BskyGraph.Settings(nil)
    /// Your Bluesky lists as last read, kept on this device under a key of
    /// their own; nil while neither counts.
    public internal(set) var bsky: BskyGraph.Held? {
        didSet { if bsky != oldValue { countGraph() } }
    }
    /// When this session last read them whole.
    public internal(set) var bskyAt: Date?
    /// The last read of them didn't come back.
    public internal(set) var bskyFailed = false
    /// The AppView has said it can count Bluesky's lists. Of the app, not of an
    /// account: once it can, it can.
    public internal(set) var isGraphOffered = false
    public internal(set) var dashboards: [RepoRecord] = [] {
        didSet { countLimits() }
    }
    public internal(set) var widgets: [RepoRecord] = []
    /// nil: the account has none, or it hasn't been read (`known` says which).
    public internal(set) var preferences: RepoRecord? {
        didSet {
            guard preferences?.value["bskyGraph"] != oldValue?.value["bskyGraph"] else { return }
            graphSettings = BskyGraph.Settings(preferences?.value)
            countGraph()
        }
    }
    public internal(set) var progress: RepoRecord?
    public internal(set) var referral: RepoRecord?
    public internal(set) var profile: RepoRecord?
    /// The clock running now, on whichever device it was started.
    public internal(set) var runningTimer: RunningClock?
    /// Two sessions from one clock, stopped on two devices.
    public internal(set) var timerConflicts: [SessionConflict] = []
    /// Who invited this account, waiting for its answer.
    public internal(set) var pendingReferrer: PendingReferrer?
    public internal(set) var checkins: RepoRecord?
    /// In occurrence order.
    public internal(set) var checkinRecords: [RepoRecord] = []
    /// The last load this session whose every read came back.
    public internal(set) var loadedAt: Date?
    /// The last load this session that came back at all, failed ones too.
    public internal(set) var settledAt: Date?
    /// Why the first load failed.
    public internal(set) var error: String?
    /// A load is running again after a failed first one. `status` stays
    /// `error` meanwhile: `loading` would swap the app for the boot screen and
    /// lose an open flow's draft.
    public internal(set) var retrying = false
    /// The trackers whose last write the host refused for good this session.
    public internal(set) var refused: [String] = []
    /// The singletons the host was seen to have or not to have (§2.7).
    public internal(set) var known: Set<SingletonSlice> = []
    /// The account bound; nil signed out.
    public internal(set) var did: String?
    /// Bumped when the device's region or time zone changes, for `unitsViewer`
    /// and `viewsClock`.
    var localeRevision = 0

    // The free limits (D-43).
    /// What the server last said of this account's support, kept on this
    /// device; nil while it has said nothing, which limits nothing.
    public internal(set) var support: SupportReading? {
        didSet { countLimits() }
    }
    /// This phone holds a subscription that counts for the account.
    @ObservationIgnored var supportsHere = false {
        didSet { countLimits() }
    }
    /// The challenges known to be over, or gone.
    @ObservationIgnored var challengesOver: Set<String> = [] {
        didSet { countLimits() }
    }
    /// The limits in force, and how many more trackers and boards they leave.
    /// Each record past one is marked (`RepoRecord.overLimit`).
    public internal(set) var room = LimitsRoom()

    // MARK: What it is built from

    @ObservationIgnored let services: any StoreServices
    @ObservationIgnored let outbox: Outbox
    @ObservationIgnored let snapshots: SnapshotCache
    @ObservationIgnored let kv: any KeyValueStore
    @ObservationIgnored let sync: SyncStatus
    @ObservationIgnored let toasts: ToastCenter
    @ObservationIgnored let spaces: SpaceStore
    @ObservationIgnored let device: CheckinDeviceStore
    @ObservationIgnored let shares: ShareLedger
    @ObservationIgnored let compose: ComposeRequests
    /// Where a post's link leads: the web app.
    @ObservationIgnored let links: AppLinks
    @ObservationIgnored let clock: any StoreClock
    @ObservationIgnored let ids: any IDSource
    @ObservationIgnored let connectivity: any ConnectivityProvider
    @ObservationIgnored let haptic: @MainActor (HapticIntent) -> Void
    @ObservationIgnored let timers: any StoreTimers
    /// Apple Health, and what this device keeps about it.
    @ObservationIgnored let health: StoreHealth
    /// Told of every log made by hand, with a number's own value: what Siri
    /// may suggest again (21 §9).
    @ObservationIgnored public var didLog: ((_ tracker: RepoRecord, _ value: Int?) -> Void)?

    // MARK: The session (the web's module variables, §1.1)

    /// JS `sessionGen`: moves with every reset. Work that began under another
    /// one is another account's.
    @ObservationIgnored var generation = 0
    /// The account's handle: share text and the invite link's `ref`.
    @ObservationIgnored var handle: String?

    // Loads.
    @ObservationIgnored var journal = LoadJournal()
    @ObservationIgnored var loadSeq = 0
    /// The newest load to have landed: an older one landing after it is stale.
    @ObservationIgnored var appliedLoadSeq = 0
    /// Loads running that began from `error`.
    @ObservationIgnored var retries = 0
    /// When the last resync began, on `timers`' clock.
    @ObservationIgnored var lastResyncAt: Duration?
    @ObservationIgnored var resyncs = Resyncs()
    /// Ticks with every change of the running clock made here: a load that
    /// began before one has a stale clock.
    @ObservationIgnored var timerEpoch = 0
    /// Reads under way that confirm a singleton (`confirmSingleton`).
    @ObservationIgnored var confirming: [SingletonSlice: Task<Bool, Never>] = [:]
    /// What the spaces were when the store last looked at them.
    @ObservationIgnored var lastSpaceKey: String?
    /// The public tracker collections the last load read whole.
    public internal(set) var trackerReads: Set<String> = []
    /// The tracker collections the last load read whole, by space. An area's
    /// screen draws by it, so it is watched.
    var spaceTrackerReads: [String: Set<String>] = [:]
    /// The spaces whose entries it read whole.
    @ObservationIgnored var spaceEntryReads: Set<String> = []
    @ObservationIgnored var spaceStreaks = SpaceMerge.Streaks()
    /// The records of a number's day this app's own stands in front of since
    /// the last load, which brings them back into the list (`putDay`).
    @ObservationIgnored var dayRest: [TrackerDay: [RepoRecord]] = [:]
    /// What the sheet behind the plus last said it logged (`logNow`).
    @ObservationIgnored var loggedToast: Int?

    // The drain.
    @ObservationIgnored var ledger = WriteLedger()
    @ObservationIgnored var refusedWrites = RefusedWrites()
    @ObservationIgnored var flushTimer: StoreTimer?
    /// The next try of what the last pass left (`retryLater`).
    @ObservationIgnored var retryTimer: StoreTimer?
    /// How long the one after it waits.
    @ObservationIgnored var retryWait = StoreLimits.retryFirst
    /// The last pass was refused for the session or its grant.
    @ObservationIgnored var signInFirst = false
    /// The app is in view (`setOnScreen`).
    @ObservationIgnored var isOnScreen = true
    /// The pass under way: whoever flushes meanwhile waits for it.
    @ObservationIgnored var drain: (id: Int, task: Task<Void, Never>)?
    @ObservationIgnored var lastDrainId = 0
    /// The ops a pass left because their answer said nothing (`isUnclear`), by
    /// id, the last asked last. Later passes send them after the rest, in that
    /// order: however many never get through, they hold up none.
    @ObservationIgnored var unclearOps: [String] = []
    /// When the clock this device last put on the host started.
    @ObservationIgnored var clockSent: String?
    /// The pass each account was left in the middle of (`reset`), by DID: the
    /// request it had out may still reach the host.
    @ObservationIgnored var leftPasses: [String: Task<Void, Never>] = [:]
    /// Each occurrence as this device last saw it on the host: the base its
    /// next write is merged from (§2.19).
    @ObservationIgnored var occurrencesSeen: [String: JSONObject] = [:]

    // Bluesky's follows and blocks (D-36).
    /// The read of the lists that count, under way.
    @ObservationIgnored var graphRead: (id: Int, task: Task<Void, Never>)?
    @ObservationIgnored var lastGraphReadId = 0
    /// What offering them read, for the next screen that asks.
    @ObservationIgnored var graphFound: (at: Date, found: BskyGraph.Found)?
    @ObservationIgnored var findingGraph: Task<BskyGraph.Found, Never>?

    // Private parts (§1.20, §2.26).
    /// `<part collection>::<rkey>` of parts whose queued write a refusal
    /// dropped or rewrote: until the parts are read again, an edit that leaves
    /// one as it is still sends it.
    @ObservationIgnored var partsDecidedAway: Set<String> = []
    /// Rows whose queued part a refusal dropped, none queued since: a load
    /// that couldn't read the parts leaves the one held out.
    @ObservationIgnored var partsDropped: Set<String> = []
    /// `changesLeft` answers for what this phone couldn't keep: no pass says it
    /// too, until another change is queued.
    @ObservationIgnored var unstoredAnswered = false
    /// Said since the last write queued or sent: not by each try again.
    @ObservationIgnored var saidUnstored = false
    /// Parts a load found without their tracker or folder.
    @ObservationIgnored var strayParts = StrayParts()
    @ObservationIgnored var strayFolderParts = StrayParts()
    /// Parts of gone trackers and folders already deleted once this session.
    @ObservationIgnored var partsSwept: Set<String> = []
    @ObservationIgnored var folderPartsSwept: Set<String> = []
    /// Areas deleted this session: an Undo may still want their parts.
    @ObservationIgnored var areasDeletedHere: Set<String> = []
    /// `_areaPartsTaken`: the parts this device deleted with an area's last
    /// private member, by the area's rkey. One known to be gone needs no read
    /// before it is written again, so an Undo before the parts are read isn't
    /// refused. Forgotten once a load reads the parts, or a refused folder
    /// write leaves the host's in doubt.
    @ObservationIgnored var areaPartsTaken: [String: RepoRecord] = [:]
    /// Form rows deleted this session, as they were held, oldest first
    /// (`rememberDeletedRow`).
    @ObservationIgnored var deletedRows: [(key: String, row: RepoRecord)] = []
    /// The unsaved-private toast on screen, said once while it shows. It
    /// outlives a reset, as the toast does.
    @ObservationIgnored var unsavedToast: (id: Int, words: String)?

    // Actions.
    /// Connected trackers with a sync under way.
    @ObservationIgnored var syncing = SourceCounts()
    /// What the account's other apps were read to hold, for a few minutes
    /// (`AppSuggestionsModel`).
    @ObservationIgnored var otherApps = OtherAppsKept()
    /// Trackers told to count another way, and not counted again yet. In the
    /// snapshot too: the next launch counts them when this one ends before it
    /// could.
    @ObservationIgnored var recounts: Set<String> = []
    /// The highest level this device has said, in the snapshot and never in a
    /// record (`LevelClaim`); nil before the first.
    @ObservationIgnored public internal(set) var levelSaid: Int?
    /// The posts that are due are being sent.
    @ObservationIgnored var isSharing = false
    /// A clock being stopped: `stopClock` must not start again inside itself.
    @ObservationIgnored var isStoppingClock = false
    /// Ticks with every assignment of `entriesByTracker`; what
    /// `heldRkeys` and `lastHealthView` were built at.
    @ObservationIgnored private(set) var entriesRevision = 0
    /// `heldEntryRkeys`' cache: rkey to the tracker holding it.
    @ObservationIgnored var heldRkeys: (revision: Int, map: [String: String])?

    // Apple Health.
    @ObservationIgnored var healthSession = HealthSession()
    /// Trackers one of whose past copies the host turned down for good: it
    /// would turn down the rest, so none goes until the app is next started.
    @ObservationIgnored var healthPastRefused: Set<String> = []
    /// Ticks when something of the past changed that nothing else tells: the
    /// host's pause, what Apple Health was found to share.
    var healthPastRevision = 0
    @ObservationIgnored var lastHealthView: HealthView?
    /// What the widgets' snapshot was last made from.
    @ObservationIgnored let glance = GlanceMemory()

    // MARK: Building it

    public convenience init(services: any StoreServices, outbox: Outbox, snapshots: SnapshotCache,
                            kv: any KeyValueStore, sync: SyncStatus, toasts: ToastCenter, spaces: SpaceStore,
                            device: CheckinDeviceStore, shares: ShareLedger, compose: ComposeRequests, links: AppLinks,
                            clock: any StoreClock, ids: any IDSource, connectivity: any ConnectivityProvider,
                            health: StoreHealth? = nil, haptic: @escaping @MainActor (HapticIntent) -> Void) {
        self.init(services: services, outbox: outbox, snapshots: snapshots, kv: kv, sync: sync, toasts: toasts,
                  spaces: spaces, device: device, shares: shares, compose: compose, links: links, clock: clock,
                  ids: ids, connectivity: connectivity, timers: SystemStoreTimers(), health: health, haptic: haptic)
    }

    init(services: any StoreServices, outbox: Outbox, snapshots: SnapshotCache, kv: any KeyValueStore,
         sync: SyncStatus, toasts: ToastCenter, spaces: SpaceStore, device: CheckinDeviceStore, shares: ShareLedger,
         compose: ComposeRequests, links: AppLinks, clock: any StoreClock, ids: any IDSource,
         connectivity: any ConnectivityProvider, timers: any StoreTimers, health: StoreHealth? = nil,
         haptic: @escaping @MainActor (HapticIntent) -> Void) {
        self.services = services
        self.outbox = outbox
        self.snapshots = snapshots
        self.kv = kv
        self.sync = sync
        self.toasts = toasts
        self.spaces = spaces
        self.device = device
        self.shares = shares
        self.compose = compose
        self.links = links
        self.clock = clock
        self.ids = ids
        self.connectivity = connectivity
        self.timers = timers
        self.health = health ?? StoreHealth()
        self.haptic = haptic
        spaces.onChange { [weak self] in self?.spacesChanged() }
    }

    // MARK: Every action's helpers

    /// No account bound. Every mutation a page can reach asks this before it
    /// changes anything (§1.19, C-97): its op would be dropped, and the page
    /// would show a follow or a log that never happened. It refuses without a
    /// word: the control that asked shouldn't be there.
    var noAccount: Bool { did == nil }

    /// `isOnline()`.
    public var isOnline: Bool { connectivity.isOnline }

    /// `nowIso()`.
    var nowIso: String { ISOTime.string(clock.now()) }

    /// JS `Date.now()`: an op's `ts`.
    var nowMs: Int { JSEpoch.ms(clock.now()) }

    /// A record as the store keeps it before the host has it: at the URI it
    /// will have, in the repo it will be kept in.
    ///
    /// - Parameter author: the account, when the caller already holds it.
    func record(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject, space: String? = nil,
                cid: String? = nil, author: String? = nil) -> RepoRecord {
        let owner = author ?? did ?? ""
        let uri = space.flatMap {
            SpaceURI.buildRecord(spaceUri: $0, authorDid: owner, collection: collection.nsid, rkey: rkey)
        } ?? buildAtUri(did: owner, collection: collection.nsid, rkey: rkey)
        return RepoRecord(uri: uri, rkey: rkey, cid: cid, collection: collection.nsid, space: space, value: value)
    }

    /// `syncGraph`: a new one only when an answer in it changed, so a load that
    /// brought the same records again has no feed read again.
    private func countGraph() {
        let next = BskyGraph.People(follows: follows, blocks: blocks, settings: graphSettings, held: bsky)
        if next != graph { graph = next }
    }

    /// Every record slice at once: what a snapshot saves and a load merges
    /// over.
    var slices: RecordSlices {
        get {
            var out = RecordSlices()
            out.trackers = trackers
            out.entriesByTracker = entriesByTracker
            out.folders = folders
            out.challenges = challenges
            out.participations = participations
            out.follows = follows
            out.likes = likes
            out.blocks = blocks
            out.dashboards = dashboards
            out.widgets = widgets
            out.checkinRecords = checkinRecords
            out.entryParts = entryParts
            out.folderParts = folderParts
            out.preferences = preferences
            out.progress = progress
            out.referral = referral
            out.profile = profile
            out.checkins = checkins
            return out
        }
        set {
            trackers = newValue.trackers
            entriesByTracker = newValue.entriesByTracker
            folders = newValue.folders
            challenges = newValue.challenges
            participations = newValue.participations
            follows = newValue.follows
            likes = newValue.likes
            blocks = newValue.blocks
            dashboards = newValue.dashboards
            widgets = newValue.widgets
            checkinRecords = newValue.checkinRecords
            entryParts = newValue.entryParts
            folderParts = newValue.folderParts
            preferences = newValue.preferences
            progress = newValue.progress
            referral = newValue.referral
            profile = newValue.profile
            checkins = newValue.checkins
        }
    }

    /// `persist()`: this device's snapshot of the account, as the state is
    /// now. The file is written a moment later (`SnapshotCache`), and at once
    /// by `persistNow`.
    func persist() {
        guard let did, mayWrite(did) else { return }
        snapshots.save(snapshot, did: did)
    }

    /// The same after a load, which writes only what the file doesn't say.
    func persistLoaded() {
        guard let did, mayWrite(did) else { return }
        snapshots.saveLoaded(snapshot, did: did)
    }

    /// The account's records as they are kept on this device: what a file of
    /// the whole account is made from.
    public var snapshot: StoreSnapshot { StoreSnapshot(slices, runningTimer: runningTimer, known: known, recounts: recounts, levelSaid: levelSaid) }

    /// Writes the snapshot, Apple Health's figures, and what the outbox's log
    /// misses, now: the app is leaving the screen.
    public func persistNow() {
        outbox.store()
        snapshots.persistNow()
        health.overlay.persistNow()
    }
}
