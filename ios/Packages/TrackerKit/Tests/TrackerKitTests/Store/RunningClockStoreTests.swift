// The one running clock over the store (docs/ios/port/02-store.md §5.17,
// §2.8): started, stopped, taken over from and let go, and what other devices
// hear of it. How a load settles two devices' clocks is `ClockResolutionTests`.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct RunningClockStoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    private static let now = "2026-10-18T19:20:00.000Z"

    private func own(_ rkey: String, _ value: JSONObject = [:], space: String? = nil) async -> RepoRecord {
        if store.did == nil { await world.signIn() }
        let tracker = V.row("time", rkey, space: space, value)
        store.trackers.append(tracker)
        return tracker
    }

    private var timer: OutboxOp? { world.queued.first { $0.collection == "\(V.ns).timer" } }
    private func clock(_ tracker: RepoRecord, _ at: String = now, category: String? = nil, note: String? = nil) -> RunningClock {
        RunningClock(trackerUri: tracker.uri, startedAt: at, category: category, note: note)
    }

    /// §5.17 1.
    @Test func start() async {
        let a = await own("a")
        #expect(store.startClock(a) == nil)
        #expect(store.runningTimer == clock(a))
        #expect(timer?.rkey == "self" && timer?.type == .put)
        #expect(timer?.record == ["$type": "to.atpota.tracker.timer", "tracker": .string(a.uri), "startedAt": .string(Self.now),
                                  "createdAt": .string(Self.now)])
        #expect(!store.isLocalClock())
    }

    /// §5.17 2: one clock for the account.
    @Test func takenOver() async throws {
        let a = await own("a"), b = await own("b")
        store.startClock(a, category: "Slow", note: " Ch. 3 ")
        world.clock.advance(seconds: 600)
        let prior = store.startClock(b, category: "Deep")
        let session = try #require(store.entries(for: a.uri).first)
        #expect(prior == OkResult(ok: true, rkey: session.rkey) && session.entry.value == 600)
        #expect(session.value["choice"] == "Slow" && session.value["note"] == "Ch. 3" && session.value["startedAt"] == .string(Self.now))
        #expect(store.runningTimer == clock(b, "2026-10-18T19:30:00.000Z", category: "Deep"))
        #expect(timer?.type == .put && timer?.record?["tracker"] == .string(b.uri) && timer?.record?["category"] == "Deep")
        #expect(world.queued.count == 2)
    }

    /// §5.17 3: a blip logs nothing.
    @Test func aBlip() async {
        let a = await own("a")
        store.startClock(a)
        world.clock.advance(ms: 400)
        #expect(store.stopClock() == nil)
        #expect(store.runningTimer == nil && store.entries(for: a.uri).isEmpty && timer?.type == .delete && world.queued.count == 1)
        #expect(store.stopClock() == nil && world.queued.count == 1, "none runs")
        // Half a second rounds up.
        store.startClock(a)
        world.clock.advance(ms: 500)
        #expect(store.stopClock()?.ok == true && store.entries(for: a.uri).map(\.entry.value) == [1])
    }

    /// §5.17 4: the time isn't lost with the tracker.
    @Test func archived() async throws {
        let a = await own("a"), b = await own("b")
        store.startClock(a)
        world.clock.advance(seconds: 60)
        store.trackers[0].value["archivedAt"] = .string(Self.now)
        #expect(store.stopClock() == nil)
        #expect(world.toasts.toasts.map(\.message) == ["Unarchive this tracker to save the running session"])
        #expect(world.toasts.toasts[0].kind == .info)
        world.timers.advance(ms: 3900)
        #expect(world.messages.count == 1)
        world.timers.advance(ms: 200)
        #expect(world.messages.isEmpty, "up for four seconds")
        #expect(store.startClock(b) == nil && store.runningTimer == clock(a) && store.entriesByTracker.isEmpty)
        #expect(timer?.record?["tracker"] == .string(a.uri))
    }

    /// §5.17 5: a clock on a space tracker is this device's alone.
    @Test func onlyOnThisDevice() async throws {
        world.allowSpaces()
        let sit = await own("sit", space: V.personal)
        store.startClock(sit, category: "Deep")
        #expect(store.isLocalClock() && store.isLocalClock(store.runningTimer) && world.queued.isEmpty)
        store.setClockCategory("Slow")
        store.setClockNote("Rain")
        #expect(store.runningTimer == clock(sit, category: "Slow", note: "Rain") && world.queued.isEmpty)
        store.cancelClock()
        #expect(store.runningTimer == nil && world.queued.isEmpty && store.entriesByTracker.isEmpty)
        store.startClock(sit)
        world.clock.advance(seconds: 90)
        #expect(store.stopClock()?.ok == true)
        // The session is an entry like any other, in the space.
        #expect(world.queued.count == 1 && world.queued[0].space == V.personal && world.queued[0].record?["value"] == 90)
        #expect(store.runningTimer == nil && timer == nil)
    }

    /// Signing out logs this device's own clock first.
    @Test func settledBeforeSignOut() async {
        world.allowSpaces()
        let a = await own("a"), sit = await own("sit", space: V.personal)
        #expect(store.settleLocalClock())
        store.startClock(a)
        #expect(store.settleLocalClock() && store.runningTimer != nil, "the account's own goes on without this device")
        store.cancelClock()
        store.startClock(sit)
        world.clock.advance(seconds: 60)
        store.trackers[1].value["archivedAt"] = .string(Self.now)
        #expect(!store.settleLocalClock() && store.runningTimer != nil)
        store.trackers[1].value["archivedAt"] = nil
        #expect(store.settleLocalClock() && store.runningTimer == nil && store.entries(for: sit.uri).count == 1)
    }

    /// §5.17 6: a tracker not here yet is not a tracker gone.
    @Test func beforeTheLoad() async {
        world.services.fail { $0.kind == .read ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(store.status != .ready)
        store.runningTimer = clock(V.row("time", "gone"))
        world.clock.advance(seconds: 60)
        #expect(store.stopClock() == nil && store.runningTimer != nil && world.queued.isEmpty && world.messages.isEmpty)
        world.services.answer()
        world.host.put(["$type": "to.atpota.tracker.timer", "tracker": .string(V.uri("time", "gone")), "startedAt": .string(Self.now)],
                       did: V.me, collection: TrackerCollection.timer.nsid, rkey: "self")
        await store.load()
        #expect(store.status == .ready && store.runningTimer != nil)
        #expect(store.stopClock() == nil && store.runningTimer == nil && timer?.type == .delete && world.messages.isEmpty)
    }

    /// Signed in on a new phone while the host fails to read one kind of
    /// tracker: the clock running elsewhere goes on until its own has been
    /// read, whether it is stopped or another is started.
    @Test func aTrackerNotRead() async {
        world.host.put(["name": "Focus"], did: V.me, collection: TrackerCollection.time.nsid, rkey: "focus")
        world.host.put(["$type": "to.atpota.tracker.timer", "tracker": .string(V.uri("time", "focus")), "startedAt": .string(Self.now)],
                       did: V.me, collection: TrackerCollection.timer.nsid, rkey: "self")
        world.services.fail { $0.reads(.time) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(store.status == .ready && store.runningTimer != nil)
        world.clock.advance(seconds: 60)
        #expect(store.stopClock() == nil && store.runningTimer != nil && world.queued.isEmpty)
        store.startClock(V.row("time", "other"))
        #expect(store.runningTimer?.trackerUri == V.uri("time", "focus") && world.queued.isEmpty)
        #expect(Set(world.messages) == ["This clock’s tracker hasn’t loaded yet. Try again in a moment."])
        world.services.answer()
        await store.refresh()
        await world.settle()
        #expect(store.stopClock()?.ok == true && store.runningTimer == nil)
        #expect(store.entries(for: V.uri("time", "focus")).map { $0.entry.value } == [60])
    }

    /// A space clock's tracker: kept until its space has answered without it.
    @Test func aSpaceTrackerGone() async {
        await world.signIn()
        let sit = V.row("time", "sit", space: V.personal)
        let waits = "This clock’s tracker hasn’t loaded yet. Try again in a moment."
        func stopped(_ status: SpaceStore.Status, _ reason: SpaceStore.Reason?, personal: String? = nil,
                     read: [String: Set<String>] = [:]) -> [String] {
            world.toasts.clear()
            world.spaces.status = status; world.spaces.reason = reason
            world.spaces.supported = status == .ready; world.spaces.personal = personal
            store.spaceTrackerReads = read
            store.runningTimer = clock(sit)
            #expect(store.stopClock(at: world.clock.now().addingTimeInterval(60)) == nil && world.queued.isEmpty)
            #expect((store.runningTimer == nil) == (world.messages != [waits]))
            return world.messages
        }
        let gone = ["This clock’s tracker is gone, so its session wasn’t saved."]
        #expect(stopped(.checking, nil) == [waits] && stopped(.idle, nil) == [waits])
        #expect(stopped(.unsupported, nil) == [waits], "no answer is not a no")
        #expect(stopped(.unsupported, .pds) == gone)
        #expect(stopped(.ready, nil) == gone, "its space is not one of the account's")
        #expect(stopped(.ready, nil, personal: V.personal) == [waits], "its trackers weren't read")
        #expect(stopped(.ready, nil, personal: V.personal, read: [V.personal: ["\(V.ns).number"]]) == [waits])
        #expect(stopped(.ready, nil, personal: V.personal, read: [V.personal: ["\(V.ns).time"]]) == gone)
    }

    /// §5.17 7, and the check-in's Undo.
    @Test func restore() async {
        let a = await own("a"), b = await own("b")
        store.startClock(a)
        #expect(store.restoreClock(clock(b)) == OkResult(ok: false) && store.runningTimer?.trackerUri == a.uri)
        store.cancelClock()
        #expect(store.restoreClock(clock(b, "soon")) == OkResult(ok: false) && store.restoreClock(clock(b, "")) == OkResult(ok: false))
        #expect(store.restoreClock(RunningClock(trackerUri: "", startedAt: Self.now)) == OkResult(ok: false) && store.runningTimer == nil)
        let was = clock(b, "2026-10-18T18:00:00.000Z", category: "Deep", note: "Ch. 3")
        #expect(store.restoreClock(was) == OkResult(ok: true) && store.runningTimer == was)
        #expect(timer?.record == ["$type": "to.atpota.tracker.timer", "tracker": .string(b.uri), "startedAt": "2026-10-18T18:00:00.000Z",
                                  "createdAt": "2026-10-18T18:00:00.000Z", "category": "Deep", "note": "Ch. 3"])
    }

    /// What it is on is said again to every device; blank is nothing.
    @Test func edited() async {
        let a = await own("a")
        store.setClockCategory("Deep")
        store.setClockNote("Ch. 3")
        store.cancelClock()
        #expect(store.runningTimer == nil && world.queued.isEmpty, "none runs")
        store.startClock(a)
        store.setClockCategory("Deep")
        store.setClockNote("Ch. 3")
        #expect(timer?.record?["category"] == "Deep" && timer?.record?["note"] == "Ch. 3")
        store.setClockCategory(nil)
        store.setClockNote("")
        #expect(timer?.record?["category"] == nil && timer?.record?["note"] == nil && world.queued.count == 1)
        #expect(store.runningTimer?.startedAt == Self.now)
    }

    /// Asked for while the app was closed: it ran from and to those times (00
    /// §3.17).
    @Test func earlier() async throws {
        let a = await own("a"), b = await own("b")
        func at(_ text: String) throws -> Date { try #require(JSDate.parse(text, cal: V.london)) }
        store.startClock(a, at: try at("2026-10-18T17:00:00.000Z"))
        #expect(store.runningTimer?.startedAt == "2026-10-18T17:00:00.000Z")
        store.startClock(b, at: try at("2026-10-18T17:30:00.000Z"))
        #expect(store.entries(for: a.uri).map(\.entry.value) == [1800] && store.runningTimer?.startedAt == "2026-10-18T17:30:00.000Z")
        store.stopClock(at: try at("2026-10-18T18:00:00.000Z"))
        #expect(store.entries(for: b.uri).map(\.value["endedAt"]) == ["2026-10-18T18:00:00.000Z"] && store.runningTimer == nil)
    }

    /// Asked for before the clock that runs began (another device started it
    /// meanwhile): a stop isn't that clock's, and a start is a clock that ended
    /// where it began, as when a load finds two.
    @Test func beforeTheOneRunning() async throws {
        let a = await own("a"), b = await own("b")
        func at(_ text: String) throws -> Date { try #require(JSDate.parse(text, cal: V.london)) }
        store.startClock(a, at: try at("2026-10-18T18:30:00.000Z"))
        let running = try #require(store.runningTimer)
        #expect(store.stopClock(at: try at("2026-10-18T18:00:00.000Z")) == nil)
        #expect(store.runningTimer == running && timer?.type == .put && world.queued.count == 1)
        #expect(store.startClock(b, category: "Deep", at: try at("2026-10-18T18:10:00.000Z")) == nil)
        #expect(store.runningTimer == running && timer?.record?["tracker"] == .string(a.uri))
        let session = store.entries(for: b.uri).first?.value
        #expect(session?["value"] == 1200 && session?["endedAt"] == .string(running.startedAt) && session?["choice"] == "Deep")
    }

    /// A start no one can read is kept, with what it holds.
    @Test func anUnreadableStart() async {
        let a = await own("a")
        store.runningTimer = clock(a, "soon")
        #expect(store.stopClock() == OkResult(ok: false) && store.runningTimer != nil && world.queued.isEmpty)
    }
}
