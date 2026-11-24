import Foundation
import Synchronization
import Testing
@testable import TrackerKit

extension SnapshotTests {
    /// `SnapshotCache`, the file (02 §3.6): `readCache` and `persist()` over
    /// a folder of the test's own, with the writer's wait made short. These
    /// run in real time: each waits, up to a deadline, for the write it
    /// expects, and never counts on a write being late.
    @Suite struct Cache {
        private static let me = "did:plc:me"

        private static func folder() -> StoreFiles {
            StoreFiles(root: FileManager.default.temporaryDirectory.appendingPathComponent("trackerkit-tests-\(UUID().uuidString)", isDirectory: true))
        }

        private static func remove(_ files: StoreFiles) {
            try? FileManager.default.removeItem(at: files.root)
        }

        private static func snapshot(_ n: Int, known: [String] = []) -> StoreSnapshot {
            let tracker = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.number/3krun", rkey: "3krun", cid: "bafy\(n)",
                                     collection: TrackerCollection.number.nsid, value: ["name": .string("Run \(n)")])
            return StoreSnapshot(trackers: [tracker], entriesByTracker: [tracker.uri: []], folders: [], challenges: [], participations: [],
                                 follows: [], likes: [], blocks: [], dashboards: [], widgets: [], checkinRecords: [], known: known)
        }

        /// The file as written, read back.
        private static func onDisk(_ files: StoreFiles, did: String = me) -> StoreSnapshot? {
            guard let data = try? Data(contentsOf: files.snapshot(did: did)), let value = try? TrackerJSON.decode(data) else { return nil }
            return StoreSnapshot(json: value, did: did)
        }

