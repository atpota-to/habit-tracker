// SCRATCH (fin-data), never committed: each fault as it stood before its fix.
import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ZZFinProof {
    typealias V = StoreVectors

    @Test func inboxAtARefusedLaunch() async {
        let world = StoreWorld(), file = IntentInboxTests.File()
        let inbox = IntentInbox(file: file, store: world.store, log: .silent)
        try? file.append(InboxRequest(id: "1", at: "2026-10-18T18:00:00.000Z", day: "2026-10-18", kind: .logNumber(trackerID: V.uri("number", "water"), stored: 3), did: V.me).encoded())
        inbox.drain()
        world.host.put(["name": "Water", "inputMethod": "counter"], did: V.me, collection: V.ns + ".number", rkey: "water")
        await world.signIn()
        inbox.drain()
        #expect(world.store.entries(for: V.uri("number", "water")).map { $0.entry.value } == [3], "the widget's 3 is gone")
    }

    @Test func fullDiskOnline() async {
        let world = StoreWorld()
        await world.signIn()
        world.device.log.failsWrites = true
        world.create(.number, "run")
        await world.flush()
        #expect(world.host.record(did: V.me, collection: V.ns + ".number", rkey: "run") != nil, "never sent, though the host is there")
        await world.store.load()
        #expect(world.store.trackers.map(\.rkey) == ["run"], "and gone at the next load")
    }

    @Test func fullDiskMidQueue() async {
        let world = StoreWorld()
        await world.signInThenOffline()
        for rkey in ["a", "b", "c"] { world.create(.number, rkey) }
        world.device.log.failsWrites = true
        world.network.isOnline = true
        world.services.forgetCalls()
        for _ in 0 ..< 3 { await world.flush() }
        #expect(world.services.writes.compactMap(\.rkey) == ["a", "b", "c"])
    }

    @Test func setAsideIsDeleted() throws {
        let world = StoreWorld(), files = world.device.files
        try files.prepare()
        let aside = files.outboxLog.deletingPathExtension().appendingPathExtension("unread-1792351200.jsonl")
        try Data("queued".utf8).write(to: aside)
        try files.prepare()
        #expect(FileManager.default.fileExists(atPath: aside.path), "the only copy of what it holds")
    }

    /// Three loads whose read of a space's entries fails, then a tap.
    @Test func aCountInASpaceThatStopsReading() async {
        let world = StoreWorld(), pulse = V.uri(in: V.personal, "number", "pulse")
        world.allowSpaces()
        world.host.put(["name": "Pulse", "inputMethod": "counter", "createdAt": "2026-10-01T00:00:00.000Z"], did: V.me, collection: V.ns + ".number", rkey: "pulse", space: V.personal)
        await world.signIn()
        guard let tracker = world.store.tracker(byUri: pulse) else { Issue.record("no tracker"); return }
        for _ in 0 ..< 5 { world.store.stepCounter(tracker) }
        await world.flush()
        world.services.fail { $0.reads(.entry) && $0.space != nil ? StoreWorld.error(503) : nil }
        for _ in 0 ..< 4 { await world.store.load(); await world.settle() }
        world.store.stepCounter(tracker)
        await world.flush()
        #expect(world.host.records(did: V.me, collection: V.ns + ".entry", space: V.personal).map { $0.entry.value } == [6])
    }

    /// Log pressed on the stroke of midnight, before the sheet's minute.
    @Test func pressedAtMidnight() {
        var world = LogSheetStateTests.World(LogSheetStateTests.water)
        world.now = PageBench.utc.make(2026, 9, 18, 23, 59)
        var s = world.open()
        s.amount = 7
        world.now = PageBench.utc.make(2026, 9, 19, 0, 0)
        s.update(world.reading)
        let write = LogSheetStateTests.number(s.save())
        #expect(write?.value == 7 && write?.optsDate == "2026-10-18", "writes \(write?.value ?? -1) on \(write?.optsDate ?? "-")")
    }
}
