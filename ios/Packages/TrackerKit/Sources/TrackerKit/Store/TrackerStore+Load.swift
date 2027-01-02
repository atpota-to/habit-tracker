// Reading the account (docs/ios/port/02-store.md §2.5, §2.6, §2.9, §2.10,
// vectors §5.18, §5.24, §5.26; `src/state/trackerStore.js#load`,
// `#mergeSpaceData`, `#subscribeSpaces`, `#settleClock`, `#commitClockAt`).
//
// A read that fails is never read as "none" (web architecture rule 9): it
// keeps what the store holds, and the load counts as partial, so `loadedAt`
// doesn't move. Only a failed read of the entries fails the whole load.

import Foundation

public extension TrackerStore {
    /// Reads every record the account has and lays this device's own writes
    /// over them. Offline there is nothing to read: a painted snapshot stands,
    /// and without one the store stays `loading` rather than call an account
    /// it never read empty.
    ///
    /// The public records may come straight from the account's host, which
    /// asks nobody whether the session still stands. So it is asked beside
    /// them, and where it was refused nothing of the load is applied: an
    /// account emptied elsewhere would read as one with nothing in it.
    ///
    /// - Parameter launch: the first load of an account just bound, whose
    ///   session was asked about a moment ago.
    func load(launch: Bool = false) async {
        guard let did, isOnline, mayWrite(did) else { return }
        let retry = status == .error
        if retry {
            retries += 1
            if !retrying { retrying = true }
        } else if status != .ready {
            status = .loading
            error = nil
        }
        let generation = generation
        loadSeq += 1
        let seq = loadSeq
        let token = journal.beginLoad()
        let clockEpoch = timerEpoch
        do {
            // First: the answer a launch may still wait for is the one that
            // says where the account's host is.
            guard await sessionStands() else { throw XRPCError.sessionEnded }
            guard generation == self.generation else { return }
            let one = await services.forOneLoad(of: did)
            guard generation == self.generation else { return }
            let stands = launch ? nil : one.stands.map { ask in Task { await ask() } }
            let reads = try await readAll(did: did, generation: generation, services: one.services, stands: stands)
            if let stands, !(await stands.value) {
                throw XRPCError.sessionEnded
            }
            if generation == self.generation {
                await land(reads, did: did, seq: seq, token: token, clockEpoch: clockEpoch)
            }
        } catch {
            if generation == self.generation { loadFailed(error) }
        }
        // The journal is the session's: after a reset this token is not in it.
        guard generation == self.generation else { return }
        journal.endLoad(token)
        if retry {
            retries = max(0, retries - 1)
            if retries == 0, retrying { retrying = false }
        }
    }
}

extension TrackerStore {
    /// `loadFailed`: what is painted stays up, and the screens say that it may
    /// be out of date.
    func loadFailed(_ error: any Error) {
        if status != .ready {
            status = .error
            self.error = XRPCError(error).message
        }
        settledAt = clock.now()
    }
}

/// What the reads of one load brought back.
private struct LoadReads {
    /// The public repo's records, the store's own where a read failed.
    var base = RecordSlices()
    /// A read failed.
    var partial = false
    /// The singletons whose read came back, a record or none.
    var confirmed: Set<SingletonSlice> = []
    /// The public tracker collections whose read came back.
    var trackersRead: Set<String> = []
    /// The occurrences came from the host, not from the store.
    var occurrencesRead = false
    var clock = ClockResolution.Read.failed
}

private extension TrackerStore {
    // MARK: The reads

