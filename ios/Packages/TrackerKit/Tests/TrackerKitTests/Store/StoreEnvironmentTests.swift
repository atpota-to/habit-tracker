// StoreEnvironment (docs/ios/port/00-conventions.md §3.7, §3.8; 02-store.md
// §3.3, §3.6): the clocks, the ids and where the files go.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct StoreEnvironmentTests {
    static let london = TimeZone(identifier: "Europe/London")!

    // MARK: Clocks

    @Test func fixedClockStandsStill() {
        let now = Date(timeIntervalSince1970: 1_792_351_200)
        let clock: any StoreClock = FixedStoreClock(now: now, timeZone: Self.london, locale: Locale(identifier: "en_US"))
        #expect(clock.now() == now && clock.now() == now)
        #expect(clock.cal == JSCalendar(timeZone: Self.london))
        #expect(clock.cal.dayKey(clock.now()) == "2026-10-18")
        #expect(clock.locale.identifier == "en_US")
    }

    @Test func systemClockIsTheDevices() {
        let clock = SystemStoreClock()
        let before = Date()
        let now = clock.now()
        #expect(now >= before && now <= Date())
        #expect(clock.cal.timeZone.identifier == TimeZone.current.identifier)
        #expect(clock.locale.identifier == Locale.current.identifier)
    }

    // MARK: Ids

    @Test func systemIds() throws {
        let ids: any IDSource = SystemIDSource()
        let tids = (0 ..< 200).map { _ in ids.tid() }
        #expect(tids.allSatisfy(TIDTests.isTid))
        #expect(zip(tids, tids.dropFirst()).allSatisfy { $0.0 < $0.1 }, "each after the last")

        let before = JSEpoch.ms(Date())
        let ops = (0 ..< 200).map { _ in ids.opId() }
        let after = JSEpoch.ms(Date())
        #expect(Set(ops).count == 200)
        for (n, op) in ops.enumerated() {
            // newOpId: base-36 milliseconds, the count, six random digits.
            let parts = op.split(separator: "-", omittingEmptySubsequences: false)
            try #require(parts.count == 3, "\(op)")
            let ms = try #require(Int(parts[0], radix: 36))
            #expect(ms >= before && ms <= after)
            #expect(Int(parts[1], radix: 36) == n + 1)
            #expect(parts[2].utf8.count == 6 && Int(parts[2], radix: 36) != nil && op == op.lowercased())
        }
    }

    @Test func systemIdsAcrossTasks() async {
        let ids = SystemIDSource()
        let all = await withTaskGroup(of: [String].self) { group in
            for _ in 0 ..< 8 { group.addTask { (0 ..< 50).flatMap { _ in [ids.opId(), ids.tid()] } } }
            return await group.reduce(into: [String]()) { $0 += $1 }
        }
        #expect(Set(all).count == 800)
    }

    @Test func sequenceIds() {
        let ids = SequenceIDSource()
        let first = ids.tid()
        #expect(TIDTests.isTid(first) && ids.tid() > first)
        #expect(SequenceIDSource().tid() == first)
        #expect(ids.opId() == "op-1" && ids.opId() == "op-2")
    }

    // MARK: Files

    @Test func filesOfAContainer() {
        let files = StoreFiles(container: URL(fileURLWithPath: "/group", isDirectory: true))
        let root = "/group/Library/Application Support/TrackerStore"
        #expect(files.root.path == root)
        #expect(files.outboxLog.path == "\(root)/outbox/outbox.jsonl")
        #expect(files.intentInbox.path == "\(root)/inbox/intents.jsonl")
        #expect(files.widgetSnapshot.path == "\(root)/widgets/widget-snapshot.json")
        // The DID percent-encoded once, as the file's own name.
        #expect(files.snapshot(did: "did:plc:abc").path == "\(root)/snapshots/did%3Aplc%3Aabc.json")
        #expect(files.snapshot(did: "did:web:example.com%3A8443").lastPathComponent
            == "did%3Aweb%3Aexample.com%253A8443.json")
        #expect(files.snapshot(did: "did:web:a/../../b").deletingLastPathComponent().path == "\(root)/snapshots",
                "nothing in a DID leaves the folder")
        #expect(StoreFiles(root: files.root) == files)
    }

    @Test func prepareMakesTheFolders() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("StoreFiles-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let files = StoreFiles(root: root)
        try files.prepare()
        try files.prepare()
        for file in [files.snapshot(did: "did:plc:a"), files.outboxLog, files.intentInbox, files.widgetSnapshot] {
            try Data("x".utf8).write(to: file)
            #expect(try Data(contentsOf: file) == Data("x".utf8), "\(file.lastPathComponent)")
        }

        // A write killed between its two steps, as Foundation names the first.
        let account = files.snapshot(did: "did:plc:a").lastPathComponent
        let outbox = files.outboxLog.deletingLastPathComponent()
        let half = [files.snapshotsFolder.appendingPathComponent("\(account).sb-a4e00fc1-6y9epH"),
                    files.snapshotsFolder.appendingPathComponent(".dat.nosync0a1b.Xy12Zz"),
                    outbox.appendingPathComponent("outbox.jsonl.sb-a4e00fc1-6y9epH"),
                    files.widgetSnapshot.deletingLastPathComponent().appendingPathComponent("widget-snapshot.json.sb-a4e00fc1-6y9epH")]
        for file in half { try Data("private".utf8).write(to: file) }
        // A widget's own, which it may be writing as the app starts.
        let now = files.intentInbox.deletingLastPathComponent().appendingPathComponent("intents.jsonl.sb-a4e00fc1-Qk31Zz")
        try Data("asked for".utf8).write(to: now)
        let aside = files.setAsideOutbox(at: 1_792_351_200)
        try Data("queued".utf8).write(to: aside)
        try files.prepare()
        for file in half { #expect(!FileManager.default.fileExists(atPath: file.path), "\(file.lastPathComponent)") }
        // A queue that couldn't be read is the only copy of what it holds.
        for file in [files.snapshot(did: "did:plc:a"), files.outboxLog, files.intentInbox, files.widgetSnapshot, aside, now] {
            #expect(FileManager.default.fileExists(atPath: file.path))
        }
        #if canImport(Darwin)
        let fresh = URL(fileURLWithPath: root.path, isDirectory: true)
        #expect(try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #endif
    }
}
