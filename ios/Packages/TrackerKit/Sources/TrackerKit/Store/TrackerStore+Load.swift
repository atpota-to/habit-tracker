import Foundation

// trackerStore.js's load (02 §1.4, §2.5 to §2.8, §2.10): every collection of
// the account read again from the PDS, the local writes laid back over what
// came back (the journal and the overlay), the running clock settled against
// the outbox, and the spaces observer that loads again when the set of
// spaces changes.
//
// The reads run side by side, as `Promise.all` runs them: each is a task of
// its own on the main actor, and only the entries read can fail the load.
// The load waits for that one first, so a failed entries read ends the load
// at once, as `Promise.all` rejects at once; the other reads go on and their
// answers are not used (the early preferences publish still looks at its
// own, and finds the store no longer `loading`).
//
// Where the JS load calls into code a later unit owns, the call is left out
// with a HOOK comment naming the unit: the occurrence bookkeeping (3n), the
// pending referrer (3m), connected-tracker sync and the space merge from the
// network (3o), and Apple Health's pass (3p).

public extension TrackerStore {
    /// `load()` (02 §2.5): reads the account's records from the PDS and
    /// makes them the store's, keeping every local write the reads may have
    /// missed.
    ///
    /// - With no account, or offline, nothing happens: the status stays what
    ///   it is (a painted snapshot `ready`, `loading` with none, `error`).
    /// - From `error` (a first load failed) the status stays `error` and
    ///   `retrying` is true while this or any other load from `error` runs:
    ///   `loading` would take the app back to the boot screen. From
    ///   anything but `ready` and `error` the status is `loading`.
    /// - With nothing painted (`loading`), the preferences record is put up
    ///   the moment its read lands (a record, not an absence), so the gate
    ///   knows early whether first run opens.
    /// - A failed read of a list keeps what the store held of it when the
    ///   load began (a tracker substrate: what it holds when that read
    ///   fails), public records only; the load is then partial and
    ///   `loadedAt` does not move. A failed singleton read keeps the record
    ///   the store holds when the load lands; an absent one (`nil`) is
    ///   confirmed absent (`known`). A failed entries read fails the load:
    ///   `error` with its message when nothing is painted, and `settledAt`
    ///   either way.
    /// - Of two loads, the newer to start wins: an older one landing after
    ///   it changes nothing, nor does one that lands after a sign-out.
    /// - What lands: every slice, the queued and just-written ops laid over
    ///   it (`LocalOverlay`), the running clock resolved against this
    ///   device's write of it (`ClockResolution`), the double stops worked
    ///   out again, `ready`, `loadedAt` (a whole load) and `settledAt`; then
    ///   the snapshot is written and the clock settled (`settleClock`).
    func load() async {
        guard let did else { return }
        guard connectivity.isOnline else { return }
        let retry = status == .error
        if retry {
            retries += 1
            if !retrying { retrying = true }
        } else if status != .ready {
            status = .loading
            error = nil
        }
        let gen = sessionGen
        loadSeq += 1
        let seq = loadSeq
        let token = journal.beginLoad()
        // The clock's epoch: a clock started or stopped here while the
        // reads are out makes the read stale for the clock.
        let epochAtStart = timerEpoch
        defer {
            // The JS `finally`: it runs for a load that landed, failed or was
            // dropped (a newer one landed, or a sign-out).
            journal.endLoad(token)
            if retry, gen == sessionGen {
                retries = max(0, retries - 1)
                if retries == 0, retrying { retrying = false }
            }
        }

        // What a failed list read keeps: the store's public records of it as
        // the load begins (`keep(p, fallback)` takes the fallback then).
        let held = LoadFallbacks(
            folders: Self.publicOnly(folders), challenges: Self.publicOnly(challenges),
            participations: Self.publicOnly(participations), follows: follows, likes: likes, blocks: blocks,
            dashboards: dashboards, widgets: widgets, checkinRecords: checkinRecords)

        let reads = startReads(did: did, gen: gen, publishEarly: status == .loading)
        do {
            // The one read that fails the load: waited for first, so its
            // failure ends the load at once.
            let entries = try await reads.entries.value.get()
            let landed = await reads.land(held)
            guard gen == sessionGen else { return }

            // HOOK(3o): mergeSpaceData's known paths (trackerStore.js
            // 708-766): `SpaceMerge.plan` over the space store's state, each
            // space's bundle read (`services.loadSpaceBundle`), `SpaceMerge.merge`
            // with `spaceFailStreak`, its `partial` and the `read` map. Until
            // the space store has its network half nothing knows whether
            // spaces work here, which is the JS's "unknown" path: the space
            // records the store holds are kept (02 §4 step 6).
            let merged = SpaceMerge.withHeldSpaceRecords(
                SpaceMerge.Slices(trackers: landed.trackers, entriesByTracker: entries, folders: landed.folders,
                                  challenges: landed.challenges, participations: landed.participations),
                store: SpaceMerge.Slices(trackers: trackers, entriesByTracker: entriesByTracker, folders: folders,
                                         challenges: challenges, participations: participations))
            let spaceReads: [String: Set<String>] = [:]

            let queued = outbox.ops(for: did)
            // Checked after the last await, so nothing local slips in before
            // the state is set; a newer load that already landed wins.
            guard gen == sessionGen, seq >= appliedLoadSeq else { return }
            appliedLoadSeq = seq
            let local = journal.localWrites(for: token, queued: queued)
            // HOOK(3n): `if (occurrencesRead) noteOccurrencesSeen(checkinRecords,
            // local)` (trackerStore.js 566): the occurrences as this device
            // last saw them, for the drain's merge. `landed.occurrencesRead`
            // says whether the read came back.

            // A singleton whose read failed keeps the record the store holds
            // now, as the load lands (a confirmSingleton read may have filled
            // it meanwhile).
            func keep(_ slice: SingletonSlice, _ read: RepoRecord?, _ current: RepoRecord?) -> RepoRecord? {
                landed.confirmed.contains(slice) ? read : current
            }
            let slices = LocalOverlay.overlayLocalWrites(
                LocalOverlay.Slices(
                    trackers: merged.trackers, entriesByTracker: merged.entriesByTracker, folders: merged.folders,
                    challenges: merged.challenges, participations: merged.participations, follows: landed.follows,
                    likes: landed.likes, blocks: landed.blocks, dashboards: landed.dashboards, widgets: landed.widgets,
                    checkinRecords: landed.checkinRecords,
                    preferences: keep(.preferences, landed.preferences, preferences),
                    progress: keep(.progress, landed.progress, progress), referral: keep(.referral, landed.referral, referral),
                    profile: keep(.profile, landed.profile, profile), checkins: keep(.checkins, landed.checkins, checkins)),
                local: local, did: did)
            let timerKey = OutboxOp.key(did: did, collection: TrackerCollection.timer.nsid, rkey: "self")
            let resolved = ClockResolution.resolve(
                current: runningTimer, read: landed.timer, local: local.first { JSText.utf8Equal($0.op.key, timerKey) },
                epochMoved: timerEpoch != epochAtStart, cal: clock.cal)
            known.formUnion(landed.confirmed)
            spaceTrackerReads = spaceReads
            let now = clock.now()
            status = .ready
            setSlices(slices)
            runningTimer = resolved.running
            timerConflicts = Analytics.findSessionConflicts(slices.entriesByTracker)
            // HOOK(3o): the space merge's `partial` joins the reads' here.
            if !landed.partial { loadedAt = now }
            settledAt = now
            error = nil
            persist()
            settleClock(resolved)
            // HOOK(3m): `resolvePendingReferrer().catch(() => {})`
            // (trackerStore.js 581): who a `?ref=` link named, offered, never
            // written.
            // HOOK(3o): `syncAllConnections(slices.trackers).catch(() => {})`
            // (trackerStore.js 586): every connected tracker synced forward.
            // HOOK(3p): Apple Health's pass after a load (20 §7, 25 §9.5): the
            // linked trackers derived again into the overlay.
        } catch {
            guard gen == sessionGen else { return }
            if status != .ready {
                status = .error
                self.error = Self.message(of: error)
            }
            settledAt = clock.now()
        }
    }
}

