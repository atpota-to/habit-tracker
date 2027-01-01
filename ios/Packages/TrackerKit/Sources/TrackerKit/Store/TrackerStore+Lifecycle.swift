// Which account the store holds, when it reads it again, and what it can say
// and forget of one it doesn't hold (docs/ios/port/02-store.md §1.3, §2.1,
// §2.30, §3.6, §3.7, §3.9, vectors §5.21, §5.37;
// `src/state/trackerStore.js#initTrackers`, `#resetTrackers`, `#resync`,
// `#startForegroundResync`, `#deviceClockOf`, `#forgetAccountOnDevice`;
// `src/hooks/useAuth.js#changesLeft`).

import Foundation

public extension TrackerStore {
    /// `initTrackers`: binds an account. What this device saved of it is
    /// painted at once, the writes still queued for it laid over (C-43), and a
    /// resync starts. For the account already bound it only takes a handle it
    /// lacked; another one's is reset first. One whose deletion has begun is
    /// never bound (docs/design/account-deletion.md §7).
    ///
    /// - Parameter reading: false where the app was started in the background
    ///   for one thing: what this device saved is painted, and the account isn't
    ///   read until something asks (`readIfUnread`, `foregroundResync`). With
    ///   nothing saved it is read all the same.
    func initialize(did next: String, handle: String?, reading: Bool = true) {
        guard !next.isEmpty else { return }
        if let did, did != next { reset() }
        guard mayWrite(next) else { return }
        let handle = handle.flatMap { $0.isEmpty ? nil : $0 }
        if let handle { self.handle = handle }
        guard did == nil else { return }
        did = next
        device.bind(did: next)
        outbox.isBack(next)

        let queued = outbox.ops(for: next)
        bsky = heldGraph(of: next)
        support = heldSupport(of: next)
        if let snapshot = snapshots.snapshot(did: next) {
            paint(snapshot, queued: queued, did: next)
        } else {
            status = .loading
        }
        // An earlier session's writes are journaled as this one's are: sent
        // while a load is out, one its reads missed still stands.
        for op in queued { journal.write(op) }
        noteOccurrencesHeld()
        sync.set(online: isOnline, pending: outbox.pending(for: next))
        // Its session has just been asked about, or is (`sessionStands`).
        if reading || status != .ready { startResync(launch: true) }
    }

    /// The first read of the account, where `initialize` left it out.
    func readIfUnread() {
        guard did != nil, lastResyncAt == nil else { return }
        startResync()
    }

    /// Reads what this device saved of an account off the main actor, before
    /// `initialize` paints it: it stands ready for an account about to be
    /// bound, and `initialize` alone reads it where it is.
    func readAhead(did: String) async {
        guard self.did != did else { return }
        await snapshots.readAhead(did: did)
    }

    /// What the gate would read of this device's copy, painted: a launch may
    /// open on it while the session is asked about (`LaunchAhead`).
    func copyAhead(of did: String) async -> OnboardingFacts? {
        guard self.did != did, let copy = await snapshots.copyAhead(did: did) else { return nil }
        return OnboardingFacts(load: LoadFacts(status: .ready, loadedAt: nil, settledAt: nil),
                               onboardedAt: copy.preferences?.preferences.onboardedAt,
                               hasTrackers: copy.trackers?.isEmpty == false, hasFolders: copy.folders?.isEmpty == false)
    }

    /// Nobody is about to be bound after all.
    func forgetReadAhead() { snapshots.forgetReadAhead() }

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
        recounts = Set(snapshot.recount ?? [])
        levelSaid = snapshot.levelSaid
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
    ///   snapshot (it can hold space records, which are not public), its
    ///   check-in times and Later, which show a routine, its Bluesky lists,
    ///   what the server said of its support, and what the outbox's log still holds of the writes it sent. Without it
    ///   (another account takes its place) the snapshot is written first.
    func reset(forgetSnapshot: Bool = false) {
        if forgetSnapshot, let did {
            snapshots.remove(did: did)
            device.forgetAccount(did)
            outbox.forgetSent(of: did)
            forgetGraph(of: did)
            forgetSupport(of: did)
        } else {
            snapshots.persistNow()
        }
        if let did, let pass = drain?.task ?? healthSession.past.sending?.task { leftPasses[did] = pass }
        generation += 1
        did = nil
        handle = nil
        forgetSession()
        device.bind(did: nil)

        status = .idle
        slices = RecordSlices()
        bsky = nil
        bskyAt = nil
        bskyFailed = false
        support = nil
        supportsHere = false
        challengesOver = []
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
        resyncs = Resyncs()
        confirming = [:]
        lastSpaceKey = nil
        trackerReads = []
        spaceTrackerReads = [:]
        spaceEntryReads = []
        dayRest = [:]
        spaceStreaks = SpaceMerge.Streaks()
        ledger.resetForSignOut()
        refusedWrites = RefusedWrites()
        flushTimer?.cancel()
        flushTimer = nil
        stopRetrying()
        writeLanded()
        drain = nil
        unclearOps = []
        clockSent = nil
        occurrencesSeen = [:]
        graphRead = nil
        graphFound = nil
        findingGraph = nil
        partsDecidedAway = []
        partsDropped = []
        strayParts = StrayParts()
        strayFolderParts = StrayParts()
        partsSwept = []
        folderPartsSwept = []
        areasDeletedHere = []
        areaPartsTaken = [:]
        deletedRows = []
        syncing = SourceCounts()
        otherApps = OtherAppsKept()
        recounts = []
        levelSaid = nil
        isSharing = false
        isStoppingClock = false
        heldRkeys = nil
        healthSession.todayTimers.values.forEach { $0.cancel() }
        healthSession.past.pause?.timer.cancel()
        healthSession = HealthSession()
        lastHealthView = nil
    }