        /// Waits until `done` holds, polling; false when the deadline passed.
        /// The deadline is long on purpose, as AuthSessionTests' is: the
        /// write runs as a task, and in a whole parallel run on a shared
        /// machine every task can wait two minutes and more for a thread
        /// (unit 3e saw a 124-second stall across 440 tests). A passing wait
        /// returns as soon as `done` holds, so only a real failure waits it
        /// out.
        private static func eventually(_ seconds: Double = 600, _ done: () -> Bool) async -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while !done() {
                if Date() > deadline { return false }
                try? await Task.sleep(for: .milliseconds(5))
            }
            return true
        }

        /// What the cache logged, for the tests that read it.
        private final class Lines: Sendable {
            let held = Mutex<[(LogLevel, String)]>([])
            var sink: LogSink {
                LogSink { level, line in self.held.withLock { $0.append((level, line)) } }
            }
            var all: [(LogLevel, String)] {
                held.withLock { $0 }
            }
        }

        @Test func thereIsNoSnapshotUntilOneIsWritten() {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files)
            #expect(cache.read(did: Self.me) == nil)
            #expect(cache.files == files)
            #expect(!FileManager.default.fileExists(atPath: files.snapshotsDirectory.path))
        }

        /// A write is read back at once, as localStorage gives back what was
        /// set; a moment later it is on disk, at `StoreFiles.snapshot(did:)`,
        /// as `json` with `TrackerJSON`, and a new cache over the folder (the
        /// next launch) reads it.
        @Test func aWriteIsReadAtOnceAndOnDiskSoon() async throws {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files, log: .silent, interval: .milliseconds(20))
            let snapshot = Self.snapshot(1, known: ["preferences"])
            cache.write(snapshot, did: Self.me)
            #expect(cache.read(did: Self.me) == snapshot)
            #expect(await Self.eventually { cache.filesWritten == 1 })
            let data = try Data(contentsOf: files.snapshot(did: Self.me))
            #expect(data == (try TrackerJSON.encode(.object(snapshot.json))))
            #expect(Self.onDisk(files) == snapshot)
            #expect(SnapshotCache(files: files).read(did: Self.me) == snapshot)
            // Nothing but the snapshot is left in the folder.
            #expect(try FileManager.default.contentsOfDirectory(atPath: files.snapshotsDirectory.path) == [files.snapshot(did: Self.me).lastPathComponent])
        }

        /// What is read is what the reader makes of it, whether it is still
        /// waiting or on disk: a `known` name that is no slice is gone either way.
        @Test func aWaitingSnapshotIsReadAsTheFileWouldBe() async {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files, log: .silent, interval: .seconds(60))
            cache.write(Self.snapshot(1, known: ["bogus", "profile"]), did: Self.me)
            #expect(cache.read(did: Self.me) == Self.snapshot(1, known: ["profile"]))
            cache.flushNow()
            #expect(cache.read(did: Self.me) == Self.snapshot(1, known: ["profile"]))
        }

        /// A burst of writes is one write, of the last; the next burst is
        /// another.
        @Test func aBurstOfWritesIsOneWrite() async {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files, log: .silent, interval: .milliseconds(400))
            for n in 1...30 { cache.write(Self.snapshot(n), did: Self.me) }
            #expect(await Self.eventually { cache.filesWritten > 0 })
            #expect(cache.filesWritten == 1)
            #expect(Self.onDisk(files) == Self.snapshot(30))
            for n in 31...40 { cache.write(Self.snapshot(n), did: Self.me) }
            #expect(await Self.eventually { cache.filesWritten > 1 })
            #expect(cache.filesWritten == 2)
            #expect(Self.onDisk(files) == Self.snapshot(40))
        }

        @Test func theDefaultWaitIsAQuarterOfASecond() {
            #expect(SnapshotCache.writeInterval == .milliseconds(250))
        }

        /// `persistNow()`: written before the call returns, and the writer,
        /// when it wakes, writes nothing older over it.
        @Test func flushNowWritesAtOnce() async {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files, log: .silent, interval: .milliseconds(30))
            cache.write(Self.snapshot(1), did: Self.me)
            cache.write(Self.snapshot(2), did: Self.me)
            cache.flushNow()
            #expect(cache.filesWritten == 1)
            #expect(Self.onDisk(files) == Self.snapshot(2))
            // Nothing waits any more, so the writer has nothing to write.
            try? await Task.sleep(for: .milliseconds(200))
            #expect(cache.filesWritten == 1)
            #expect(Self.onDisk(files) == Self.snapshot(2))
            // Flushing with nothing waiting writes nothing.
            cache.flushNow()
            #expect(cache.filesWritten == 1)
        }

        /// A write the writer took before a newer one went to disk is not
        /// written over it, nor over a forget: a file only takes a later
        /// stamp than the one it holds.
        @Test func anOlderWriteNeverLandsOverANewerOne() {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files, log: .silent, interval: .seconds(60))
            cache.write(Self.snapshot(1), did: Self.me)
            // What the writer takes when its wait is over, before it writes.
            let stale = cache.takeWaiting()
            #expect(stale.map(\.waiting.snapshot) == [Self.snapshot(1)])
            cache.write(Self.snapshot(2), did: Self.me)
            cache.flushNow()
            #expect(Self.onDisk(files) == Self.snapshot(2))
            cache.write(stale)
            #expect(Self.onDisk(files) == Self.snapshot(2) && cache.filesWritten == 1)
            #expect(cache.read(did: Self.me) == Self.snapshot(2))
            // Taken, then the account forgotten: the file stays gone.
            cache.write(Self.snapshot(3), did: Self.me)
            let taken = cache.takeWaiting()
            cache.forget(did: Self.me)
            cache.write(taken)
            #expect(Self.onDisk(files) == nil && cache.read(did: Self.me) == nil && cache.filesWritten == 1)
            // A write taken while a newer one waits leaves the newer one waiting.
            cache.write(Self.snapshot(4), did: Self.me)
            let first = cache.takeWaiting()
            cache.write(Self.snapshot(5), did: Self.me)
            cache.write(first)
            #expect(Self.onDisk(files) == Self.snapshot(4))
            #expect(cache.read(did: Self.me) == Self.snapshot(5))
            cache.flushNow()
            #expect(Self.onDisk(files) == Self.snapshot(5) && cache.filesWritten == 3)
        }

        /// Sign-out's `forgetSnapshot`: the file goes, a write still waiting
        /// is dropped and never brings it back, and a later write is written.
        @Test func forgettingAnAccountRemovesItsSnapshotForGood() async {
            let files = Self.folder()
            defer { Self.remove(files) }
            let lines = Lines()
            let cache = SnapshotCache(files: files, log: lines.sink, interval: .milliseconds(30))
            cache.write(Self.snapshot(1), did: Self.me)
            cache.flushNow()
            #expect(Self.onDisk(files) == Self.snapshot(1))
            cache.write(Self.snapshot(2), did: Self.me)
            cache.forget(did: Self.me)
            #expect(cache.read(did: Self.me) == nil)
            #expect(!FileManager.default.fileExists(atPath: files.snapshot(did: Self.me).path))
            try? await Task.sleep(for: .milliseconds(200))
            cache.flushNow()
            #expect(cache.read(did: Self.me) == nil && cache.filesWritten == 1)
            // Forgetting an account with no snapshot is nothing to say.
            cache.forget(did: "did:plc:never")
            #expect(lines.all.isEmpty)
            // Signed in again: written as before.
            cache.write(Self.snapshot(3), did: Self.me)
            #expect(await Self.eventually { cache.filesWritten == 2 })
            #expect(Self.onDisk(files) == Self.snapshot(3))
        }

        /// Each account has its own file, written in the same pass.
        @Test func eachAccountHasItsOwnFile() async {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files, log: .silent, interval: .milliseconds(20))
            // The longest name that is still the DID escaped: 255 bytes with `.json`,
            // so the write's scratch name must be short to sit beside it.
            let long = "did:web:" + String(repeating: "a", count: 238)
            #expect(files.snapshot(did: long).lastPathComponent.utf8.count == 255)
            let longer = long + "a"
            #expect(files.snapshot(did: longer).lastPathComponent.hasPrefix("sha256="))
            let dids = [Self.me, "did:plc:other", "did:web:A.example", "did:web:a.example", long, longer]
            for (n, did) in dids.enumerated() { cache.write(Self.snapshot(n), did: did) }
            #expect(await Self.eventually { cache.filesWritten == dids.count })
            for (n, did) in dids.enumerated() {
                #expect(Self.onDisk(files, did: did) == Self.snapshot(n), "\(did)")
                #expect(SnapshotCache(files: files).read(did: did) == Self.snapshot(n), "\(did)")
            }
            cache.forget(did: "did:plc:other")
            #expect(cache.read(did: "did:plc:other") == nil && cache.read(did: Self.me) == Self.snapshot(0))
        }

        /// A file that is not JSON is no snapshot (readCache's catch), and
        /// the cache says so; a JSON value that is no object is a snapshot
        /// with nothing in it, which does not paint.
        @Test func aFileThatIsNotJSONIsNoSnapshot() throws {
            let files = Self.folder()
            defer { Self.remove(files) }
            let lines = Lines()
            let cache = SnapshotCache(files: files, log: lines.sink)
            try FileManager.default.createDirectory(at: files.snapshotsDirectory, withIntermediateDirectories: true)
            try Data(#"{"trackers": ["#.utf8).write(to: files.snapshot(did: Self.me))
            #expect(cache.read(did: Self.me) == nil)
            #expect(lines.all.map(\.0) == [.warning])
            try Data("5".utf8).write(to: files.snapshot(did: Self.me))
            #expect(cache.read(did: Self.me) == StoreSnapshot())
            try Data(#"{"trackers":[],"known":["checkins"]}"#.utf8).write(to: files.snapshot(did: Self.me))
            #expect(cache.read(did: Self.me)?.knownSlices == [.checkins])
        }

        /// A write that cannot be made (here the folder cannot be, a file
        /// stands where it would go) leaves things as they were, as a
        /// `setItem` that throws does, and is logged; the next one tries again.
        @Test func aWriteThatFailsIsLoggedAndLeavesTheFileAsItWas() throws {
            let files = Self.folder()
            defer { Self.remove(files) }
            try FileManager.default.createDirectory(at: files.root, withIntermediateDirectories: true)
            try Data("in the way".utf8).write(to: files.snapshotsDirectory)
            let lines = Lines()
            let cache = SnapshotCache(files: files, log: lines.sink, interval: .seconds(60))
            cache.write(Self.snapshot(1), did: Self.me)
            cache.flushNow()
            #expect(cache.filesWritten == 0)
            #expect(lines.all.map(\.0) == [.warning])
            #expect(cache.read(did: Self.me) == nil)
            // Out of the way: the next write lands.
            try FileManager.default.removeItem(at: files.snapshotsDirectory)
            cache.write(Self.snapshot(2), did: Self.me)
            cache.flushNow()
            #expect(cache.filesWritten == 1 && Self.onDisk(files) == Self.snapshot(2))
        }

        /// 00 §3.9: two DIDs that are one Swift `String` but differ by code
        /// unit (an "é" and an "e" with a combining accent) have two files,
        /// so they are two accounts, waiting and on disk; one never reads
        /// or writes over the other's snapshot.
        @Test func twoSpellingsOfOneTextAreTwoAccounts() {
            let files = Self.folder()
            defer { Self.remove(files) }
            let a = "did:web:caf\u{E9}.example"
            let b = "did:web:cafe\u{301}.example"
            #expect(a == b && files.snapshot(did: a) != files.snapshot(did: b))
            let cache = SnapshotCache(files: files, log: .silent, interval: .seconds(60))
            cache.write(Self.snapshot(1), did: a)
            #expect(cache.read(did: b) == nil)
            cache.write(Self.snapshot(2), did: b)
            #expect(cache.read(did: a) == Self.snapshot(1) && cache.read(did: b) == Self.snapshot(2))
            cache.flushNow()
            #expect(cache.filesWritten == 2)
            #expect(Self.onDisk(files, did: a) == Self.snapshot(1) && Self.onDisk(files, did: b) == Self.snapshot(2))
            #expect((try? FileManager.default.contentsOfDirectory(atPath: files.snapshotsDirectory.path).count) == 2)
            #expect(SnapshotCache(files: files).read(did: a) == Self.snapshot(1))
            cache.forget(did: b)
            #expect(cache.read(did: b) == nil && Self.onDisk(files, did: b) == nil)
            #expect(cache.read(did: a) == Self.snapshot(1) && Self.onDisk(files, did: a) == Self.snapshot(1))
            // A stamp given to one is not the other's: a's next write lands.
            cache.write(Self.snapshot(3), did: a)
            cache.flushNow()
            #expect(Self.onDisk(files, did: a) == Self.snapshot(3) && cache.filesWritten == 3)
        }

        /// 00 C-18: `snapshots/` is kept out of backups. The first write of
        /// a launch marks it whoever made it (here a launch before), later
        /// writes do not ask again, and the next launch does.
        @Test func aFolderMadeBeforeIsMarkedOnTheFirstWriteOfEachLaunch() throws {
            let files = Self.folder()
            defer { Self.remove(files) }
            try FileManager.default.createDirectory(at: files.snapshotsDirectory, withIntermediateDirectories: true)
            let marks = BackupMarks()
            let cache = SnapshotCache(files: files, log: .silent, interval: .seconds(60), exclude: marks.exclude)
            #expect(cache.read(did: Self.me) == nil && marks.tried.isEmpty)
            cache.write(Self.snapshot(1), did: Self.me)
            cache.flushNow()
            #expect(marks.set == [files.snapshotsDirectory])
            cache.write(Self.snapshot(2), did: Self.me)
            cache.flushNow()
            #expect(marks.tried == [files.snapshotsDirectory] && cache.filesWritten == 2)
            let next = SnapshotCache(files: files, log: .silent, interval: .seconds(60), exclude: marks.exclude)
            next.write(Self.snapshot(3), did: Self.me)
            next.flushNow()
            #expect(marks.set == [files.snapshotsDirectory, files.snapshotsDirectory])
        }

        /// A mark that fails does not cost the write, and nothing is logged;
        /// the next launch marks the folder again.
        @Test func aMarkThatFailsDoesNotFailTheWriteAndIsTriedAgainNextLaunch() {
            let files = Self.folder()
            defer { Self.remove(files) }
            let marks = BackupMarks(failing: true)
            let lines = Lines()
            let cache = SnapshotCache(files: files, log: lines.sink, interval: .seconds(60), exclude: marks.exclude)
            cache.write(Self.snapshot(1), did: Self.me)
            cache.flushNow()
            #expect(cache.filesWritten == 1 && Self.onDisk(files) == Self.snapshot(1))
            #expect(lines.all.isEmpty)
            cache.write(Self.snapshot(2), did: Self.me)
            cache.flushNow()
            #expect(marks.tried == [files.snapshotsDirectory] && marks.set.isEmpty)
            marks.failing = false
            let next = SnapshotCache(files: files, log: lines.sink, interval: .seconds(60), exclude: marks.exclude)
            #expect(next.read(did: Self.me) == Self.snapshot(2))
            next.write(Self.snapshot(3), did: Self.me)
            next.flushNow()
            #expect(marks.set == [files.snapshotsDirectory] && Self.onDisk(files) == Self.snapshot(3))
        }

        /// The cache is used from the main actor, and its writer runs off it.
        @Test @MainActor func writesFromTheMainActorLandOffIt() async {
            let files = Self.folder()
            defer { Self.remove(files) }
            let cache = SnapshotCache(files: files, log: .silent, interval: .milliseconds(10))
            for n in 1...5 {
                cache.write(Self.snapshot(n), did: Self.me)
                #expect(await Self.eventually { Self.onDisk(files) == Self.snapshot(n) })
            }
        }
    }
}
