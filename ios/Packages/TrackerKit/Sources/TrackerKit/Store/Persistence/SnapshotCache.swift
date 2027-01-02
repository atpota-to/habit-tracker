// The snapshot files, one per account (docs/ios/port/02-store.md §3.6;
// `src/state/trackerStore.js#persist`, `#readCache`, `#deviceClockOf`): the
// web writes its whole state after every change; here the last state goes to
// the file at most once every 250 ms, encoded and written off the main actor,
// and at once when the app leaves the foreground or the account changes. A
// launch and a change of account read the file ahead of asking for it
// (`readAhead`), off the main actor too: years of entries take a while.
//
// A load that brought nothing new writes nothing (`saveLoaded`): every launch
// and every return to the front ends in one, and the file is megabytes for an
// account of a few years.
//
// A write lost costs a stale first paint, which the next load puts right: what
// must not be lost is the outbox's. One that fails leaves the file it would
// have replaced.

import Foundation
import Synchronization

@MainActor public final class SnapshotCache {
    /// The most a change waits before its write.
    static let interval: Duration = .milliseconds(250)

    private let files: StoreFiles
    private let timers: any StoreTimers
    private let log: LogSink
    private let writer = SnapshotWriter()
    /// The state waiting for its write, and whose.
    private var pending: (did: String, snapshot: StoreSnapshot)?
    /// The last write handed to the writer for each account, until it is done.
    private var inHand: [String: Write] = [:]
    /// What the file of the account last read or written says: nil where that
    /// isn't known, a write that failed among them.
    private var inFile: (did: String, snapshot: StoreSnapshot)?
    private var timer: StoreTimer?
    /// An account's snapshot read before it was asked for: on its way, then here.
    private var reading: (did: String, id: Int, read: Task<StoreSnapshot?, Never>)?
    private var ahead: (did: String, snapshot: StoreSnapshot?)?
    private var lastReading = 0
    /// One more for each write or delete, so the file ends as the last one
    /// asked for, whichever thread gets there last.
    private var version = 0

    public convenience init(files: StoreFiles, log: LogSink = .silent) {
        self.init(files: files, timers: SystemStoreTimers(), log: log)
    }

    init(files: StoreFiles, timers: any StoreTimers, log: LogSink = .silent) {
        self.files = files
        self.timers = timers
        self.log = log
    }

    private struct Write: Sendable {
        let did: String
        let snapshot: StoreSnapshot
        let url: URL
        let version: Int
    }

    // MARK: Reading

    /// `readCache`: the account's snapshot; nil when there is none, or none
    /// that paints.
    public func snapshot(did: String) -> StoreSnapshot? {
        let read: StoreSnapshot?
        if let ahead, ahead.did == did {
            self.ahead = nil
            read = ahead.snapshot
        } else {
            // One still being read ahead has nobody left to be ready for.
            isStale(did)
            read = json(did: did).flatMap { Self.painting($0, did: did) }
        }
        inFile = read.map { (did, $0) }
        return read
    }

    /// Reads and decodes the account's snapshot off the main actor, for the
    /// `snapshot(did:)` that follows to have at once. Callers at once share
    /// one read. A write or a delete meanwhile leaves the file to be read when
    /// it is asked for.
    public func readAhead(did: String) async {
        guard !did.isEmpty, ahead?.did != did, pending?.did != did, inHand[did] == nil else { return }
        let id: Int, read: Task<StoreSnapshot?, Never>
        if let reading, reading.did == did {
            (id, read) = (reading.id, reading.read)
        } else {
            lastReading += 1
            let url = files.snapshot(did: did)
            id = lastReading
            read = Task { await Self.read(url, did: did) }
            reading = (did, id, read)
            ahead = nil
        }
        let snapshot = await read.value
        guard reading?.id == id else { return }
        reading = nil
        ahead = (did, snapshot)
    }

    /// The same, and what it holds: nil when nothing of the account's would
    /// paint. It stays ready for `snapshot(did:)`.
    func copyAhead(did: String) async -> StoreSnapshot? {
        await readAhead(did: did)
        return ahead?.did == did ? ahead?.snapshot : nil
    }

    /// Lets go of what was read ahead for nobody: the session was over.
    public func forgetReadAhead() {
        reading = nil
        ahead = nil
    }

    @concurrent private static func read(_ url: URL, did: String) async -> StoreSnapshot? {
        object(at: url).flatMap { painting($0, did: did) }
    }

