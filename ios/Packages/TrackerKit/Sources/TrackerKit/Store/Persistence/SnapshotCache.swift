import Foundation
import Synchronization

// The store's cold-paint snapshots, one file for each account (02 §3.6): the
// web's `localStorage['tracker-cache-v2-<did>']`, read by `readCache` and
// written by `persist()` (trackerStore.js).
//
// The JS writes the snapshot whole after every change, at once. Here a
// write is queued and written off the main actor a moment later
// (`SnapshotWriter`), the latest snapshot of a burst once; `flushNow()` is
// the synchronous write for when the app goes to the background. The outbox,
// not the snapshot, is what keeps a change: a write lost to a crash only
// costs a stale cold paint, which the next load puts right.

/// Each account's snapshot, at `StoreFiles.snapshot(did:)`.
///
/// Every write is stamped with a number that only grows, and the file of an
/// account only ever takes a stamp higher than the one it holds. So a write
/// that was queued, or was being written, when a newer one went to disk
/// (by `flushNow()`) or when the account was forgotten never lands over it.
///
/// Safe to use from any thread. The store calls it from the main actor.
public final class SnapshotCache: Sendable {
    /// Where the files are.
    public let files: StoreFiles

    /// The JS writes at every change; this writes at most once in this
    /// long, the latest snapshot of the moment.
    public static let writeInterval: Duration = .milliseconds(250)

    private let interval: Duration
    private let log: LogSink
    private let writer = SnapshotWriter()
    /// What is waiting to be written, and the stamps.
    private let queue = Mutex(Queue())
    /// What is on disk. Held while a file is written or removed, so two
    /// writes of one account never cross.
    private let disk = Mutex(Disk())
    /// The file a write goes to before it is renamed over the snapshot. One
    /// name does, since a cache's writes take turns and one cache owns a
    /// folder (the app's container holds one). Short, so that it fits beside
    /// a snapshot name of 255 bytes, and with no `.json` to be taken for one.
    private static let scratchName = ".writing.tmp"

    public convenience init(files: StoreFiles, log: LogSink = .silent) {
        self.init(files: files, log: log, interval: Self.writeInterval)
    }

    /// A test hands in a shorter wait.
    init(files: StoreFiles, log: LogSink, interval: Duration) {
        self.files = files
        self.log = log
        self.interval = interval
    }

    // MARK: - The calls

    /// `readCache(did)`: the account's snapshot, or nil when there is none
    /// or its file is not JSON. A snapshot waiting to be written is the one
    /// read, as localStorage gives back what was last set.
    ///
    /// A snapshot that does not paint (`paints` is false) is still given:
    /// whether to paint is the store's decision.
    public func read(did: String) -> StoreSnapshot? {
        if let waiting = queue.withLock({ $0.waiting[did]?.snapshot }) {
            // Through the reader, so that what is read is what a file holding
            // it would give.
            return StoreSnapshot(json: .object(waiting.json), did: did)
        }
        guard let data = try? Data(contentsOf: files.snapshot(did: did)) else { return nil }
        do {
            return try StoreSnapshot(json: TrackerJSON.decode(data), did: did)
        } catch {
            // The JS's `JSON.parse` throws and readCache gives null: the store
            // starts empty and loads.
            log(.warning, "The snapshot of \(did) is not JSON: \(error)")
            return nil
        }
    }

    /// `persist()`: writes the account's snapshot soon, off the main actor.
    /// A snapshot written again before then replaces this one, so a burst
    /// of changes is one write, at most one every `writeInterval`.
    public func write(_ snapshot: StoreSnapshot, did: String) {
        let start = queue.withLock { queue in
            queue.stamp += 1
            queue.waiting[did] = Waiting(stamp: queue.stamp, snapshot: snapshot)
            guard !queue.scheduled else { return false }
            queue.scheduled = true
            return true
        }
        guard start else { return }
        let writer = writer
        let interval = interval
        Task {
            await writer.write(after: interval, self)
        }
    }

    /// Writes every snapshot that is waiting, now, on the caller's thread:
    /// the store's `persistNow()`, when the app goes to the background and
    /// may not run again.
    public func flushNow() {
        writeWaiting()
    }

