// What was asked for outside the app, done once it is there (docs/ios/port/
// 00-conventions.md §3.17, C-16, C-219, C-223).

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct IntentInboxTests {
    final class File: InboxFile {
        struct Failure: Error {}
        private let state = Mutex((lines: [Data](), fails: false))
        var count: Int { state.withLock { $0.lines.count } }
        func append(_ line: Data) throws { state.withLock { $0.lines.append(line) } }
        func fail(_ fails: Bool) { state.withLock { $0.fails = fails } }
        func take(where isTaken: (Data) -> Bool) throws -> [Data] {
            try state.withLock {
                if $0.fails { throw Failure() }
                let taken = $0.lines.filter(isTaken)
                $0.lines.removeAll(where: isTaken)
                return taken
            }
        }
    }

    final class Log: Sendable {
        private let state = Mutex([String]())
        var lines: [String] { state.withLock { $0 } }
        var sink: LogSink { LogSink { [self] _, line in state.withLock { $0.append(line) } } }
    }

    typealias V = StoreVectors
    let world = StoreWorld()
    let file = File()
    let log = Log()
    var store: TrackerStore { world.store }
    private var inbox: IntentInbox { IntentInbox(file: file, store: store, log: log.sink) }

    private func ask(_ kind: InboxRequest.Kind, at: String = "2026-10-18T18:00:00.000Z", day: String = "2026-10-18", did: String = StoreWorld.me) {
        try? file.append(InboxRequest(id: "r\(file.count)", at: at, day: day, kind: kind, did: did).encoded())
    }

    private func tracker(_ rkey: String, _ value: JSONObject, _ collection: String = "number") -> RepoRecord {
        let row = StoreVectors.row(collection, rkey, ["name": .string(rkey), "scale": 0, "createdAt": "2026-10-01T00:00:00.000Z"].merging(value) { $1 })
        store.trackers.append(row)
        return row
    }

    private func figures(_ tracker: RepoRecord) -> [String] {
        store.entries(for: tracker.uri).map { "\($0.value["date"]?.stringValue ?? "") \($0.entry.value ?? 0)" }
    }

    // MARK: The line

    @Test(arguments: [.logNumber(trackerID: "at://t", stored: 25), .setDone(trackerID: "at://t", done: true), .clearDay(trackerID: "at://t"),
                      .startClock(trackerID: "at://t", category: nil), .startClock(trackerID: "at://t", category: "Work"), .stopClock,
                      .addListEntry(trackerID: "at://t", text: "One\ntwo", title: nil, choice: "Good")] as [InboxRequest.Kind])
    func aLineAndBack(_ kind: InboxRequest.Kind) throws {
        let request = InboxRequest(id: "1", at: "2026-10-18T18:00:00.000Z", day: "2026-10-18", kind: kind, did: "did:plc:me")
        let line = try request.encoded()
        #expect(!line.contains(UInt8(ascii: "\n")), "one line, whatever was written")
        #expect(try JSONDecoder().decode(InboxRequest.self, from: line) == request)
    }

    // MARK: Done

    @Test func doneAsIfTappedThen() async {
        await world.signInThenOffline()
        let water = tracker("water", ["inputMethod": "counter"]), brushed = tracker("teeth", ["inputMethod": "toggle"])
        let notes = tracker("notes", ["inputMethod": "note"], "list")
        ask(.logNumber(trackerID: water.uri, stored: 2), day: "2026-10-17")
        ask(.logNumber(trackerID: water.uri, stored: 3), day: "2026-10-17")
        ask(.logNumber(trackerID: water.uri, stored: 1))
        ask(.clearDay(trackerID: water.uri))
        ask(.setDone(trackerID: brushed.uri, done: true))
        ask(.addListEntry(trackerID: notes.uri, text: "Rain", title: "Out", choice: nil), day: "2026-10-16")
        inbox.drain()
        #expect(figures(water) == ["2026-10-17 3"] && figures(brushed) == ["2026-10-18 1"] && file.count == 0)
        let note = store.entries(for: notes.uri).first?.value
        #expect(note?["note"] == "Rain" && note?["title"] == "Out" && note?["date"] == "2026-10-16")
        // Felt when it was tapped, not now, and nothing to say.
        #expect(world.haptics.felt.isEmpty && world.messages.isEmpty && log.lines.isEmpty)
        // Asked again: it is as it was asked to be.
        let queued = world.queued
        ask(.setDone(trackerID: brushed.uri, done: true))
        inbox.drain()
        #expect(world.queued == queued)
        ask(.setDone(trackerID: brushed.uri, done: false))
        ask(.setDone(trackerID: brushed.uri, done: false))
        inbox.drain()
        #expect(figures(brushed).isEmpty)
        inbox.drain()
    }

    // MARK: Whose (C-223)

    @Test func onlyTheAccountsOwn() async {
        await world.signInThenOffline()
        let water = tracker("water", ["inputMethod": "counter"])
        ask(.logNumber(trackerID: water.uri, stored: 2), did: "did:plc:other")
        ask(.logNumber(trackerID: "at://did:plc:me/to.atpota.tracker.number/gone", stored: 2))
        ask(.logNumber(trackerID: water.uri, stored: 3), at: "soon")
        try? file.append(Data("not a request".utf8))
        ask(.logNumber(trackerID: water.uri, stored: 4))
        inbox.drain()
        #expect(figures(water) == ["2026-10-18 4"] && file.count == 1, "the other account's waits for it")
        #expect(log.lines.count == 3 && !log.lines.contains { $0.contains("did:") || $0.contains("at://") || $0.contains("water") })
    }

    /// A widget tapped, then a launch whose session the host turns down:
    /// nobody is bound, and signing in again finds what was tapped, as it does
    /// the writes in the outbox. Signing in as someone else leaves it.
    @Test func aSessionOverAtLaunch() async {
        ask(.logNumber(trackerID: V.uri("number", "water"), stored: 3))
        inbox.drain()
        #expect(file.count == 1 && log.lines.isEmpty)
        await world.signIn("did:plc:other")
        inbox.drain()
        #expect(file.count == 1 && world.outbox.count(for: "did:plc:other") == 0 && store.entriesByTracker.isEmpty)
        store.reset()
        await world.signInThenOffline()
        let water = tracker("water", ["inputMethod": "counter"])
        inbox.drain()
        #expect(figures(water) == ["2026-10-18 3"] && file.count == 0 && world.queued.count == 1)
    }

    /// A load lands without the trackers it couldn't read: what was asked for
    /// on one of them waits until they are, and so does the stop of a clock
    /// that waits.
    @Test func aTrackerNotRead() async {
        let water = V.uri("number", "water"), focus = V.uri("time", "focus")
        for (collection, rkey) in [("number", "water"), ("time", "focus"), ("list", "notes")] {
            world.host.put(["name": .string(rkey), "inputMethod": "counter"], did: V.me, collection: "\(V.ns).\(collection)", rkey: rkey)
        }
        world.services.fail { $0.reads(.number) || $0.reads(.time) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(store.trackersReady && store.trackers.map(\.rkey) == ["notes"])
        ask(.logNumber(trackerID: water, stored: 3))
        ask(.addListEntry(trackerID: V.uri("list", "notes"), text: "Rain", title: nil, choice: nil))
        ask(.startClock(trackerID: focus, category: nil), at: "2026-10-18T17:00:00.000Z")
        ask(.stopClock, at: "2026-10-18T17:30:00.000Z")
        inbox.drain()
        #expect(file.count == 3 && log.lines.isEmpty && store.entries(for: V.uri("list", "notes")).count == 1)
        world.services.answer()
        await store.refresh()
        await world.settle()
        inbox.drain()
        #expect(store.entries(for: water).map { $0.entry.value } == [3] && file.count == 0)
        #expect(store.entries(for: focus).map { $0.entry.value } == [1800] && store.runningTimer == nil)
    }

    /// Before the first load nothing is taken out, and neither is a file that
    /// can't be read.
    @Test func waits() async {
        let gate = world.services.hold { $0.reads(.number) }
        store.initialize(did: StoreWorld.me, handle: "me.test")
        await world.settle()
        ask(.stopClock)
        inbox.drain()
        #expect(file.count == 1)
        gate.open()
        await world.settle()
        file.fail(true)
        inbox.drain()
        #expect(file.count == 1 && log.lines == ["intent inbox: not read"])
        file.fail(false)
        inbox.drain()
        #expect(file.count == 0)
    }

    // MARK: Clocks

    private func sessions(_ tracker: RepoRecord) -> [String] {
        store.entries(for: tracker.uri).map {
            "\($0.value["startedAt"]?.stringValue?.dropFirst(11).prefix(5) ?? "") \($0.entry.value ?? 0)\($0.value["choice"]?.stringValue.map { " \($0)" } ?? "")"
        }
    }

    @Test func aClockStartedAndStopped() async {
        await world.signInThenOffline()
        let work = tracker("work", ["inputMethod": "clock"], "time"), read = tracker("read", ["inputMethod": "clock"], "time")
        ask(.startClock(trackerID: work.uri, category: "Deep"), at: "2026-10-18T10:00:00.000Z")
        ask(.startClock(trackerID: read.uri, category: nil), at: "2026-10-18T10:20:00.000Z")
        ask(.stopClock, at: "2026-10-18T10:30:00.000Z")
        ask(.startClock(trackerID: work.uri, category: nil), at: "2026-10-18T11:00:00.000Z")
        inbox.drain()
        #expect(sessions(work) == ["10:00 1200 Deep"] && sessions(read) == ["10:20 600"])
        #expect(store.runningTimer?.trackerUri == work.uri && store.runningTimer?.startedAt == "2026-10-18T11:00:00.000Z")
    }

    /// One began since, here or on another device: it goes on, and what was
    /// over before it is logged.
    @Test func aClockSince() async {
        await world.signInThenOffline()
        let work = tracker("work", ["inputMethod": "clock"], "time"), read = tracker("read", ["inputMethod": "clock"], "time")
        store.startClock(read)
        ask(.startClock(trackerID: work.uri, category: nil), at: "2026-10-18T10:00:00.000Z")
        ask(.stopClock, at: "2026-10-18T10:10:00.000Z")
        ask(.startClock(trackerID: work.uri, category: nil), at: "2026-10-18T10:20:00.000Z")
        ask(.startClock(trackerID: read.uri, category: "Novel"), at: "2026-10-18T10:21:00.000Z")
        ask(.stopClock, at: "2026-10-18T10:25:00.000Z")
        ask(.startClock(trackerID: work.uri, category: nil), at: "2026-10-18T10:30:00.500Z")
        ask(.stopClock, at: "2026-10-18T10:30:00.900Z")
        inbox.drain()
        #expect(sessions(work) == ["10:00 600", "10:20 60"] && sessions(read) == ["10:21 240 Novel"])
        #expect(store.runningTimer?.trackerUri == read.uri && store.runningTimer?.startedAt == "2026-10-18T19:20:00.000Z")
    }

    /// Archived in the meantime: a clock on it could never be stopped, so it
    /// isn't started, and the one that runs goes on.
    @Test func aClockOnAnArchivedTracker() async {
        await world.signInThenOffline()
        let work = tracker("work", ["inputMethod": "clock", "archivedAt": "2026-10-18T10:30:00.000Z"], "time")
        let read = tracker("read", ["inputMethod": "clock"], "time")
        ask(.startClock(trackerID: read.uri, category: nil), at: "2026-10-18T09:00:00.000Z")
        ask(.startClock(trackerID: work.uri, category: nil), at: "2026-10-18T10:00:00.000Z")
        inbox.drain()
        #expect(store.runningTimer?.trackerUri == read.uri && sessions(work).isEmpty && sessions(read).isEmpty)
        #expect(world.messages == [StoreRefusal.archived.message])
        ask(.stopClock, at: "2026-10-18T10:10:00.000Z")
        inbox.drain()
        #expect(store.runningTimer == nil && sessions(read) == ["09:00 4200"])
    }

    /// A stop with nothing running is nothing.
    @Test func aStopTooMany() async {
        await world.signInThenOffline()
        ask(.stopClock)
        inbox.drain()
        #expect(world.queued.isEmpty && world.messages.isEmpty)
    }
}
