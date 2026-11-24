import Foundation
import Observation

// state/trackerStore.js (02 §0, §1.1, §1.2, §3.4, §3.7): the optimistic,
// offline-first store of the signed-in account's own records.
//
// Every mutation changes the state at once, writes a snapshot for the next
// cold paint (`persist`), and queues one durable op per record in the outbox
// (`enqueue`); a debounced flush drains the outbox to the PDS while the
// device is online (`TrackerStore+Drain.swift`). The account is bound and
// let go, and the store kept in step with the PDS, in
// `TrackerStore+Lifecycle.swift`.
//
// This file is the class: the observed state (the JS `state`, one property
// per key of `INITIAL_STATE`), the JS module's private variables as
// instance state, the initializer, and the helpers every action file uses
// (`noAccount`, `persist`, the slices as one value, background work). A
// Swift extension cannot hold a stored property, so the state every file of
// the store keeps is declared here; a unit that adds one adds it here and
// clears it in `reset` as resetTrackers does.

/// The signed-in account's trackers, entries and the records around them,
/// as this device holds them.
///
/// Observed state is set only by the store (`internal(set)`: the action
/// files are extensions in other files). What the JS keeps in module
/// variables (the account, the generations, the journal, the refusals) is
/// `@ObservationIgnored` instance state.
@MainActor @Observable public final class TrackerStore {
    // MARK: - Observed state (02 §1.2, INITIAL_STATE)

    /// `idle` before an account is bound; `loading` with nothing painted;
    /// `ready` from a snapshot or a load that landed; `error` when the first
    /// load failed with nothing painted. It stays `error` through every
    /// retry until one lands.
    public internal(set) var status: LoadStatus = .idle
    /// Every tracker, newest first (`byNewest`).
    public internal(set) var trackers: [TrackerRef] = []
    /// Each tracker's entries by its URI, each list `byEntryTime`. After a
    /// load a tracker with no entries has no key; an optimistic delete
    /// leaves `[]` until the next load. Read a missing key and `[]` alike.
    public internal(set) var entriesByTracker: [String: [EntryRef]] = [:]
    public internal(set) var folders: [FolderRef] = []
    public internal(set) var challenges: [ChallengeRef] = []
    public internal(set) var participations: [ParticipantRef] = []
    public internal(set) var follows: [FollowRef] = []
    public internal(set) var likes: [LikeRef] = []
    public internal(set) var blocks: [BlockRef] = []
    public internal(set) var dashboards: [DashboardRef] = []
    public internal(set) var widgets: [WidgetRef] = []
    /// The five singletons at the key `self`. nil is "absent" or "not
    /// read": `known` tells the two apart.
    public internal(set) var preferences: PreferencesRef?
    public internal(set) var progress: ProgressRef?
    public internal(set) var referral: ReferralRef?
    public internal(set) var profile: ProfileRef?
    /// The one running clock, or nil.
    public internal(set) var runningTimer: RunningClock?
    /// Sessions two devices stopped from one start
    /// (`Analytics.findSessionConflicts`); worked out again, never stored.
    public internal(set) var timerConflicts: [SessionConflict] = []
    /// The account a `?ref=` link named, waiting for a yes or a no.
    public internal(set) var pendingReferrer: PendingReferrer?
    public internal(set) var checkins: CheckinsRef?
    /// Check-in occurrences, `byOccurrence`.
    public internal(set) var checkinRecords: [OccurrenceRef] = []
    /// When the last load this session came back with every read whole;
    /// never from the snapshot.
    public internal(set) var loadedAt: Date?
    /// When the last load this session came back at all (whole, partial or
    /// failed).
    public internal(set) var settledAt: Date?
    /// The message of a failed first load; a retry that fails again
    /// replaces it with its own.
    public internal(set) var error: String?
    /// A load that started from `error` is running (02 §2.5). Never stored.
    public internal(set) var retrying = false
    /// The at:// URIs (the space form for a tracker in a space) of the
    /// trackers whose put the server refused for good this session, each
    /// once, in the order their writes were noted (02 §1.18). Never stored.
    public internal(set) var refused: [String] = []
    /// The singleton slices the PDS confirmed (a record, or absent), by a
    /// load this session or as of the snapshot. Observed: `checkinsKnown`
    /// reads it.
    public internal(set) var known: Set<SingletonSlice> = []

    // MARK: - What the store calls (handed in)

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
    @ObservationIgnored let clock: any StoreClock
    @ObservationIgnored let ids: any IDSource
    @ObservationIgnored let connectivity: any ConnectivityProvider
    @ObservationIgnored let haptic: @MainActor (HapticIntent) -> Void
    @ObservationIgnored let log: LogSink
    /// `setTimeout`: the flush's debounce (00 §6.4 pitfall 47).
    @ObservationIgnored let timers: any StoreTimers

    // MARK: - The account (02 §1.1)

