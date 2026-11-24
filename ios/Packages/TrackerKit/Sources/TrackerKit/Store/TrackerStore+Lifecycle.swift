import Foundation

// trackerStore.js's lifecycle and sync (02 §1.3, §3.9): binding an account
// (initTrackers), letting it go (resetTrackers), the resync (a flush, then a
// load), and the two moments the app asks for one: connectivity coming back
// and the app coming to the foreground.
//
// The JS attaches the browser's `online` and `visibilitychange` listeners
// itself. Here the app's glue calls `connectivityChanged(online:)` from its
// `NWPathMonitor` and `foregroundResync(minInterval:)` from `scenePhase`
// (02 §3.9).

public extension TrackerStore {
    // MARK: Binding an account

    /// `initTrackers(agent, did, handle)`: binds the signed-in account.
    ///
    /// Another account bound before is let go first (`reset`), so nothing of
    /// it carries over. The handle is kept whenever one is given; the same
    /// account again changes nothing else. Then:
    /// - the device's check-in settings for the account are read
    ///   (`CheckinDeviceStore.bind`);
    /// - the account's snapshot, when one paints (`trackers` there, an empty
    ///   list too), is painted `ready`: every slice as stored, `known` as the
    ///   slices it confirmed, `timerConflicts` worked out again, and
    ///   `loadedAt`, `settledAt` and `error` empty. Over it the ops still
    ///   queued for the account are laid (`LocalOverlay`, 00 C-43: a
    ///   snapshot write lost before the app ended cannot show the account
    ///   as it was before an edit), the running clock included: a queued
    ///   `timer/self` put or delete is the clock, as it is in a load. With
    ///   no snapshot the state starts over, `loading`;
    /// - the sync words learn how many writes wait and whether the device
    ///   is online;
    /// - a resync starts (a flush, then a load), not waited for.
    ///
    /// The JS takes the agent too; here the store's `services` are the
    /// agent's calls, handed in once.
    func initialize(did next: String, handle: String?) {
        guard !next.isEmpty else { return }
        if let loadedFor, !JSText.utf8Equal(loadedFor, next) { reset() }
        did = next
        if let handle, !handle.isEmpty { myHandle = handle }
        if let loadedFor, JSText.utf8Equal(loadedFor, next) { return }
        loadedFor = next
        device.bind(did: next)

        if let cached = snapshots.read(did: next), let painted = cached.painted {
            paint(painted, did: next)
        } else {
            setInitialState()
            status = .loading
        }

        sync.set(online: connectivity.isOnline, pending: outbox.count(for: next))
        startResync()
    }

    /// `resetTrackers({ forgetSnapshot })`: lets the account go. The state
    /// is `INITIAL_STATE` again, nothing is bound, and anything still in
    /// flight for the account (a load, a drain) drops its result when it
    /// lands (`sessionGen`).
    ///
    /// `forgetSnapshot` (sign-out) also deletes this device's snapshot of
    /// the account, which can hold records of private spaces, and its
    /// check-in times and Later. The outbox is kept: its ops are the
    /// account's unsynced work, keyed by DID, and drain the next time it
    /// signs in.
    func reset(forgetSnapshot: Bool = false) {
        if forgetSnapshot, let did {
            snapshots.forget(did: did)
            device.forgetAccount(did)
        }
        sessionGen += 1
        did = nil
        myHandle = nil
        loadedFor = nil
        stopping = false
        flushTimer?.cancel()
        flushTimer = nil
        drainTask = nil
        // `_counterState.clear()`: the Swift store keeps no accumulator for
        // the counter's taps. `stepCounter` applies each tap to the state at
        // once (02 §2.13, §3.4), so nothing of a tap outlives its call.
        // HOOK(3o): `_syncing.clear()`, the connected-tracker syncs in flight.
        journal.reset()
        lastSpaceKey = nil
        lastResyncAt = 0
        known = []
        // HOOK(3n): `_occSeen.clear()`, the occurrences as this device last
        // saw them.
        // HOOK(3m): `_confirming.clear()`, the singleton reads in flight.
        spaceTrackerReads = [:]
        spaceFailStreak = SpaceMerge.FailStreaks()
        refusedWrites.removeAll()
        claimed = []
        deletedTrackers = []
        dropped = DroppedToast()
        retries = 0
        device.bind(did: nil)
        setInitialState()
        sync.set(pending: 0, syncing: false)
    }

    // MARK: Keeping in step with the PDS

    /// `refresh` (pull to refresh, Try again): the resync. Queued writes go
    /// first, so a reload cannot read back over a change not yet on the
    /// PDS.
    func refresh() async {
        await resync()
    }

