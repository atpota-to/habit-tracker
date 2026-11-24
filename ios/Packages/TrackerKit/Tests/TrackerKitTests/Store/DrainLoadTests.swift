import Foundation
import Testing
@testable import TrackerKit

/// The store's core over a fake network (02 §5.18, §5.21, §5.23, §5.25;
/// check-shell.mjs "trackerStore · refused writes" and "· signed out, every
/// mutation refuses (P6.19)"): the drain, the refusals and the one
/// dropped-write toast, the paint from a snapshot, and what a signed-out
/// store refuses. `@testable`: the writes are queued through the store's
/// internal `enqueuePut`/`enqueueDelete`, as the actions that call them
/// (unit 3l's entries, 3m's trackers and folders) are not built yet; 3m
/// runs §5.23's table again through `createTracker`, `createFolder`,
/// `updateTracker` and `deleteTracker`.
///
/// Where a vector says a load runs (§5.18 rows 1, 2 and 5, §5.23 rows 1
/// and 9), the load the drain or the resync started is counted by its read
/// of the entries. The load itself (§5.18 rows 8 to 12, §5.21's
/// `initialize`, §5.24, §5.26) is in `DrainLoadTests+Load.swift`.
@MainActor @Suite struct DrainLoadTests {
    static let me = StoreRig.me
    static let drop1 = "A change couldn’t be saved and was reverted."
    static let leakWords = "A change that would have made private space data public wasn’t saved."
    static let personal = "at://did:plc:me/space/\(trackerNS).personal/self"

    static func uri(_ collection: TrackerCollection, _ rkey: String) -> String {
        buildAtUri(did: me, collection: collection.nsid, rkey: rkey)
    }

    static func key(_ collection: TrackerCollection, _ rkey: String, space: String? = nil) -> String {
        OutboxOp.key(did: me, collection: collection.nsid, rkey: rkey, space: space)
    }

    static func tracker(_ substrate: Substrate, _ name: String) -> JSONObject {
        ["$type": .string(substrate.collection.nsid), "name": .string(name), "inputMethod": "value", "visibility": "unlisted",
         "createdAt": "2026-10-18T19:20:00.000Z", "updatedAt": "2026-10-18T19:20:00.000Z"]
    }

    static func folder(_ name: String, members: [String] = []) -> JSONObject {
        ["$type": .string(TrackerCollection.folder.nsid), "name": .string(name), "members": .array(members.map(JSONValue.string)),
         "createdAt": "2026-10-18T19:20:00.000Z"]
    }

    static func entry(tracker: String, date: String, value: Int) -> JSONObject {
        ["$type": .string(TrackerCollection.entry.nsid), "tracker": .string(tracker), "trackerKind": "number", "date": .string(date),
         "value": .int(value), "visibility": "unlisted", "createdAt": "2026-10-18T19:20:00.000Z"]
    }

    /// Queues a put of a new tracker at `rkey` (what `createTracker`
    /// queues) and answers its URI.
    @discardableResult
    static func putTracker(_ rig: StoreRig, _ rkey: String, name: String, _ substrate: Substrate = .number) -> String {
        rig.store.enqueuePut(substrate.collection.nsid, rkey: rkey, record: tracker(substrate, name))
        return uri(substrate.collection, rkey)
    }

    // MARK: 02 §5.18, the drain