    nonisolated private static func object(at url: URL) -> JSONObject? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? TrackerJSON.decodeKept(data))?.objectValue
    }

    nonisolated private static func painting(_ json: JSONObject, did: String) -> StoreSnapshot? {
        let snapshot = StoreSnapshot(json: json, did: did)
        return snapshot.paints ? snapshot : nil
    }

    /// The file is about to say something else.
    private func isStale(_ did: String) {
        if reading?.did == did { reading = nil }
        if ahead?.did == did { ahead = nil }
    }

    /// The file as plain JSON, for the one field asked of another account's:
    /// nil when it is missing, unreadable or not an object. It says the last
    /// state saved, as the web's does: one still on its way is written first.
    public func json(did: String) -> JSONObject? {
        if pending?.did == did || inHand[did] != nil { persistNow() }
        return Self.object(at: files.snapshot(did: did))
    }

    // MARK: Writing

    /// `persist`: the state changed. Written within `interval`, with whatever
    /// it has become by then.
    public func save(_ snapshot: StoreSnapshot, did: String) {
        if let pending, pending.did != did { persistNow() }
        isStale(did)
        pending = (did, snapshot)
        guard timer == nil else { return }
        timer = timers.after(Self.interval) { [weak self] in self?.writePending() }
    }

    /// The state after a load, which mostly found what was here: saved unless
    /// the file says all of it already. With a write waiting or on its way it
    /// isn't known what the file will say, so this one is asked for too.
    public func saveLoaded(_ snapshot: StoreSnapshot, did: String) {
        if pending == nil, inHand.isEmpty, let inFile, inFile.did == did, snapshot.isSaved(as: inFile.snapshot),
           FileManager.default.fileExists(atPath: files.snapshot(did: did).path) { return }
        save(snapshot, did: did)
    }

    /// Writes the state waiting, if any, before it returns, and one the writer
    /// was handed and hasn't written yet: leaving the foreground, where the
    /// app may be stopped before the writer's turn comes, and before the
    /// account changes.
    public func persistNow() {
        let last = takePending()
        let late = inHand.values.sorted { $0.version < $1.version }
        inHand = [:]
        for write in late + [last].compactMap(\.self) {
            wrote(write, writer.writeNow(write.snapshot, to: write.url, version: write.version))
        }
    }

    /// Whether anything of the account is kept, or on its way to be.
    func holds(_ did: String) -> Bool {
        pending?.did == did || inHand[did] != nil || FileManager.default.fileExists(atPath: files.snapshot(did: did).path)
    }

    /// Deletes the account's file, after any write on its way.
    public func remove(did: String) {
        if pending?.did == did { _ = takePending() }
        isStale(did)
        inHand[did] = nil
        if inFile?.did == did { inFile = nil }
        version += 1
        if let error = writer.remove(files.snapshot(did: did), version: version) {
            log(.error, "The snapshot wasn't deleted: \(error)")
        }
        keepWeek(nil, did: did)
    }

    // MARK: The last week

    /// What the on-device model wrote of the account's last week, beside its
    /// snapshot and out of backups as that is: it may say what is in a private
    /// space, or came from Apple Health.
    func week(did: String) -> KeptReflection? {
        (try? Data(contentsOf: files.week(did: did))).flatMap { try? JSONDecoder().decode(KeptReflection.self, from: $0) }
    }

    func keepWeek(_ kept: KeptReflection?, did: String) {
        let url = files.week(did: did)
        do {
            if let kept {
                try StoreFiles.replace(url, with: JSONEncoder().encode(kept))
            } else if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        } catch {
            log(.warning, "The week wasn't kept: \(error)")
        }
    }

    private func writePending() {
        guard let write = takePending() else { return }
        inHand[write.did] = write
        Task {
            let error = await writer.write(write.snapshot, to: write.url, version: write.version)
            // One taken over by a later write or a delete says nothing of the file.
            guard inHand[write.did]?.version == write.version else { return report(error) }
            inHand[write.did] = nil
            wrote(write, error)
        }
    }

    /// The state waiting, as a write that takes the place of any before it.
    private func takePending() -> Write? {
        timer?.cancel()
        timer = nil
        guard let taken = pending else { return nil }
        pending = nil
        inHand[taken.did] = nil
        version += 1
        return Write(did: taken.did, snapshot: taken.snapshot, url: files.snapshot(did: taken.did), version: version)
    }

    private func wrote(_ write: Write, _ error: (any Error)?) {
        inFile = error == nil ? (write.did, write.snapshot) : nil
        report(error)
    }

    private func report(_ error: (any Error)?) {
        if let error { log(.warning, "The snapshot wasn't written: \(error)") }
    }
}

/// Encodes and writes snapshots, one at a time, off the main actor.
actor SnapshotWriter {
    /// By file, the version it holds or was deleted at. Held through a write,
    /// so a write from the main actor waits for one in hand and then wins.
    private let versions = Mutex<[URL: Int]>([:])

    /// → why it failed, nil when it is written or a later one already is.
    func write(_ snapshot: StoreSnapshot, to url: URL, version: Int) -> (any Error)? {
        writeNow(snapshot, to: url, version: version)
    }

    nonisolated func writeNow(_ snapshot: StoreSnapshot, to url: URL, version: Int) -> (any Error)? {
        do {
            try versions.withLock { versions in
                guard versions[url, default: 0] < version else { return }
                try StoreFiles.replace(url, with: TrackerJSON.encode(.object(snapshot.json)))
                versions[url] = version
            }
            return nil
        } catch {
            return error
        }
    }

    /// → why the file is still there, nil when it is gone.
    nonisolated func remove(_ url: URL, version: Int) -> (any Error)? {
        versions.withLock { versions in
            versions[url] = version
            do {
                try FileManager.default.removeItem(at: url)
                return nil
            } catch {
                return FileManager.default.fileExists(atPath: url.path) ? error : nil
            }
        }
    }
}