// MARK: - The reads

extension TrackerStore {
    /// `publicOnly(list)`: the records that are not in a space.
    static func publicOnly(_ list: [RepoRecord]) -> [RepoRecord] {
        list.filter { LeakRule.spaceOf($0) == nil }
    }

    /// JS `e.message`: what a failed load says.
    static func message(of error: any Error) -> String {
        switch error {
        case let error as XRPCError: error.message
        case let error as HTTPStatusError: error.message
        default: String(describing: error)
        }
    }

    /// What each list read falls back to when it fails, taken as the load
    /// begins.
    struct LoadFallbacks {
        var folders: [FolderRef]
        var challenges: [ChallengeRef]
        var participations: [ParticipantRef]
        var follows: [FollowRef]
        var likes: [LikeRef]
        var blocks: [BlockRef]
        var dashboards: [DashboardRef]
        var widgets: [WidgetRef]
        var checkinRecords: [OccurrenceRef]
    }

    /// One substrate's read: its trackers, or (`failed`) the public ones the
    /// store held of that substrate when the read failed.
    struct SubstrateRead: Sendable {
        var trackers: [TrackerRef]
        var failed: Bool
    }

    typealias ListRead = Task<Result<[RepoRecord], any Error>, Never>
    typealias SingletonRead = Task<Result<RepoRecord?, any Error>, Never>