    /// `did`: the signed-in account, nil signed out (`noAccount`).
    @ObservationIgnored var did: String?
    /// `myHandle`: its handle, for share text and the referral `ref`.
    @ObservationIgnored var myHandle: String?
    /// `loadedFor`: the account `initialize` last bound.
    @ObservationIgnored var loadedFor: String?
    /// `sessionGen`: bumped by `reset`. Every async path reads it before an
    /// `await` and drops its result when it moved.
    @ObservationIgnored var sessionGen = 0

    // MARK: - Loads (02 §1.1, §2.5, §2.6)

    /// `writeClock`, `journal`, `activeLoads`, `_loadToken`.
    @ObservationIgnored var journal = LoadJournal()
    /// `loadSeq` / `appliedLoadSeq`: the newest load to land wins.
    @ObservationIgnored var loadSeq = 0
    @ObservationIgnored var appliedLoadSeq = 0
    /// `retries`: loads in flight that started from `error`; `retrying`
    /// while it is above 0.
    @ObservationIgnored var retries = 0
    /// `timerEpoch`: bumped on every change this device makes to the
    /// running clock; a load that saw it move keeps the clock it has.
    @ObservationIgnored var timerEpoch = 0
    /// `_lastSpaceKey`: the last `${supported}:${spaceUris}` the spaces
    /// observer saw.
    @ObservationIgnored var lastSpaceKey: String?
    /// `_spaceTrackerReads`: per space, the tracker collections the last
    /// applied load read whole there.
    @ObservationIgnored var spaceTrackerReads: [String: Set<String>] = [:]
    /// `_spaceFailStreak`.
    @ObservationIgnored var spaceFailStreak = SpaceMerge.FailStreaks()
    /// `_lastResyncAt`: when the last resync started, in JS milliseconds
    /// (0 before the first), for the foreground resync's floor.
    @ObservationIgnored var lastResyncAt: Double = 0

    // MARK: - The clock (02 §1.1, §2.8)

    /// `stopping`: a stop is running (`stopClock`).
    @ObservationIgnored var stopping = false

    // MARK: - The drain (02 §1.1, §1.18, §3.7)

    /// `_flushP`: the drain in flight, which a re-entrant `flush()` waits
    /// for. `id` tells a drain's own completion from a later one's.
    @ObservationIgnored var drainTask: (id: Int, task: Task<Bool, Never>)?
    @ObservationIgnored var drainCount = 0
    /// `_flushTimer`.
    @ObservationIgnored var flushTimer: StoreTimer?
    /// `_refused`: by op key, the tracker URI its put was refused for, in
    /// the order the keys were noted (a key noted again keeps its place).
    @ObservationIgnored var refusedWrites = OrderedOpMap<RefusedWrite>()
    /// `_deletedTrackers`: trackers deleted this session. URIs are told
    /// apart by code unit, as a JS `Set` tells strings apart.
    @ObservationIgnored var deletedTrackers: Set<OutboxKey> = []
    /// `_claimed`: refusals a screen has claimed.
    @ObservationIgnored var claimed: Set<OutboxKey> = []
    /// `_dropped`: the dropped-write toast on screen.
    @ObservationIgnored var dropped = DroppedToast()

    // MARK: - Background work

    /// What the store started and does not wait for (the JS's
    /// `x().catch(() => {})`), by a number of its own.
    @ObservationIgnored private var background: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var backgroundCount = 0

    // MARK: - Making one

    /// The store over what it is handed (the composition root, 00 §3.15).
    /// Nothing is bound until `initialize(did:handle:)`: until then every
    /// mutation refuses (`noAccount`).
    ///
    /// `haptic` is the app's feedback for a tap the store makes (02 §2.21);
    /// `log` gets a line for each write the drain drops.
    // HOOK(3p): 00 §3.17's `health: (any HealthSource)?` and
    // `healthDevice: HealthDeviceStore` parameters.
    public convenience init(services: any StoreServices, outbox: Outbox, snapshots: SnapshotCache, kv: any KeyValueStore,
                            sync: SyncStatus, toasts: ToastCenter, spaces: SpaceStore, device: CheckinDeviceStore,
                            shares: ShareLedger, compose: ComposeRequests, clock: any StoreClock, ids: any IDSource,
                            connectivity: any ConnectivityProvider, log: LogSink = .silent,
                            haptic: @escaping @MainActor (HapticIntent) -> Void) {
        self.init(services: services, outbox: outbox, snapshots: snapshots, kv: kv, sync: sync, toasts: toasts, spaces: spaces,
                  device: device, shares: shares, compose: compose, clock: clock, ids: ids, connectivity: connectivity, log: log,
                  timers: SystemStoreTimers(), haptic: haptic)
    }

    /// With timers of the caller's own: a test that moves time by hand.
    init(services: any StoreServices, outbox: Outbox, snapshots: SnapshotCache, kv: any KeyValueStore,
         sync: SyncStatus, toasts: ToastCenter, spaces: SpaceStore, device: CheckinDeviceStore,
         shares: ShareLedger, compose: ComposeRequests, clock: any StoreClock, ids: any IDSource,
         connectivity: any ConnectivityProvider, log: LogSink, timers: any StoreTimers,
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
        self.clock = clock
        self.ids = ids
        self.connectivity = connectivity
        self.log = log
        self.timers = timers
        self.haptic = haptic
        // subscribeSpaces (trackerStore.js 687-699): a load when the set of
        // spaces changes (`spacesChanged`, TrackerStore+Load.swift).
        spaces.onChange { [weak self] in self?.spacesChanged() }
    }

