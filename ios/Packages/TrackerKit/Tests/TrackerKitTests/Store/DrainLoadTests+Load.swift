import Foundation
import Testing
@testable import TrackerKit

/// The load (02 §5.18 rows 8 to 12, §5.24 `retrying`, §5.26 the early
/// preferences), the spaces observer, and the load's reads as
/// `Promise.all` runs them.
extension DrainLoadTests {
    static let prefsNS = TrackerCollection.preferences.nsid

    /// 02 §5.26's `P`.
    static let prefs = RepoRecord(
        uri: buildAtUri(did: me, collection: prefsNS, rkey: "self"), rkey: "self", cid: "cp", collection: prefsNS,
        value: ["$type": .string(prefsNS), "onboardedAt": "2026-10-01T08:00:00.000Z", "theme": "dark"])

    static func folderRecord(_ rkey: String, _ name: String, updatedAt: String = "2026-10-18T19:20:00.000Z") -> RepoRecord {
        var value = folder(name)
        value["updatedAt"] = .string(updatedAt)
        return RepoRecord(uri: uri(.folder, rkey), rkey: rkey, cid: "bafy\(rkey)", collection: TrackerCollection.folder.nsid, value: value)
    }

    static let entriesRead = PreviewStoreServices.Match.call(.loadEntriesByTracker)

    // MARK: 02 §5.18, the load