    /// Every read at once. Throws the entries' failure as soon as it comes;
    /// the rest are left to finish and are dropped. `stands`: nothing is shown
    /// before it says so.
    func readAll(did: String, generation: Int, services: any StoreServices, stands: Task<Bool, Never>?) async throws -> LoadReads {
        func read<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) -> Task<Result<T, any Error>, Never> {
            Task {
                do { return .success(try await work()) } catch { return .failure(error) }
            }
        }
        // What a failed read keeps, as it was when the load began: a write
        // made since is laid over it. The public records only, since the
        // spaces' are merged after.
        let held = slices
        func own(_ slice: ListSlice) -> Task<Result<[RepoRecord], any Error>, Never> {
            read { try await services.loadOwnCollection(did: did, collection: slice.collection) }
        }
        let trackerReads = Substrate.allCases.map { substrate in
            Task { () -> (list: [RepoRecord], failed: Bool) in
                do {
                    return (try await services.loadTrackers(did: did, substrate: substrate), false)
                } catch {
                    return (trackers.filter { $0.substrate == substrate && $0.spaceURI == nil }, true)
                }
            }
        }
        let entries = read { try await services.loadEntriesByTracker(did: did) }
        let publicSlices: [ListSlice] = [.folders, .challenges, .participations]
        let setup = read { try await services.loadSingleton(did: did, collection: .checkins) }
        let occurrences = read { try await services.loadCheckinRecords(did: did) { try? await setup.value.get()?.value } }
        let lists = (publicSlices + [.follows, .likes, .blocks, .dashboards, .widgets]).map { (slice: $0, read: own($0)) }
            + [(slice: .checkinRecords, read: occurrences)]
        // With nothing painted yet the preferences go up the moment they are
        // read, long before the rest: an `onboardedAt` tells the gate that
        // first run won't open, and the account's theme applies.
        let early = status == .loading
        let preferences = Task { () -> Result<RepoRecord?, any Error> in
            do {
                let record = try await services.loadSingleton(did: did, collection: .preferences)
                if early, let record, await stands?.value ?? true, generation == self.generation, status == .loading { self.preferences = record }
                return .success(record)
            } catch { return .failure(error) }
        }
        let singletons = SingletonSlice.allCases.map { slice in
            (slice: slice, read: slice == .preferences ? preferences : slice == .checkins ? setup : read {
                try await services.loadSingleton(did: did, collection: slice.collection)
            })
        }
        let timer = read { try await services.loadSingleton(did: did, collection: .timer) }