    // MARK: Reading it again

    /// `resync`, pull to refresh: sends what is queued, then reads. In that
    /// order, so a read can't bring back what a queued write is about to
    /// change. Of an account whose session the launch has just heard is over,
    /// it does neither.
    func refresh() async { await resync(resyncs.begin(at: timers.now)) }

    /// The launch may have opened ahead of its session's check: whether that
    /// stands, waited for. True at once at any other time. Asked before
    /// anything of the account is sent or read.
    internal func sessionStands() async -> Bool {
        guard let did else { return true }
        return await services.sessionStands(did: did)
    }

    /// - Parameter launch: the first of an account just bound.
    private func startResync(launch: Bool = false) {
        let generation = generation, id = resyncs.begin(at: timers.now)
        lastResyncAt = timers.now
        Task {
            guard generation == self.generation else { return }
            await resync(id, launch: launch)
        }
    }

    private func resync(_ id: Int, launch: Bool = false) async {
        let generation = generation, landed = appliedLoadSeq
        lastResyncAt = timers.now
        guard await sessionStands() else {
            guard generation == self.generation else { return }
            _ = resyncs.end(id)
            retryLater(XRPCError.sessionEnded)
            return loadFailed(XRPCError.sessionEnded)
        }
        guard generation == self.generation else { return }
        await flush()
        guard generation == self.generation else { return }
        await load(launch: launch)
        // The spaces changed while it was out, and what is on screen was read
        // with those from before, or nothing was read at all (the load failed;
        // this is then its second try).
        while generation == self.generation, resyncs.isOut(id), resyncs.spacesMoved {
            resyncs.spacesMoved = false
            if resyncs.spacesRead != spaceKey { await load() }
        }
        guard generation == self.generation else { return }
        let cameBack = resyncs.cameBack
        if resyncs.end(id), cameBack, appliedLoadSeq == landed { startResync() }
        sendWaitingShares()
    }

    /// The device went online or offline. The app sets `SyncStatus.online`
    /// first, signed in or out; back online, a bound account is read again,
    /// but for one a start in the background hasn't read yet.
    func connectivityChanged(online: Bool) {
        guard online, did != nil, lastResyncAt != nil else { return }
        startResync()
    }

    /// `startForegroundResync`: the app is on screen again, perhaps hours
    /// after it last loaded. Reads the account again, unless anything did
    /// within `minInterval` seconds, or a read is still out: that one's answer
    /// is as new as another's would be, and when it brings none another is
    /// begun (C-325).
    func foregroundResync(minInterval: TimeInterval = 30) {
        // Thirty days after support ended may have run out meanwhile.
        countLimits()
        guard did != nil, isOnline else { return }
        if let lastResyncAt, timers.now - lastResyncAt < .seconds(minInterval) { return }
        if resyncs.stands(at: timers.now) {
            resyncs.cameBack = true
            return
        }
        startResync()
    }
}

// MARK: - Several accounts on one device

public extension TrackerStore {
    /// `changesLeft()`: sends what is queued, waiting at most `limit`, and
    /// answers what is left: how many writes leaving the account would hold
    /// back until it is bound again, and how many of them this phone can't
    /// keep. The pass itself goes on past `limit`. A past copy of Apple
    /// Health's is no change, and isn't waited for but for one on its way.
    /// None with no account.
    func changesLeft(limit: Duration = .seconds(4)) async -> ChangesLeft {
        guard let did else { return ChangesLeft() }
        unstoredAnswered = true
        await wait(atMost: limit) { await self.flush() }
        outbox.store()
        return ChangesLeft(pending: outbox.pending(for: did), unkept: outbox.unstored(for: did))
    }

    /// `unkeptChanges()`: the `unkept` of `changesLeft`, at once when
    /// everything is stored.
    func unkeptChanges() async -> Int {
        outbox.isStored ? 0 : await changesLeft().unkept
    }

    /// Waits for `work`, `limit` at most: past that it goes on by itself.
    internal func wait(atMost limit: Duration, for work: @escaping @MainActor () async -> Void) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            // Whichever comes first, once.
            var waiting: CheckedContinuation<Void, Never>? = continuation
            let goOn: @MainActor () -> Void = {
                waiting?.resume()
                waiting = nil
            }
            let timer = timers.after(limit, goOn)
            Task {
                await work()
                timer.cancel()
                goOn()
            }
        }
    }

    /// `deviceClockOf(did)`: whether a clock of that account's runs on a
    /// tracker in a space, which only this device knows of. The bound account's
    /// is the state's; another's is the one field of its snapshot, whatever the
    /// rest of the file says, and one that can't be read is none.
    func deviceClock(of other: String) -> Bool {
        if other.isEmpty { return false }
        if other == did { return isLocalClock() }
        guard let uri = snapshots.json(did: other)?["runningTimer"]?.objectValue?["trackerUri"]?.stringValue else { return false }
        return SpaceURI.isSpace(uri)
    }

    /// `forgetAccountOnDevice(did)`: another account was signed out of here, or
    /// taken off the list. Its snapshot goes, with its check-in times and
    /// Later, its Bluesky lists, what the server said of its support, and what the
    /// outbox's log holds of the writes
    /// it sent. The writes it never sent stay in the outbox, for when it signs
    /// in here again. Nothing for the bound account, whose way out is `reset`.
    func forgetAccountOnDevice(_ other: String) {
        guard !other.isEmpty, other != did else { return }
        snapshots.remove(did: other)
        device.forgetAccount(other)
        outbox.forgetSent(of: other)
        forgetGraph(of: other)
        forgetSupport(of: other)
    }
}