    /// The seventeen reads of one load, started together.
    struct LoadReads {
        var substrates: [Task<SubstrateRead, Never>]
        var entries: Task<Result<[String: [EntryRef]], any Error>, Never>
        var folders: ListRead
        var challenges: ListRead
        var participations: ListRead
        var follows: ListRead
        var likes: ListRead
        var blocks: ListRead
        var dashboards: ListRead
        var widgets: ListRead
        var preferences: SingletonRead
        var progress: SingletonRead
        var referral: SingletonRead
        var profile: SingletonRead
        var timer: SingletonRead
        var checkins: SingletonRead
        var checkinRecords: ListRead

        /// Every read but the entries, once each has come back: the JS
        /// `keep`s and `onError`s, which never fail.
        @MainActor func land(_ fallbacks: LoadFallbacks) async -> LandedReads {
            var out = LandedReads()
            var trackers: [TrackerRef] = []
            for read in substrates {
                let read = await read.value
                trackers += read.trackers
                if read.failed { out.partial = true }
            }
            // loadAllTrackers: the substrates in their order, then `byNewest`.
            out.trackers = trackers.stableSorted(by: byNewest)
            func list(_ read: ListRead, _ fallback: [RepoRecord]) async -> [RepoRecord] {
                switch await read.value {
                case .success(let records): return records
                case .failure:
                    out.partial = true
                    return fallback
                }
            }
            out.folders = await list(folders, fallbacks.folders)
            out.challenges = await list(challenges, fallbacks.challenges)
            out.participations = await list(participations, fallbacks.participations)
            out.follows = await list(follows, fallbacks.follows)
            out.likes = await list(likes, fallbacks.likes)
            out.blocks = await list(blocks, fallbacks.blocks)
            out.dashboards = await list(dashboards, fallbacks.dashboards)
            out.widgets = await list(widgets, fallbacks.widgets)
            func singleton(_ read: SingletonRead, _ slice: SingletonSlice) async -> RepoRecord? {
                switch await read.value {
                case .success(let record):
                    out.confirmed.insert(slice)
                    return record
                case .failure:
                    out.partial = true
                    return nil
                }
            }
            out.preferences = await singleton(preferences, .preferences)
            out.progress = await singleton(progress, .progress)
            out.referral = await singleton(referral, .referral)
            out.profile = await singleton(profile, .profile)
            switch await timer.value {
            case .success(let record?): out.timer = .found(record)
            case .success(nil): out.timer = .absent
            case .failure:
                out.partial = true
                out.timer = .failed
            }
            out.checkins = await singleton(checkins, .checkins)
            switch await checkinRecords.value {
            case .success(let records):
                out.checkinRecords = records
                out.occurrencesRead = true
            case .failure:
                out.partial = true
                out.checkinRecords = fallbacks.checkinRecords
            }
            return out
        }
    }

    /// What the reads other than the entries came to.
    struct LandedReads {
        var trackers: [TrackerRef] = []
        var folders: [FolderRef] = []
        var challenges: [ChallengeRef] = []
        var participations: [ParticipantRef] = []
        var follows: [FollowRef] = []
        var likes: [LikeRef] = []
        var blocks: [BlockRef] = []
        var dashboards: [DashboardRef] = []
        var widgets: [WidgetRef] = []
        /// A singleton read that failed is nil here and not `confirmed`.
        var preferences: PreferencesRef?
        var progress: ProgressRef?
        var referral: ReferralRef?
        var profile: ProfileRef?
        var checkins: CheckinsRef?
        var timer: ClockResolution.Read = .failed
        var checkinRecords: [OccurrenceRef] = []
        /// The singletons whose read came back: a record, or an absence.
        var confirmed: Set<SingletonSlice> = []
        /// A read failed: `loadedAt` does not move.
        var partial = false
        /// `occurrencesRead`: the occurrences read came back.
        var occurrencesRead = false
    }

