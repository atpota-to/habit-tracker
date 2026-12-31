// The store's session: what a snapshot paints, what signing out leaves, what
// was refused, and that nothing happens with no account (docs/ios/port/
// 02-store.md §5.21's painting, §5.23, §5.25; 00-conventions.md §3.18). 00
// §4.6 names no suite for §5.23 and §5.25 over the store.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct StoreCoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    private func put(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject) {
        world.host.put(value, did: V.me, collection: collection.nsid, rkey: rkey)
    }

    private func run(_ rkey: String = "run") -> RepoRecord { V.row("number", rkey, ["name": "Run", "inputMethod": "value"]) }

    // MARK: §5.21, painting

    /// The preview's sample account, painted offline: ready, never loaded.
    @Test func theFixture() async throws {
        let fixture = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json")).objectValue
        for (name, value) in try #require(fixture?["variants"]?.objectValue) {
            let variant = try #require(value.objectValue)
            let did = try #require(variant["did"]?.stringValue)
            let world = StoreWorld()
            let snapshot = StoreSnapshot(json: try #require(variant["snapshot"]?.objectValue), did: did)
            world.snapshots.save(snapshot, did: did)
            world.snapshots.persistNow()
            world.network.isOnline = false
            let store = world.store
            store.initialize(did: did, handle: nil)
            guard snapshot.paints else { continue }
            #expect(store.status == .ready && store.loadedAt == nil && store.settledAt == nil && store.partsAt == nil, "\(name)")
            #expect(store.slices == snapshot.slices && store.runningTimer == snapshot.runningTimer, "\(name)")
            #expect(store.known == snapshot.knownSlices, "\(name)")
            // Saved again, it says the same, under the same keys.
            await world.settle()
            store.persist()
            store.persistNow()
            let saved = try #require(world.snapshots.json(did: did))
            #expect(Set(saved.keys) == SnapshotTests.keys, "\(name)")
            let again = StoreSnapshot(json: saved, did: did)
            #expect(again.slices == snapshot.slices && again.runningTimer == snapshot.runningTimer
                && again.knownSlices == snapshot.knownSlices, "\(name)")
        }
    }

    /// Nothing tracked yet is an answer, not a wait.
    @Test func anEmptySnapshot() async {
        world.snapshots.save(StoreSnapshot(json: ["trackers": [], "known": ["preferences", "bogus"]], did: V.me), did: V.me)
        world.network.isOnline = false
        await world.signIn()
        #expect(store.status == .ready && store.trackers.isEmpty && store.known == [.preferences] && store.loadedAt == nil)
    }

    /// Without one it waits for its first load.
    @Test func noSnapshot() async {
        world.network.isOnline = false
        await world.signIn()
        #expect(store.status == .loading && store.did == V.me)
    }

    /// The launch after one that was cut short: a snapshot older than the
    /// queue is painted with the queue over it (C-43).
    @Test func theQueueOverTheSnapshot() async throws {
        put(.number, "run", ["name": "Run"])
        await world.signIn()
        store.persistNow()
        let old = try #require(world.snapshots.snapshot(did: V.me))
        world.network.isOnline = false
        world.log(run(), 7)
        world.create(.list, "journal")
        world.delete(run())
        store.enqueuePut(.timer, "self", ["tracker": .string(V.uri("time", "reading")), "startedAt": "2026-10-18T19:00:00.000Z"])
        store.persistNow()
        world.snapshots.save(old, did: V.me)
        world.snapshots.persistNow()

        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        next.network.isOnline = false
        next.store.initialize(did: V.me, handle: nil)
        #expect(next.store.status == .ready && next.store.trackers.map(\.rkey) == ["journal"])
        #expect(next.store.runningTimer?.trackerUri == V.uri("time", "reading"))
        #expect(next.sync.pending == 4 && !next.sync.online)
    }

    /// A clock on a space's tracker runs on this device only, so a queued
    /// public one doesn't take its place.
    @Test func aClockOfItsOwn() throws {
        let local = RunningClock(trackerUri: V.uri(in: V.personal, "time", "sit"), startedAt: "2026-10-18T19:00:00.000Z")
        world.snapshots.save(StoreSnapshot(RecordSlices(), runningTimer: local, known: []), did: V.me)
        try world.outbox.add(V.delete("d", "timer", "self"))
        world.network.isOnline = false
        store.initialize(did: V.me, handle: nil)
        #expect(store.runningTimer == local && store.isLocalClock())
    }

    // MARK: Signing out, and in again

    /// Everything goes but the snapshot and the queue, unless the account is
    /// forgotten.
    @Test(arguments: [false, true]) func reset(_ forget: Bool) async {
        put(.number, "run", ["name": "Run"])
        await world.signIn()
        world.network.isOnline = false
        world.create(.number, "swim")
        #expect(world.sync.pending == 1)
        store.reset(forgetSnapshot: forget)
        #expect(store.did == nil && store.status == .idle && store.trackers.isEmpty && store.known.isEmpty)
        #expect(store.loadedAt == nil && store.settledAt == nil && store.refused.isEmpty && store.partsAt == nil)
        #expect(world.sync.pending == 0 && !world.sync.syncing && world.queued.count == 1)
        let kept = world.snapshots.snapshot(did: V.me)
        #expect(forget ? kept == nil : kept?.trackers?.count == 2)
        // A flush set before it isn't another account's.
        world.network.isOnline = true
        world.timers.advance(ms: 1000)
        await world.settle()
        #expect(world.services.writes.isEmpty)
    }

    /// Another account straight after: its own snapshot, its own queue, and
    /// the pass still sending for the first one touches nothing.
    @Test func anotherAccount() async {
        await world.signIn()
        world.create(.number, "run")
        world.create(.number, "swim")
        let gate = world.services.hold { $0.puts(.number) }
        Task { await store.flush() }
        await world.settle()
        #expect(gate.isWaiting)
        store.reset()
        world.host.put(["name": "Sketch"], did: "did:plc:mira", collection: TrackerCollection.number.nsid, rkey: "sketch")
        await world.signIn("did:plc:mira")
        #expect(store.trackers.map(\.rkey) == ["sketch"] && store.status == .ready)
        gate.open()
        await world.settle()
        // The write landed as the account that made it; the next waits for it.
        #expect(world.services.writes.map(\.did) == [V.me] && world.queued.map(\.rkey) == ["swim"])
        #expect(store.trackers.map(\.rkey) == ["sketch"] && world.sync.pending == 0 && !world.sync.syncing)
        store.reset()
        await world.signIn()
        #expect(world.queued.isEmpty && Set(store.trackers.map(\.rkey)) == ["run", "swim"])
        #expect(world.services.writes.map(\.did) == [V.me, V.me])
    }

    // MARK: §5.23, refused writes

    @Test func refusedWrites() async {
        let one = DrainLoadTests.dropped
        func n(_ n: Int) -> String { "\(n) changes couldn’t be saved and were reverted." }
        await world.signIn()
        let services = world.services
        let refuse: FakeStoreServices.Rule = { $0.kind == .put ? StoreWorld.error(400) : nil }
        services.fail(refuse)

        // 1
        let t1 = world.create(.number, "t1", name: "Run")
        await world.flush()
        #expect(store.refused == [t1.uri] && store.wasRefused(t1.uri) && !store.wasRefused(nil))
        #expect(world.messages == [one] && store.trackers.isEmpty)
        // 2, 3
        #expect(store.claimRefused(t1.uri) && world.messages.isEmpty)
        #expect(store.claimRefused(t1.uri) && !store.claimRefused(V.uri("number", "nope")) && world.messages.isEmpty)
        // 4
        let t2 = world.create(.number, "t2")
        world.createFolder("mornings", name: "Mornings")
        await world.flush()
        #expect(world.messages == [n(2)] && store.refused == [t1.uri, t2.uri])
        // 5
        let t3 = world.create(.list, "t3")
        await world.flush()
        #expect(world.messages == [n(3)] && store.refused == [t1.uri, t2.uri, t3.uri])
        // 6
        #expect(store.claimRefused(t2.uri) && world.messages == [n(2)])
        #expect(store.claimRefused(t3.uri) && world.messages == [one])
        // 7
        let t4 = world.create(.number, "t4")
        await world.flush()
        for toast in world.toasts.toasts { world.toasts.dismiss(toast.id) }
        #expect(store.claimRefused(t4.uri) && world.messages.isEmpty)
        // 8
        services.answer()
        world.create(.number, "t4", name: "Again")
        await world.flush()
        #expect(!store.wasRefused(t4.uri) && store.refused == [t1.uri, t2.uri, t3.uri])
        // 9
        services.fail { call in
            call.kind == .put ? StoreWorld.error(call.rkey == "a" ? 400 : 503) : nil
        }
        services.forgetCalls()
        let a = world.create(.number, "a")
        world.create(.number, "b")
        await world.flush()
        #expect(services.writes.count == 2 && world.messages == [one] && store.wasRefused(a.uri))
        #expect(world.queued.map(\.rkey) == ["b"] && services.calls.contains { $0.reads(.entry) })
        for toast in world.toasts.toasts { world.toasts.dismiss(toast.id) }
        services.answer()
        await world.flush()
        // 10
        let gone = world.create(.number, "gone")
        let gate = services.hold { $0.puts(.number) }
        Task { await store.flush() }
        await world.settle()
        world.delete(gone)
        gate.open(StoreWorld.error(400))
        await world.settle()
        #expect(!store.wasRefused(gone.uri) && world.messages == [one])
        await world.flush()
        // 11
        services.fail(refuse)
        let t5 = world.create(.number, "t5")
        await world.flush()
        #expect(store.wasRefused(t5.uri))
        world.delete(t5)
        #expect(!store.wasRefused(t5.uri) && !store.refused.contains(t5.uri))
        // 12
        store.reset()
        #expect(store.refused.isEmpty && !store.retrying)
    }

    /// A page claims its tracker while the pass runs: only the folder is said.
    @Test func claimedMidPass() async {
        await world.signIn()
        world.services.fail { $0.kind == .put ? StoreWorld.error(400) : nil }
        let run = world.create(.number, "run")
        world.clock.advance(seconds: 1)
        world.createFolder("body")
        let gate = world.services.hold { $0.puts(.folder) }
        Task { await store.flush() }
        await world.settle()
        #expect(gate.isWaiting && store.wasRefused(run.uri) && world.messages.isEmpty)
        #expect(store.claimRefused(run.uri))
        gate.open(StoreWorld.error(400))
        await world.settle()
        #expect(world.messages == [DrainLoadTests.dropped])
    }

    /// A host that is down refuses nothing.
    @Test func downIsNotRefused() async {
        await world.signIn()
        world.services.fail { $0.kind == .put ? StoreWorld.error(503) : nil }
        let run = world.create(.number, "run")
        await world.flush()
        #expect(!store.wasRefused(run.uri) && world.messages.isEmpty)
    }

    // MARK: §5.25, no account

    /// What a mutation can reach without an account changes nothing and says
    /// nothing. Its table's other rows are the later writers' own.
    @Test func noAccount() async {
        let reading = V.row("time", "reading", ["name": "Reading"])
        #expect(store.noAccount)
        store.enqueuePut(.number, "run", ["name": "Run"])
        store.enqueueDelete(.number, "run")
        store.enqueueDeletes(.entry, ["a", "b"])
        store.enqueueOccurrence("evening-2026-10-18-1", [:])
        #expect(store.addTimeEntry(reading, startedAt: "2026-10-20T08:00:00.000Z", endedAt: "2026-10-20T08:30:00.000Z")
            == OkResult(ok: false))
        noEntry(reading)
        await store.savePreferences(["theme": .set("dark")])
        await store.setUnits(.imperial)
        #expect(await store.syncConnectedTracker(run()) == ConnectionSyncResult(ok: false))
        await noConnections()
        await noSingletons()
        await noCheckins()
        await noThings()
        #expect(await store.changesLeft() == ChangesLeft() && !store.deviceClock(of: V.me))
        store.forgetAccountOnDevice(V.me)
        await store.load()
        await store.flush()
        await store.refresh()
        store.persist()
        await world.settle()
        #expect(store.status == .idle && store.slices == RecordSlices() && store.settledAt == nil && store.known.isEmpty)
        #expect(world.outbox.ops(for: V.me).isEmpty && world.toasts.toasts.isEmpty && world.services.calls.isEmpty)
        #expect(world.haptics.felt.isEmpty)
    }

    /// The entry writers and the clock, each with what it answers.
    private func noEntry(_ reading: RepoRecord) {
        let no = OkResult(ok: false), run = run(), garden = V.row("list", "garden"), lifts = V.row("dataset", "lifts"),
            darts = V.row("game", "darts"), entry = V.row("entry", "e", ["createdAt": "2026-10-18T09:00:00.000Z"]),
            clock = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T09:00:00.000Z")
        #expect(store.logNumber(run, value: 5) == no && store.stepCounter(run, delta: 1) == CounterResult(ok: false))
        #expect(store.tapToggle(run, entries: []) == no && store.editDay(run, date: "2026-10-18", value: 1) == no)
        #expect(store.applyPreset(run, preset: Preset(raw: ["value": 1])) == no)
        store.clearDay(run)
        store.untapToggle(run, entries: [])
        #expect(store.editTimeEntry(reading, entry: entry, note: "x") == no)
        store.deleteTimeEntry(reading, entry: entry)
        #expect(store.resolveTimerConflict(trackerUri: reading.uri, drop: ["e"]) == no)
        #expect(store.startClock(reading) == nil && store.stopClock() == nil && store.restoreClock(clock) == no)
        #expect(store.settleLocalClock())
        store.setClockCategory("Deep")
        store.setClockNote("x")
        store.cancelClock()
        #expect(store.addListEntry(garden, text: "Planted garlic") == no && store.editListEntry(garden, entry: entry, text: "x") == no)
        store.deleteListEntry(garden, entry: entry)
        #expect(store.addRow(lifts, fields: [FieldValue(raw: ["key": "reps", "value": 5])]) == no)
        #expect(store.editRow(lifts, entry: entry, note: "x") == no)
        store.deleteRow(lifts, entry: entry)
        #expect(store.startGameSession(darts) == no && store.logGameSession(darts, rounds: []) == no)
        #expect(store.addGameRound(darts, session: entry, round: GameRound()) == no && store.endGameSession(darts, session: entry) == no)
        #expect(store.editGameRound(darts, session: entry, index: 0, round: GameRound()) == no)
        #expect(store.deleteGameRound(darts, session: entry, index: 0) == no)
        #expect(store.setGameResult(darts, session: entry, result: .win) == no && store.setGameOpponent(darts, session: entry, opponent: "x") == no)
        store.deleteGameSession(darts, session: entry)
        store.cancelGameSession(darts, session: entry)
        store.restoreEntry(garden, entry: entry)
        #expect(store.setEntryVisibility(garden, entry: entry, visibility: .public) == no)
        #expect(store.runningTimer == nil && store.timerConflicts.isEmpty && store.deletedRows.isEmpty)
    }

    /// Counting another app's records, and sharing.
    private func noConnections() async {
        let no = ConnectionSyncResult(ok: false), run = run(), posts = ConnectionConfig(raw: ["collection": "app.bsky.feed.post"])
        #expect(await store.syncLibraryCount(run, records: []) == no)
        #expect(await store.refreshConnection(run) == no)
        #expect(await store.backfillConnectedTracker(run) == no)
        #expect(await store.backfillWithFeedback(run) == no)
        #expect(await store.previewConnection(posts) == nil)
        #expect(await store.fetchRepoCollections() == [])
        #expect(await store.fetchSampleFields("app.bsky.feed.post") == SampleFields())
        await store.connectTracker(run, connection: posts)
        store.disconnectTracker(run)
        store.saveShareConfig(run, ShareConfig(raw: ["enabled": true]))
        store.markTrackerShared(run.uri)
        store.maybeAutoShare(run, entry: "r1")
        store.maybeAutoShareMilestone(V.row("project", "move", ["share": ["enabled": true]]), step: "m1")
        await store.setAutoShareEnabled(false)
        await store.setHaptics(false)
        #expect(store.isAutoShareEnabled && world.compose.pendingCount == 0)
        #expect(world.device.kv.string(forKey: ShareLedger.key(did: V.me)) == nil)
    }

    private func noSingletons() async {
        #expect(await store.saveProfile(["displayName": .set("Al")]) == OkResult(ok: false))
        #expect((try? await store.getBskyProfileRecord()) == .some(nil))
        #expect((try? await store.importBskyProfile()) == ProfileImportResult(ok: false, empty: true))
        await store.saveProgress(["claimedLevel": .set(3)])
        await store.equipBadge("first-week")
        await store.markLevelClaimed(3)
        #expect(await store.recordReferral("did:plc:mira") == ReferralResult(ok: false, reason: .signedOut))
        #expect(await store.acceptReferral() == ReferralResult(ok: false, reason: .noPending))
        store.declineReferral()
        await store.completeOnboarding()
        #expect(store.seedOnboarding(items: [SeedItem(id: "water", substrate: .number, fields: ["name": "Water"])],
                                     groups: [FolderDef(name: "Body", ids: ["water"])]).isEmpty)
        await store.saveQuickLog(QuickLogState(removed: [V.uri("number", "run")]))
        await store.setQuickLogMode(V.uri("number", "run"), .square)
    }

    /// The setup's actions toast on the web; here nothing signed out speaks
    /// (C-97).
    private func noCheckins() async {
        #expect(await store.createCheckin(name: "Evening") == nil && store.startOccurrence("evening") == nil)
        await store.saveCheckins(["checkins": .set([])])
        #expect(await store.updateCheckin("evening", ["name": .set("X")]) == nil)
        await store.deleteCheckin("evening")
        await store.reorderCheckins(["evening"])
        #expect(await store.reorderCheckinTrackers("evening", orderedUris: []) == nil)
        #expect(await store.moveCheckinTracker("evening", trackerUri: V.uri("number", "run"), to: 0) == nil)
        #expect(await store.toggleCheckinTracker("evening", trackerUri: V.uri("number", "run")) == nil)
        #expect(await store.setCheckinPaused("evening", true) == nil)
        #expect(await store.pauseCheckins(until: .distantFuture) == OkResult(ok: false))
        await store.resumeCheckins()
        let rkey = "evening-2026-10-18-1", run = V.uri("number", "run")
        #expect(store.answerOccurrence(rkey, trackerUri: run) == OkResult(ok: false))
        #expect(store.skipOccurrence(rkey, trackerUri: run) == OkResult(ok: false))
        #expect(store.unanswerOccurrence(rkey, trackerUri: run) == OkResult(ok: false))
        #expect(store.finishOccurrence(rkey) == OkResult(ok: false))
    }

    /// Trackers, projects, folders, challenges, people and boards, each given
    /// one it could have written.
    private func noThings() async {
        let run = run(), reno = V.row("project", "reno", ["milestones": [["id": "m1", "title": "Paint"]]]), body = V.row("folder", "body")
        let easy = V.row("challenge", "easy", ["substrate": "number"]), board = V.row("dashboard", "week"), chart = V.row("dashboard.widget", "line")
        let trackers: [RepoRecord?] = [store.createTracker(.number, fields: ["name": "Run"]), store.copyTracker(.number, record: ["name": "Run"], source: nil),
                                       store.joinChallengeByClone(easy), store.createChallenge(["name": "Easy"]), store.createFolder(["name": "Body"]),
                                       store.postComment(subjectUri: run.uri, subjectDid: V.me, subjectCollection: run.collection, text: "Nice"),
                                       store.joinChallenge(challengeUri: easy.uri, trackerUri: run.uri, substrate: "number"),
                                       store.createDashboard(["title": "Week"]), store.createWidget(dashboardUri: board.uri, fields: ["tracker": .string(run.uri)])]
        #expect(trackers.allSatisfy { $0 == nil })
        let refused = OkResult(ok: false)
        #expect(store.toggleMilestone(reno, id: "m1") == refused && store.addLinkedMilestone(reno, trackerUri: run.uri, title: "Run") == refused)
        #expect(store.relinkMilestone(reno, id: "m1", trackerUri: run.uri) == refused && store.applyEngagementToAll("nobody") == 0)
        #expect(store.likeSubject(subjectUri: run.uri) == LikeResult(ok: false))
        #expect(store.toggleFolderMember(body, memberUri: run.uri) == AreaWriteResult(ok: false) && store.updateFolder(body, ["name": .set("Mind")]) == nil)
        #expect(store.deleteFolder(body) == nil && store.createArea(name: "Body", members: [run.uri]) == nil)
        #expect(store.setAreaMembers(body, [run.uri]) == AreaWriteResult(ok: false) && store.restoreArea(AreaDeletion(folder: body)) == nil)
        #expect(store.seedArea(name: "Reading", draft: Areas.templateDraft(id: "reader")) == AreaSeedResult(folder: nil))
        let workout = V.row("dataset", "ride", ImportWorld.workout("Ride", .ride, routes: .public))
        #expect(store.importWorkouts(workout, [ImportWorld.ride3]) == ImportResult(ok: false))

        store.updateTracker(run, ["name": .set("Runs")])
        store.updateTracker(run) { $0.name = "Runs" }
        store.toggleArchive(run)
        await store.deleteTracker(run)
        store.addMilestone(reno, title: "Tile")
        store.renameMilestone(reno, id: "m1", title: "Tile")
        store.removeMilestone(reno, id: "m1")
        store.moveMilestone(reno, id: "m1", by: 1)
        store.moveMilestone(reno, id: "m1", to: 0)
        store.reorderMilestones(reno, orderedIds: ["m1"])
        store.updateChallenge(easy, ["name": .set("Hard")])
        store.deleteChallenge(easy)
        store.leaveChallenge(easy.uri)
        store.followUser("did:plc:mira")
        store.unfollowUser("did:plc:mira")
        store.blockUser("did:plc:mira")
        store.unblockUser("did:plc:mira")
        store.unlikeSubject(run.uri)
        await store.setDefaultEngagement("nobody")
        await store.setDefaultVisibility("public")
        await store.setShowStreak(true)
        store.updateDashboard(board, ["title": .set("Month")])
        store.reorderWidgets(board, orderedUris: [chart.uri])
        store.deleteDashboard(board)
        store.updateWidget(chart, ["type": .set("bar")])
        store.deleteWidget(chart)
    }

    /// Nothing asked of a signed-out store reads back as yours.
    @Test func signedOutReads() {
        #expect(!store.isFollowing("did:plc:mira") && !store.isLiked(V.uri("entry", "e")) && !store.isBlocked("did:plc:mira"))
        #expect(store.blockedDids.isEmpty && store.privatePartSpace == nil && store.partsState == PartsState(read: false, reachable: false))
        #expect(store.loadFacts == LoadFacts(status: .idle, loadedAt: nil, settledAt: nil) && store.ownRecords != .known)
        #expect(store.ownBlockRead().localOutgoing == false && !store.trackersReady && store.tracker(byUri: V.uri("number", "run")) == nil)
        #expect(store.checkinList.isEmpty && !store.checkinsKnown && store.checkin(byId: "evening") == nil && !store.checkinsPaused(now: .now))
        #expect(store.occurrence(byRkey: "evening-2026-10-18-1") == nil && store.occurrences(for: "evening").isEmpty)
        #expect(store.quickLog() == QuickLogState() && store.quickLogMode(V.uri("number", "run")) == .full)
        #expect(store.routeWriteState(V.row("dataset", "running")) == nil && store.heldEntryRkeys.isEmpty)
        #expect(store.areaGate(for: V.row("folder", "body")) == .unavailable && store.folderPart(of: V.row("folder", "body")) == nil)
        #expect(store.areaPartsState == AreaPartsState(partSpace: nil, read: false, reachable: false, privateRead: false))
    }

    // MARK: Own records (C-98, C-99)

    /// An absence is believed only once a whole load came back, or a snapshot
    /// is all there is to go on.
    @Test func ownRecords() async {
        put(.block, "b", ["subject": "did:plc:troll"])
        world.services.fail { $0.reads(.block) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(store.status == .ready && store.ownRecords == .failed && store.ownBlockRead() == ([], false))
        world.services.answer()
        await store.load()
        #expect(store.ownRecords == .known && store.ownBlockRead() == (["did:plc:troll"], true))
        #expect(store.isBlocked("did:plc:troll"))

        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        store.persistNow()
        next.network.isOnline = false
        next.sync.set(online: false)
        next.store.initialize(did: V.me, handle: nil)
        #expect(next.store.ownRecords == .known && next.store.ownBlockRead() == (["did:plc:troll"], true))
        next.network.isOnline = true
        next.sync.set(online: true)
        #expect(next.store.ownRecords == .wait && next.store.ownBlockRead().localOutgoing == false)
    }

    // MARK: The queue

    /// A full phone, with the network there: the write goes to the host all the
    /// same, and nothing need be said.
    @Test func aFullDisk() async {
        await world.signIn()
        world.device.log.failsWrites = true
        let row = world.create(.number, "run")
        #expect(world.messages.isEmpty && world.sync.pending == 1)
        await world.flush()
        #expect(world.host.record(did: V.me, collection: row.collection, rkey: "run") != nil && world.queued.isEmpty)
        await store.load()
        #expect(store.trackers.map(\.rkey) == ["run"])
    }

    /// With no network it says so: closing the app now would lose the write.
    /// It still waits to be sent, and is kept once there is room.
    @Test func aFullDiskOffline() async throws {
        await world.signInThenOffline()
        world.device.log.failsWrites = true
        let row = world.create(.number, "run")
        #expect(world.messages == ["Couldn’t queue an offline change."] && world.queuedKeys == ["put number/run"])
        #expect(try world.device.log.open().count(for: V.me) == 0)
        // Leaving the screen tries again.
        store.persistNow()
        world.device.log.failsWrites = false
        store.persistNow()
        #expect(try world.device.log.open().ops(for: V.me).map(\.rkey) == ["run"])
        world.network.isOnline = true
        await world.flush()
        #expect(world.host.record(did: V.me, collection: row.collection, rkey: "run") != nil)
        #expect(try world.device.log.open().count(for: V.me) == 0)
    }

    /// The disk fills with writes waiting: each still goes, once, though what
    /// was sent can't be struck from the log.
    @Test func theDiskFillsMidQueue() async throws {
        await world.signInThenOffline()
        for rkey in ["a", "b", "c"] { world.create(.number, rkey) }
        world.device.log.failsWrites = true
        world.network.isOnline = true
        world.services.forgetCalls()
        await world.flush()
        await world.flush()
        #expect(world.services.writes.compactMap(\.rkey) == ["a", "b", "c"] && world.queued.isEmpty && world.sync.pending == 0)
        // The host down as well: the write may be lost, and that is said.
        world.services.fail { $0.writes ? StoreWorld.error(503) : nil }
        world.create(.number, "d")
        #expect(world.messages.isEmpty)
        await world.flush()
        #expect(world.messages == ["Couldn’t queue an offline change."] && world.queuedKeys == ["put number/d"])
    }

    /// A burst is one pass, 200 ms after its first write.
    @Test func aBurst() async {
        await world.signIn()
        world.services.forgetCalls()
        for n in 1 ... 5 {
            world.log(run(), n)
            world.timers.advance(ms: 30)
        }
        await world.settle()
        #expect(world.queued.count == 1 && world.services.writes.isEmpty)
        world.timers.advance(ms: 50)
        await world.settle()
        #expect(world.queued.isEmpty && world.services.writes.map { $0.record?["value"] } == [5])
    }

    /// Refused before it is queued: a folder of the public repo naming a
    /// space, a private part bound for it, a private column's value in an
    /// entry (its part with it).
    @Test func whatIsNeverQueued() async {
        await world.signIn()
        let ride = V.row("dataset", "ride", ["fields": [["key": "km", "type": "number"], ["key": "hr", "type": "number", "visibility": "private"]]])
        store.trackers = [ride]
        let row: JSONObject = ["tracker": .string(ride.uri), "trackerKind": "dataset", "fields": [["key": "hr", "value": 150]]]
        let part: JSONObject = ["entry": .string(V.uri("entry", "r")), "tracker": .string(ride.uri), "fields": [["key": "hr", "value": 150]]]
        store.enqueuePut(.folder, "body", ["members": [.string(V.uri(in: V.personal, "number", "pulse"))]])
        store.enqueuePut(.entryPart, "r", part)
        store.enqueuePut(.entryPart, "r", part, space: V.group)
        store.enqueuePut(.folderPart, "body", ["folder": .string(V.uri("folder", "mind")), "members": []], space: V.personal)
        #expect(world.queued.isEmpty && world.messages == Array(repeating: DrainLoadTests.leaked, count: 4))
        store.enqueueBatch([
            BatchItem(type: .put, collection: TrackerCollection.entry.nsid, rkey: "r", record: row),
            BatchItem(type: .put, collection: TrackerCollection.entryPart.nsid, rkey: "r", record: part, space: V.personal, after: true),
        ])
        #expect(world.queued.isEmpty && world.messages.count == 5)
        // The same value, already public, may stay; and the part alone may go.
        store.enqueuePut(.entry, "r", row, prior: [["key": "hr", "value": 150]])
        store.enqueuePut(.entryPart, "r", part, space: V.personal, after: true)
        store.enqueuePut(.folderPart, "body", ["folder": .string(V.uri("folder", "body")), "members": [.string(V.uri(in: V.personal, "number", "pulse"))]],
                         space: V.personal)
        #expect(world.messages.count == 5)
        #expect(world.queuedKeys == ["put entry/r", "put folderPart/body", "put entryPart/r"])
    }

    /// A record follows what it names into its space, and a delete says where.
    @Test func whereItGoes() async {
        await world.signIn()
        let pulse = V.uri(in: V.personal, "number", "pulse")
        store.enqueuePut(.entry, "e", ["tracker": .string(pulse), "value": 60])
        store.enqueueDelete(.entry, "f", space: V.personal)
        store.enqueueDelete(.entry, "g")
        #expect(world.queued.map(\.space) == [nil, V.personal, V.personal])
        await world.flush()
        #expect(world.host.record(did: V.me, collection: TrackerCollection.entry.nsid, rkey: "e", space: V.personal) != nil)
    }

    /// An archived tracker says why it takes nothing.
    @Test func archived() async {
        await world.signIn()
        var old = run()
        store.trackers = [old]
        #expect(store.refuseReadOnly(old) == nil && world.messages.isEmpty)
        old.value["archivedAt"] = "2026-10-01T08:00:00.000Z"
        store.trackers = [old]
        #expect(store.refuseReadOnly(run()) == .archived && world.messages == ["This tracker is archived. Unarchive it to log."])
    }
}
