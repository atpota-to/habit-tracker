// The one running clock on two devices, one of them offline while it is
// started or stopped (docs/ios/port/02-store.md §2.8, §4.4). Whatever each of
// them knew, no time that was tracked goes without a word.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ClockTwoDevicesTests {
    typealias V = StoreVectors
    static let start = "2026-10-18T18:00:00.000Z"
    let phone: StoreWorld
    let pad: StoreWorld

    init() async {
        phone = StoreWorld(now: Self.start)
        pad = StoreWorld(on: StoreWorld.Device(), services: phone.services, now: Self.start, launch: 1)
        for rkey in ["focus", "chores"] {
            phone.host.put(["name": .string(rkey)], did: V.me, collection: TrackerCollection.time.nsid, rkey: rkey)
        }
        await phone.signIn()
        await pad.signIn()
    }

    private func pass(minutes: Int) {
        for world in [phone, pad] { world.clock.advance(seconds: minutes * 60) }
    }

    private func online(_ world: StoreWorld, _ isOnline: Bool) async {
        world.network.isOnline = isOnline
        world.sync.set(online: isOnline)
        world.store.connectivityChanged(online: isOnline)
        await world.settle()
        await world.flush()
    }

    private func refresh(_ worlds: StoreWorld...) async {
        for world in worlds {
            await world.store.refresh()
            await world.settle()
            await world.flush()
        }
    }

    private func start(_ rkey: String, on world: StoreWorld) async {
        world.store.startClock(world.store.tracker(byUri: V.uri("time", rkey))!)
        await world.flush()
    }

    /// Each session on the host: its tracker, the minutes in and its length.
    private var sessions: [String] {
        phone.host.records(did: V.me, collection: TrackerCollection.entry.nsid).map { row in
            let from = Int((JSDate.parseMs(row.value["startedAt"]?.stringValue, cal: V.london)! - JSDate.parseMs(Self.start, cal: V.london)!) / 60000)
            return "\(row.value["tracker"]!.stringValue!.split(separator: "/").last!) \(from)+\(row.value["value"]!.intValue! / 60)"
        }.sorted()
    }

    private var running: [String?] {
        [phone.host.record(did: V.me, collection: TrackerCollection.timer.nsid, rkey: "self")?.value["tracker"]?.stringValue,
         phone.store.runningTimer?.trackerUri, pad.store.runningTimer?.trackerUri].map { $0?.split(separator: "/").last.map(String.init) }
    }

    /// Stopped offline; meanwhile the iPad has moved on to another. The stop
    /// that comes in late is of the first one only.
    @Test func aLateStopLeavesTheNextClock() async {
        await start("focus", on: phone)
        await refresh(pad)
        #expect(running == ["focus", "focus", "focus"])
        await online(phone, false)
        pass(minutes: 10)
        phone.store.stopClock()
        await phone.settle()
        pass(minutes: 10)
        pad.store.stopClock()
        await start("chores", on: pad)
        pass(minutes: 5)
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == ["chores", "chores", "chores"])
        pass(minutes: 5)
        pad.store.stopClock()
        await pad.flush()
        await refresh(phone, pad)
        #expect(running == [nil, nil, nil] && sessions == ["chores 20+10", "focus 0+10", "focus 0+20"])
    }

    /// Started offline, while another started later on the iPad: the later one
    /// runs, and the first ends where it began.
    @Test func anEarlierStartComesInLate() async {
        await online(phone, false)
        await start("focus", on: phone)
        pass(minutes: 10)
        await start("chores", on: pad)
        pass(minutes: 10)
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == ["chores", "chores", "chores"] && sessions == ["focus 0+10"])
    }

    /// Started offline, while the iPad's already ran.
    @Test func aLaterStartComesInLate() async {
        await online(phone, false)
        await start("chores", on: pad)
        pass(minutes: 10)
        await start("focus", on: phone)
        pass(minutes: 10)
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == ["focus", "focus", "focus"] && sessions == ["chores 0+10"])
    }

    /// On a tracker made on the iPad since this phone last read the account:
    /// its time is kept too, and while that tracker can't be read the start
    /// waits.
    @Test func overATrackerNeverReadHere() async {
        await online(phone, false)
        phone.host.put(["name": "fresh"], did: V.me, collection: TrackerCollection.time.nsid, rkey: "fresh")
        await refresh(pad)
        await start("fresh", on: pad)
        pass(minutes: 10)
        await start("focus", on: phone)
        pass(minutes: 10)
        phone.services.fail { $0.reads(.time) ? StoreWorld.error(503) : nil }
        await online(phone, true)
        #expect(running == ["fresh", "focus", "fresh"] && sessions.isEmpty)
        // Nor while a server in front of the host answers 404, for its tracker
        // or for the clock itself. What was queued after it goes on.
        phone.store.createTracker(.number, fields: ["name": "Water", "inputMethod": "counter"])
        for away in [TrackerCollection.time, .timer] {
            phone.services.fail { $0.reads(away) ? StoreWorld.error(404, "Not Found") : nil }
            await online(phone, false)
            await online(phone, true)
            #expect(running == ["fresh", "focus", "fresh"] && sessions.isEmpty && phone.queuedKeys == ["put timer/self"], "\(away)")
        }
        phone.services.answer()
        await refresh(phone, pad)
        #expect(running == ["focus", "focus", "focus"] && sessions == ["fresh 0+10"])
    }

    /// One whose tracker is gone holds nothing up.
    @Test func overATrackerThatIsGone() async {
        await online(phone, false)
        phone.host.put(["tracker": .string(V.uri("time", "gone")), "startedAt": .string(Self.start)], did: V.me,
                       collection: TrackerCollection.timer.nsid, rkey: "self")
        pass(minutes: 10)
        await start("focus", on: phone)
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == ["focus", "focus", "focus"] && sessions.isEmpty)
    }

    /// Nor on a host with words of its own for it, whose list goes without it.
    @Test func overATrackerThatIsGoneInOtherWords() async {
        await online(phone, false)
        phone.host.put(["tracker": .string(V.uri("time", "gone")), "startedAt": .string(Self.start)], did: V.me,
                       collection: TrackerCollection.timer.nsid, rkey: "self")
        phone.services.fail { $0.reads(.time) && $0.rkey == "gone" ? StoreWorld.error(404, "Not found", code: "NotFound") : nil }
        pass(minutes: 10)
        await start("focus", on: phone)
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == ["focus", "focus", "focus"] && sessions.isEmpty)
    }

    /// Its answer lost, the write goes again, and logs nothing twice.
    @Test func sentAgain() async {
        await online(phone, false)
        await start("chores", on: pad)
        pass(minutes: 10)
        await start("focus", on: phone)
        phone.services.loseAnswers { $0.collection == TrackerCollection.timer.nsid && $0.kind == .put ? URLError(.networkConnectionLost) : nil }
        await online(phone, true)
        await phone.flush()
        phone.services.loseAnswers { _ in nil }
        await refresh(phone, pad)
        await refresh(phone, pad)
        #expect(running == ["focus", "focus", "focus"] && sessions == ["chores 0+10"])
    }

    /// Its answer lost, and stopped on the iPad before it goes again: it stays
    /// stopped. Undo puts a stopped one back as it was, and that goes on.
    @Test func sentAgainOnceStopped() async throws {
        phone.services.loseAnswers { $0.collection == TrackerCollection.timer.nsid && $0.kind == .put ? URLError(.networkConnectionLost) : nil }
        await start("focus", on: phone)
        await online(phone, false)
        phone.services.loseAnswers { _ in nil }
        await refresh(pad)
        pass(minutes: 10)
        pad.store.stopClock()
        await pad.flush()
        #expect(phone.queuedKeys == ["put timer/self"] && running == [nil, "focus", nil])
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == [nil, nil, nil] && sessions == ["focus 0+10"] && phone.queued.isEmpty)
        await start("focus", on: phone)
        let was = try #require(phone.store.runningTimer), tracker = try #require(phone.store.tracker(byUri: was.trackerUri))
        pass(minutes: 5)
        let stopped = phone.store.stopClock()
        await phone.flush()
        phone.store.deleteTimeEntry(tracker, entry: try #require(phone.store.entries(for: tracker.uri).first { $0.rkey == stopped?.rkey }))
        #expect(phone.store.restoreClock(was).ok)
        await phone.flush()
        await refresh(phone, pad)
        #expect(running == ["focus", "focus", "focus"] && sessions == ["focus 0+10"])
    }

    /// A clock this device knew and let go of is no other device's.
    @Test func cancelledOffline() async {
        await start("focus", on: pad)
        await refresh(phone)
        await online(phone, false)
        pass(minutes: 10)
        phone.store.cancelClock()
        await start("chores", on: phone)
        pass(minutes: 10)
        phone.store.cancelClock()
        await phone.settle()
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == [nil, nil, nil] && sessions.isEmpty)
    }

    /// A stop queued by a version of the app that didn't note which clock it
    /// was of is sent as it was then.
    @Test func queuedBeforeClocksWereNoted() async throws {
        await start("focus", on: pad)
        try phone.outbox.add(V.delete("old", "timer", "self", ts: 1))
        await refresh(phone, pad)
        #expect(running == [nil, nil, nil])
    }

    // MARK: A category or note is for the clock it was chosen for

    private var onHost: JSONObject? {
        phone.host.record(did: V.me, collection: TrackerCollection.timer.nsid, rkey: "self")?.value
    }

    /// Stopped on the iPad since: nothing is written, and the clock leaves
    /// this screen, its session in its place.
    @Test func chosenForOneStoppedSince() async {
        await start("focus", on: phone)
        await refresh(pad)
        await online(phone, false)
        pass(minutes: 10)
        phone.store.setClockCategory("Writing")
        phone.store.setClockNote("Chapter 3")
        pass(minutes: 10)
        pad.store.stopClock()
        await pad.flush()
        await online(phone, true)
        await refresh(phone, pad)
        #expect(running == [nil, nil, nil] && sessions == ["focus 0+20"] && phone.queued.isEmpty)
        #expect(phone.store.entries(for: V.uri("time", "focus")).count == 1 && phone.messages.isEmpty)
    }

    /// Another started on the iPad since keeps its own category, though the
    /// app was closed in between.
    @Test func chosenBeforeAnotherStarted() async {
        await start("focus", on: phone)
        await refresh(pad)
        await online(phone, false)
        pass(minutes: 10)
        phone.store.setClockCategory("Writing")
        phone.store.persistNow()
        let again = StoreWorld(on: phone.device, services: phone.services, now: ISOTime.string(phone.clock.now()), launch: 2)
        again.network.isOnline = false
        await again.signIn()
        again.store.setClockNote("Chapter 3")
        #expect(again.store.runningTimer?.category == "Writing")
        pad.store.startClock(pad.store.tracker(byUri: V.uri("time", "chores"))!, category: "Kitchen")
        await pad.flush()
        pass(minutes: 5)
        again.network.isOnline = true
        await refresh(again, pad)
        #expect(onHost?["tracker"] == .string(V.uri("time", "chores")) && onHost?["category"] == "Kitchen" && onHost?["note"] == nil)
        #expect(sessions == ["focus 0+10"] && again.queued.isEmpty)
        #expect(again.store.runningTimer?.trackerUri == V.uri("time", "chores") && again.store.runningTimer?.category == "Kitchen")
    }

    /// What lands between the read and the put is read again.
    @Test func chosenAsItChanges() async {
        await start("focus", on: phone)
        for (n, category) in ["Writing", "Reading"].enumerated() {
            let gate = phone.services.hold { $0.puts(.timer) }
            phone.store.setClockCategory(category)
            Task { await phone.store.flush() }
            await phone.settle()
            #expect(gate.isWaiting)
            if n == 0 {
                phone.host.put((onHost ?? [:]).merging(["note": "theirs"]) { _, new in new }, did: V.me,
                               collection: TrackerCollection.timer.nsid, rkey: "self")
            } else {
                phone.host.remove(did: V.me, collection: TrackerCollection.timer.nsid, rkey: "self")
            }
            gate.open()
            await phone.settle()
            #expect(onHost?["category"] == (n == 0 ? "Writing" : nil))
        }
        #expect(phone.store.runningTimer == nil && phone.queued.isEmpty)
    }

    /// While the clock's start is queued they go as that start.
    @Test func chosenBeforeTheStartWent() async {
        await online(phone, false)
        await start("focus", on: phone)
        phone.store.setClockCategory("Writing")
        phone.store.setClockNote("Chapter 3")
        await online(phone, true)
        #expect(running[0] == "focus" && onHost?["category"] == "Writing" && onHost?["note"] == "Chapter 3")
        phone.store.setClockCategory("Reading")
        await phone.flush()
        #expect(onHost?["category"] == "Reading")
        pass(minutes: 10)
        phone.store.stopClock()
        await phone.flush()
        #expect(onHost == nil && sessions.count == 1)
    }

    /// Chosen while the start is on its way, and stopped on the iPad before
    /// it follows.
    @Test func chosenAsTheStartGoes() async {
        let gate = phone.services.hold { $0.puts(.timer) }
        phone.store.startClock(phone.store.tracker(byUri: V.uri("time", "focus"))!)
        Task { await phone.store.flush() }
        await phone.settle()
        phone.store.setClockCategory("Writing")
        #expect(gate.isWaiting)
        gate.open()
        await phone.settle()
        #expect(running[0] == "focus" && phone.queuedKeys == ["put timer/self"])
        phone.host.remove(did: V.me, collection: TrackerCollection.timer.nsid, rkey: "self")
        await phone.flush()
        #expect(onHost == nil && phone.store.runningTimer == nil && phone.queued.isEmpty)
    }

    /// While the host's clock can't be read, whatever stands in its way.
    @Test(arguments: [UnclearAnswerTests.bare, StoreWorld.error(503)])
    func chosenAndNotRead(_ away: XRPCError) async {
        await start("focus", on: phone)
        phone.services.fail { $0.kind == .read && $0.collection == TrackerCollection.timer.nsid ? away : nil }
        phone.store.setClockCategory("Writing")
        await phone.flush()
        #expect(phone.queuedKeys == ["put timer/self"] && onHost?["category"] == nil && phone.store.runningTimer?.category == "Writing")
        phone.services.answer()
        await refresh(phone)
        #expect(phone.queued.isEmpty && onHost?["category"] == "Writing" && running[1] == "focus")
    }
}