    /// Starts the load's reads, each as a task of its own.
    ///
    /// The preferences are read once and used twice: with `publishEarly`
    /// (nothing painted as the load starts), a record that comes back is
    /// put up at once, while the session is the same and the store still
    /// `loading`; the load itself takes the same read when it lands.
    func startReads(did: String, gen: Int, publishEarly: Bool) -> LoadReads {
        let services = services
        func list(_ collection: TrackerCollection) -> ListRead {
            Task { @MainActor in await Self.attempt { try await services.loadOwnCollection(did: did, collection: collection) } }
        }
        func singleton(_ collection: TrackerCollection) -> SingletonRead {
            Task { @MainActor in await Self.attempt { try await services.loadSingleton(did: did, collection: collection) } }
        }
        let preferences: SingletonRead = Task { @MainActor in
            let read = await Self.attempt { try await services.loadSingleton(did: did, collection: .preferences) }
            if publishEarly, case .success(let record?) = read, gen == self.sessionGen, self.status == .loading {
                self.preferences = record
            }
            return read
        }
        let substrates = Substrate.order.map { substrate in
            Task { @MainActor () -> SubstrateRead in
                do {
                    return SubstrateRead(trackers: try await services.loadTrackers(did: did, substrate: substrate), failed: false)
                } catch {
                    // loadAllTrackers' onError: what the store holds of this
                    // substrate when the read fails.
                    return SubstrateRead(trackers: Self.publicOnly(self.trackers).filter { $0.substrate == substrate }, failed: true)
                }
            }
        }
        return LoadReads(
            substrates: substrates,
            entries: Task { @MainActor in await Self.attempt { try await services.loadEntriesByTracker(did: did) } },
            folders: list(.folder), challenges: list(.challenge), participations: list(.challengeParticipant),
            follows: list(.follow), likes: list(.like), blocks: list(.block), dashboards: list(.dashboard),
            widgets: list(.dashboardWidget), preferences: preferences, progress: singleton(.progress),
            referral: singleton(.referral), profile: singleton(.profile), timer: singleton(.timer),
            checkins: singleton(.checkins), checkinRecords: list(.checkin))
    }

    /// `body`'s answer, or its failure, as a value.
    static func attempt<Value>(_ body: () async throws -> Value) async -> Result<Value, any Error> {
        do {
            return .success(try await body())
        } catch {
            return .failure(error)
        }
    }
}

// MARK: - The clock after a load

extension TrackerStore {
    /// `settleClock({ handoff, dropSingleton })`: what `resolveClock` asked
    /// for, once the load has landed. The public singleton is deleted when it
    /// named a space tracker or lost to this device's clock, and a clock the
    /// other one replaced is committed as a session ending where the later
    /// began.
    func settleClock(_ resolved: ClockResolution.Result) {
        if resolved.dropsSingleton { enqueueDelete(TrackerCollection.timer.nsid, rkey: "self") }
        if let handoff = resolved.handoff { commitClockAt(handoff.running, endedAt: handoff.endedAt) }
    }

    /// `commitClockAt(running, endedAt)`: a clock another one replaced, kept
    /// as a session ending at `endedAt`. Nothing for a tracker that is gone
    /// or archived, or for less than a second (a start that is no date is
    /// never a second).
    func commitClockAt(_ running: RunningClock, endedAt: String) {
        guard let tracker = currentTracker(running.trackerUri), !jsTruthy(tracker.value["archivedAt"]) else { return }
        let end = JSDate.parse(endedAt, cal: clock.cal).map(JSTime.ms) ?? .nan
        let start = JSDate.parse(running.startedAt, cal: clock.cal).map(JSTime.ms) ?? .nan
        guard end - start >= 1000 else { return }
        addTimeEntry(tracker, startedAt: running.startedAt, endedAt: endedAt, category: running.category, note: running.note)
    }
}

// MARK: - The spaces observer

extension TrackerStore {
    /// The `subscribeSpaces` handler (02 §2.10), registered once in `init`:
    /// a load when the set of spaces this account can reach changes, so a
    /// space made or joined mid-session is folded in. Nothing with no
    /// account, while the probe is out, or when nothing changed; nothing
    /// either the first time, when there are no spaces (the load already
    /// running covers it).
    func spacesChanged() {
        guard did != nil, spaces.status != .checking else { return }
        let uris = spaces.allSpaceUris
        let key = "\(spaces.supported):\(uris.joined(separator: "|"))"
        if let lastSpaceKey, JSText.utf8Equal(lastSpaceKey, key) { return }
        let first = lastSpaceKey == nil
        lastSpaceKey = key
        if first, uris.isEmpty { return }
        spawn { await self.load() }
    }
}
