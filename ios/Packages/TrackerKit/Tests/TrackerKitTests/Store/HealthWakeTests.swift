// Apple Health starting the app in the background to say that something
// changed (docs/ios/port/20-healthkit.md §5.4; 00-conventions.md C-333): what
// this phone kept is painted, the account isn't read, and a change that only
// goes on this phone is done with all the same. One that is copied waits for
// the account, as it always has.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthWakeTests {
    typealias V = StoreVectors

    /// The overlay's file, which outlives the app.
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("wake-\(UUID().uuidString).json")
    let first: HealthWorld

    init() { first = HealthWorld(overlay: url) }

    /// The phone as the app leaves it, once `make` has linked something.
    private func lastUse(_ make: (HealthWorld) -> RepoRecord) async -> RepoRecord {
        await first.world.signIn()
        let tracker = make(first)
        await first.store.reconcileRecentDays()
        await first.world.settle()
        await first.world.flush()
        #expect(first.world.queued.isEmpty)
        #expect(await end(first))
        return tracker
    }

    /// Everything to come is in its file, and this process does no more.
    private func end(_ w: HealthWorld) async -> Bool {
        w.store.persist()
        w.store.persistNow()
        w.isInFront = false
        w.world.network.isOnline = false
        return await w.overlay.persist()
    }

    /// The system starts the app in the background, for Apple Health.
    private func wake(_ launch: Int = 1, overlay: URL? = nil) async -> HealthWorld {
        let w = HealthWorld(first, overlay: overlay ?? url, launch: launch)
        w.isInFront = false
        w.world.services.forgetCalls()
        w.store.initialize(did: V.me, handle: "me.test", reading: false)
        await w.world.settle()
        return w
    }

    // MARK: Only on this phone

    @Test func aFigureOfThisPhonesAlone() async {
        let steps = await lastUse {
            $0.health.set("steps", ["2026-10-17": 100])
            return $0.link("steps", "steps")
        }
        let w = await wake()
        #expect(w.store.status == .ready && w.shown(steps) == ["17 = 100 auto"], "painted")
        w.health.set("steps", "2026-10-18", 300)
        #expect(!w.store.healthNeedsAccount(["steps"]))
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-18"]), "it needn't be said again")
        #expect(w.world.services.calls.isEmpty && w.store.loadedAt == nil, "and nothing was asked of the account")

        // The system ends the app there and then: the change isn't said again,
        // so it has to be on the phone. Apple Health may be locked next time.
        w.health.setLocked(true)
        let next = await wake(2)
        #expect(next.shown(steps) == ["17 = 100 auto", "18 = 300 auto"])
        #expect(next.world.services.calls.isEmpty)
    }

    /// A day from before the last ones, which nothing reads again by itself.
    @Test func anOlderDay() async {
        let steps = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        w.health.set("steps", ["2026-10-04": 40])
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-04"]))
        let next = await wake(2)
        #expect(next.shown(steps) == ["04 = 40 auto"] && next.world.services.calls.isEmpty)
    }

    /// The app is opened after it, in the same process or another: read then,
    /// once, and nothing that was already in hand is read for.
    @Test func theAppIsOpened() async {
        let steps = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        w.health.set("steps", "2026-10-18", 300)
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-18"]))
        w.isInFront = true
        w.store.readIfUnread()
        w.store.foregroundResync()
        await w.world.settle()
        #expect(w.store.loadedAt != nil)
        #expect(w.world.services.calls.filter { $0.reads(.entry) }.count == 1, "once")
        #expect(w.shown(steps) == ["18 = 300 auto"] && w.stored(steps).isEmpty && w.world.queued.isEmpty)
    }

    /// A private space or a group: the spaces' own answer comes as the account
    /// is bound, and again once the host has listed them.
    @Test func anAccountWithSpaces() async {
        let steps = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        let group = SpaceStore.Group(uri: "at:space/did:plc:x/\(SpaceType.group.nsid)/3lgroup222222", authority: "did:plc:x", skey: "3lgroup222222", mine: false)
        for groups in [[], [group]] {
            w.world.spaces.update {
                $0.status = .ready
                $0.supported = true
                $0.reason = nil
                $0.personal = V.personal
                $0.groups = groups
            }
            await w.world.settle()
        }
        w.health.set("steps", "2026-10-18", 300)
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-18"]))
        #expect(w.world.services.calls.isEmpty && w.store.loadedAt == nil, "and nothing was asked of the account")

        // Opened, it is read with them, once.
        w.store.readIfUnread()
        await w.world.settle()
        #expect(w.store.loadedAt != nil && w.shown(steps) == ["18 = 300 auto"])
        #expect(w.world.services.calls.filter { $0.reads(.entry) }.count == 1, "once")
        #expect(w.world.services.calls.contains { "\($0)".contains(V.personal) })
    }

    /// Back in front without the scene having said so first.
    @Test func comingToTheFrontReads() async {
        _ = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        w.store.foregroundResync()
        await w.world.settle()
        #expect(w.store.loadedAt != nil)
    }

    /// The network coming back reads nothing that hasn't been read, and does
    /// once it has.
    @Test func theNetworkComesBack() async {
        _ = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        w.store.connectivityChanged(online: true)
        await w.world.settle()
        #expect(w.world.services.calls.isEmpty)
        w.store.readIfUnread()
        await w.world.settle()
        w.world.services.forgetCalls()
        w.store.connectivityChanged(online: true)
        await w.world.settle()
        #expect(w.world.services.calls.contains { $0.reads(.entry) })
    }

    // MARK: Not done with

    /// What can't be written here would be gone with the app.
    @Test func whatIsNotOnThePhoneIsNotDone() async {
        _ = await lastUse { $0.link("steps", "steps") }
        // A folder's place, which no file can be written to.
        let taken = FileManager.default.temporaryDirectory.appendingPathComponent("wake-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: taken.appendingPathComponent("held"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: taken) }
        let w = await wake(overlay: taken)
        w.health.set("steps", "2026-10-18", 300)
        #expect(await !w.store.healthChanged(["steps"], days: ["2026-10-18"]))
    }

    @Test func aLockedPhone() async {
        _ = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        w.health.setLocked(true)
        #expect(await !w.store.healthChanged(["steps"], days: ["2026-10-18"]))
        w.health.setLocked(false)
        w.health.set("steps", "2026-10-18", 300)
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-18"]))
    }

    /// A tracker this phone reads for that isn't in what it kept: nothing can
    /// be shown of it, and nothing of it is done.
    @Test func aTrackerNotHere() async {
        let steps = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        w.store.trackers = []
        #expect(w.store.healthNeedsAccount(["steps"]) && !w.store.healthNeedsAccount(["water"]))
        w.health.set("steps", "2026-10-18", 300)
        #expect(await !w.store.healthChanged(["steps"], days: ["2026-10-18"]))
        w.store.readIfUnread()
        await w.world.settle()
        #expect(!w.store.healthNeedsAccount(["steps"]) && w.shown(steps) == ["18 = 300 auto"])
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-18"]))
    }

    /// Nothing of the account is on this phone: read, as ever.
    @Test func nothingKept() async {
        let w = HealthWorld(overlay: url)
        w.isInFront = false
        w.store.initialize(did: V.me, handle: nil, reading: false)
        await w.world.settle()
        #expect(w.store.loadedAt != nil)
    }

    // MARK: Copied to the account

    /// A day logged by hand since, on another device: known only by reading the
    /// account, and never written over.
    @Test func oneThatIsCopiedWaitsForTheAccount() async {
        let steps = await lastUse { $0.link("steps", "steps", copiesFrom: "2026-10-01") }
        let byHand: JSONObject = ["$type": .string("\(V.ns).entry"), "tracker": .string(steps.uri), "trackerKind": "number", "date": "2026-10-17",
                                  "value": 5, "createdAt": "2026-10-17T12:00:00.000Z"]
        let rkey = deterministicEntryRkey(trackerUri: steps.uri, date: "2026-10-17")
        first.world.host.put(byHand, did: V.me, collection: "\(V.ns).entry", rkey: rkey)
        let w = await wake()
        w.health.set("steps", ["2026-10-17": 70, "2026-10-18": 300])
        #expect(w.store.healthNeedsAccount(["steps"]))
        #expect(await !w.store.healthChanged(["steps"], days: ["2026-10-17", "2026-10-18"]))
        #expect(w.world.queued.isEmpty && w.stored(steps).isEmpty, "nothing is copied before then")

        w.store.readIfUnread()
        await w.world.settle()
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-17", "2026-10-18"]))
        await w.world.flush()
        #expect(w.stored(steps) == ["17 = 5", "18 = 300 auto"])
        #expect(w.world.host.record(did: V.me, collection: "\(V.ns).entry", rkey: rkey)?.value["value"] == 5)
    }

    /// Two trackers of one type, one of them copied: the change is the whole
    /// of it, so it waits.
    @Test func oneOfTwoIsCopied() async {
        _ = await lastUse {
            $0.link("walks", "steps", copiesFrom: "2026-10-01")
            return $0.link("steps", "steps")
        }
        let w = await wake()
        w.health.set("steps", "2026-10-18", 300)
        #expect(w.store.healthNeedsAccount(["steps"]))
        #expect(await !w.store.healthChanged(["steps"], days: ["2026-10-18"]))
    }

    /// Agreed to on this phone, and switched off on the web meanwhile, or the
    /// other way about: what this phone was told is what counts.
    @Test func theRecordIsNotAsked() async {
        let steps = await lastUse { $0.link("steps", "steps") }
        let w = await wake()
        w.store.trackers = w.store.trackers.map { t in
            var t = t, link = t.value["health"]?.objectValue ?? [:]
            link["publish"] = true
            link["publishFrom"] = "2026-10-01"
            t.value["health"] = .object(link)
            return t
        }
        w.health.set("steps", "2026-10-18", 300)
        #expect(!w.store.healthNeedsAccount(["steps"]), "another phone copies it, not this one")
        #expect(await w.store.healthChanged(["steps"], days: ["2026-10-18"]) && w.world.queued.isEmpty && w.shown(steps) == ["18 = 300 auto"])
    }

    // MARK: Workouts

    private static let run = HealthWorkout(uuid: "A", sport: .run, startedAt: "2026-10-18T07:00:00.000Z", endedAt: "2026-10-18T07:50:00.000Z",
                                           summary: WorkoutSummary(sport: .run, sportNamed: true, distance: 10_200, moving: 3000))

    private func running(_ w: HealthWorld, copiesFrom from: String? = nil) -> RepoRecord {
        var value = ImportWorld.workout("Running", .run, routes: nil)
        value["share"] = nil
        let t = w.link("running", "workout", copiesFrom: from, value: value, collection: "dataset")
        w.device.update(t.uri) { $0.receipt?.copy?.scope = HealthCopyScope.of(tracker: t) }
        return t
    }

    @Test func aRunOfThisPhonesAlone() async {
        let t = await lastUse { running($0) }
        let w = await wake()
        w.health.setWorkouts([Self.run])
        #expect(await w.store.healthChanged(["workout"], days: ["2026-10-18"]))
        #expect(w.world.services.calls.isEmpty && w.world.queued.isEmpty)
        let next = await wake(2)
        #expect(next.store.readEntries(for: t.uri).count == 1)
    }

    /// Logged by hand on another device that morning: it is that run, and
    /// isn't copied beside it.
    @Test func aRunLoggedByHandElsewhere() async {
        let t = await lastUse { running($0, copiesFrom: "2026-10-01") }
        var byHand: JSONObject = ["$type": .string("\(V.ns).entry"), "tracker": .string(t.uri), "trackerKind": "dataset", "date": "2026-10-18",
                                  "createdAt": "2026-10-18T09:00:00.000Z"]
        byHand["fields"] = PartsWorld.json([("distance", 10_200_000), ("moving", 3000)])
        first.world.host.put(byHand, did: V.me, collection: "\(V.ns).entry", rkey: "3lhand2222222")
        let w = await wake()
        w.health.setWorkouts([Self.run])
        #expect(w.store.healthNeedsAccount(["workout"]) && w.store.healthNeedsAccount(["workout"], ofRoutes: true))
        #expect(await !w.store.healthChanged(["workout"], days: ["2026-10-18"]) && w.world.queued.isEmpty)
        w.store.readIfUnread()
        await w.world.settle()
        #expect(await w.store.healthChanged(["workout"], days: ["2026-10-18"]))
        await w.world.flush()
        #expect(w.store.readEntries(for: t.uri).count == 1 && w.world.host.records(did: V.me, collection: "\(V.ns).entry").count == 1)
    }
}
