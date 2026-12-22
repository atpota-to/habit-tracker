// The snapshot files, one per account (docs/ios/port/02-store.md §3.6;
// `src/state/trackerStore.js#persist`, `#readCache`, `#deviceClockOf`): the
// web writes its whole state after every change; here the last state goes to
// the file at most once every 250 ms, encoded and written off the main actor,
// and at once when the app leaves the foreground or the account changes.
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
    private var timer: StoreTimer?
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

    // MARK: Reading

    /// `readCache`: the account's snapshot; nil when there is none, or none
    /// that paints.
    public func snapshot(did: String) -> StoreSnapshot? {
        guard let json = json(did: did) else { return nil }
        let snapshot = StoreSnapshot(json: json, did: did)
        return snapshot.paints ? snapshot : nil
    }

    /// The file as plain JSON, for the one field asked of another account's:
    /// nil when it is missing, unreadable or not an object.
    public func json(did: String) -> JSONObject? {
        guard let data = try? Data(contentsOf: files.snapshot(did: did)) else { return nil }
        return (try? TrackerJSON.decode(data))?.objectValue
    }

    // MARK: Writing

    /// `persist`: the state changed. Written within `interval`, with whatever
    /// it has become by then.
    public func save(_ snapshot: StoreSnapshot, did: String) {
        if let pending, pending.did != did { persistNow() }
        pending = (did, snapshot)
        guard timer == nil else { return }
        timer = timers.after(Self.interval) { [weak self] in self?.writePending() }
    }

    /// Writes the state waiting, if any, before it returns: leaving the
    /// foreground, and before the account changes.
    public func persistNow() {
        guard let write = takePending() else { return }
        report(writer.writeNow(write.snapshot, to: write.url, version: write.version))
    }

    /// Deletes the account's file, after any write on its way.
    public func remove(did: String) {
        if pending?.did == did { _ = takePending() }
        version += 1
        writer.remove(files.snapshot(did: did), version: version)
    }

    private func writePending() {
        guard let write = takePending() else { return }
        Task { [writer, log] in
            Self.report(await writer.write(write.snapshot, to: write.url, version: write.version), log)
        }
    }

    private func takePending() -> (snapshot: StoreSnapshot, url: URL, version: Int)? {
        timer?.cancel()
        timer = nil
        guard let taken = pending else { return nil }
        pending = nil
        version += 1
        return (taken.snapshot, files.snapshot(did: taken.did), version)
    }

    private func report(_ error: (any Error)?) {
        Self.report(error, log)
    }

    private nonisolated static func report(_ error: (any Error)?, _ log: LogSink) {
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
            let data = try TrackerJSON.encoder.encode(snapshot)
            try versions.withLock { versions in
                guard versions[url, default: 0] < version else { return }
                try StoreFiles.replace(url, with: data)
                versions[url] = version
            }
            return nil
        } catch {
            return error
        }
    }

    nonisolated func remove(_ url: URL, version: Int) {
        versions.withLock { versions in
            try? FileManager.default.removeItem(at: url)
            versions[url] = version
        }
    }
}
