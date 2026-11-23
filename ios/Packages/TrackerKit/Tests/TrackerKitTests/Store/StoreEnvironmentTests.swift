import Foundation
import Testing
import TrackerKit

/// What the stores take from the world (00 §3.8, 02 §3.3, §3.6): the clock,
/// the ids, connectivity, and where their files are. No spec gives cases
/// for these; each is held to what 00 declares and to the JS it stands for
/// (`new Date()`, `generateRkey()`, trackerStore.js `newOpId`,
/// `navigator.onLine`).
@Suite struct StoreEnvironmentTests {
    private static let london = TimeZone(identifier: "Europe/London")!

    // MARK: The clock

    @Test func aFixedClockStandsStill() {
        let moment = Date(timeIntervalSince1970: 1_792_351_200)               // 2026-10-18T19:20:00Z, 20:20 in London
        let apia = TimeZone(identifier: "Pacific/Apia")!
        let clock = FixedStoreClock(now: moment, timeZone: Self.london, locale: Locale(identifier: "en_US"))
        #expect(clock.now() == moment && clock.now() == moment)
        #expect(clock.cal == JSCalendar(timeZone: Self.london))
        #expect(clock.cal.dayKey(clock.now()) == "2026-10-18")
        #expect(clock.locale == Locale(identifier: "en_US"))
        // The same moment in another zone is another day there.
        let far = FixedStoreClock(now: moment, timeZone: apia, locale: Locale(identifier: "en_GB"))
        #expect(far.cal.dayKey(far.now()) == "2026-10-19" && far.locale.identifier == "en_GB")
    }

    @Test func theSystemClockIsTheDevices() {
        let clock = SystemStoreClock()
        let before = Date()
        let now = clock.now()
        let after = Date()
        #expect(before <= now && now <= after)
        #expect(clock.cal.timeZone == TimeZone.current)
        #expect(clock.locale == Locale.current)
    }

    /// A store takes either as `any StoreClock`, from any task.
    @Test func aClockIsHandedAround() async {
        let clocks: [any StoreClock] = [SystemStoreClock(), FixedStoreClock(now: Date(timeIntervalSince1970: 0), timeZone: Self.london, locale: Locale(identifier: "en_US"))]
        let years = await withTaskGroup(of: Int.self) { group in
            for clock in clocks { group.addTask { clock.cal.parts(of: clock.now()).year } }
            return await group.reduce(into: [Int]()) { $0.append($1) }
        }
        #expect(years.sorted().first == 1970 && years.count == 2)
    }

    // MARK: Ids

    /// A TID is 13 characters of the sortable alphabet, and each is larger
    /// than the one before (tid.js).
    @Test func aSystemTidOnlyGrows() {
        let ids = SystemIDSource()
        let tids = (0..<2000).map { _ in ids.tid() }
        #expect(tids.allSatisfy { $0.utf8.count == 13 && $0.utf8.allSatisfy { "234567abcdefghijklmnopqrstuvwxyz".utf8.contains($0) } })
        #expect(zip(tids, tids.dropFirst()).allSatisfy { $0 < $1 })
    }

    /// `newOpId`: `<ms in base 36>-<count in base 36>-<six of base 36>`. The
    /// millisecond is now, the count only grows, and no id is made twice.
    @Test func anOpIdIsTheMomentACountAndSixRandomCharacters() throws {
        let ids = SystemIDSource()
        let before = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
        let made = (0..<5000).map { _ in ids.opId() }
        let after = Int64((Date().timeIntervalSince1970 * 1000).rounded(.up))
        var counts: [UInt64] = []
        for id in made {
            let parts = id.split(separator: "-", omittingEmptySubsequences: false)
            try #require(parts.count == 3, "\(id)")
            let ms = try #require(Int64(parts[0], radix: 36), "\(id)")
            #expect(before <= ms && ms <= after, "\(id)")
            #expect(String(ms, radix: 36) == parts[0], "\(id): the JS writes lower case, with no zero in front")
            let count = try #require(UInt64(parts[1], radix: 36), "\(id)")
            #expect(String(count, radix: 36) == parts[1], "\(id)")
            counts.append(count)
            #expect(parts[2].utf8.count == 6 && parts[2].utf8.allSatisfy { "0123456789abcdefghijklmnopqrstuvwxyz".utf8.contains($0) }, "\(id)")
        }
        #expect(counts.first! >= 1)
        #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 < $1 })
        #expect(Set(made).count == made.count)
        // The random part is drawn, not counted: 5000 draws from 36^6 are not one value.
        #expect(Set(made.map { $0.split(separator: "-")[2] }).count > 4900)
    }

    /// The count is the process's, as trackerStore.js's `_opSeq` is the
    /// page's: two sources, and many tasks at once, never make one id twice.
    @Test func opIdsAreUniqueAcrossSourcesAndTasks() async {
        let made = await withTaskGroup(of: [String].self) { group in
            for _ in 0..<16 {
                group.addTask {
                    let ids = SystemIDSource()
                    return (0..<500).map { _ in ids.opId() }
                }
            }
            return await group.reduce(into: [String]()) { $0 += $1 }
        }
        #expect(made.count == 8000 && Set(made).count == 8000)
        #expect(Set(made.map { $0.split(separator: "-")[1] }).count == 8000)   // the counts alone tell them apart
    }

    /// A test hands a store ids of its own.
    private struct CountingIDs: IDSource {
        func tid() -> String { "3kfixedtid222" }
        func opId() -> String { "op-1" }
    }

    @Test func anIdSourceIsHandedAround() {
        let sources: [any IDSource] = [SystemIDSource(), CountingIDs()]
        #expect(sources[1].tid() == "3kfixedtid222" && sources[1].opId() == "op-1")
        #expect(sources[0].tid() != sources[0].tid())
    }

