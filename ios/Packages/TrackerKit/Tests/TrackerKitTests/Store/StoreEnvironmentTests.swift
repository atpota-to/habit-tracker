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

    /// A did:web host of labels `sizes` long, the first all a, the next all
    /// b, and so on, joined by dots.
    private static func host(_ sizes: [Int]) -> String {
        sizes.enumerated().map { index, size in
            String(repeating: String(UnicodeScalar(UInt8(ascii: "a") + UInt8(index))), count: size)
        }.joined(separator: ".")
    }

    /// The longest name a file system takes (238 characters of host), one
    /// past it, the longest host DNS allows, and that one in capitals.
    private static let longDIDs = [
        "did:web:" + host([63, 63, 63, 46]), "did:web:" + host([63, 63, 63, 47]),
        "did:web:" + host([63, 63, 63, 61]), "did:web:" + host([63, 63, 63, 61]).uppercased(),
    ]

    /// Every DID the file cases try: the awkward ones, and pairs that only
    /// a case-sensitive volume, or only a length, would tell apart.
    private static let dids = [
        "did:plc:abc123", "did:web:example.com", "did:web:example.com%3A8080", "did:web:example.com:user:alice", "../../outbox/outbox", "a/b", "..", ".", "",
        "did:plc:\u{E9}", "did:plc:e\u{301}", "did plc", "did:plc:ABC", "did:plc:abc?x=1#y", "did%3Aplc%3Aabc123",
        "did:plc:abc", "did%3Aplc%3Aabc", "did:web:a.com%3A1", "did:web:a.com:1", "did:web:Example.com", "did:web:EXAMPLE.COM",
        "did:web:a.com%3a1", "did:web:a.com%3A1".uppercased(), "sha256=abc", "%41", "A", "a",
    ] + longDIDs

    /// A snapshot's name is the DID as `encodeURIComponent` writes it, with
    /// capitals escaped too, or its SHA-256 when that is longer than a file
    /// name may be. Whatever a DID holds, it names one file, in the
    /// snapshots folder.
    @Test(arguments: dids)
    func aSnapshotIsOneFileInTheSnapshotsFolder(_ did: String) {
        let files = StoreFiles(root: URL(fileURLWithPath: "/tmp/trackerkit-tests/TrackerStore", isDirectory: true))
        let url = files.snapshot(did: did)
        #expect(url.isFileURL)
        #expect(url.deletingLastPathComponent().standardizedFileURL.path == files.snapshotsDirectory.standardizedFileURL.path, "\(url.path)")
        #expect(url.standardizedFileURL.path == url.path, "\(url.path) has a step in it")
        let name = url.lastPathComponent
        #expect(!name.contains("/") && name.hasSuffix(".json"))
        #expect(name.utf8.count <= 255, "\(name) is longer than a file name may be")
        #expect(name.utf8.allSatisfy { $0 > 0x20 && $0 < 0x7F }, "\(name) is not printable ASCII")
        let stem = String(name.dropLast(5))
        // How long the escaped name is: a byte kept is one, an escape three.
        let kept = Array("abcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()".utf8)
        let escapedLength = did.utf8.reduce(5) { $0 + (kept.contains($1) ? 1 : 3) }
        if escapedLength > 255 {
            // Too long for a file name: its hash.
            #expect(stem.hasPrefix("sha256=") && stem.utf8.count == 7 + 64, "\(name)")
            #expect(stem.utf8.dropFirst(7).allSatisfy { "0123456789abcdef".utf8.contains($0) })
            return
        }
        #expect(name.utf8.count == escapedLength && !stem.contains("="), "\(name)")
        // No capital but in an escape, so folding case changes nothing.
        let bytes = Array(stem.utf8)
        var index = 0
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "%") {
                index += 3
                continue
            }
            #expect(!(0x41...0x5A).contains(bytes[index]), "\(name)")
            index += 1
        }
        // With no capital in it, it is the web's encodeURIComponent.
        if !did.utf8.contains(where: { (0x41...0x5A).contains($0) }) {
            #expect(stem.utf8.elementsEqual(URIComponent.encode(did).utf8), "\(name)")
        }
        // The name gives the DID back.
        #expect(URIComponent.decode(stem)?.utf8.elementsEqual(did.utf8) == true)
    }

    /// The names themselves.
    @Test func aSnapshotsNameIsTheDidEscapedOrItsHash() {
        let files = StoreFiles(root: URL(fileURLWithPath: "/tmp/trackerkit-tests/TrackerStore", isDirectory: true))
        let names: [(String, String)] = [
            ("did:plc:abc123", "did%3Aplc%3Aabc123.json"),
            ("did:plc:ABC", "did%3Aplc%3A%41%42%43.json"),
            ("did:web:Example.com%3A8080", "did%3Aweb%3A%45xample.com%253%418080.json"),
            ("did:plc:\u{E9}", "did%3Aplc%3A%C3%A9.json"),
            ("did:plc:e\u{301}", "did%3Aplc%3Ae%CC%81.json"),
            ("a/b", "a%2Fb.json"), ("..", "...json"), ("", ".json"),
            ("sha256=abc", "sha256%3Dabc.json"), ("%41", "%2541.json"), ("A", "%41.json"),
            ("did:web:" + Self.host([63, 63, 63, 46]), "did%3Aweb%3A" + Self.host([63, 63, 63, 46]) + ".json"),
            ("did:web:" + Self.host([63, 63, 63, 47]), "sha256=1e026cbebe2a41009062b111c2a2c63d35b637e22399eec4cc40aaec954f96d5.json"),
            ("did:web:" + Self.host([63, 63, 63, 61]), "sha256=145e1befc734ef7fd334bae5c10c4cd055b191cbeff96b63269788b6c0a92f3e.json"),
            ("did:web:" + Self.host([63, 63, 63, 61]).uppercased(), "sha256=083ff8ff624271cf27f4c30fc9a9dc8612c2c627f44dbd5731ca838ebbb3c6c9.json"),
        ]
        for (did, name) in names {
            #expect(files.snapshot(did: did).lastPathComponent.utf8.elementsEqual(name.utf8), "\(did.prefix(40)): \(files.snapshot(did: did).lastPathComponent)")
        }
        #expect(files.snapshot(did: Self.longDIDs[0]).lastPathComponent.utf8.count == 255)
    }

    /// No two DIDs name one file, even on a volume that ignores case
    /// (macOS's and the Simulator's): their names differ once case is
    /// folded.
    @Test func twoAccountsNeverShareASnapshot() {
        let files = StoreFiles(root: URL(fileURLWithPath: "/tmp/trackerkit-tests/TrackerStore", isDirectory: true))
        let folded = Self.dids.map { did in
            files.snapshot(did: did).path.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }
        }
        #expect(Set(Self.dids.map { Array($0.utf8) }).count == Self.dids.count)
        #expect(Set(folded).count == Self.dids.count)
    }

    /// Every DID's snapshot, written to one real folder, is its own file and
    /// reads back as written: a did:web host too long for a file name, and,
    /// on a volume that ignores case, two DIDs that differ only in case.
    @Test func everyAccountsSnapshotIsWrittenAndReadBack() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("trackerkit-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = StoreFiles(root: root)
        try FileManager.default.createDirectory(at: files.snapshotsDirectory, withIntermediateDirectories: true)
        for (index, did) in Self.dids.enumerated() {
            try Data("{\"n\":\(index)}".utf8).write(to: files.snapshot(did: did), options: .atomic)
        }
        for (index, did) in Self.dids.enumerated() {
            #expect(try Data(contentsOf: files.snapshot(did: did)) == Data("{\"n\":\(index)}".utf8), "\(did.prefix(40))")
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: files.snapshotsDirectory.path).count == Self.dids.count)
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
        #expect(try FileManager.default.contentsOfDirectory(atPath: files.snapshotsDirectory.path) == ["did%3Aweb%3Aexample.com%253%418080.json"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: files.outboxDirectory.path) == ["outbox.jsonl"])
        #expect(try Data(contentsOf: snapshot) == Data("{}".utf8))
    }
}
