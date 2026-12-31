// The check-ins' setup in the store (docs/ios/port/02-store.md §1.14, §2.18;
// vectors §5.9): one record written whole, so nothing is changed over a setup
// that was never read. The shapes themselves are `CheckinSetupNormalizeTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct CheckinStoreTests {
    typealias V = StoreVectors
    let world = StoreWorld()
    var store: TrackerStore { world.store }
    static let now = "2026-10-18T19:20:00.000Z"
    static let a = V.uri("number", "a"), b = V.uri("list", "b"), c = V.uri("time", "c"), hidden = V.uri(in: V.personal, "number", "s")

    func setup(_ text: String) {
        world.host.put(V.object(text), did: V.me, collection: TrackerCollection.checkins.nsid, rkey: "self")
    }

    /// Two check-ins, the evening's asking for all three.
    func signedIn() async {
        setup("""
        {"checkins":[{"id":"morning","name":"Morning","trackers":["\(Self.a)"],"schedule":{"kind":"times","count":1}},
         {"id":"evening","name":"Evening","trackers":["\(Self.a)","\(Self.b)","\(Self.c)"],"schedule":{"kind":"anytime"}}],
         "createdAt":"2026-10-01T08:00:00.000Z","futureField":1}
        """)
        await world.signIn()
    }

    var written: JSONObject? { store.checkins?.value }

    // MARK: The record

    @Test func theFirstOne() async {
        await world.signIn()
        #expect(store.checkinsKnown && store.checkinList.isEmpty)
        let made = await store.createCheckin(id: "evening", name: "  Evening  ", trackers: [Self.a, Self.b],
                                             schedule: CheckinSchedule(raw: ["kind": "times", "count": 1, "times": ["20:30"]]))
        let one = V.object("""
        {"id":"evening","name":"Evening","trackers":["\(Self.a)","\(Self.b)"],"schedule":{"kind":"times","count":1}}
        """)
        #expect(made?.raw == one)
        #expect(written == ["$type": .string(TrackerCollection.checkins.nsid), "checkins": [.object(one)],
                            "createdAt": .string(Self.now), "updatedAt": .string(Self.now)])
        #expect(world.queuedKeys == ["put checkins/self"] && world.queued[0].record == written && world.messages.isEmpty)
    }

    /// The rest of the record, and what this version doesn't know, stays.
    @Test func merged() async {
        await signedIn()
        let cid = store.checkins?.cid
        await store.saveCheckins(["pausedUntil": .set("2026-10-20T00:00:00.000Z")])
        #expect(written?["futureField"] == 1 && written?["createdAt"] == "2026-10-01T08:00:00.000Z")
        #expect(store.checkinList.map(\.id) == ["morning", "evening"] && store.checkins?.cid == cid && cid != nil)
        #expect(store.checkinsPaused(now: world.clock.now()))
        await store.saveCheckins(["pausedUntil": .remove, "checkins": .set([["id": "x", "name": "X"], ["id": "x", "name": "Y"], 5, ["name": "no id"]])])
        #expect(written?["pausedUntil"] == nil && store.checkinList.map(\.name) == ["X"] && world.queued.count == 1)
    }

    /// Never read: nothing is written over whatever is there.
    @Test func neverRead() async {
        setup(#"{"checkins":[{"id":"morning","name":"Morning"}]}"#)
        world.services.fail { $0.reads(.checkins) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(!store.checkinsKnown)
        #expect(await store.createCheckin(name: "Evening") == nil)
        #expect(await store.updateCheckin("morning", ["name": .set("M")]) == nil)
        #expect(await store.pauseCheckins(until: world.clock.now().addingTimeInterval(60)) == OkResult(ok: false))
        #expect(world.queued.isEmpty && Set(world.messages) == [NotLoadedRefusal.checkins.message])

        world.services.answer()
        #expect(await store.createCheckin(name: "Evening") != nil)
        #expect(store.checkinList.map(\.name) == ["Morning", "Evening"] && world.queued.count == 1)
    }

    /// Two edits waiting on one read: the second goes over the first.
    @Test func twoAtOnce() async {
        setup(#"{"checkins":[{"id":"morning","name":"Morning"}]}"#)
        world.services.fail { $0.reads(.checkins) ? StoreWorld.error(502) : nil }
        await world.signIn()
        world.services.answer()
        world.services.forgetCalls()
        async let one = store.createCheckin(name: "Lunch")
        async let two = store.setCheckinPaused("morning", true)
        _ = await (one, two)
        #expect(world.services.calls.filter { $0.reads(.checkins) }.count == 1)
        #expect(store.checkinList.map(\.name) == ["Morning", "Lunch"] && store.checkin(byId: "morning")?.paused == true)
    }

    // MARK: Adding

    @Test func thirtyTwo() async {
        setup(#"{"checkins":[\#((0 ..< 32).map { #"{"id":"c\#($0)","name":"C\#($0)"}"# }.joined(separator: ","))]}"#)
        await world.signIn()
        #expect(await store.createCheckin(name: "One more") == nil)
        #expect(world.messages == ["You can have up to 32 check-ins."] && world.toasts.toasts[0].kind == .info)
        #expect(store.checkinList.count == 32 && world.queued.isEmpty)
    }

    @Test func whatItWontTake() async {
        await signedIn()
        #expect(await store.createCheckin(name: "   ") == nil && world.queued.isEmpty)
        let made = await store.createCheckin(name: "Lunch", trackers: [Self.hidden, Self.a, Self.a])
        #expect(made?.trackers == [Self.a] && made?.schedule?.raw == ["kind": "anytime"])
        #expect(world.messages == ["Trackers in a private space can’t be in a check-in."] && world.toasts.toasts[0].kind == .error)
    }

    /// An id is a TID, or what was wished for, numbered when a check-in has it
    /// or an old occurrence names it.
    @Test func ids() async {
        world.host.put(["checkin": "night", "date": "2026-10-01", "n": 1], did: V.me, collection: TrackerCollection.checkin.nsid,
                       rkey: "night-2026-10-01-1")
        await signedIn()
        #expect(await store.createCheckin(id: "Evening", name: "Evening")?.id == "evening-2")
        #expect(await store.createCheckin(id: "Night", name: "Night")?.id == "night-2")
        let tid = await store.createCheckin(name: "Whenever")?.id
        #expect(tid?.wholeMatch(of: /[2-7a-z]{13}/) != nil)
        await store.deleteCheckin("evening-2")
        #expect(await store.createCheckin(id: "evening", name: "Evening")?.id == "evening-2")
    }

    /// It begins paused: the stretch is there from the start.
    @Test func beginsPaused() async {
        await world.signIn()
        let made = await store.createCheckin(name: "Lunch", paused: true)
        #expect(made?.raw["paused"] == true && made?.raw["pauses"] == [["start": .string(Self.now)]])
    }

    // MARK: Changing one

    /// What the record needs stays when it is cleared; the id never changes.
    @Test func required() async {
        await signedIn()
        let next = await store.updateCheckin("morning", ["name": .set("  "), "trackers": .set(.null), "schedule": .remove, "id": .set("x"),
                                                         "remind": .set(true), "note": .set("kept")])
        #expect(next?.raw == V.object("""
        {"id":"morning","name":"Morning","trackers":["\(Self.a)"],"schedule":{"kind":"times","count":1},"note":"kept"}
        """))
        #expect(store.checkin(byId: "morning") == next && store.checkinList.count == 2)
        #expect(await store.updateCheckin("nope", ["name": .set("X")]) == nil)
        #expect(await store.updateCheckin("morning", ["trackers": .set([.string(Self.hidden), .string(Self.b)])])?.trackers == [Self.b])
        #expect(world.messages == [StoreRefusal.checkinSpaceTracker.message])
    }

    /// Pausing begins a stretch and resuming ends it; saying it twice doesn't.
    @Test func pausedAndResumed() async {
        await signedIn()
        #expect(await store.setCheckinPaused("evening", true)?.raw["pauses"] == [["start": .string(Self.now)]])
        world.clock.advance(seconds: 3600)
        #expect(await store.setCheckinPaused("evening", true)?.raw["pauses"] == [["start": .string(Self.now)]])
        let resumed = await store.setCheckinPaused("evening", false)
        #expect(resumed?.raw["paused"] == nil)
        #expect(resumed?.raw["pauses"] == [["start": .string(Self.now), "end": "2026-10-18T20:20:00.000Z"]])
        world.clock.advance(seconds: 3600)
        let again = await store.updateCheckin("evening", ["paused": .set(true), "pauses": .set([["start": "2026-09-01"]])])
        #expect(again?.raw["pauses"] == [["start": "2026-09-01"], ["start": "2026-10-18T21:20:00.000Z"]])
    }

    /// This device forgets it; the occurrences stay.
    @Test func deleted() async {
        await signedIn()
        store.startOccurrence("evening")
        world.store.device.setSettings("evening", times: ["20:30"])
        world.store.device.setLater("evening", date: "2026-10-18", trackerUri: Self.a)
        await store.deleteCheckin("nope")
        #expect(world.queuedKeys == ["put checkin/evening-2026-10-18-1"])
        await store.deleteCheckin("evening")
        #expect(store.checkinList.map(\.id) == ["morning"] && store.checkinRecords.count == 1)
        #expect(store.device.checkins.isEmpty && store.device.later.isEmpty)
    }

    /// An id is what the record says, code unit for code unit, as the web
    /// store compares it: "é" as one letter names another check-in than "e"
    /// with its mark (Node: `updateCheckin`, `deleteCheckin`, `checkinById`,
    /// `occurrencesFor`).
    @Test func anIdIsItsBytes() async {
        let one = "caf\u{e9}", two = "cafe\u{301}"
        setup("""
        {"checkins":[{"id":"\(two)","name":"Two","trackers":["\(Self.a)","\(Self.b)"],"schedule":{"kind":"anytime"}}]}
        """)
        world.host.put(["checkin": .string(two), "date": "2026-10-18", "n": 1], did: V.me,
                       collection: TrackerCollection.checkin.nsid, rkey: "old-2026-10-18-1")
        await world.signIn()
        #expect(store.occurrences(for: one).isEmpty && store.occurrences(for: two).count == 1)
        #expect(store.checkin(byId: one) == nil && store.checkin(byId: two)?.name == "Two")
        #expect(await store.updateCheckin(one, ["name": .set("One")]) == nil)
        #expect(await store.reorderCheckinTrackers(one, orderedUris: [Self.b]) == nil)
        #expect(await store.moveCheckinTracker(one, trackerUri: Self.a, to: 1) == nil)
        #expect(await store.toggleCheckinTracker(one, trackerUri: Self.c) == nil)
        #expect(await store.setCheckinPaused(one, true) == nil)
        await store.deleteCheckin(one)
        #expect(store.checkinList.map(\.name) == ["Two"] && world.queued.isEmpty)

        // With both, each is changed alone.
        #expect(await store.createCheckin(id: nil, name: "Third") != nil)
        await store.saveCheckins(["checkins": .set([["id": .string(two), "name": "Two"], ["id": .string(one), "name": "One"]])])
        #expect(await store.updateCheckin(one, ["name": .set("Un")])?.name == "Un")
        #expect(store.checkinList.map(\.name) == ["Two", "Un"])
        await store.deleteCheckin(two)
        #expect(store.checkinList.map(\.name) == ["Un"])
    }

    // MARK: Order

    @Test func reordered() async {
        await signedIn()
        await store.reorderCheckins(["evening", "gone"])
        #expect(store.checkinList.map(\.id) == ["evening", "morning"])
        #expect(await store.reorderCheckinTrackers("evening", orderedUris: [Self.c, Self.a])?.trackers == [Self.c, Self.a, Self.b])
        #expect(await store.reorderCheckinTrackers("nope", orderedUris: []) == nil)
        let still = store.checkins
        #expect(await store.moveCheckinTracker("evening", trackerUri: Self.c, to: -4) == store.checkin(byId: "evening") && store.checkins == still)
        #expect(await store.moveCheckinTracker("evening", trackerUri: Self.c, to: 99)?.trackers == [Self.a, Self.b, Self.c])
        #expect(await store.moveCheckinTracker("evening", trackerUri: Self.c, to: 1)?.trackers == [Self.a, Self.c, Self.b])
        #expect(await store.moveCheckinTracker("evening", trackerUri: V.uri("number", "z"), to: 0) == nil)
        #expect(await store.moveCheckinTracker("nope", trackerUri: Self.a, to: 0) == nil)
    }

    @Test func toggled() async {
        await signedIn()
        #expect(await store.toggleCheckinTracker("morning", trackerUri: Self.b)?.trackers == [Self.a, Self.b])
        #expect(await store.toggleCheckinTracker("morning", trackerUri: Self.a)?.trackers == [Self.b])
        #expect(world.messages.isEmpty)
        #expect(await store.toggleCheckinTracker("morning", trackerUri: Self.hidden) == nil)
        #expect(await store.toggleCheckinTracker("morning", trackerUri: "") == nil)
        #expect(await store.toggleCheckinTracker("nope", trackerUri: Self.a) == nil)
        #expect(world.messages == [StoreRefusal.checkinSpaceTracker.message] && store.checkin(byId: "morning")?.trackers == [Self.b])
    }

    // MARK: Pause check-ins

    @Test func allPaused() async {
        await signedIn()
        let now = world.clock.now()
        #expect(await store.pauseCheckins(until: now) == OkResult(ok: false) && world.queued.isEmpty)
        #expect(await store.pauseCheckins(until: now.addingTimeInterval(86400)) == OkResult(ok: true))
        #expect(written?["pausedUntil"] == "2026-10-19T19:20:00.000Z")
        #expect(written?["pauses"] == [["start": .string(Self.now), "end": "2026-10-19T19:20:00.000Z"]])
        #expect(store.checkinsPaused(now: now) && !store.checkinsPaused(now: now.addingTimeInterval(86400)))

        // Again while paused: the same stretch ends later.
        world.clock.advance(seconds: 3600)
        #expect(await store.pauseCheckins(until: now.addingTimeInterval(2 * 86400)) == OkResult(ok: true))
        #expect(written?["pauses"] == [["start": .string(Self.now), "end": "2026-10-20T19:20:00.000Z"]])

        await store.resumeCheckins()
        #expect(written?["pausedUntil"] == nil && !store.checkinsPaused(now: now))
        #expect(written?["pauses"] == [["start": .string(Self.now), "end": "2026-10-18T20:20:00.000Z"]])

        // Once it is over, another is another stretch.
        world.clock.advance(seconds: 3600)
        #expect(await store.pauseCheckins(until: now.addingTimeInterval(86400)) == OkResult(ok: true))
        #expect(written?["pauses"]?.arrayValue?.count == 2 && world.queued.count == 1)
        // Resumed the moment it began, it never was.
        await store.resumeCheckins()
        #expect(written?["pauses"]?.arrayValue?.count == 1)
    }
}
