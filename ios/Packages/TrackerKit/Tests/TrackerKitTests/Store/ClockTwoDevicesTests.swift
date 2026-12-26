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
        // or for the clock itself.
        for away in [TrackerCollection.time, .timer] {
            phone.services.fail { $0.reads(away) ? StoreWorld.error(404, "Not Found") : nil }
            await online(phone, false)
            await online(phone, true)
            #expect(running == ["fresh", "focus", "fresh"] && sessions.isEmpty, "\(away)")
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
}
