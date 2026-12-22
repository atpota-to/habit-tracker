// Which account the store holds, and when it reads it again (docs/ios/port/
// 02-store.md §1.3, §2.1, §3.6, §3.7, §3.9, vectors §5.21;
// `src/state/trackerStore.js#initTrackers`, `#resetTrackers`, `#resync`,
// `#startForegroundResync`).

import Foundation

public extension TrackerStore {
    /// `initTrackers`: binds an account. What this device saved of it is
    /// painted at once, the writes still queued for it laid over (C-43), and a
    /// resync starts. For the account already bound it only takes a handle it
    /// lacked; another one's is reset first.
    func initialize(did next: String, handle: String?) {
        guard !next.isEmpty else { return }
        if let did, did != next { reset() }
        let handle = handle.flatMap { $0.isEmpty ? nil : $0 }
        if let handle { self.handle = handle }
        guard did == nil else { return }
        did = next
        device.bind(did: next)

        let queued = outbox.ops(for: next)
        if let snapshot = snapshots.snapshot(did: next) {
            paint(snapshot, queued: queued, did: next)
        } else {
            status = .loading
        }
        // An earlier session's writes are journaled as this one's are: sent
        // while a load is out, one its reads missed still stands.
        for op in queued { journal.write(op) }
        sync.set(online: isOnline, pending: queued.count)
        startResync()
    }

    /// The snapshot, with the writes queued since laid over it. `partsAt` waits
    /// for this session's own read of the parts.
    private func paint(_ snapshot: StoreSnapshot, queued: [OutboxOp], did: String) {
        var painted = snapshot.slices
        var running = snapshot.runningTimer
        if !queued.isEmpty {
            let local = LocalWrites(queued: queued)
            painted = LocalOverlay.overlay(painted, with: local, did: did)
            joinRows(of: queued, in: &painted, did: did)
            let key = OutboxOp.key(did: did, collection: TrackerCollection.timer.nsid, rkey: "self")
            if let write = local[key], !ClockResolution.isLocal(running) {
                running = ClockResolution.clock(from: write.op.record)
            }
        }
        known = snapshot.knownSlices
        slices = painted
        runningTimer = running
        timerConflicts = Analytics.findSessionConflicts(painted.entriesByTracker)
        status = .ready
    }

    /// The overlay rebuilds a queued row from its public record alone, so each
    /// one is joined with its part again. Every other row stays as it was
    /// saved: one whose part a refusal dropped is still painted whole.
    private func joinRows(of queued: [OutboxOp], in painted: inout RecordSlices, did: String) {
        let rows = [TrackerCollection.entry.nsid, TrackerCollection.entryPart.nsid]
        let queuedRows = Set(queued.lazy.filter { rows.contains($0.collection) }.map(\.rkey))
        guard !queuedRows.isEmpty, !painted.entryParts.isEmpty else { return }
        let joined = FieldPrivacy.joinEntryParts(painted.entriesByTracker, parts: painted.entryParts, did: did,
                                                 trackers: painted.trackers)
        painted.entriesByTracker = painted.entriesByTracker.reduce(into: [:]) { out, list in
            out[list.key] = zip(list.value, joined[list.key] ?? list.value).map { queuedRows.contains($0.rkey) ? $1 : $0 }
        }
    }

    /// `resetTrackers`: forgets the account. Memory goes back to empty, and
    /// whatever is still under way for it drops what it brings. Its outbox is
    /// kept, writes to its spaces too: they are unsynced work, and go out the
    /// next time it is bound.
    ///
    /// - Parameter forgetSnapshot: signing out. Also deletes this device's
    ///   snapshot (it can hold space records, which are not public) and its
    ///   check-in times and Later, which show a routine. Without it (another
    ///   account takes its place) the snapshot is written first.
    func reset(forgetSnapshot: Bool = false) {
        if forgetSnapshot, let did {
            snapshots.remove(did: did)
            device.forgetAccount(did)
        } else {
            snapshots.persistNow()
        }
        if let did, let drain { leftPasses[did] = drain.task }
        generation += 1
        did = nil
        handle = nil
        forgetSession()
        device.bind(did: nil)

        status = .idle
        slices = RecordSlices()
        partsAt = nil
        folderPartsAt = nil
        runningTimer = nil
        timerConflicts = []
        pendingReferrer = nil
        loadedAt = nil
        settledAt = nil
        error = nil
        retrying = false
        refused = []
        known = []
        sync.set(pending: 0, syncing: false)
    }

    private func forgetSession() {
        journal = LoadJournal()
        retries = 0
        lastResyncAt = nil
        confirming = [:]
        lastSpaceKey = nil
        spaceTrackerReads = [:]
        spaceStreaks = SpaceMerge.Streaks()
        ledger.resetForSignOut()
        refusedWrites = RefusedWrites()
        flushTimer?.cancel()
        flushTimer = nil
        drain = nil
        occurrencesSeen = [:]
        partsDecidedAway = []
        partsDropped = []
        partsSwept = []
        folderPartsSwept = []
        areasDeletedHere = []
        deletedRows = []
        syncing = []
        isStoppingClock = false
        heldRkeys = nil
    }

    // MARK: Reading it again

    /// `resync`, pull to refresh: sends what is queued, then reads. In that
    /// order, so a read can't bring back what a queued write is about to
    /// change.
    func refresh() async {
        let generation = generation
        lastResyncAt = timers.now
        await flush()
        guard generation == self.generation else { return }
        await load()
    }

    private func startResync() {
        let generation = generation
        lastResyncAt = timers.now
        Task {
            guard generation == self.generation else { return }
            await refresh()
        }
    }

    /// The device went online or offline. The app sets `SyncStatus.online`
    /// first, signed in or out; back online, a bound account is read again.
    func connectivityChanged(online: Bool) {
        guard online, did != nil else { return }
        startResync()
    }

    /// `startForegroundResync`: the app is on screen again, perhaps hours
    /// after it last loaded. Reads the account again, unless anything did
    /// within `minInterval` seconds.
    func foregroundResync(minInterval: TimeInterval = 30) {
        guard did != nil, isOnline else { return }
        if let lastResyncAt, timers.now - lastResyncAt < .seconds(minInterval) { return }
        startResync()
    }
}