    // MARK: - The no-account guard (02 §1.19)

    /// `noAccount`: no account is bound (signed out: `initialize` never
    /// ran, or `reset` let it go). Every mutation a page can reach asks
    /// this first and returns its failure value before any change: state,
    /// snapshot, outbox, haptic or toast. An async one returns before its
    /// first `await`.
    var noAccount: Bool {
        did == nil
    }

    // MARK: - The state as one value

    /// `INITIAL_STATE`, as `set({ ...INITIAL_STATE })` puts it back.
    func setInitialState() {
        status = .idle
        setSlices(LocalOverlay.Slices())
        runningTimer = nil
        timerConflicts = []
        pendingReferrer = nil
        loadedAt = nil
        settledAt = nil
        error = nil
        retrying = false
        refused = []
    }

    /// The sixteen slices a load sets and the overlay changes, as they are.
    var slices: LocalOverlay.Slices {
        LocalOverlay.Slices(trackers: trackers, entriesByTracker: entriesByTracker, folders: folders, challenges: challenges,
                            participations: participations, follows: follows, likes: likes, blocks: blocks,
                            dashboards: dashboards, widgets: widgets, checkinRecords: checkinRecords, preferences: preferences,
                            progress: progress, referral: referral, profile: profile, checkins: checkins)
    }

    /// `set({ ...slices })`.
    func setSlices(_ slices: LocalOverlay.Slices) {
        trackers = slices.trackers
        entriesByTracker = slices.entriesByTracker
        folders = slices.folders
        challenges = slices.challenges
        participations = slices.participations
        follows = slices.follows
        likes = slices.likes
        blocks = slices.blocks
        dashboards = slices.dashboards
        widgets = slices.widgets
        checkinRecords = slices.checkinRecords
        preferences = slices.preferences
        progress = slices.progress
        referral = slices.referral
        profile = slices.profile
        checkins = slices.checkins
    }

    // MARK: - The snapshot (02 §3.6)

    /// What `persist()` writes: every slice as it is held (a list always,
    /// an empty one too, so it paints next time; a singleton or the clock
    /// as nil when there is none), and `known` in `SingletonSlice.allCases`
    /// order (the JS writes its `Set`'s order; the order means nothing).
    var snapshot: StoreSnapshot {
        StoreSnapshot(trackers: trackers, entriesByTracker: entriesByTracker, folders: folders, challenges: challenges,
                      participations: participations, follows: follows, likes: likes, blocks: blocks, dashboards: dashboards,
                      widgets: widgets, preferences: preferences, progress: progress, referral: referral, profile: profile,
                      runningTimer: runningTimer, checkins: checkins, checkinRecords: checkinRecords,
                      known: SingletonSlice.allCases.filter(known.contains).map(\.rawValue))
    }

    /// `persist()`: the snapshot of the bound account, for the next cold
    /// paint. Signed out there is nothing to write and no account to write
    /// it under. The write itself is the cache's, a moment later and off
    /// the main actor (`SnapshotCache.write`).
    func persist() {
        guard let did else { return }
        snapshots.write(snapshot, did: did)
    }

    /// The snapshot written now, before the call returns: the app calls it
    /// as it goes to the background (`scenePhase == .background`, 02 §3.9),
    /// so a write still waiting is not lost if the app is then ended.
    public func persistNow() {
        persist()
        snapshots.flushNow()
    }

    // MARK: - Background work

    /// Starts `work` without waiting for it, as the JS starts a promise it
    /// does not await. The store keeps the task until it ends, so a test
    /// can wait for everything the store set going (`backgroundWork()`).
    @discardableResult
    func spawn(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        backgroundCount += 1
        let id = backgroundCount
        let task = Task { @MainActor in
            await work()
            self.background[id] = nil
        }
        background[id] = task
        return task
    }

    /// Waits until nothing the store started on its own is running: no
    /// background task (those it starts meanwhile included) and no drain.
    /// A debounce that has not fired yet is not waited for. For the tests.
    func backgroundWork() async {
        while true {
            if let next = background.values.first {
                await next.value
            } else if let drain = drainTask?.task {
                _ = await drain.value
            } else {
                return
            }
        }
    }
}

// MARK: - The drain's small types

/// One `_refused` entry: the op key and the tracker URI it was noted for.
struct RefusedWrite: Sendable, Hashable {
    var key: String
    var uri: String
}

/// `_dropped`: the dropped-write toast on screen (its toast id, 0 for
/// none), the count it says, and the refused trackers it counts, so a
/// claim can take one back out.
struct DroppedToast: Sendable, Hashable {
    var id = 0
    var count = 0
    var uris: [String] = []
}