    /// Row 8: an op still queued for a new folder is laid over a load whose
    /// read lacks it.
    @Test func aQueuedOpIsLaidOverTheLoad() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("Mornings"))
        await rig.store.load()
        #expect(rig.store.folders.map(\.rkey) == ["3kfolderaaa22"])
        #expect(rig.store.folders.first?.value == Self.folder("Mornings") && rig.store.folders.first?.cid == nil)
        #expect(rig.services.preview.records(did: Self.me, collection: TrackerCollection.folder.nsid).isEmpty)
    }

    /// A write that reached the PDS after a load began is laid over it too,
    /// though its read went out before it (the journal).
    @Test func aWriteFlushedMidLoadIsKept() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        // Every read but the entries has come back, the folders' with none.
        let hold = rig.services.preview.hold(Self.entriesRead)
        let load = Task { @MainActor in await rig.store.load() }
        await hold.reached()
        await rig.settle()
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("Mornings"))
        await rig.store.flush()
        #expect(rig.queued().isEmpty && rig.store.journal.entries.first?.done != nil)
        hold.release()
        await load.value
        #expect(rig.store.folders.map(\.rkey) == ["3kfolderaaa22"], "the read had left before the write")
        #expect(rig.store.journal.entries.isEmpty, "every load in flight has seen it")
    }

    /// Row 9: a failed folder read keeps the public folders held when the
    /// load began and leaves `loadedAt` where it was; `settledAt` moves.
    @Test func aPartialLoadKeepsWhatItHeld() async throws {
        let rig = try StoreRig()
        let morning = Self.folderRecord("3kfolderaaa22", "Mornings")
        rig.services.preview.seed([morning], did: Self.me)
        await rig.signIn()
        let loadedAt = try #require(rig.store.loadedAt)
        #expect(rig.store.folders == [morning])

        rig.services.preview.seed([Self.folderRecord("3kfolderbbb22", "Evenings")], did: Self.me)
        rig.services.preview.fail(.call(.loadOwnCollection, collection: TrackerCollection.folder.nsid), with: FakeStoreServices.status(500))
        rig.clock.advance(by: 5)
        await rig.store.load()
        #expect(rig.store.folders == [morning])
        #expect(rig.store.loadedAt == loadedAt)
        #expect(rig.store.settledAt == rig.clock.now() && rig.store.status == .ready)

        // A failed tracker substrate keeps the public trackers of that
        // substrate the store holds.
        let run = RepoRecord(uri: Self.uri(.number, "3kruntrack22a"), rkey: "3kruntrack22a", collection: TrackerCollection.number.nsid,
                             value: Self.tracker(.number, "Run"))
        rig.services.preview.clearFailures()
        rig.services.preview.seed([run], did: Self.me)
        await rig.store.load()
        #expect(rig.store.trackers == [run] && rig.store.loadedAt == rig.clock.now())
        rig.services.preview.fail(.call(.loadTrackers, collection: TrackerCollection.number.nsid), with: FakeStoreServices.noAnswer)
        try await rig.services.preview.deleteRecord(did: Self.me, collection: TrackerCollection.number.nsid, rkey: "3kruntrack22a")
        rig.clock.advance(by: 5)
        await rig.store.load()
        #expect(rig.store.trackers == [run] && rig.store.loadedAt != rig.clock.now())
    }

    /// Row 9's second half: a failed entries read fails the load. From a
    /// snapshot (`ready`) the status stays and only `settledAt` moves; with
    /// nothing painted it is `error` with the read's message.
    @Test func aFailedEntriesReadFailsTheLoad() async throws {
        let painted = try StoreRig()
        painted.snapshots.write(try Self.snapshot(#"{"trackers":[]}"#), did: Self.me)
        painted.services.preview.fail(Self.entriesRead, with: FakeStoreServices.status(502, message: "Upstream failure"))
        await painted.signIn()
        #expect(painted.store.status == .ready && painted.store.error == nil && painted.store.loadedAt == nil)
        #expect(painted.store.settledAt == painted.clock.now())

        let cold = try StoreRig()
        cold.services.preview.fail(Self.entriesRead, with: FakeStoreServices.status(502, message: "Upstream failure"))
        await cold.signIn()
        #expect(cold.store.status == .error && cold.store.error == "Upstream failure")
        #expect(cold.store.loadedAt == nil && cold.store.settledAt == cold.clock.now())
    }

    /// The entries read fails the load as soon as it fails, as
    /// `Promise.all` rejects at once: a read still out is not waited for.
    @Test func aFailedEntriesReadDoesNotWaitForTheRest() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let hold = rig.services.preview.hold(.call(.loadOwnCollection, collection: TrackerCollection.folder.nsid))
        rig.services.preview.fail(Self.entriesRead, with: FakeStoreServices.status(503, message: "Down"), times: 1)
        rig.clock.advance(by: 5)
        await rig.store.load()
        #expect(rig.store.settledAt == rig.clock.now() && rig.store.status == .ready)
        hold.release()
        await rig.settle()
    }

    /// Row 10: a singleton read that fails keeps the record held, and what
    /// is known is unchanged; one that says the record is not there is an
    /// absence, and known.
    @Test func aSingletonReadFailureKeepsTheRecord() async throws {
        let rig = try StoreRig()
        rig.services.preview.seed([Self.prefs], did: Self.me)
        await rig.signIn()
        #expect(rig.store.preferences == Self.prefs && rig.store.known.contains(.preferences))
        let known = rig.store.known

        var newer = Self.prefs
        newer.value["theme"] = "light"
        rig.services.preview.seed([newer], did: Self.me)
        rig.services.preview.fail(.call(.loadSingleton, collection: Self.prefsNS), with: FakeStoreServices.status(500), times: 1)
        await rig.store.load()
        #expect(rig.store.preferences == Self.prefs && rig.store.known == known)

        rig.services.preview.fail(.call(.loadSingleton, collection: Self.prefsNS), with: FakeStoreServices.status(404), times: 1)
        await rig.store.load()
        #expect(rig.store.preferences == nil && rig.store.known.contains(.preferences))

        // Never read: a failure leaves it unknown.
        let cold = try StoreRig()
        cold.services.preview.fail(.call(.loadSingleton, collection: Self.prefsNS), with: FakeStoreServices.status(500), times: 1)
        await cold.signIn()
        #expect(cold.store.preferences == nil && !cold.store.known.contains(.preferences))
        #expect(cold.store.known == [.progress, .referral, .profile, .checkins] && cold.store.loadedAt == nil)
        cold.services.preview.fail(.call(.loadSingleton, collection: Self.prefsNS), with: FakeStoreServices.status(404), times: 1)
        await cold.store.load()
        #expect(cold.store.preferences == nil && cold.store.known.contains(.preferences) && cold.store.loadedAt != nil)
    }

    /// Row 11: of two loads the newer to start wins; the older landing after
    /// it changes nothing, `settledAt` included.
    @Test func aSupersededLoadIsDropped() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let hold = rig.services.preview.hold(Self.entriesRead)
        let first = Task { @MainActor in await rig.store.load() }
        await hold.reached()
        await rig.settle()
        let evening = Self.folderRecord("3kfolderbbb22", "Evenings")
        rig.services.preview.seed([evening], did: Self.me)
        rig.clock.advance(by: 5)
        await rig.store.load()
        let landed = rig.clock.now()
        #expect(rig.store.folders == [evening] && rig.store.settledAt == landed)

        rig.clock.advance(by: 5)
        hold.release()
        await first.value
        #expect(rig.store.folders == [evening], "the first read none, and lost")
        #expect(rig.store.settledAt == landed && rig.store.loadedAt == landed)
        #expect(rig.store.appliedLoadSeq == rig.store.loadSeq)
    }

    /// Row 12: a sign-out while a load is out: its answer is dropped and the
    /// state stays as the reset left it.
    @Test func aResetMidLoadDropsIt() async throws {
        let rig = try StoreRig()
        rig.services.preview.seed([Self.prefs, Self.folderRecord("3kfolderaaa22", "Mornings")], did: Self.me)
        let hold = rig.services.preview.hold(Self.entriesRead)
        rig.store.initialize(did: Self.me, handle: nil)
        await hold.reached()
        rig.store.reset()
        let before = rig.store.snapshot
        hold.release()
        await rig.store.backgroundWork()
        #expect(rig.store.status == .idle && rig.store.snapshot == before && rig.store.folders.isEmpty)
        #expect(rig.store.preferences == nil && rig.store.settledAt == nil && rig.store.known.isEmpty)
        #expect(rig.snapshots.read(did: Self.me) == nil, "nothing persisted for the account")
    }

    // MARK: 02 §5.24, retrying

    /// The table: a load from `error` keeps `error` and says `retrying`
    /// until the last such load ends, landed, failed or dropped.
    @Test func retrying() async throws {
        let rig = try StoreRig()
        let store = rig.store
        func facts() -> (LoadStatus, Bool, String?, Bool, Bool) {
            (store.status, store.retrying, store.error, store.loadedAt != nil, store.settledAt != nil)
        }
        func failing(_ message: String, status: Int) -> XRPCError {
            FakeStoreServices.status(status, message: message)
        }
        #expect(facts() == (.idle, false, nil, false, false))

        rig.services.preview.fail(Self.entriesRead, with: failing("Upstream failure", status: 502), times: 1)
        store.initialize(did: Self.me, handle: nil)
        #expect(facts() == (.loading, false, nil, false, false))
        await store.backgroundWork()
        #expect(facts() == (.error, false, "Upstream failure", false, true))

        var hold = rig.services.preview.hold(Self.entriesRead)
        var load = Task { @MainActor in await store.load() }
        await hold.reached()
        #expect(facts() == (.error, true, "Upstream failure", false, true))
        hold.release(throwing: failing("Still failing", status: 503))
        await load.value
        #expect(facts() == (.error, false, "Still failing", false, true))

        let one = rig.services.preview.hold(Self.entriesRead)
        let two = rig.services.preview.hold(Self.entriesRead)
        let first = Task { @MainActor in await store.load() }
        await one.reached()
        let second = Task { @MainActor in await store.load() }
        await two.reached()
        #expect(facts() == (.error, true, "Still failing", false, true))
        one.release(throwing: failing("Down", status: 503))
        await first.value
        #expect(facts() == (.error, true, "Down", false, true))
        two.release(throwing: failing("Down", status: 503))
        await second.value
        #expect(facts() == (.error, false, "Down", false, true))

        hold = rig.services.preview.hold(Self.entriesRead)
        load = Task { @MainActor in await store.load() }
        await hold.reached()
        #expect(facts() == (.error, true, "Down", false, true))
        hold.release()
        await load.value
        #expect(facts() == (.ready, false, nil, true, true))

        hold = rig.services.preview.hold(Self.entriesRead)
        load = Task { @MainActor in await store.load() }
        await hold.reached()
        #expect(facts() == (.ready, false, nil, true, true))
        hold.release(throwing: failing("Server error", status: 500))
        await load.value
        #expect(facts() == (.ready, false, nil, true, true))

        // A new session (signed out, its snapshot forgotten): a retry in
        // flight, then a sign-out.
        store.reset(forgetSnapshot: true)
        rig.services.preview.fail(Self.entriesRead, with: failing("Upstream failure", status: 502), times: 1)
        store.initialize(did: Self.me, handle: nil)
        await store.backgroundWork()
        #expect(facts() == (.error, false, "Upstream failure", false, true))
        hold = rig.services.preview.hold(Self.entriesRead)
        load = Task { @MainActor in await store.load() }
        await hold.reached()
        #expect(store.retrying && store.retries == 1)
        store.reset()
        #expect(facts() == (.idle, false, nil, false, false))
        hold.release()
        await load.value
        #expect(facts() == (.idle, false, nil, false, false) && store.retries == 0)
    }

    // MARK: 02 §5.26, the early preferences

    /// With nothing painted, the preferences go up as soon as their read
    /// lands, a record and not an absence; a load that fails leaves them; a
    /// retry publishes nothing early.
    @Test func theEarlyPreferences() async throws {
        // P, the entries read held: up before the load lands.
        let rig = try StoreRig()
        rig.services.preview.seed([Self.prefs], did: Self.me)
        var hold = rig.services.preview.hold(Self.entriesRead)
        rig.store.initialize(did: Self.me, handle: nil)
        await hold.reached()
        await rig.settle()
        #expect(rig.store.status == .loading && rig.store.preferences == Self.prefs)
        #expect(!rig.store.known.contains(.preferences), "known waits for the load")
        hold.release()
        await rig.store.backgroundWork()
        #expect(rig.store.status == .ready && rig.store.preferences == Self.prefs && rig.store.known.contains(.preferences))

        // Absent: nothing goes up early.
        let absent = try StoreRig()
        hold = absent.services.preview.hold(Self.entriesRead)
        absent.store.initialize(did: Self.me, handle: nil)
        await hold.reached()
        await absent.settle()
        #expect(absent.store.status == .loading && absent.store.preferences == nil)
        hold.release()
        await absent.store.backgroundWork()

        // P, the entries read failing: the early row stays.
        let failing = try StoreRig()
        failing.services.preview.seed([Self.prefs], did: Self.me)
        let prefsHold = failing.services.preview.hold(.call(.loadSingleton, collection: Self.prefsNS))
        hold = failing.services.preview.hold(Self.entriesRead)
        failing.store.initialize(did: Self.me, handle: nil)
        await prefsHold.reached()
        prefsHold.release()
        await failing.settle()
        #expect(failing.store.status == .loading && failing.store.preferences == Self.prefs)
        hold.release(throwing: FakeStoreServices.status(502, message: "Upstream failure"))
        await failing.store.backgroundWork()
        #expect(failing.store.status == .error && failing.store.preferences == Self.prefs)

        // A retry in flight publishes nothing early: the row is the first
        // load's.
        var newer = Self.prefs
        newer.value["theme"] = "light"
        failing.services.preview.seed([newer], did: Self.me)
        hold = failing.services.preview.hold(Self.entriesRead)
        let retry = Task { @MainActor in await failing.store.load() }
        await hold.reached()
        await failing.settle()
        #expect(failing.store.status == .error && failing.store.retrying && failing.store.preferences == Self.prefs)
        hold.release()
        await retry.value
        #expect(failing.store.status == .ready && failing.store.preferences?.value["theme"] == "light")
    }

    /// A preferences read that lands after its load has failed puts nothing
    /// up: the store is no longer `loading`.
    @Test func aLatePreferencesReadPublishesNothing() async throws {
        let rig = try StoreRig()
        rig.services.preview.seed([Self.prefs], did: Self.me)
        let prefsHold = rig.services.preview.hold(.call(.loadSingleton, collection: Self.prefsNS))
        rig.services.preview.fail(Self.entriesRead, with: FakeStoreServices.status(502, message: "Upstream failure"), times: 1)
        rig.store.initialize(did: Self.me, handle: nil)
        await prefsHold.reached()
        await rig.settle()
        #expect(rig.store.status == .error && rig.store.preferences == nil)
        prefsHold.release()
        await rig.store.backgroundWork()
        await rig.settle()
        #expect(rig.store.status == .error && rig.store.preferences == nil)
    }

    // MARK: The spaces observer

    /// A load when the set of spaces changes, not before the probe has
    /// settled, not when nothing changed, and not on the first settle with
    /// no spaces.
    @Test func theSpacesObserverLoadsOnAChange() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let loads = { rig.services.count(.loadEntriesByTracker) }
        let start = loads()
        func cache(_ json: String) {
            rig.kv.setString(json, forKey: "tracker-spaces-\(Self.me)")
        }
        // No cache: the probe is out (`checking`): nothing.
        #expect(rig.spaces.bind(did: Self.me))
        await rig.store.backgroundWork()
        #expect(rig.spaces.status == .checking && loads() == start && rig.store.lastSpaceKey == nil)

        // Settled with no spaces, the first time: nothing.
        rig.spaces.reset()
        cache(#"{"supported":false}"#)
        #expect(rig.spaces.bind(did: Self.me))
        await rig.store.backgroundWork()
        #expect(loads() == start && rig.store.lastSpaceKey == "false:")

        // Now a personal space: a load.
        rig.spaces.reset()
        await rig.store.backgroundWork()
        #expect(loads() == start, "a sign-out of the space store changes nothing it can see")
        cache(#"{"supported":true,"personal":"\#(Self.personal)","groups":[]}"#)
        #expect(rig.spaces.bind(did: Self.me))
        await rig.store.backgroundWork()
        #expect(loads() == start + 1 && rig.store.lastSpaceKey == "true:\(Self.personal)")

        // Back to none (the space store let go): a change too, a load.
        rig.spaces.reset()
        await rig.store.backgroundWork()
        #expect(loads() == start + 2 && rig.store.lastSpaceKey == "false:")

        // Signed out: nothing, and a sign-in starts over.
        rig.store.reset()
        #expect(rig.store.lastSpaceKey == nil)
        #expect(rig.spaces.bind(did: Self.me))
        rig.spaces.reset()
        await rig.store.backgroundWork()
        #expect(loads() == start + 2)
    }

    /// A load from the preview account's PDS: what it holds, sorted as the
    /// JS loaders sort, with the double stops worked out and every slice
    /// confirmed.
    @Test func aLoadReadsThePreviewAccount() async throws {
        let (json, did) = try Self.preview()
        let snapshot = StoreSnapshot(json: .object(json), did: did)
        let rig = try StoreRig()
        rig.services.preview.seed((snapshot.trackers ?? []) + (snapshot.folders ?? []), did: did)
        for (_, entries) in snapshot.entriesByTracker ?? [:] { rig.services.preview.seed(entries, did: did) }
        rig.services.preview.seed((snapshot.checkinRecords ?? []) + [snapshot.preferences, snapshot.checkins].compactMap { $0 }, did: did)
        await rig.signIn(did)
        let store = rig.store
        #expect(store.status == .ready && store.loadedAt != nil && store.error == nil)
        #expect(store.trackers.map(\.uri) == snapshot.trackers?.map(\.uri))
        #expect(store.entriesByTracker == snapshot.entriesByTracker)
        #expect(store.checkinRecords == snapshot.checkinRecords && store.preferences == snapshot.preferences)
        #expect(store.known == Set(SingletonSlice.allCases))
        #expect(store.timerConflicts == Analytics.findSessionConflicts(store.entriesByTracker))
        #expect(rig.services.count(.loadTrackers) == 6 && rig.services.count(.loadSingleton) == 6)
        #expect(rig.services.count(.loadOwnCollection) == 9 && rig.services.count(.loadEntriesByTracker) == 1)
        #expect(rig.snapshots.read(did: did)?.painted?.trackers?.map(\.uri) == snapshot.trackers?.map(\.uri), "persisted")
    }

    /// Offline, or signed out, a load reads nothing and changes nothing.
    @Test func noLoadOfflineOrSignedOut() async throws {
        let rig = try StoreRig(online: false)
        await rig.store.load()
        await rig.signIn()
        #expect(rig.store.status == .loading)
        await rig.store.load()
        #expect(rig.store.status == .loading && rig.services.calls.isEmpty && rig.store.loadSeq == 0)
    }
}
