// A sitting of a check-in in the store (docs/ios/port/02-store.md §1.15,
// §2.19; vectors §5.9's keys and §5.10 end to end): begun once, answered,
// skipped and undone, and merged with another device's on its way out. The
// merge itself is `CheckinFlowMergeTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct OccurrenceStoreTests {
    typealias V = StoreVectors
    let world = StoreWorld()
    var store: TrackerStore { world.store }
    static let now: JSONValue = "2026-10-18T19:20:00.000Z", evening = "evening-2026-10-18-1"
    nonisolated static func T(_ k: String) -> String { V.uri("number", k) }
    nonisolated static func E(_ k: String) -> String { V.uri("entry", k) }

    var held: JSONObject { store.occurrence(byRkey: Self.evening)?.value ?? [:] }

    func onHost(_ rkey: String = evening) -> JSONObject? {
        world.host.record(did: V.me, collection: TrackerCollection.checkin.nsid, rkey: rkey)?.value
    }

    func put(_ value: JSONObject, _ rkey: String = evening) {
        world.host.put(value, did: V.me, collection: TrackerCollection.checkin.nsid, rkey: rkey)
    }

    // MARK: Beginning

    @Test func begun() async {
        #expect(store.startOccurrence("evening") == nil)
        await world.signIn()
        let row = store.startOccurrence("evening")
        #expect(row?.value == ["$type": .string(TrackerCollection.checkin.nsid), "checkin": "evening", "date": "2026-10-18", "n": 1,
                               "answered": [], "skipped": [], "startedAt": Self.now, "createdAt": Self.now, "updatedAt": Self.now])
        #expect(row?.uri == V.uri("checkin", Self.evening) && row?.cid == nil && row == store.occurrence(byRkey: Self.evening))
        #expect(world.queuedKeys == ["put checkin/\(Self.evening)"] && world.queued[0].record == row?.value && world.queued[0].base == nil)

        // Come back to: as it was left.
        world.clock.advance(seconds: 600)
        store.answerOccurrence(Self.evening, trackerUri: Self.T("a"))
        let left = store.occurrence(byRkey: Self.evening)
        #expect(store.startOccurrence("evening") == left && left?.value["startedAt"] == Self.now)
        #expect(left?.value["updatedAt"] == "2026-10-18T19:30:00.000Z" && world.queued.count == 1)
    }

    /// Only the shape of the day is looked at (§5.9).
    @Test(arguments: [("evening", "2026-10-18", 1, true), ("evening", "2026-10-18", 99, true), ("evening", "2026-02-30", 1, true),
                      ("evening", "2026-13-45", 1, true), ("evening", "0050-01-01", 1, true), ("Evening", "2026-10-18", 1, false),
                      ("evening", "2026-1-1", 1, false), ("evening", "2026-10-18", 0, false), ("evening", "2026-10-18", 100, false),
                      ("", "2026-10-18", 1, false), ("evening", "", 1, false)] as [(String, String, Int, Bool)])
    func keys(_ id: String, _ date: String, _ n: Int, _ taken: Bool) async {
        await world.signIn()
        #expect(store.startOccurrence(id, date: date, n: n)?.rkey == (taken ? "\(id)-\(date)-\(n)" : nil))
        #expect(world.queued.count == (taken ? 1 : 0) && store.checkinRecords.count == world.queued.count)
    }

    /// In the order they happened, wherever they were made.
    @Test func inOrder() async {
        put(["checkin": "morning", "date": "2026-10-17", "n": 1, "startedAt": "2026-10-17T07:00:00.000Z"], "morning-2026-10-17-1")
        put(["checkin": "evening", "date": "2026-10-19", "n": 1, "startedAt": "2026-10-19T19:00:00.000Z"], "evening-2026-10-19-1")
        await world.signIn()
        store.startOccurrence("evening")
        store.startOccurrence("evening", n: 2)
        store.startOccurrence("evening", date: "2026-10-16")
        #expect(store.checkinRecords.map(\.rkey) == ["evening-2026-10-16-1", "morning-2026-10-17-1", Self.evening, "evening-2026-10-18-2",
                                                     "evening-2026-10-19-1"])
        #expect(store.occurrences(for: "evening").count == 4 && store.occurrences(for: "evening", date: "2026-10-18").count == 2)
        #expect(store.occurrences(for: "morning", date: "2026-10-18").isEmpty)
    }

    // MARK: Answers

    /// A number's entry is found by its day, so only the others are listed.
    @Test func answered() async {
        await world.signIn()
        world.create(.number, "a")
        world.create(.time, "t")
        store.startOccurrence("evening")
        store.device.setLater("evening", date: "2026-10-18", trackerUri: Self.T("a"))
        #expect(store.answerOccurrence(Self.evening, trackerUri: Self.T("a"), entryRkey: "e1") == OkResult(ok: true))
        #expect(held["answered"] == [.string(Self.T("a"))] && held["entries"] == nil && store.device.later.isEmpty)
        store.answerOccurrence(Self.evening, trackerUri: V.uri("time", "t"), entryRkey: "e2")
        store.answerOccurrence(Self.evening, trackerUri: V.uri("time", "t"), entryUri: Self.E("e3"))
        store.answerOccurrence(Self.evening, trackerUri: V.uri("time", "t"), entryRkey: "e2")
        store.answerOccurrence(Self.evening, trackerUri: V.uri("list", "unknown"), entryRkey: "e4")
        store.answerOccurrence(Self.evening, trackerUri: V.uri("time", "t"), entryUri: V.uri(in: V.personal, "entry", "e5"))
        #expect(held["answered"] == [.string(Self.T("a")), .string(V.uri("time", "t")), .string(V.uri("list", "unknown"))])
        #expect(held["entries"] == [.string(Self.E("e2")), .string(Self.E("e3")), .string(Self.E("e4"))])
    }

    @Test func whatIsNoAnswer() async {
        await world.signIn()
        store.startOccurrence("evening")
        let before = store.checkinRecords
        let hidden = V.uri(in: V.personal, "number", "s")
        for (rkey, uri) in [("nope", Self.T("a")), (Self.evening, ""), (Self.evening, hidden)] {
            #expect(store.answerOccurrence(rkey, trackerUri: uri) == OkResult(ok: false))
            #expect(store.skipOccurrence(rkey, trackerUri: uri) == OkResult(ok: false))
        }
        #expect(store.unanswerOccurrence("nope", trackerUri: Self.T("a")) == OkResult(ok: false))
        #expect(store.unanswerOccurrence(Self.evening, trackerUri: "") == OkResult(ok: false))
        #expect(store.finishOccurrence("nope") == OkResult(ok: false))
        #expect(store.checkinRecords == before)
        #expect(store.unanswerOccurrence(Self.evening, trackerUri: hidden) == OkResult(ok: true), "an undo may name one")
    }

    /// The lexicon's own limit: an entry past it isn't listed.
    @Test func aHundredAndTwentyEight() async {
        await world.signIn()
        store.startOccurrence("evening")
        for i in 0 ..< 130 { store.answerOccurrence(Self.evening, trackerUri: V.uri("list", "l"), entryRkey: "e\(i)") }
        #expect(held["entries"]?.arrayValue?.count == 128 && held["answered"]?.arrayValue?.count == 1)
    }

    /// An answer turned into a no: its entries leave, the tracker's own and
    /// the one named, whether they are still held or not.
    @Test func skipped() async {
        for (rkey, tracker) in [("e1", "l"), ("e2", "l"), ("e9", "m")] {
            world.host.put(["tracker": .string(V.uri("list", tracker)), "date": "2026-10-18"], did: V.me,
                           collection: TrackerCollection.entry.nsid, rkey: rkey)
        }
        await world.signIn()
        store.startOccurrence("evening")
        let l = V.uri("list", "l"), m = V.uri("list", "m")
        for rkey in ["e1", "e2", "gone"] { store.answerOccurrence(Self.evening, trackerUri: l, entryRkey: rkey) }
        store.answerOccurrence(Self.evening, trackerUri: m, entryRkey: "e9")
        store.device.setLater("evening", date: "2026-10-18", trackerUri: l)
        #expect(store.skipOccurrence(Self.evening, trackerUri: l, entryRkey: "gone") == OkResult(ok: true))
        #expect(held["skipped"] == [.string(l)] && held["answered"] == [.string(m)] && held["entries"] == [.string(Self.E("e9"))])
        #expect(store.device.later.isEmpty)
        store.skipOccurrence(Self.evening, trackerUri: m)
        store.skipOccurrence(Self.evening, trackerUri: m)
        #expect(held["skipped"] == [.string(l), .string(m)] && held["entries"] == nil && held["answered"] == [])
        store.answerOccurrence(Self.evening, trackerUri: l)
        #expect(held["skipped"] == [.string(m)] && held["answered"] == [.string(l)])
    }

    @Test func undone() async {
        await world.signIn()
        store.startOccurrence("evening")
        store.answerOccurrence(Self.evening, trackerUri: V.uri("list", "l"), entryRkey: "e1")
        store.skipOccurrence(Self.evening, trackerUri: Self.T("a"))
        store.device.setLater("evening", date: "2026-10-18", trackerUri: Self.T("a"))
        #expect(store.finishOccurrence(Self.evening) == OkResult(ok: true) && held["finishedAt"] == Self.now)
        world.clock.advance(seconds: 60)
        #expect(store.finishOccurrence(Self.evening) == OkResult(ok: true) && held["finishedAt"] == Self.now)

        store.unanswerOccurrence(Self.evening, trackerUri: Self.T("a"))
        #expect(held["skipped"] == [] && held["finishedAt"] == Self.now && !store.device.later.isEmpty)
        store.unanswerOccurrence(Self.evening, trackerUri: V.uri("list", "l"), entryUri: Self.E("e1"), reopen: true)
        #expect(held["answered"] == [] && held["entries"] == nil && held["finishedAt"] == nil && world.queued.count == 1)
    }

    // MARK: Two devices (§5.10, through the drain)

    /// The desktop finished tonight; the phone, which hadn't heard, opens it.
    static let desktop: JSONObject = [
        "$type": .string(TrackerCollection.checkin.nsid), "checkin": "evening", "date": "2026-10-18", "n": 1,
        "answered": ["water", "run", "strength"].map(T).json, "skipped": [T("mood")].json, "entries": [E("s1"), E("s2")].json,
        "startedAt": "2026-10-18T18:30:00.000Z", "finishedAt": "2026-10-18T18:34:00.000Z", "createdAt": "2026-10-18T18:30:00.000Z",
        "updatedAt": "2026-10-18T18:34:00.000Z",
    ]

    /// 1, 2 and 5. Nothing of the desktop's is lost, and both read the same.
    @Test func bothAnswered() async {
        await world.signIn()
        store.startOccurrence("evening")
        store.answerOccurrence(Self.evening, trackerUri: V.uri("list", "garden"), entryRkey: "g1")
        store.skipOccurrence(Self.evening, trackerUri: Self.T("run"))
        put(Self.desktop)
        await world.flush()
        let merged = onHost()
        #expect(merged?["answered"] == [V.uri("list", "garden"), Self.T("water"), Self.T("strength")].json)
        #expect(merged?["skipped"] == [Self.T("run"), Self.T("mood")].json && merged?["entries"] == ["g1", "s1", "s2"].map(Self.E).json)
        #expect(merged?["startedAt"] == Self.desktop["startedAt"] && merged?["finishedAt"] == Self.desktop["finishedAt"])
        #expect(held == merged && world.queued.isEmpty)
        #expect(store.occurrencesSeen[Self.evening] == merged)
    }

    /// The host's copy names a tracker in a space, which no check-in of this
    /// app's writes. Merged it would be said again in public, so only this
    /// device's answers go.
    @Test func aSpacesTrackerIsNotRepeated() async {
        await world.signIn()
        store.startOccurrence("evening")
        store.answerOccurrence(Self.evening, trackerUri: Self.T("water"))
        let ours = held
        var remote = Self.desktop
        remote["answered"] = [Self.T("run"), V.uri(in: V.personal, "number", "pulse")].json
        #expect(LeakRule.namesSpace(remote))
        put(remote)
        await world.flush()
        #expect(onHost() == ours && onHost()?["answered"] == [Self.T("water")].json)
        #expect(onHost().map(LeakRule.namesSpace) == false && world.queued.isEmpty)
    }

    /// 3, 4 and 6. Read first: an undo stays undone, and what the other device
    /// took away stays away.
    @Test func undoneOverWhatWasRead() async {
        put(Self.desktop)
        await world.signIn()
        var remote = Self.desktop
        remote["answered"] = ["water", "run"].map(Self.T).json
        remote["entries"] = [Self.E("s1")].json
        put(remote)
        store.answerOccurrence(Self.evening, trackerUri: Self.T("garden"))
        store.unanswerOccurrence(Self.evening, trackerUri: Self.T("water"), reopen: true)
        await world.flush()
        #expect(onHost()?["answered"] == ["run", "garden"].map(Self.T).json && onHost()?["entries"] == [Self.E("s1")].json)
        #expect(onHost()?["finishedAt"] == nil && held == onHost())
    }

    /// The copy it was built from goes with the write, so it still merges when
    /// the app was closed before it was sent.
    @Test func afterARelaunch() async {
        put(Self.desktop)
        await world.signIn()
        world.network.isOnline = false
        store.unanswerOccurrence(Self.evening, trackerUri: Self.T("strength"), entryRkey: "s2")
        store.answerOccurrence(Self.evening, trackerUri: Self.T("garden"))
        #expect(world.queued.count == 1 && world.queued[0].base == Self.desktop)
        store.persistNow()

        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        next.network.isOnline = false
        next.store.initialize(did: V.me, handle: nil)
        await next.settle()
        next.store.skipOccurrence(Self.evening, trackerUri: Self.T("garden"))
        #expect(next.queued.count == 1 && next.queued[0].base == Self.desktop, "the write it replaces passes it on")
        var remote = Self.desktop
        remote["answered"] = ["water", "run", "strength", "read"].map(Self.T).json
        put(remote)
        next.network.isOnline = true
        await next.flush()
        #expect(onHost()?["answered"] == ["water", "run", "read"].map(Self.T).json)
        #expect(onHost()?["skipped"] == ["mood", "garden"].map(Self.T).json && onHost()?["entries"] == [Self.E("s1")].json)
    }

    /// Picked up from what an earlier launch saved, before this one has read
    /// the host: what that shows was read there, not answered here, so what
    /// another device changed since stands.
    @Test func pickedUpFromTheSnapshot() async {
        put(Self.desktop)
        await world.signIn()
        store.persistNow()
        var remote = Self.desktop
        remote["answered"] = ["water", "mood"].map(Self.T).json
        remote["skipped"] = []
        remote["entries"] = [Self.E("s1")].json
        put(remote)

        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        next.network.isOnline = false
        next.store.initialize(did: V.me, handle: nil)
        await next.settle()
        next.store.answerOccurrence(Self.evening, trackerUri: Self.T("garden"))
        #expect(next.queued.count == 1 && next.queued[0].base == Self.desktop)
        next.network.isOnline = true
        await next.flush()
        #expect(onHost()?["answered"] == ["water", "garden", "mood"].map(Self.T).json)
        #expect(onHost()?["skipped"] == [] && onHost()?["entries"] == [Self.E("s1")].json)
    }

    /// Answered here offline, and the app closed twice before it was sent: it
    /// is this device's own, whatever the host says.
    @Test func answeredBeforeTheRelaunch() async {
        await world.signIn()
        world.network.isOnline = false
        store.startOccurrence("evening")
        store.answerOccurrence(Self.evening, trackerUri: Self.T("water"))
        store.persistNow()
        var remote = Self.desktop
        remote["answered"] = ["run"].map(Self.T).json
        remote["skipped"] = []
        remote["entries"] = nil
        put(remote)

        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        next.network.isOnline = false
        next.store.initialize(did: V.me, handle: nil)
        await next.settle()
        next.store.answerOccurrence(Self.evening, trackerUri: Self.T("garden"))
        #expect(next.queued.count == 1 && next.queued[0].base == nil)
        next.network.isOnline = true
        await next.flush()
        #expect(onHost()?["answered"] == ["water", "garden", "run"].map(Self.T).json)
    }

    /// Answered again while the write is on its way: the next goes from what
    /// this one said, and neither is lost.
    @Test func answeredMeanwhile() async {
        await world.signIn()
        store.startOccurrence("evening")
        store.answerOccurrence(Self.evening, trackerUri: Self.T("water"))
        let gate = world.services.hold { $0.puts(.checkin) }
        let pass = Task { await store.flush() }
        await world.settle()
        #expect(gate.isWaiting)
        store.answerOccurrence(Self.evening, trackerUri: Self.T("run"))
        gate.open()
        await pass.value
        await world.flush()
        #expect(onHost()?["answered"] == ["water", "run"].map(Self.T).json && held == onHost() && world.queued.isEmpty)
    }

    /// The desktop's lands between this one's read and its put: the host
    /// refuses a put that isn't over what it holds, and it is merged again.
    /// The first sitting has nothing to name, and says so.
    @Test(arguments: [false, true]) func bothAtTheSameMoment(_ isFirst: Bool) async {
        var before = Self.desktop
        before["answered"] = [Self.T("water")].json
        before["finishedAt"] = nil
        if !isFirst { put(before) }
        await world.signIn()
        if isFirst { store.startOccurrence("evening") }
        store.answerOccurrence(Self.evening, trackerUri: Self.T("garden"))
        let was = world.host.record(did: V.me, collection: TrackerCollection.checkin.nsid, rkey: Self.evening)?.cid
        let gate = world.services.hold { $0.puts(.checkin) }
        let pass = Task { await store.flush() }
        await world.settle()
        #expect(gate.isWaiting)
        put(Self.desktop)
        gate.open()
        await pass.value
        #expect(Set(onHost()?["answered"]?.arrayValue ?? []) == Set(["water", "run", "strength", "garden"].map { .string(Self.T($0)) }))
        #expect(onHost()?["finishedAt"] == Self.desktop["finishedAt"] && onHost()?["entries"] == Self.desktop["entries"])
        #expect(held == onHost() && world.queued.isEmpty && store.occurrencesSeen[Self.evening] == onHost())
        let puts = world.services.calls.filter { $0.puts(.checkin) }
        #expect(puts.map(\.swap).first == (isFirst ? .absent : was.map(SwapRecord.version)) && puts.count == 2)
    }

    /// Another device keeps writing it: a few tries, and it waits its turn
    /// queued, with nothing said, while the rest of the queue goes.
    @Test func itKeepsChanging() async {
        await world.signIn()
        store.startOccurrence("evening")
        store.answerOccurrence(Self.evening, trackerUri: Self.T("garden"))
        await store.savePreferences(["theme": .set("dark")])
        world.services.fail { $0.puts(.checkin) ? XRPCError(status: 400, code: "InvalidSwap", message: "Record was at bafyx") : nil }
        await world.flush()
        #expect(world.services.calls.count { $0.puts(.checkin) } == 5)
        #expect(world.queuedKeys == ["put checkin/\(Self.evening)"] && world.toasts.toasts.isEmpty)
        await world.settle()
        #expect(world.services.calls.count { $0.puts(.checkin) } == 5, "not tried again at once")
        world.services.answer()
        await world.flush()
        #expect(world.queued.isEmpty && onHost()?["answered"] == [Self.T("garden")].json)
    }

    /// The host's copy can't be read now: the write waits, and nothing of it
    /// is lost. A read that fails and says nothing of the record never has it
    /// written over: the write waits still, and one with no record there goes.
    @Test func whenTheHostWontSay() async {
        await world.signIn()
        put(Self.desktop)
        store.startOccurrence("evening")
        store.answerOccurrence(Self.evening, trackerUri: Self.T("garden"))
        world.services.fail { $0.reads(.checkin) ? StoreWorld.error(503) : nil }
        await world.flush()
        #expect(world.queued.count == 1 && onHost() == Self.desktop)
        world.services.fail { $0.reads(.checkin) ? StoreWorld.error(404) : nil }
        await world.flush()
        #expect(world.queued.count == 1 && onHost() == Self.desktop)
        #expect(world.services.calls.last { $0.puts(.checkin) }?.swap == .absent)
        world.services.answer()
        await world.flush()
        #expect(world.queued.isEmpty && onHost()?["finishedAt"] == Self.desktop["finishedAt"])
        #expect(onHost()?["answered"]?.arrayValue?.contains(.string(Self.T("garden"))) == true)

        world.services.fail { $0.reads(.checkin) ? StoreWorld.error(404) : nil }
        let other = store.startOccurrence("evening", n: 2)
        await world.flush()
        #expect(world.queued.isEmpty && other.flatMap { onHost($0.rkey) } != nil, "there was none")
    }
}