        var out = LoadReads()
        out.base.entriesByTracker = try await entries.value.get()
        for (substrate, read) in zip(Substrate.allCases, trackerReads) {
            let (list, failed) = await read.value
            out.base.trackers += list
            if failed { out.partial = true } else { out.trackersRead.insert(substrate.collection.nsid) }
        }
        out.base.trackers = out.base.trackers.newestFirst()
        for (slice, read) in lists {
            switch await read.value {
            case .success(let list):
                out.base[slice] = list
                if slice == .checkinRecords { out.occurrencesRead = true }
            case .failure:
                out.partial = true
                out.base[slice] = publicSlices.contains(slice) ? held[slice].filter { $0.spaceURI == nil } : held[slice]
            }
        }
        for (slice, read) in singletons {
            switch await read.value {
            case .success(let record):
                out.base[slice] = record
                out.confirmed.insert(slice)
            case .failure:
                out.partial = true
            }
        }
        switch await timer.value {
        case .success(let record): out.clock = record.map { .value($0.value) } ?? .absent
        case .failure: out.partial = true
        }
        return out
    }

    // MARK: Landing

    func land(_ reads: LoadReads, did: String, seq: Int, token: LoadJournal.Token, clockEpoch: Int) async {
        // The spaces `mergeSpaces` is about to read.
        let generation = generation, spacesAt = spaceFacts.support == .unknown ? nil : spaceKey
        guard let merged = await mergeSpaces(reads.base, did: did), generation == self.generation,
              seq >= appliedLoadSeq else { return }
        // Nothing below suspends, so nothing local can slip in.
        appliedLoadSeq = seq
        resyncs.spacesRead = spacesAt
        let partial = reads.partial || merged.partial
        dropWritten(merged.slices.entriesByTracker, spacesRead: merged.entriesRead, did: did)
        let local = journal.localWrites(for: token, queued: outbox.ops(for: did))
        if reads.occurrencesRead { noteOccurrencesSeen(reads.base.checkinRecords, local: local) }

        var landed = merged.slices
        // Read as the load lands: a `confirmSingleton` may have filled one in
        // meanwhile.
        for slice in SingletonSlice.allCases where !reads.confirmed.contains(slice) { landed[slice] = slices[slice] }
        // A row's part a refusal dropped stays out of a load that couldn't
        // read the parts, even one whose reads came back before the refusal.
        // A part queued since is laid over.
        if !merged.partsRead, !partsDropped.isEmpty {
            landed.entryParts.removeAll { partsDropped.contains(PartBackstop.rkey(of: $0) ?? "") }
        }
        landed = LocalOverlay.overlay(landed, with: local, did: did)

        // The parts of trackers and folders that are gone, deleted where the
        // personal space couldn't be reached. Only a load that read all of it
        // leaves them out: what wasn't read is not gone. The next such load
        // that finds one gone too deletes it (`StrayParts`).
        var goneParts: [RepoRecord] = [], goneFolderParts: [RepoRecord] = []
        if merged.partsRead, !partial {
            let strays = PartBackstop.partsOfGoneTrackers(landed.entryParts,
                                                          trackers: landed.trackers + merged.slices.trackers, did: did)
            goneParts = strayParts.stillGone(strays, load: seq, newest: loadSeq)
            landed.entryParts.remove(strays)
        }
        if merged.folderPartsRead, !partial {
            let strays = Areas
                .partsOfGoneFolders(landed.folderParts, folders: landed.folders + merged.slices.folders, did: did)
                .filter { !areasDeletedHere.contains(PartBackstop.rkey(of: $0) ?? "") }
            goneFolderParts = strayFolderParts.stillGone(strays, load: seq, newest: loadSeq)
            landed.folderParts.remove(strays)
        }
        // After the overlay, which rebuilds a queued row from its public
        // record alone. A part whose entry is gone is kept, joined to nothing
        // and never deleted: that entry may still be on its way.
        landed.entriesByTracker = FieldPrivacy.joinEntryParts(landed.entriesByTracker, parts: landed.entryParts,
                                                              did: did, trackers: landed.trackers)

        let timerKey = OutboxOp.key(did: did, collection: TrackerCollection.timer.nsid, rkey: "self")
        let resolved = ClockResolution.resolve(held: runningTimer, read: reads.clock, local: local[timerKey],
                                               changedHere: timerEpoch != clockEpoch, cal: clock.cal) { isLogged($0, among: landed.entriesByTracker[$0.trackerUri]) }
        let now = clock.now()
        known.formUnion(reads.confirmed)
        trackerReads = reads.trackersRead
        dayRest = [:]
        spaceTrackerReads = merged.trackersRead
        spaceEntryReads = merged.entriesRead
        if merged.partsRead {
            partsDecidedAway = partsDecidedAway.filter { !$0.hasPrefix("\(TrackerCollection.entryPart.nsid)::") }
            partsDropped = []
            partsAt = now
        }
        if merged.folderPartsRead {
            partsDecidedAway = partsDecidedAway.filter { !$0.hasPrefix("\(TrackerCollection.folderPart.nsid)::") }
            areaPartsTaken = [:]
            folderPartsAt = now
        }
        slices = landed.sharing(slices)
        runningTimer = resolved.running
        timerConflicts = Analytics.findSessionConflicts(landed.entriesByTracker)
        if !partial { loadedAt = now }
        settledAt = now
        error = nil
        status = .ready
        persistLoaded()

        deleteParts(goneParts)
        deleteFolderParts(goneFolderParts)
        settleClock(resolved)
        Task {
            guard generation == self.generation else { return }
            await resolvePendingReferrer()
        }
        Task {
            guard generation == self.generation else { return }
            await syncAllConnections(landed.trackers)
        }
        Task {
            guard generation == self.generation else { return }
            await syncBskyGraph()
        }
        healthLoadLanded(whole: !partial)
    }

    // MARK: Spaces

    /// `mergeSpaceData`: the load with every reachable space's records in it.
    /// nil when another account was bound meanwhile.
    func mergeSpaces(_ base: RecordSlices, did: String) async -> SpaceMerge.Merged? {
        let facts = spaceFacts
        switch SpaceMerge.plan(base: base, held: slices, facts: facts) {
        case .done(let merged): return merged
        case .read(let uris):
            let generation = generation, services = services
            let reads = uris.map { uri in Task { await services.loadSpaceBundle(did: did, space: uri) } }
            var bundles: [SpaceBundle] = []
            for read in reads { bundles.append(await read.value) }
            guard generation == self.generation else { return nil }
            return SpaceMerge.merge(base: base, held: slices, facts: facts, bundles: bundles, did: did,
                                    streaks: &spaceStreaks)
        }
    }

    /// Not known yet while the probe is out, or when it got no answer.
    var spaceFacts: SpaceMerge.Facts {
        let support: SpaceMerge.Facts.Support = switch spaces.status {
        case .idle, .checking: .unknown
        case .ready, .unsupported: spaces.supported ? .on : spaces.reason == nil ? .unknown : .off
        }
        return SpaceMerge.Facts(support: support, spaces: spaces.allSpaceUris, listingFailed: spaces.error != nil)
    }

    // MARK: The clock

    /// A handoff whose tracker can't be read yet leaves both clocks as they
    /// are: the next load finds them again.
    func settleClock(_ clock: ClockResolution) {
        guard let handoff = clock.handoff else {
            if let gone = clock.drop { enqueueTimer(nil, knowing: gone) }
            return
        }
        func settle(on tracker: RepoRecord?) {
            endUnlessLogged(handoff.running, on: tracker, at: handoff.endedAt)
            if let gone = clock.drop { enqueueTimer(nil, knowing: gone) }
        }
        if let tracker = currentTracker(handoff.running.trackerUri) { return settle(on: tracker) }
        let generation = generation, epoch = timerEpoch
        Task {
            do {
                let tracker = try await clockTracker(handoff.running)
                guard generation == self.generation, epoch == timerEpoch else { return }
                settle(on: tracker)
            } catch {}
        }
    }
}