    // MARK: Connectivity

    @MainActor private final class Network: ConnectivityProvider {
        var isOnline = true
    }

    /// The store reads it on the main actor, each time it needs to know.
    @MainActor @Test func connectivityIsReadFromWhateverTheAppHandsIn() {
        let network = Network()
        let provider: any ConnectivityProvider = network
        #expect(provider.isOnline)                                              // true until known otherwise
        network.isOnline = false
        #expect(!provider.isOnline)
    }

    // MARK: Files

    /// 02 §3.6: `<root>/snapshots/<percent-encoded did>.json` and
    /// `<root>/outbox/outbox.jsonl`.
    @Test func theStoresFilesAreUnderOneFolder() {
        let root = URL(fileURLWithPath: "/tmp/trackerkit-tests/TrackerStore", isDirectory: true)
        let files = StoreFiles(root: root)
        #expect(files.root == root)
        #expect(files.snapshotsDirectory.path == "/tmp/trackerkit-tests/TrackerStore/snapshots")
        #expect(files.snapshot(did: "did:plc:abc123").path == "/tmp/trackerkit-tests/TrackerStore/snapshots/did%3Aplc%3Aabc123.json")
        #expect(files.outboxDirectory.path == "/tmp/trackerkit-tests/TrackerStore/outbox")
        #expect(files.outboxLog.path == "/tmp/trackerkit-tests/TrackerStore/outbox/outbox.jsonl")
        #expect(files.snapshotsDirectory.hasDirectoryPath && files.outboxDirectory.hasDirectoryPath)
        #expect(!files.outboxLog.hasDirectoryPath && !files.snapshot(did: "did:plc:abc123").hasDirectoryPath)
        #expect(files == StoreFiles(root: root) && files != StoreFiles(root: root.appendingPathComponent("other")))
    }

    /// A snapshot's name is the DID as `encodeURIComponent` writes it, so
    /// whatever a DID holds it names one file, in the snapshots folder, and
    /// two DIDs never name the same one.
    @Test(arguments: [
        "did:plc:abc123", "did:web:example.com", "did:web:example.com%3A8080", "did:web:example.com:user:alice", "../../outbox/outbox", "a/b", "..", ".", "",
        "did:plc:\u{E9}", "did:plc:e\u{301}", "did plc", "did:plc:ABC", "did:plc:abc?x=1#y", "did%3Aplc%3Aabc123",
    ])
    func aSnapshotIsOneFileInTheSnapshotsFolder(_ did: String) {
        let files = StoreFiles(root: URL(fileURLWithPath: "/tmp/trackerkit-tests/TrackerStore", isDirectory: true))
        let url = files.snapshot(did: did)
        #expect(url.isFileURL)
        #expect(url.deletingLastPathComponent().standardizedFileURL.path == files.snapshotsDirectory.standardizedFileURL.path, "\(url.path)")
        #expect(url.standardizedFileURL.path == url.path, "\(url.path) has a step in it")
        let name = url.lastPathComponent
        #expect(name.utf8.elementsEqual("\(URIComponent.encode(did)).json".utf8), "\(name)")
        #expect(!name.contains("/"))
        // The name gives the DID back.
        #expect(URIComponent.decode(String(name.dropLast(5)))?.utf8.elementsEqual(did.utf8) == true)
    }

    @Test func twoAccountsNeverShareASnapshot() {
        let files = StoreFiles(root: URL(fileURLWithPath: "/tmp/trackerkit-tests/TrackerStore", isDirectory: true))
        let dids = ["did:plc:abc", "did:plc:ABC", "did%3Aplc%3Aabc", "did:plc:\u{E9}", "did:plc:e\u{301}", "did:web:a.com%3A1", "did:web:a.com:1", ""]
        let paths = dids.map { Array(files.snapshot(did: $0).path.utf8) }
        #expect(Set(paths).count == dids.count)
    }

    /// 00 §2 "App Group files", C-18: the store's folder inside the App
    /// Group's container.
    @Test func theAppsFilesAreInTheAppGroupsContainer() {
        let container = URL(fileURLWithPath: "/private/var/mobile/Containers/Shared/AppGroup/0F0F", isDirectory: true)
        let files = StoreFiles.inContainer(container)
        #expect(StoreFiles.containerPath == "Library/Application Support/TrackerStore")
        #expect(files.root.path == "/private/var/mobile/Containers/Shared/AppGroup/0F0F/Library/Application Support/TrackerStore")
        #expect(files.outboxLog.path == "/private/var/mobile/Containers/Shared/AppGroup/0F0F/Library/Application Support/TrackerStore/outbox/outbox.jsonl")
        #expect(files.snapshot(did: "did:plc:abc").path.hasSuffix("/TrackerStore/snapshots/did%3Aplc%3Aabc.json"))
    }

    /// The paths are real ones: a file written at one is found there.
    @Test func aFileWrittenAtAPathIsThere() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("trackerkit-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = StoreFiles(root: root)
        try FileManager.default.createDirectory(at: files.snapshotsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: files.outboxDirectory, withIntermediateDirectories: true)
        let snapshot = files.snapshot(did: "did:web:example.com%3A8080")
        try Data("{}".utf8).write(to: snapshot)
        try Data("{\"del\":\"k\"}\n".utf8).write(to: files.outboxLog)
        #expect(try FileManager.default.contentsOfDirectory(atPath: files.snapshotsDirectory.path) == ["did%3Aweb%3Aexample.com%253A8080.json"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: files.outboxDirectory.path) == ["outbox.jsonl"])
        #expect(try Data(contentsOf: snapshot) == Data("{}".utf8))
    }
}