    /// The tracker store's `online` listener (02 §3.9): back online, a
    /// bound account flushes and reloads, not waited for. Offline, or with
    /// no account (a public page), nothing happens here.
    ///
    /// The app sets `SyncStatus`' flag first (`sync.set(online:)`, signed
    /// in or out), so the flag is already true when the resync's drain
    /// reads it.
    func connectivityChanged(online: Bool) {
        guard online, did != nil else { return }
        startResync()
    }

    /// `startForegroundResync`'s listener: the app came to the foreground
    /// (`scenePhase == .active`). A bound account, online, resyncs when no
    /// resync (launch, reconnect, pull to refresh, this) started in the last
    /// `minInterval` seconds, not waited for. The JS's default is
    /// `FOREGROUND_RESYNC_MIN_MS` (`StoreConstants.foregroundResyncMinInterval`).
    func foregroundResync(minInterval: TimeInterval = 30) {
        guard did != nil, connectivity.isOnline else { return }
        guard !(JSTime.ms(clock.now()) - lastResyncAt < minInterval * 1000) else { return }
        startResync()
    }
}

extension TrackerStore {
    /// `resync()`: push the queued writes, then read the PDS back (the
    /// order matters: a load before the flush could read a record from
    /// before a change still queued, and `load()` waits for the flush in
    /// flight, so a clock just started is on the PDS before it is read).
    ///
    /// When the drain it waited for could not take a refused write out of
    /// the outbox, the resync stops there, with no load: the JS's drain
    /// rejects at that `deleteOpIf`, and so do `flush()` and the resync
    /// awaiting it (02 §2.4).
    func resync() async {
        lastResyncAt = JSTime.ms(clock.now())
        await flushThenLoad()
    }

    /// `resync()` started and not waited for (`resync()` and
    /// `resync().catch(() => {})` in the JS). The time is taken now, as the
    /// JS takes it before its first `await`, so a foreground resync asked
    /// for in the same turn finds it and does not start a second.
    func startResync() {
        lastResyncAt = JSTime.ms(clock.now())
        spawn { await self.flushThenLoad() }
    }

    private func flushThenLoad() async {
        guard await drained() else { return }
        await load()
    }

    /// The paint from a snapshot (`initTrackers`' `set({ status: 'ready',
    /// … })`), then the ops still queued laid over it (00 C-43).
    ///
    /// The JS writes its snapshot before it queues an op, so the two never
    /// disagree; here the snapshot write waits (`SnapshotCache`) and the op
    /// does not, so the app can end in between. `LocalOverlay` leaves the
    /// clock out, as a load does, which settles it against the queued
    /// `timer/self` op instead (`ClockResolution`). The paint does the same
    /// with no read: a queued put is the clock, a queued delete none, and a
    /// clock kept on this device (which writes no singleton) stands. Only
    /// the clock is taken: no handoff and no delete of the singleton, as
    /// the session of a clock so replaced is already queued.
    func paint(_ painted: StoreSnapshot, did: String) {
        known = painted.knownSlices
        var slices = LocalOverlay.Slices(
            trackers: painted.trackers ?? [], entriesByTracker: painted.entriesByTracker ?? [:], folders: painted.folders ?? [],
            challenges: painted.challenges ?? [], participations: painted.participations ?? [], follows: painted.follows ?? [],
            likes: painted.likes ?? [], blocks: painted.blocks ?? [], dashboards: painted.dashboards ?? [],
            widgets: painted.widgets ?? [], checkinRecords: painted.checkinRecords ?? [], preferences: painted.preferences,
            progress: painted.progress, referral: painted.referral, profile: painted.profile, checkins: painted.checkins)
        let queued = outbox.ops(for: did).map { LoadJournal.LocalWrite(op: $0, queued: true) }
        if !queued.isEmpty { slices = LocalOverlay.overlayLocalWrites(slices, local: queued, did: did) }
        status = .ready
        setSlices(slices)
        let timerKey = OutboxOp.key(did: did, collection: TrackerCollection.timer.nsid, rkey: "self")
        if let op = outbox.op(forKey: timerKey) {
            runningTimer = ClockResolution.resolve(current: painted.runningTimer, read: .absent,
                                                   local: LoadJournal.LocalWrite(op: op, queued: true), epochMoved: false,
                                                   cal: clock.cal).running
        } else {
            runningTimer = painted.runningTimer
        }
        timerConflicts = Analytics.findSessionConflicts(slices.entriesByTracker)
        loadedAt = nil
        settledAt = nil
        error = nil
    }
}