    /// `resetTrackers({ forgetSnapshot: true })`'s
    /// `localStorage.removeItem`: removes the account's snapshot, and drops
    /// one waiting to be written, so no write queued before can bring it
    /// back. A write after this one is written as usual.
    public func forget(did: String) {
        let stamp = queue.withLock { queue in
            queue.stamp += 1
            queue.waiting[did] = nil
            return queue.stamp
        }
        disk.withLock { disk in
            disk.written[did] = max(stamp, disk.written[did] ?? 0)
            do {
                try FileManager.default.removeItem(at: files.snapshot(did: did))
            } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
                // Nothing to forget.
            } catch {
                log(.error, "The snapshot of \(did) could not be removed: \(error)")
            }
        }
    }

    /// How many snapshot files have been written, for the tests.
    var filesWritten: Int {
        disk.withLock { $0.count }
    }

    // MARK: - Writing

    /// Writes what is waiting. The writer calls it once its wait is over;
    /// `flushNow()` calls it at once.
    func writeWaiting() {
        write(takeWaiting())
    }

    /// What is waiting, each account's latest snapshot with its stamp. The
    /// next `write` schedules the writer again from this moment, and each
    /// snapshot stays where `read` finds it until `write(_:)` has put it
    /// on disk.
    func takeWaiting() -> [(did: String, waiting: Waiting)] {
        queue.withLock { queue in
            queue.scheduled = false
            return queue.waiting.map { (did: $0.key, waiting: $0.value) }
        }
    }

    /// Writes each snapshot taken, unless its account's file already has a
    /// later one, and then stops holding it for `read`, unless a later one
    /// has been written meanwhile.
    func write(_ batch: [(did: String, waiting: Waiting)]) {
        for (did, waiting) in batch {
            store(waiting, did: did)
            queue.withLock { queue in
                if let held = queue.waiting[did], held.stamp <= waiting.stamp { queue.waiting[did] = nil }
            }
        }
    }

    /// Writes one snapshot, unless the account's file already has a later
    /// one. A write that fails leaves the file as it was, as a
    /// `localStorage.setItem` that throws does (the JS ignores it); the
    /// next write tries again, the folder included.
    private func store(_ waiting: Waiting, did: String) {
        // TrackerJSON.encode does not throw (its declared shape does).
        guard let data = try? TrackerJSON.encode(.object(waiting.snapshot.json)) else { return }
        disk.withLock { disk in
            guard waiting.stamp > disk.written[did] ?? 0 else { return }
            do {
                try replace(files.snapshot(did: did), with: data, folderMade: &disk.folderMade)
                disk.written[did] = waiting.stamp
                disk.count += 1
            } catch {
                disk.folderMade = false
                log(.warning, "The snapshot of \(did) could not be written: \(error)")
            }
        }
    }

    /// Writes the scratch file beside the snapshot and renames it over the
    /// snapshot, which replaces the file whole or not at all.
    private func replace(_ url: URL, with data: Data, folderMade: inout Bool) throws {
        let folder = files.snapshotsDirectory
        if !folderMade {
            try Self.makeFolder(folder)
            folderMade = true
        }
        let scratch = folder.appendingPathComponent(Self.scratchName, isDirectory: false)
        try data.write(to: scratch)
        guard rename(scratch.path, url.path) == 0 else {
            let code = errno
            try? FileManager.default.removeItem(at: scratch)
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path, "errno": Int(code)])
        }
    }

    /// Makes `snapshots/` when it is not there, kept out of backups on Apple
    /// platforms (00 C-18). A snapshot takes the container's default file
    /// protection, as the outbox does.
    private static func makeFolder(_ folder: URL) throws {
        guard !FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A resource value Linux does not have (00 §6.3).
        #if !os(Linux)
        var marked = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try marked.setResourceValues(values)
        #endif
    }

    // MARK: - State

    /// A snapshot waiting to be written, and its stamp.
    struct Waiting: Sendable {
        var stamp: UInt64
        var snapshot: StoreSnapshot
    }

    private struct Queue: Sendable {
        /// The last stamp given, to a write or to a forget.
        var stamp: UInt64 = 0
        /// The latest snapshot of each account not yet on disk.
        var waiting: [String: Waiting] = [:]
        /// Whether the writer has been asked to write and has not yet taken
        /// what is waiting.
        var scheduled = false
    }

    private struct Disk: Sendable {
        /// The stamp of what each account's file holds (or of its removal).
        var written: [String: UInt64] = [:]
        var folderMade = false
        var count = 0
    }
}

/// Where the snapshot's writes run (00 §6.1): off the main actor, after the
/// wait that gathers a burst of changes into one write.
actor SnapshotWriter {
    func write(after interval: Duration, _ cache: SnapshotCache) async {
        // A cancelled wait writes at once, which is never wrong.
        try? await Task.sleep(for: interval)
        cache.writeWaiting()
    }
}
