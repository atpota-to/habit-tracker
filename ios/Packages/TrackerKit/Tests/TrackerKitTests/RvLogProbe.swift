// Scratch: never committed.
import Foundation
import Testing
@testable import TrackerKit

@MainActor struct RvLogProbe {
    static let ny = TimeZone(identifier: "America/New_York")!
    static func out(_ line: String) {
        let url = URL(fileURLWithPath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-log/probe-more.txt")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data((line + "\n").utf8)); try? h.close() }
        else { try? Data((line + "\n").utf8).write(to: url) }
    }
    func held(_ run: PreviewRun) -> [String: String] {
        var out: [String: String] = [:]
        let did = run.store.did!
        for repo in [PreviewHost.Repo(did: did), PreviewHost.Repo(did: did, space: "at://\(did)/space/to.atpota.tracker.personal/self")] {
            for c in run.world.host.collections(repo) {
                for r in run.world.host.records(repo, c) { out["\(repo.space == nil ? "PUBLIC" : "SPACE") \(c) \(r.rkey)"] = PreviewRig.canonical(.object(r.value)) }
            }
        }
        return out
    }
    func settle(_ run: PreviewRun) async throws {
        run.store.scheduleFlush()
        for _ in 0..<400 { try await Task.sleep(for: .milliseconds(10)); if await run.store.outbox.count(for: run.store.did!) == 0 { return } }
        Self.out("NOT DRAINED")
    }

    @Test func pause() async throws {
        let run = try PreviewRun(.init(), timeZone: Self.ny)
        try await run.open()
        let store = run.store, before = held(run)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = Self.ny
        let until = cal.date(from: DateComponents(year: 2026, month: 10, day: 25))!
        let ok = await store.pauseCheckins(until: until).ok
        try await settle(run)
        Self.out("pause ok=\(ok)")
        let paused = held(run)
        for (k, v) in paused.sorted(by: { $0.key < $1.key }) where before[k] != v { Self.out("HOST\t\(k)\t\(v)") }
        await store.resumeCheckins()
        try await settle(run)
        Self.out("resume")
        for (k, v) in held(run).sorted(by: { $0.key < $1.key }) where paused[k] != v { Self.out("HOST\t\(k)\t\(v)") }
    }

    /// A private column edited on an older row, and a rating changed yesterday.
    @Test func privateEdit() async throws {
        let run = try PreviewRun(.init("private-fields", spaces: .on), timeZone: Self.ny)
        try await run.open()
        let store = run.store
        let ride = try #require(store.trackers.first { $0.tracker.name == "Ride" })
        let row = try #require(store.entriesByTracker[ride.uri]?.first { $0.part != nil })
        var fields = (row.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue }.map { FieldValue(raw: $0) }
        if let i = fields.firstIndex(where: { $0.raw["key"]?.stringValue == "hr" }) { fields[i] = FieldValue(raw: ["key": "hr", "value": 199]) }
        let before = held(run)
        let ok = store.editRow(ride, entry: row, fields: fields, note: .some("n")).ok
        try await settle(run)
        Self.out("ride-hr-edit ok=\(ok)")
        for (k, v) in held(run).sorted(by: { $0.key < $1.key }) where before[k] != v { Self.out("HOST\t\(k)\t\(v)") }
        let mood = try #require(store.trackers.first { $0.tracker.name == "Mood" })
        let mid = held(run)
        for day in ["2026-10-17", "2026-10-10"] { _ = store.logNumber(mood, value: 2, op: .set, date: day, note: nil) }
        try await settle(run)
        Self.out("mood-2 older days")
        for (k, v) in held(run).sorted(by: { $0.key < $1.key }) where mid[k] != v { Self.out("HOST\t\(k)\t\(v)") }
        let leaks = held(run).filter { $0.key.hasPrefix("PUBLIC") && $0.value.contains(ride.uri) && $0.key.contains("entry ") && $0.value.contains("\"hr\"") }
        Self.out("public Ride entries naming hr: \(leaks.count)")
    }
}
