// The figures shown on this device alone (docs/ios/port/00-conventions.md
// §3.17, C-81, C-216): kept across a launch, in one file that names no one who
// has left.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthOverlayTests {
    typealias V = StoreVectors
    static let mine = "at://did:plc:me/to.atpota.tracker.number/a"
    static let theirs = "at://did:plc:other/to.atpota.tracker.number/a"
    /// Another member's, in a space of `me`'s.
    static let inGroup = "\(V.group)/did:plc:other/to.atpota.tracker.number/a"

    let timers = ManualStoreTimers()
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("overlay-\(UUID().uuidString).json")

    private func overlay() -> HealthOverlay { HealthOverlay(cacheURL: url, timers: timers) }
    private func row(_ day: String, _ value: Int, space: String? = nil) -> RepoRecord {
        V.row("entry", "e\(day)", space: space, ["date": .string(day), "value": .int(value), "auto": true, "createdAt": .string("\(day)T12:00:00.000Z")])
    }
    private var text: String? { (try? Data(contentsOf: url)).flatMap { String(data: $0, encoding: .utf8) } }

    @Test func keptAcrossALaunch() async {
        defer { try? FileManager.default.removeItem(at: url) }
        let first = overlay()
        #expect(first.entriesByTracker.isEmpty && first.revision == 0)
        first.replace(trackerURI: Self.mine, entries: [row("2026-10-18", 2), row("2026-10-17", 1, space: V.personal)], knownFrom: "2026-10-01")
        let running = V.uri("dataset", "running")
        first.replaceWorkouts(trackerURI: running, [row("2026-10-18", 1)], heartRate: ["r": [["key": "hr", "value": 140]]], knownFrom: nil, routes: .public)
        #expect(first.entriesByTracker[Self.mine]?.map(\.entry.value) == [1, 2] && first.revision == 2)
        first.replaceWorkouts(trackerURI: running, [row("2026-10-18", 1)], heartRate: ["r": [["key": "hr", "value": 140]]], knownFrom: nil, routes: .public)
        #expect(first.revision == 2, "nothing changed")
        #expect(text == nil, "not at once")
        timers.advance(by: HealthOverlay.interval)
        for _ in 0 ..< 2000 where text == nil { await Task.yield(); try? await Task.sleep(for: .milliseconds(1)) }
        let second = overlay()
        #expect(second.entriesByTracker == first.entriesByTracker && second.knownFrom == [Self.mine: "2026-10-01"])
        #expect(second.heartRate == first.heartRate && second.routes == [running: .public])
        second.forget(trackerURI: running)
        #expect(second.heartRate.isEmpty && second.routes.isEmpty)
    }

    /// How far each has been read, and as what (26-health-history.md §2.1): the
    /// file of someone it says nothing of is the one it was.
    @Test func howFarItHasBeenRead() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let first = overlay()
        first.replace(trackerURI: Self.mine, entries: [row("2026-10-18", 2)], knownFrom: nil)
        first.persistNow()
        #expect(text?.contains("readF") == false)
        let tracker = V.row("number", "a", ["scale": 1, "unit": "ml", "dimension": "volume", "name": "Water"])
        let water = HealthReadFor(HealthLinked(tracker: tracker, link: HealthCase.link("dietaryWater", .read), source: .record), routes: nil)
        #expect(water.raw == ["metric": "dietaryWater", "scale": 1, "unit": "ml", "dimension": "volume"])
        first.setReadFor(Self.mine, water)
        first.setReadFrom(Self.mine, "2025-10-19")
        first.setReadFrom(Self.theirs, "2025-10-19")
        let revision = first.revision
        first.setReadFrom(Self.mine, "2025-10-19")
        first.setReadFor(Self.mine, water)
        #expect(first.revision == revision && timers.count == 1)
        #expect(await first.persist() && timers.count == 0)
        let second = overlay()
        #expect(second.readFrom == [Self.mine: "2025-10-19", Self.theirs: "2025-10-19"] && second.readFor == [Self.mine: water])
        #expect(second.entriesByTracker == first.entriesByTracker)
        #expect(second.eraseAll(did: "did:plc:other") && overlay().readFrom == [Self.mine: "2025-10-19"])
        second.forget(trackerURI: Self.mine)
        #expect(second.readFrom.isEmpty && second.readFor.isEmpty && overlay().readFrom.isEmpty)

        // A day that is none is as if it had never been read.
        try Data(#"{"version":1,"readFrom":{"a":"all","b":7,"c":"2026-01-01"},"readFor":{"a":7}}"#.utf8).write(to: url)
        #expect(overlay().readFrom == ["c": "2026-01-01"] && overlay().readFor.isEmpty)
    }

    @Test func writtenAsTheAppLeaves() {
        defer { try? FileManager.default.removeItem(at: url) }
        let first = overlay()
        first.persistNow()
        #expect(text == nil)
        first.replace(trackerURI: Self.mine, entries: [row("2026-10-18", 2)], knownFrom: nil)
        first.persistNow()
        #expect(overlay().entriesByTracker.count == 1 && timers.count == 0)
        // No figures is none kept.
        first.replace(trackerURI: Self.mine, entries: [], knownFrom: nil)
        first.persistNow()
        #expect(overlay().entriesByTracker.isEmpty)
    }

    @Test func anAccountsGoAtOnce() {
        defer { try? FileManager.default.removeItem(at: url) }
        let first = overlay()
        for uri in [Self.mine, Self.theirs, Self.inGroup] { first.replace(trackerURI: uri, entries: [row("2026-10-18", 2)], knownFrom: nil) }
        first.persistNow()
        first.removeAll(did: "did:plc:me")
        #expect(Set(overlay().entriesByTracker.keys) == [Self.theirs, Self.inGroup], "a tracker in a group is its author's")
        #expect(text?.contains(Self.mine) == false)
        first.forget(trackerURI: Self.inGroup)
        #expect(Array(overlay().entriesByTracker.keys) == [Self.theirs])
        let revision = first.revision
        first.forget(trackerURI: Self.inGroup)
        #expect(first.revision == revision)
        first.removeAll()
        #expect(overlay().entriesByTracker.isEmpty && first.entriesByTracker.isEmpty)
    }

    /// One whose data was deleted (docs/design/account-deletion.md §8.2): it is
    /// said to be gone only when the file says so.
    @Test func anErasedAccountsFigures() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let first = overlay()
        for uri in [Self.mine, Self.theirs] { first.replace(trackerURI: uri, entries: [], knownFrom: "2026-10-01") }
        first.persistNow()
        let held = try #require(text)
        #expect(first.eraseAll(did: "did:plc:me") && overlay().knownFrom == [Self.theirs: "2026-10-01"])
        #expect(first.eraseAll(did: "did:plc:me"), "nothing of it is left to write")
        // Something put the older file back, and there is nothing to take out of memory.
        try Data(held.utf8).write(to: url)
        #expect(!first.eraseAll(did: "did:plc:me"))
        #expect(HealthOverlay(cacheURL: nil, timers: timers).eraseAll(did: "did:plc:me"))
    }

    @Test(arguments: ["", "{", "[]", #"{"version":2,"entries":{}}"#, #"{"version":1,"entries":{"a":7,"b":[7]},"knownFrom":7}"#])
    func whatIsNoFileIsNothing(_ text: String) throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(text.utf8).write(to: url)
        let first = overlay()
        #expect(first.entriesByTracker.isEmpty && first.knownFrom.isEmpty)
        first.replace(trackerURI: Self.mine, entries: [row("2026-10-18", 2)], knownFrom: nil)
        first.persistNow()
        #expect(overlay().entriesByTracker.count == 1)
    }

    @Test func inMemory() {
        let first = HealthOverlay(cacheURL: nil, timers: timers)
        first.replace(trackerURI: Self.mine, entries: [row("2026-10-18", 2)], knownFrom: nil)
        first.persistNow()
        first.removeAll()
        #expect(timers.count == 0)
    }

    /// Several changes are one write.
    @Test func oneWriteForABurst() {
        defer { try? FileManager.default.removeItem(at: url) }
        let first = overlay()
        for i in 0 ..< 10 { first.replace(trackerURI: Self.mine, entries: [row("2026-10-18", i)], knownFrom: nil) }
        #expect(timers.count == 1 && first.revision == 10)
    }

    // MARK: The device file, all or nothing

    @Test func turnedOnOnlyOnDisk() {
        let file = HealthDeviceStoreTests.File()
        let store = HealthDeviceStore(file: file, log: .silent)
        file.writeFails = true
        #expect(!store.updateOnDisk(Self.mine) { $0.syncHere = true })
        #expect(store.entry(Self.mine) == nil)
        file.writeFails = false
        #expect(store.updateOnDisk(Self.mine) { $0.syncHere = true } && store.entry(Self.mine)?.syncHere == true && file.writes == 1)
        file.readFails = true
        let held = HealthDeviceStore(file: file, log: .silent)
        #expect(!held.updateOnDisk(Self.theirs) { $0.syncHere = true } && held.state.trackers.isEmpty)
        file.readFails = false
        held.reload()
        #expect(held.state == store.state && held.updateOnDisk(Self.theirs) { $0.syncHere = true })
    }
}