    /// Row 1: offline, the write waits and the drain says so; back online,
    /// the reconnect writes it.
    @Test func offlineThenOnline() async throws {
        let rig = try StoreRig(online: false)
        await rig.signIn()
        #expect(rig.services.calls.isEmpty && !rig.sync.online)

        let run = Self.uri(.number, "3kruntrack22a")
        let rkey = deterministicEntryRkey(trackerUri: run, date: "2026-10-18")
        let record = Self.entry(tracker: run, date: "2026-10-18", value: 5)
        rig.store.enqueuePut(TrackerCollection.entry.nsid, rkey: rkey, record: record)
        #expect(rig.queued() == [Self.key(.entry, rkey)] && rig.sync.pending == 1)
        await rig.store.flush()
        #expect(rig.services.calls.isEmpty)
        #expect(rig.sync.online == false)

        // The app sets the flag first, then tells the store (02 §3.9).
        rig.network.isOnline = true
        rig.sync.set(online: true)
        rig.store.connectivityChanged(online: true)
        await rig.store.backgroundWork()
        #expect(rig.services.writeLines == ["put \(TrackerCollection.entry.nsid)/\(rkey)"])
        #expect(rig.services.writes.first?.record == record)
        #expect(rig.queued().isEmpty && rig.sync.pending == 0 && !rig.sync.syncing && rig.sync.online)
        // Then a load runs: the write first, the read after it.
        #expect(rig.services.count(.loadEntriesByTracker) == 1)
        #expect(rig.services.calls.firstIndex { $0.kind == .putRecord } ?? .max
            < rig.services.calls.firstIndex { $0.kind == .loadEntriesByTracker } ?? -1)
        #expect(rig.store.status == .ready && rig.store.entriesByTracker[run]?.map(\.rkey) == [rkey])
    }

    /// Row 1's last sentence: with no account bound the same two calls set
    /// the flag and make no call.
    @Test func signedOutReconnectMakesNoCall() async throws {
        let rig = try StoreRig(online: false)
        rig.sync.set(online: false)
        rig.network.isOnline = true
        rig.sync.set(online: true)
        rig.store.connectivityChanged(online: true)
        await rig.store.backgroundWork()
        #expect(rig.sync.online)
        #expect(rig.services.calls.isEmpty)
    }

    /// Row 2: a put refused for good (400, a folder) is dropped and said
    /// once; a folder is no refused tracker. A refused delete is dropped
    /// with nothing said.
    @Test func aPermanentFailureDrops() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.preview.fail(.writes, with: FakeStoreServices.status(400))
        let loads = rig.services.count(.loadEntriesByTracker)
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("Mornings"))
        await rig.store.flush()
        #expect(rig.queued().isEmpty)
        #expect(rig.toastLines == [Self.drop1] && rig.toasts.toasts.first?.kind == .error)
        #expect(rig.store.refused == [])
        #expect(rig.services.writeLines == ["put \(TrackerCollection.folder.nsid)/3kfolderaaa22"])
        // A load is triggered: the folder the server refused is not shown.
        await rig.store.backgroundWork()
        #expect(rig.services.count(.loadEntriesByTracker) == loads + 1)
        #expect(rig.store.folders.isEmpty)

        for toast in rig.toasts.toasts { rig.toasts.dismiss(toast.id) }
        rig.store.enqueueDelete(TrackerCollection.folder.nsid, rkey: "3kfolderbbb22")
        await rig.store.flush()
        await rig.store.backgroundWork()
        #expect(rig.queued().isEmpty)
        #expect(rig.toasts.toasts.isEmpty)
        #expect(rig.services.writes.count == 2)
        #expect(rig.services.count(.loadEntriesByTracker) == loads + 1, "a dropped delete loads nothing")
    }

    /// A refused put the outbox then cannot take out (its storage failing):
    /// the JS's drain rejects at that `deleteOpIf`, and so does the resync
    /// awaiting it, before its load. Launched offline with no snapshot, then
    /// back online, the store so stays `loading`: the put was written once
    /// and stays queued, the sync words say so, and nothing is toasted or
    /// noted as refused. trackerStore.js gives every answer here (the
    /// differential tester's case A13). With the storage back, the next
    /// resync writes the put and loads.
    @Test func aResyncStopsWhenItsDrainCannotTakeOutARefusedWrite() async throws {
        let rig = try StoreRig(online: false)
        await rig.signIn(handle: nil)
        #expect(rig.store.status == .loading)
        Self.putTracker(rig, "3knewtrak122", name: "3knewtrak122")
        rig.log.failAppends = true
        rig.log.failReplaces = true
        rig.services.script([.fail(FakeStoreServices.status(400))])
        rig.network.isOnline = true
        rig.store.connectivityChanged(online: true)
        await rig.store.backgroundWork()
        #expect(rig.store.status == .loading && rig.store.trackers.isEmpty && rig.store.loadedAt == nil)
        #expect(rig.services.count(.loadEntriesByTracker) == 0)
        #expect(rig.services.writeLines == ["put \(TrackerCollection.number.nsid)/3knewtrak122"])
        #expect(rig.queued() == [Self.key(.number, "3knewtrak122")])
        #expect(rig.sync.online && rig.sync.pending == 1 && rig.sync.syncing)
        #expect(rig.toasts.toasts.isEmpty && rig.store.refused.isEmpty && rig.store.flushTimer != nil)

        rig.log.failAppends = false
        rig.log.failReplaces = false
        await rig.store.refresh()
        #expect(rig.queued().isEmpty && rig.services.writes.count == 2)
        #expect(rig.store.status == .ready && rig.store.trackers.map(\.rkey) == ["3knewtrak122"])
        #expect(rig.services.count(.loadEntriesByTracker) == 1)
    }

    /// The same under `refresh()` from a store that has loaded (the
    /// tester's A1): no load, so the queued put is not laid over anything.
    @Test func aRefreshStopsWhenItsDrainCannotTakeOutARefusedWrite() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let loads = rig.services.count(.loadEntriesByTracker)
        Self.putTracker(rig, "3knewtrak122", name: "3knewtrak122")
        rig.log.failAppends = true
        rig.log.failReplaces = true
        rig.services.script([.fail(FakeStoreServices.status(400))])
        await rig.store.refresh()
        await rig.store.backgroundWork()
        #expect(rig.services.count(.loadEntriesByTracker) == loads)
        #expect(rig.store.status == .ready && rig.store.trackers.isEmpty)
        #expect(rig.queued() == [Self.key(.number, "3knewtrak122")] && rig.toasts.toasts.isEmpty)
    }

    /// Row 3: a 503 stops the pass with that op and the rest queued.
    @Test func aRetryableFailureStopsThePass() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.script([.fail(FakeStoreServices.status(503))])
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("A"))
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderbbb22", record: Self.folder("B"))
        await rig.store.flush()
        #expect(rig.services.writes.count == 1)
        #expect(rig.queued() == [Self.key(.folder, "3kfolderaaa22"), Self.key(.folder, "3kfolderbbb22")])
        #expect(rig.sync.syncing == false && rig.sync.pending == 2)
        #expect(rig.toasts.toasts.isEmpty && rig.store.refused.isEmpty)
    }

    /// Row 4, and the other answers that wait: the two session codes, a
    /// transient validation, no answer at all, 5xx, 408, 429.
    @Test(arguments: [
        FakeStoreServices.status(401, code: "FRONTEND_SESSION_INVALID"),
        FakeStoreServices.status(401, code: "OAUTH_SESSION_MISSING"),
        FakeStoreServices.status(400, code: "VALIDATION_TRANSIENT_ERROR"),
        FakeStoreServices.noAnswer,
        FakeStoreServices.status(500), FakeStoreServices.status(408), FakeStoreServices.status(429),
    ])
    func aFailureThatMayPassKeepsTheOp(_ error: XRPCError) async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.script([.fail(error)])
        let run = Self.putTracker(rig, "3kruntrack22a", name: "Run")
        await rig.store.flush()
        #expect(rig.queued() == [Self.key(.number, "3kruntrack22a")])
        #expect(!rig.store.wasRefused(run) && rig.toasts.toasts.isEmpty)
        // The next pass writes it.
        await rig.store.flush()
        #expect(rig.queued().isEmpty && rig.services.writes.count == 2)
    }

    /// Every other 4xx drops: a 401 with no session code is about the
    /// record, like a 403.
    @Test(arguments: [400, 401, 403, 404, 409, 413])
    func everyOther4xxDrops(_ status: Int) async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.script([.fail(FakeStoreServices.status(status))])
        let run = Self.putTracker(rig, "3kruntrack22a", name: "Run")
        await rig.store.flush()
        #expect(rig.queued().isEmpty)
        #expect(rig.store.refused == [run] && rig.toastLines == [Self.drop1])
    }

    /// Row 5: the leak backstop. A public put naming a space anywhere is
    /// never sent, is dropped, and is said once, after the pass's drop
    /// toast.
    @Test func theLeakBackstop() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let spaceTracker = "\(Self.personal)/\(Self.me)/\(TrackerCollection.number.nsid)/3kspacetrk22"
        var nested = Self.folder("Leaky")
        nested["deep"] = ["list": [["uri": .string(spaceTracker)]]]
        let loads = rig.services.count(.loadEntriesByTracker)
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: nested, space: nil)
        #expect(rig.queued() == [Self.key(.folder, "3kfolderaaa22")], "a folder names no parent: it stays public")
        await rig.store.flush()
        #expect(rig.services.writes.isEmpty)
        #expect(rig.queued().isEmpty)
        #expect(rig.toastLines == [Self.leakWords])
        await rig.store.backgroundWork()
        #expect(rig.services.count(.loadEntriesByTracker) == loads + 1, "a load is triggered")

        // With a dropped put in the same pass: the drop is said first.
        for toast in rig.toasts.toasts { rig.toasts.dismiss(toast.id) }
        rig.services.script([.fail(FakeStoreServices.status(400))])
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderbbb22", record: Self.folder("Plain"))
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderccc22", record: nested)
        await rig.store.flush()
        #expect(rig.toastLines == [Self.drop1, Self.leakWords])
        #expect(rig.services.writes.count == 1 && rig.queued().isEmpty)
    }

    /// A record in a space goes to its space, and is not the backstop's:
    /// an entry follows its tracker there, so its key is the space's.
    @Test func aSpaceWriteGoesToItsSpace() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let tracker = "\(Self.personal)/\(Self.me)/\(TrackerCollection.number.nsid)/3kspacetrk22"
        let rkey = deterministicEntryRkey(trackerUri: tracker, date: "2026-10-18")
        rig.store.enqueuePut(TrackerCollection.entry.nsid, rkey: rkey, record: Self.entry(tracker: tracker, date: "2026-10-18", value: 2))
        #expect(rig.queued() == [Self.key(.entry, rkey, space: Self.personal)])
        rig.clock.advance(by: 0.001)
        rig.store.enqueueDelete(TrackerCollection.entry.nsid, rkey: "3kentryold22", space: Self.personal)
        await rig.store.flush()
        #expect(rig.services.writes.map(\.kind) == [.spacePutRecord, .spaceDeleteRecord])
        #expect(rig.services.writes.allSatisfy { $0.space == Self.personal })
        #expect(rig.queued().isEmpty && rig.toasts.toasts.isEmpty)
        #expect(rig.services.preview.records(did: Self.me, collection: TrackerCollection.entry.nsid, space: Self.personal).map(\.rkey) == [rkey])
    }

    /// Row 6: an edit made while its record's write is in flight replaces
    /// the op and stays queued; the flush its enqueue asked for fired
    /// mid-drain and only joined it, so the pass asks for another.
    @Test func anEditDuringItsWriteStaysQueued() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let drains = rig.store.drainCount
        let hold = rig.services.preview.hold(.puts)
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("A"))
        rig.timers.advance(by: StoreConstants.flushDebounce)
        await hold.reached()
        #expect(rig.store.flushTimer == nil)

        let edited = Self.folder("A, renamed")
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: edited)
        // Its debounce runs out while the first write is still out: it joins
        // the drain in flight.
        rig.timers.advance(by: StoreConstants.flushDebounce)
        #expect(rig.store.flushTimer == nil && rig.store.drainCount == drains + 1)

        hold.release()
        await rig.store.flush()
        #expect(rig.queued() == [Self.key(.folder, "3kfolderaaa22")])
        #expect(rig.outbox.op(forKey: Self.key(.folder, "3kfolderaaa22"))?.record == edited)
        #expect(rig.store.flushTimer != nil, "left > 0: another pass is asked for")
        #expect(rig.sync.pending == 1)

        await rig.tick()
        #expect(rig.queued().isEmpty)
        #expect(rig.services.writes.map(\.record) == [Self.folder("A"), edited])
    }

    /// Row 7: two flushes at once are one drain, and both return once it
    /// is over.
    @Test func reentrantFlushesShareOneDrain() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let drains = rig.store.drainCount
        let hold = rig.services.preview.hold(.puts)
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("A"))
        let first = Task { @MainActor in
            await rig.store.flush()
            return rig.queued().isEmpty
        }
        let second = Task { @MainActor in
            await rig.store.flush()
            return rig.queued().isEmpty
        }
        await hold.reached()
        #expect(rig.store.drainCount == drains + 1)
        hold.release()
        let (one, two) = (await first.value, await second.value)
        #expect(one && two, "each returned after the write")
        #expect(rig.store.drainCount == drains + 1 && rig.services.writes.count == 1)
    }

    /// A sign-out while a write is out stops the pass: the answer that
    /// comes after changes nothing of the next session.
    @Test func aResetMidDrainDropsThePass() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let hold = rig.services.preview.hold(.puts)
        Self.putTracker(rig, "3kruntrack22a", name: "Run")
        Self.putTracker(rig, "3kruntrack22b", name: "Walk")
        let pass = Task { @MainActor in await rig.store.flush() }
        await hold.reached()
        rig.store.reset()
        hold.release(throwing: FakeStoreServices.status(400))
        await pass.value
        #expect(rig.services.writes.count == 1, "the second op was not tried")
        #expect(rig.toasts.toasts.isEmpty && rig.store.refused.isEmpty)
        #expect(rig.queued().count == 2, "the outbox keeps the account's ops")
        #expect(rig.sync.pending == 0 && !rig.sync.syncing)
    }

    /// The same with a write that lands after the sign-out: it is taken out
    /// of the outbox (it is on the PDS), and nothing of the old session is
    /// put on the sync words.
    @Test func aWriteThatLandsAfterAResetChangesNothingElse() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let hold = rig.services.preview.hold(.puts)
        Self.putTracker(rig, "3kruntrack22a", name: "Run")
        Self.putTracker(rig, "3kruntrack22b", name: "Walk")
        let pass = Task { @MainActor in await rig.store.flush() }
        await hold.reached()
        rig.store.reset()
        hold.release()
        await pass.value
        #expect(rig.services.writes.count == 1)
        #expect(rig.queued() == [Self.key(.number, "3kruntrack22b")])
        #expect(rig.sync.pending == 0 && !rig.sync.syncing)
        #expect(rig.store.journal.entries.isEmpty && rig.toasts.toasts.isEmpty)
    }

    /// The preview services answer as a PDS would: what they were seeded
    /// with and what was written, sorted as the JS loaders sort; "not
    /// found" is nil for a singleton or a record.
    @Test func thePreviewServicesAnswerAsAPDS() async throws {
        let (json, did) = try Self.preview()
        let snapshot = StoreSnapshot(json: .object(json), did: did)
        let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
        let preview = PreviewStoreServices(snapshot: snapshot, did: did, cal: cal)
        var trackers: [RepoRecord] = []
        for substrate in Substrate.order { trackers += try await preview.loadTrackers(did: did, substrate: substrate) }
        #expect(trackers.stableSorted(by: byNewest).map(\.uri) == snapshot.trackers?.map(\.uri))
        let entries = try await preview.loadEntriesByTracker(did: did)
        #expect(entries == snapshot.entriesByTracker)
        #expect(try await preview.loadOwnCollection(did: did, collection: .checkin) == snapshot.checkinRecords)
        #expect(try await preview.loadSingleton(did: did, collection: .preferences) == snapshot.preferences)
        #expect(try await preview.loadSingleton(did: did, collection: .referral) == nil)
        #expect(try await preview.getRecord(did: did, collection: TrackerCollection.preferences.nsid, rkey: "self") == snapshot.preferences?.value)

        try await preview.putRecord(did: did, collection: TrackerCollection.referral.nsid, rkey: "self", record: ["referrer": "did:plc:mira"])
        #expect(try await preview.loadSingleton(did: did, collection: .referral)?.value == ["referrer": "did:plc:mira"])
        try await preview.deleteRecord(did: did, collection: TrackerCollection.referral.nsid, rkey: "self")
        #expect(try await preview.getRecord(did: did, collection: TrackerCollection.referral.nsid, rkey: "self") == nil)

        preview.fail(.call(.loadSingleton, collection: TrackerCollection.progress.nsid), with: FakeStoreServices.status(404))
        preview.fail(.call(.loadSingleton, collection: TrackerCollection.profile.nsid), with: FakeStoreServices.status(502), times: 1)
        #expect(try await preview.loadSingleton(did: did, collection: .progress) == nil)
        await #expect(throws: XRPCError.self) { try await preview.loadSingleton(did: did, collection: .profile) }
        _ = try await preview.loadSingleton(did: did, collection: .profile)

        preview.fail(.call(.loadSpaceBundle, collection: TrackerCollection.folder.nsid), with: FakeStoreServices.status(500))
        let bundle = await preview.loadSpaceBundle(did: did, space: Self.personal)
        #expect(bundle.failed == [TrackerCollection.folder.nsid] && bundle.trackers.isEmpty)
        #expect(await preview.listRepoCollections(did: did)?.contains(TrackerCollection.entry.nsid) == true)
        preview.setHandle("mira.test", did: "did:plc:mira")
        #expect(try await preview.resolveHandleToDid("mira.test") == "did:plc:mira")
        #expect(try await preview.resolveHandleToDid("nobody.test") == nil)
        #expect(preview.calls.count == 22 && preview.calls.filter { $0.kind == .loadTrackers }.count == 6)
    }

    /// The debounce: a write waits `flushDebounce` before its drain.
    @Test func aWriteDrainsAfterTheDebounce() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("A"))
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderbbb22", record: Self.folder("B"))
        #expect(rig.timers.waiting == 1, "one debounce for both")
        rig.timers.advance(by: .milliseconds(199))
        await rig.store.backgroundWork()
        #expect(rig.services.writes.isEmpty)
        await rig.tick()
        #expect(rig.services.writes.count == 2 && rig.queued().isEmpty)
    }

    /// An op the outbox cannot store never syncs: the journal forgets it
    /// and a toast says so (`enqueue`'s and `enqueueDeletes`' catch).
    @Test func anOpTheOutboxCannotStore() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.log.failAppends = true
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("A"))
        #expect(rig.queued().isEmpty && rig.store.journal.entries.isEmpty)
        #expect(rig.toastLines == ["Couldn’t queue an offline change."] && rig.toasts.toasts.first?.kind == .error)
        #expect(rig.store.flushTimer == nil)
        rig.store.enqueueDeletes(TrackerCollection.entry.nsid, rkeys: ["3kentryaaa22", "3kentrybbb22"])
        #expect(rig.queued().isEmpty && rig.store.journal.entries.isEmpty)
        #expect(rig.toastLines == ["Couldn’t queue an offline change.", "Couldn’t queue an offline change."])
    }

    /// `enqueueDeletes`: one write to the outbox, every op journaled with
    /// an id of its own; nothing for no keys.
    @Test func deletesAreOneWrite() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let appends = rig.log.appends
        rig.store.enqueueDeletes(TrackerCollection.entry.nsid, rkeys: [])
        #expect(rig.log.appends == appends)
        rig.store.enqueueDeletes(TrackerCollection.entry.nsid, rkeys: ["3kentryaaa22", "3kentrybbb22"])
        #expect(rig.log.appends == appends + 1)
        #expect(rig.queued() == [Self.key(.entry, "3kentryaaa22"), Self.key(.entry, "3kentrybbb22")])
        #expect(Set(rig.outbox.ops(for: Self.me).compactMap(\.id)).count == 2)
        #expect(rig.store.journal.entries.map(\.op.key) == rig.queued())
        await rig.tick()
        #expect(rig.services.writes.map(\.kind) == [.deleteRecord, .deleteRecord])
    }

    // MARK: 02 §5.23, refused writes (through `enqueuePut`)

    @Test func refusedWrites() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        let store = rig.store
        func closeToasts() {
            for toast in rig.toasts.toasts { rig.toasts.dismiss(toast.id) }
        }
        rig.services.preview.fail(.puts, with: FakeStoreServices.status(400))

        // 1. A new tracker the server refuses: noted, and said once; the
        // reload shows no tracker.
        let t1 = Self.putTracker(rig, "3kruntrack22a", name: "Run")
        let loads = rig.services.count(.loadEntriesByTracker)
        await store.flush()
        #expect(store.refused == [t1])
        #expect(store.wasRefused(t1) && !store.wasRefused(nil) && !store.wasRefused(""))
        #expect(rig.toastLines == [Self.drop1])
        await store.backgroundWork()
        #expect(rig.services.count(.loadEntriesByTracker) == loads + 1 && store.trackers == [])

        // 2. Its page claims it: the toast that counted only it goes.
        #expect(store.claimRefused(t1))
        #expect(rig.toasts.toasts.isEmpty)

        // 3. Again, and one never refused.
        #expect(store.claimRefused(t1))
        #expect(rig.toasts.toasts.isEmpty)
        #expect(!store.claimRefused(Self.uri(.number, "nope")))

        // 4. A tracker and a folder dropped in one pass: one toast.
        let t2 = Self.putTracker(rig, "3kruntrack22b", name: "Walk")
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("Mornings"))
        await store.flush()
        #expect(rig.toastLines == ["2 changes couldn’t be saved and were reverted."])
        #expect(!store.refused.contains { $0.contains(".folder/") })

        // 5. Another pass while that toast is up: its count runs on.
        let t3 = Self.putTracker(rig, "3kjournal22a", name: "Garden", .list)
        await store.flush()
        #expect(rig.toastLines == ["3 changes couldn’t be saved and were reverted."])
        #expect(rig.toasts.toasts.count == 1)
        #expect(store.refused == [t1, t2, t3])

        // 6. Two claims: the toast counts the folder alone.
        #expect(store.claimRefused(t2))
        #expect(rig.toastLines == ["2 changes couldn’t be saved and were reverted."])
        #expect(store.claimRefused(t3))
        #expect(rig.toastLines == [Self.drop1])

        // 7. Claimed once its toast has gone: nothing is pushed.
        let t4 = Self.putTracker(rig, "3kruntrack22c", name: "Row")
        await store.flush()
        closeToasts()
        #expect(store.claimRefused(t4))
        #expect(rig.toasts.toasts.isEmpty)

        // 8. A later put of the same record that lands clears it.
        rig.services.preview.clearFailures()
        rig.store.enqueuePut(TrackerCollection.number.nsid, rkey: "3kruntrack22c", record: Self.tracker(.number, "Row far"))
        await store.flush()
        #expect(!store.wasRefused(t4))
        #expect(store.refused == [t1, t2, t3])

        // 9. One refused, the next a 503: both tried, the drop said, the
        // other still queued.
        let writes = rig.services.writes.count
        rig.services.script([.fail(FakeStoreServices.status(400)), .fail(FakeStoreServices.status(503))])
        let a = Self.putTracker(rig, "3kruntrack22d", name: "A")
        Self.putTracker(rig, "3kruntrack22e", name: "B")
        let loadsBefore9 = rig.services.count(.loadEntriesByTracker)
        await store.flush()
        #expect(rig.services.writes.count == writes + 2)
        #expect(rig.toastLines == [Self.drop1])
        #expect(store.wasRefused(a))
        #expect(rig.queued() == [Self.key(.number, "3kruntrack22e")])
        await store.backgroundWork()
        #expect(rig.services.count(.loadEntriesByTracker) == loadsBefore9 + 1, "a load ran (the pass was stopped to retry)")
        await store.flush()
        #expect(rig.queued().isEmpty)

        // 10. A put in flight when its tracker is deleted, refused after:
        // counted, and no refusal stands.
        closeToasts()
        let hold = rig.services.preview.hold(.puts)
        let gone = Self.putTracker(rig, "3kruntrack22f", name: "Gone")
        let pass = Task { @MainActor in await store.flush() }
        await hold.reached()
        store.forgetRefused(gone)                 // what deleteTracker calls
        hold.release(throwing: FakeStoreServices.status(400))
        await pass.value
        #expect(!store.wasRefused(gone))
        #expect(rig.toastLines == [Self.drop1])
        #expect(!store.claimRefused(gone), "it can't be claimed")

        // 11. Refused, then deleted.
        closeToasts()
        rig.services.preview.fail(.puts, with: FakeStoreServices.status(400))
        let t5 = Self.putTracker(rig, "3kruntrack22g", name: "T5")
        await store.flush()
        #expect(store.wasRefused(t5))
        store.forgetRefused(t5)
        #expect(!store.wasRefused(t5) && !store.refused.contains(t5))
        #expect(store.refused == [t1, t2, t3, a])

        // 12. Sign-out forgets them.
        store.reset()
        #expect(store.refused == [] && store.retrying == false && !store.wasRefused(t1))
    }

    /// check-shell: claimed while the pass still runs (the screen saw
    /// `refused` first), it is left out of the pass's toast.
    @Test func aClaimMidPassIsLeftOut() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.preview.fail(.put(TrackerCollection.number.nsid), with: FakeStoreServices.status(400))
        let hold = rig.services.preview.hold(.put(TrackerCollection.folder.nsid))
        let swim = Self.putTracker(rig, "3kruntrack22a", name: "Swim")
        rig.clock.advance(by: 0.001)                       // the folder's op is the later one
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("Evenings"))
        let pass = Task { @MainActor in await rig.store.flush() }
        await hold.reached()
        #expect(rig.store.refused == [swim])
        #expect(rig.store.claimRefused(swim))
        hold.release(throwing: FakeStoreServices.status(400))
        await pass.value
        #expect(rig.toastLines == [Self.drop1], "only the folder is said")
    }

    /// check-shell: a transient failure is no refusal.
    @Test func aTransientFailureIsNoRefusal() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.preview.fail(.puts, with: FakeStoreServices.status(503))
        let row = Self.putTracker(rig, "3kruntrack22a", name: "Row")
        await rig.store.flush()
        #expect(!rig.store.wasRefused(row) && rig.toasts.toasts.isEmpty)
    }

    /// A refused tracker in a space is noted by its space URI.
    @Test func aRefusedSpaceTrackerIsNotedByItsSpaceUri() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.preview.fail(.puts, with: FakeStoreServices.status(403))
        rig.store.enqueuePut(TrackerCollection.number.nsid, rkey: "3kspacetrk22", record: Self.tracker(.number, "Private"),
                             space: Self.personal)
        await rig.store.flush()
        #expect(rig.store.refused == ["\(Self.personal)/\(Self.me)/\(TrackerCollection.number.nsid)/3kspacetrk22"])
    }

    // MARK: 02 §5.25, signed out (the core's part)

    /// No account: nothing is queued, written, toasted or stored, and the
    /// state is as it was.
    @Test func signedOutTheCoreDoesNothing() async throws {
        let rig = try StoreRig()
        let store = rig.store
        store.reset()
        let before = store.snapshot
        store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("Body"))
        store.enqueueDelete(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22")
        store.enqueueDeletes(TrackerCollection.entry.nsid, rkeys: ["3kentryaaa22"])
        await store.flush()
        await store.refresh()
        store.connectivityChanged(online: true)
        store.foregroundResync()
        store.persist()
        await store.backgroundWork()
        #expect(store.noAccount)
        #expect(!store.claimRefused(Self.uri(.number, "3kruntrack22a")) && !store.wasRefused(Self.uri(.number, "3kruntrack22a")))
        #expect(rig.outbox.count(for: Self.me) == 0 && rig.log.appends == 0)
        #expect(rig.services.calls.isEmpty)
        #expect(rig.toasts.toasts.isEmpty && rig.timers.waiting == 0)
        #expect(rig.snapshots.read(did: Self.me) == nil)
        #expect(store.status == .idle && store.snapshot == before && store.refused.isEmpty)
    }

    // MARK: 02 §5.21, initialize paints

    /// The preview account's snapshot paints `ready`, with nothing of a
    /// load in it.
    @Test func initializePaintsTheFixturesSnapshot() async throws {
        let (json, did) = try Self.preview()
        let rig = try StoreRig()
        rig.snapshots.write(StoreSnapshot(json: .object(json), did: did), did: did)
        rig.store.initialize(did: did, handle: "alex.test")
        let store = rig.store
        #expect(store.status == .ready)
        #expect(store.loadedAt == nil && store.settledAt == nil && store.error == nil)
        let names = (json["trackers"]?.arrayValue ?? []).compactMap { $0.objectValue?["value"]?.objectValue?["name"]?.stringValue }
        #expect(names.count == 10 && store.trackers.map(\.tracker.name) == names)
        #expect(store.entriesByTracker.values.reduce(0) { $0 + $1.count } == 317)
        #expect(store.checkinRecords.count == 78 && store.preferences != nil && store.checkins != nil)
        #expect(store.known.isEmpty, "the fixture has no known")
        #expect(store.timerConflicts == Analytics.findSessionConflicts(store.entriesByTracker))
        #expect(store.did == did && store.myHandle == "alex.test" && rig.device.did == did)
        #expect(rig.sync.pending == 0 && rig.sync.online)
        await store.backgroundWork()
        #expect(rig.services.writes.isEmpty)
    }

    @Test func anEmptyTrackersListPaintsReady() async throws {
        let rig = try StoreRig()
        rig.snapshots.write(try Self.snapshot(#"{"trackers":[]}"#), did: Self.me)
        rig.store.initialize(did: Self.me, handle: nil)
        #expect(rig.store.status == .ready && rig.store.trackers.isEmpty)
    }

    @Test func noSnapshotStartsLoading() async throws {
        let rig = try StoreRig()
        rig.snapshots.write(try Self.snapshot(#"{"folders":[]}"#), did: Self.me)
        rig.store.initialize(did: Self.me, handle: nil)
        #expect(rig.store.status == .loading)
        let other = try StoreRig()
        other.store.initialize(did: Self.me, handle: nil)
        #expect(other.store.status == .loading)
    }

    @Test func knownRestoresOnlyTheSlices() async throws {
        let rig = try StoreRig()
        rig.snapshots.write(try Self.snapshot(#"{"trackers":[],"known":["preferences","bogus"]}"#), did: Self.me)
        rig.store.initialize(did: Self.me, handle: nil)
        #expect(rig.store.known == [.preferences])
    }

    /// The painted state written back has `persist()`'s keys, and reads
    /// back as what was painted.
    @Test func persistWritesThePaintedState() async throws {
        let (json, did) = try Self.preview()
        let rig = try StoreRig()
        let cached = StoreSnapshot(json: .object(json), did: did)
        rig.snapshots.write(cached, did: did)
        rig.store.initialize(did: did, handle: nil)
        let written = rig.store.snapshot
        #expect(Set(written.json.keys) == Set(JSStoreSnapshotFixture.persistKeys))
        #expect(written == cached.painted)
        rig.store.persistNow()
        let file = try Data(contentsOf: rig.files.snapshot(did: did))
        #expect(StoreSnapshot(json: try TrackerJSON.decode(file), did: did).painted == cached.painted)
    }

    /// 00 C-43: the ops still queued are laid over the painted snapshot.
    @Test func initializeLaysTheQueuedOpsOverThePaint() async throws {
        let rig = try StoreRig(online: false)
        let kept = RepoRecord(uri: Self.uri(.folder, "3kfolderaaa22"), rkey: "3kfolderaaa22", cid: "bafy1",
                              collection: TrackerCollection.folder.nsid, value: Self.folder("Kept"))
        let gone = RepoRecord(uri: Self.uri(.folder, "3kfolderbbb22"), rkey: "3kfolderbbb22", cid: "bafy2",
                              collection: TrackerCollection.folder.nsid, value: Self.folder("Gone"))
        rig.snapshots.write(StoreSnapshot(trackers: [], folders: [kept, gone]), did: Self.me)
        try rig.outbox.add(.delete(did: Self.me, collection: TrackerCollection.folder.nsid, rkey: "3kfolderbbb22", ts: 1, id: "a"))
        try rig.outbox.add(.put(did: Self.me, collection: TrackerCollection.folder.nsid, rkey: "3kfolderccc22",
                                record: Self.folder("New"), ts: 2, id: "b"))
        try rig.outbox.add(.put(did: Self.me, collection: TrackerCollection.number.nsid, rkey: "3kruntrack22a",
                                record: Self.tracker(.number, "Queued"), ts: 3, id: "c"))
        try rig.outbox.add(.put(did: "did:plc:other", collection: TrackerCollection.folder.nsid, rkey: "3kfolderddd22",
                                record: Self.folder("Theirs"), ts: 4, id: "d"))
        rig.store.initialize(did: Self.me, handle: nil)
        #expect(rig.store.status == .ready)
        #expect(rig.store.folders.map(\.rkey) == ["3kfolderccc22", "3kfolderaaa22"])
        #expect(rig.store.folders.first?.cid == nil && rig.store.folders.last?.cid == "bafy1")
        #expect(rig.store.trackers.map(\.rkey) == ["3kruntrack22a"] && rig.store.trackers.first?.substrate == .number)
        #expect(rig.sync.pending == 3 && !rig.sync.online)
    }

    /// 00 C-43 for the clock: the snapshot was not written after the clock
    /// changed, but the `timer/self` op was queued. A queued delete (the
    /// clock stopped and its session queued) paints no clock, so it cannot
    /// be stopped and committed twice; a queued put (a clock started) is
    /// the clock, so the next start commits it; a clock kept on this device
    /// stands over a queued delete, and gives way to a later public clock
    /// whose put is queued, with nothing handed off or queued.
    @Test func initializeSettlesTheClockAgainstTheQueuedTimerOp() async throws {
        typealias Clock = RunningClockStoreTests
        let (piano, reading) = (Clock.time("3ktimebbbb22", "Piano"), Clock.time("3ktimeaaaa22", "Reading"))
        let running = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:00:00.000Z")
        let timerNS = TrackerCollection.timer.nsid
        let timerKey = Self.key(.timer, "self")

        let stopped = try StoreRig(tids: Clock.tids, online: false)
        stopped.snapshots.write(StoreSnapshot(trackers: [piano], runningTimer: running), did: Self.me)
        let session = Clock.session(piano, "3ksessionold1", start: running.startedAt, end: "2026-10-18T19:20:00.000Z", seconds: 1200)
        try stopped.outbox.add(.put(did: Self.me, collection: TrackerCollection.entry.nsid, rkey: session.rkey, record: session.value,
                                    ts: 1, id: "a"))
        try stopped.outbox.add(.delete(did: Self.me, collection: timerNS, rkey: "self", ts: 2, id: "b"))
        stopped.store.initialize(did: Self.me, handle: nil)
        #expect(stopped.store.runningTimer == nil)
        #expect(stopped.store.entriesByTracker[piano.uri]?.map(\.rkey) == ["3ksessionold1"])
        #expect(stopped.store.stopClock() == nil && stopped.store.entriesByTracker[piano.uri]?.count == 1)
        #expect(stopped.queued() == [Self.key(.entry, "3ksessionold1"), timerKey])

        let started = try StoreRig(tids: Clock.tids, online: false)
        started.snapshots.write(StoreSnapshot(trackers: [piano, reading]), did: Self.me)
        try started.outbox.add(.put(did: Self.me, collection: timerNS, rkey: "self", record: Clock.timerRecord(running), ts: 1, id: "a"))
        started.store.initialize(did: Self.me, handle: nil)
        #expect(started.store.runningTimer == running)
        #expect(started.store.startClock(reading) == OkResult(ok: true, rkey: "3ksession0001"))
        #expect(started.store.entriesByTracker[piano.uri]?.first?.value["value"] == 1200)

        let secret = Clock.time("3kspacetrk22", "Secret", space: Clock.personal)
        let mine = RunningClock(trackerUri: secret.uri, startedAt: "2026-10-18T18:50:00.000Z")
        let local = try StoreRig(tids: Clock.tids, online: false)
        local.snapshots.write(StoreSnapshot(trackers: [secret, piano], runningTimer: mine), did: Self.me)
        try local.outbox.add(.delete(did: Self.me, collection: timerNS, rkey: "self", ts: 1, id: "a"))
        local.store.initialize(did: Self.me, handle: nil)
        #expect(local.store.runningTimer == mine)

        let later = try StoreRig(tids: Clock.tids, online: false)
        later.snapshots.write(StoreSnapshot(trackers: [secret, piano], runningTimer: mine), did: Self.me)
        try later.outbox.add(.put(did: Self.me, collection: timerNS, rkey: "self", record: Clock.timerRecord(running), ts: 1, id: "a"))
        later.store.initialize(did: Self.me, handle: nil)
        #expect(later.store.runningTimer == running)
        #expect(later.store.entriesByTracker.isEmpty && later.queued() == [timerKey])
    }

    // MARK: Binding and letting go

    @Test func initializeIsOncePerAccount() async throws {
        let rig = try StoreRig()
        await rig.signIn(handle: "me.test")
        let drains = rig.store.drainCount
        rig.store.initialize(did: Self.me, handle: "renamed.test")
        rig.store.initialize(did: Self.me, handle: nil)
        rig.store.initialize(did: "", handle: "nobody.test")
        await rig.store.backgroundWork()
        #expect(rig.store.myHandle == "renamed.test" && rig.store.did == Self.me)
        #expect(rig.store.drainCount == drains, "the same account again starts no resync")
    }

    /// Another account in the same session: the first is let go first.
    @Test func anotherAccountResetsFirst() async throws {
        let rig = try StoreRig()
        await rig.signIn()
        rig.services.preview.fail(.puts, with: FakeStoreServices.status(400))
        let run = Self.putTracker(rig, "3kruntrack22a", name: "Run")
        await rig.store.flush()
        #expect(rig.store.refused == [run])
        let gen = rig.store.sessionGen
        rig.store.initialize(did: "did:plc:other", handle: nil)
        #expect(rig.store.sessionGen == gen + 1)
        #expect(rig.store.did == "did:plc:other" && rig.store.myHandle == nil)
        #expect(rig.store.refused.isEmpty && rig.store.status == .loading && rig.device.did == "did:plc:other")
        // Its resync's load lands: the other account, read whole.
        await rig.store.backgroundWork()
        #expect(rig.store.status == .ready && rig.store.trackers.isEmpty && rig.store.loadedAt != nil)
        #expect(rig.services.calls.last { $0.kind == .loadEntriesByTracker }?.did == "did:plc:other")
    }

    /// `reset(forgetSnapshot: true)` deletes the account's snapshot; a
    /// plain reset keeps it (and the outbox either way).
    @Test func resetForgetsTheSnapshotOnlyWhenAsked() async throws {
        let rig = try StoreRig()
        rig.snapshots.write(try Self.snapshot(#"{"trackers":[]}"#), did: Self.me)
        await rig.signIn()
        rig.store.enqueuePut(TrackerCollection.folder.nsid, rkey: "3kfolderaaa22", record: Self.folder("A"))
        rig.store.reset()
        #expect(rig.snapshots.read(did: Self.me) != nil)
        #expect(rig.store.status == .idle && rig.store.did == nil && rig.device.did == nil)
        #expect(rig.store.flushTimer == nil && rig.sync.pending == 0)
        rig.network.isOnline = false                       // the resync drains nothing
        await rig.signIn()
        rig.store.reset(forgetSnapshot: true)
        #expect(rig.snapshots.read(did: Self.me) == nil)
        #expect(rig.outbox.count(for: Self.me) == 1)
    }

    /// The foreground resync: online and bound, at most once in
    /// `minInterval`, counting every other resync.
    @Test func theForegroundResyncHasAFloor() async throws {
        #expect(StoreConstants.foregroundResyncMinInterval == .seconds(30))
        let rig = try StoreRig()
        await rig.signIn()                                   // a resync at 20:20:00
        let drains = rig.store.drainCount
        rig.clock.advance(by: 29.9)
        rig.store.foregroundResync()
        await rig.store.backgroundWork()
        #expect(rig.store.drainCount == drains)
        rig.clock.advance(by: 0.1)
        rig.network.isOnline = false
        rig.store.foregroundResync()
        await rig.store.backgroundWork()
        #expect(rig.store.drainCount == drains)
        rig.network.isOnline = true
        rig.store.foregroundResync()
        await rig.store.backgroundWork()
        #expect(rig.store.drainCount == drains + 1)
        // That one counts too.
        rig.clock.advance(by: 10)
        rig.store.foregroundResync(minInterval: 5)
        await rig.store.backgroundWork()
        #expect(rig.store.drainCount == drains + 2)
        await rig.store.refresh()
        rig.store.foregroundResync(minInterval: 5)
        await rig.store.backgroundWork()
        #expect(rig.store.drainCount == drains + 3, "refresh() is a resync; the foreground's waited")
    }

    /// A resync's time is taken as it starts, before its first wait, as the
    /// JS's is: the app coming to the foreground in the same turn as the
    /// launch's resync (or a reconnect's) finds it and starts no second
    /// load.
    @Test func aResyncCountsFromTheMomentItStarts() async throws {
        let rig = try StoreRig()
        rig.store.initialize(did: Self.me, handle: nil)
        rig.store.foregroundResync()
        await rig.store.backgroundWork()
        #expect(rig.services.count(.loadEntriesByTracker) == 1 && rig.store.drainCount == 1)
        rig.clock.advance(by: 60)
        rig.store.connectivityChanged(online: true)
        rig.store.foregroundResync()
        await rig.store.backgroundWork()
        #expect(rig.services.count(.loadEntriesByTracker) == 2 && rig.store.drainCount == 2)
    }

    // MARK: Fixtures

    /// A preview account's snapshot (preview-london-2026-10-18T2020.json's
    /// `artboard` variant) and its DID.
    static func preview() throws -> (json: JSONObject, did: String) {
        let url = try #require(Bundle.module.url(forResource: "preview-london-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
        let file = try TrackerJSON.decode(Data(contentsOf: url))
        let entry = try #require(file.objectValue?["variants"]?.objectValue?["artboard"]?.objectValue)
        return (try #require(entry["snapshot"]?.objectValue), try #require(entry["did"]?.stringValue))
    }

    static func snapshot(_ text: String) throws -> StoreSnapshot {
        StoreSnapshot(json: try TrackerJSON.decode(Data(text.utf8)), did: me)
    }
}
