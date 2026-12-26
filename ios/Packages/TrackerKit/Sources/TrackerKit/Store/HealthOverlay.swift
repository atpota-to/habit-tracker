// The figures Apple Health shows on this device alone (docs/ios/port/
// 00-conventions.md §3.17, C-81, C-216; 20-healthkit.md §7.3; 25-health-opt-in.md
// §9.1): the entries the sync works out, by tracker. They are never queued,
// never in the account's snapshot and never leave the device; what the person
// agreed to copy is written to the tracker as well.
//
// The file is a cache of what Apple Health can be asked again, kept so that a
// tracker has its figures at launch, before the first query answers, and on a
// phone that is locked. It is never in a backup.

import Foundation
import Observation
import Synchronization

@MainActor @Observable public final class HealthOverlay {
    /// The most a change waits before its write.
    static let interval: Duration = .milliseconds(250)

    /// Worked out entries, each `auto` and under the key a copied one has, in
    /// entry-time order.
    public private(set) var entriesByTracker: [String: [EntryRef]] = [:]
    /// The first whole day Apple Health shares of a tracker's type, by tracker,
    /// where that is limited.
    public private(set) var knownFrom: [String: String] = [:]
    /// The heart rate Apple Health has for a workout tracker's stored rows, by
    /// tracker, then by the row's rkey: its `hr` and `hrMax` cells. Display
    /// only (C-231).
    public private(set) var heartRate: [String: [String: [JSONValue]]] = [:]
    /// Where a workout tracker's routes went when those of its rows here were
    /// read; none for one whose routes are off.
    private(set) var routes: [String: RouteVisibility] = [:]

    /// The workout trackers whose routes are read here, by URI: a route saved
    /// in Apple Health after its workout is news of them.
    public var trackersWithRoutes: Set<String> { Set(routes.keys) }

    /// Ticks with every change, for what is worked out from this.
    @ObservationIgnored private(set) var revision = 0
    @ObservationIgnored private let url: URL?
    @ObservationIgnored private let timers: any StoreTimers
    @ObservationIgnored private let log: LogSink
    @ObservationIgnored private var timer: StoreTimer?
    @ObservationIgnored private let writer = HealthOverlayWriter()
    /// One more for each write.
    @ObservationIgnored private var version = 0

    /// Reads the cache. No `cacheURL` keeps everything in memory.
    public convenience init(cacheURL: URL?) {
        self.init(cacheURL: cacheURL, timers: SystemStoreTimers())
    }

    init(cacheURL: URL?, timers: any StoreTimers, log: LogSink = .silent) {
        url = cacheURL
        self.timers = timers
        self.log = log
        if let cacheURL, let data = try? Data(contentsOf: cacheURL) {
            let file = HealthOverlayFile.read(data)
            entriesByTracker = file.entries
            knownFrom = file.knownFrom
            heartRate = file.heartRate
            routes = file.routes
        }
    }

    /// A tracker's figures, in place of those it had.
    public func replace(trackerURI: String, entries: [EntryRef], knownFrom: String?) {
        change {
            entriesByTracker[trackerURI] = entries.isEmpty ? nil : entries.inEntryOrder()
            self.knownFrom[trackerURI] = knownFrom
        }
    }

    /// All that is kept of a workout tracker, in place of what was.
    func replaceWorkouts(trackerURI: String, _ rows: [EntryRef], heartRate cells: [String: [JSONValue]], knownFrom day: String?,
                         routes: RouteVisibility?) {
        let rows = rows.inEntryOrder()
        guard entriesByTracker[trackerURI] ?? [] != rows || heartRate[trackerURI] ?? [:] != cells || knownFrom[trackerURI] != day
            || self.routes[trackerURI] != routes else { return }
        change {
            entriesByTracker[trackerURI] = rows.isEmpty ? nil : rows
            heartRate[trackerURI] = cells.isEmpty ? nil : cells
            knownFrom[trackerURI] = day
            self.routes[trackerURI] = routes
        }
    }

    /// A tracker no longer reads Apple Health here.
    public func forget(trackerURI: String) {
        forget { JSText.utf8Equal($0, trackerURI) }
    }

    /// Everyone's: only for a device that uses Apple Health no more, never for
    /// an account that leaves.
    public func removeAll() {
        forget { _ in true }
    }

    /// An account's: it signed out here, or was forgotten. A tracker in a
    /// group's space is its author's, whoever the space belongs to.
    public func removeAll(did: String) {
        forget { HealthDeviceState.isOwn($0, did) }
    }

    /// The same for one whose data was deleted; whether the file says so.
    func eraseAll(did: String) -> Bool {
        removeAll(did: did)
        guard let url, let data = try? Data(contentsOf: url) else { return true }
        let file = HealthOverlayFile.read(data)
        let kept = [Array(file.entries.keys), Array(file.knownFrom.keys), Array(file.heartRate.keys), Array(file.routes.keys)].joined()
        return !kept.contains { HealthDeviceState.isOwn($0, did) }
    }