extension TrackerStore {
    /// What the store hears from `SpaceStore`. The probe runs beside the first
    /// load, which may land before it, so a change of which spaces there are
    /// loads again; that covers a space made or joined later too. A resync
    /// that is out covers the change itself when its merge comes after it;
    /// when it came before, it loads once more as it ends (`resync`).
    func spacesChanged() {
        guard did != nil, spaces.status != .checking else { return }
        let key = spaceKey
        guard key != lastSpaceKey else { return }
        let first = lastSpaceKey == nil
        lastSpaceKey = key
        // A start in the background reads nothing for them: the account's
        // first load, when it comes, takes them with it.
        guard lastResyncAt != nil else { return }
        // The load already running covers a first answer with no spaces.
        if first, spaces.allSpaceUris.isEmpty { return }
        if resyncs.stands(at: timers.now) { resyncs.spacesMoved = true } else { Task { await load() } }
    }

    /// Which spaces there are.
    var spaceKey: String { "\(spaces.supported):\(spaces.allSpaceUris.joined(separator: "|"))" }

    /// `commitClockAt`: a clock another one took over from, as a session
    /// ending where that one began. Nothing for a tracker that is gone or
    /// archived, or under a second.
    func commitClock(_ running: RunningClock, on tracker: RepoRecord? = nil, endedAt: String) {
        guard let tracker = tracker ?? currentTracker(running.trackerUri), !isArchived(tracker),
              let start = JSDate.parseMs(running.startedAt, cal: clock.cal),
              let end = JSDate.parseMs(endedAt, cal: clock.cal), end - start >= 1000 else { return }
        logSession(tracker, startedAt: running.startedAt, endedAt: endedAt, category: running.category, note: running.note)
    }
}

private extension [RepoRecord] {
    mutating func remove(_ gone: [RepoRecord]) {
        guard !gone.isEmpty else { return }
        let uris = Set(gone.map(\.uri))
        removeAll { uris.contains($0.uri) }
    }
}