    /// Writes a change still waiting: the app is leaving the screen.
    public func persistNow() {
        guard timer != nil else { return }
        write()
    }

    /// Gone from the file before this returns: it says what the person tracks.
    private func forget(where isGone: (String) -> Bool) {
        let gone = Set(entriesByTracker.keys).union(knownFrom.keys).union(heartRate.keys).union(routes.keys).filter(isGone)
        guard !gone.isEmpty else { return }
        for uri in gone {
            entriesByTracker[uri] = nil
            knownFrom[uri] = nil
            heartRate[uri] = nil
            routes[uri] = nil
        }
        revision += 1
        write()
    }

    private func change(_ make: () -> Void) {
        make()
        revision += 1
        guard url != nil, timer == nil else { return }
        timer = timers.after(Self.interval) { [weak self] in self?.writeSoon() }
    }

    // MARK: The file

    /// Writes what there is now, before it returns.
    private func write() {
        guard let write = nextWrite() else { return }
        report(writer.writeNow(write.contents, to: write.url, version: write.version))
    }

    /// The same, encoded and written off the main actor.
    private func writeSoon() {
        guard let write = nextWrite() else { return }
        Task { report(await writer.write(write.contents, to: write.url, version: write.version)) }
    }

    private func nextWrite() -> (contents: HealthOverlayFile, url: URL, version: Int)? {
        timer?.cancel()
        timer = nil
        guard let url else { return nil }
        version += 1
        return (HealthOverlayFile(entries: entriesByTracker, knownFrom: knownFrom, heartRate: heartRate, routes: routes), url, version)
    }

    private func report(_ failed: Bool) {
        if failed { log(.warning, "health overlay: not written") }
    }
}

/// `health-overlay.json`.
private struct HealthOverlayFile: Sendable {
    static let version = 1

    var entries: [String: [EntryRef]] = [:]
    var knownFrom: [String: String] = [:]
    var heartRate: [String: [String: [JSONValue]]] = [:]
    var routes: [String: RouteVisibility] = [:]

    var isEmpty: Bool { entries.isEmpty && knownFrom.isEmpty && heartRate.isEmpty && routes.isEmpty }

    /// Whatever isn't this file reads as nothing: the next pass fills it in.
    static func read(_ data: Data) -> HealthOverlayFile {
        var file = HealthOverlayFile()
        guard let object = (try? TrackerJSON.decode(data))?.objectValue, object["version"]?.intValue == version else { return file }
        for (uri, list) in object["entries"]?.objectValue ?? [:] {
            let rows = (list.arrayValue ?? []).compactMap { item in
                item.objectValue.flatMap {
                    try? RepoRecord(persisted: $0, defaultCollection: TrackerCollection.entry.nsid, did: nil)
                }
            }
            if !rows.isEmpty { file.entries[uri] = rows.inEntryOrder() }
        }
        file.knownFrom = (object["knownFrom"]?.objectValue ?? [:]).compactMapValues(\.stringValue)
        for (uri, rows) in object["heartRate"]?.objectValue ?? [:] {
            let cells = (rows.objectValue ?? [:]).compactMapValues(\.arrayValue)
            if !cells.isEmpty { file.heartRate[uri] = cells }
        }
        file.routes = (object["routes"]?.objectValue ?? [:]).compactMapValues { $0.stringValue.flatMap(RouteVisibility.init(rawValue:)) }
        return file
    }

    func encoded() throws -> Data {
        try TrackerJSON.encode([
            "version": .int(Self.version),
            "entries": .object(entries.mapValues { .array($0.map(Self.json)) }),
            "knownFrom": .object(knownFrom.mapValues(JSONValue.string)),
            "heartRate": .object(heartRate.mapValues { .object($0.mapValues(JSONValue.array)) }),
            "routes": .object(routes.mapValues { .string($0.rawValue) }),
        ])
    }

    private static func json(_ entry: EntryRef) -> JSONValue {
        var out: JSONObject = ["uri": .string(entry.uri), "rkey": .string(entry.rkey), "value": .object(entry.value)]
        if let space = entry.space { out["space"] = .string(space) }
        return .object(out)
    }
}

/// Writes the file, one write at a time and never an older one over a newer.
private actor HealthOverlayWriter {
    private let last = Mutex(0)

    /// → whether it failed.
    func write(_ contents: HealthOverlayFile, to url: URL, version: Int) -> Bool {
        writeNow(contents, to: url, version: version)
    }

    nonisolated func writeNow(_ contents: HealthOverlayFile, to url: URL, version: Int) -> Bool {
        last.withLock { last in
            guard last < version else { return false }
            do {
                if contents.isEmpty {
                    if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                } else {
                    try StoreFiles.replace(url, with: contents.encoded())
                    // Its folder is the app's own, backed up: a file replaced
                    // loses the flag, so each write says it again.
                    try StoreFiles.leaveOutOfBackups(url)
                }
                last = version
                return false
            } catch {
                return true
            }
        }
    }
}
