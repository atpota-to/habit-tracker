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
    /// How far back a tracker of days or sessions has been read: every day from
    /// it on (26-health-history.md §3.5). None before its past is.
    private(set) var readFrom: [String: String] = [:]
    /// What each tracker was when its rows here were read: they count only for
    /// that. None from before this was kept, and those count as they are.
    private(set) var readFor: [String: HealthReadFor] = [:]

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
            readFrom = file.readFrom
            readFor = file.readFor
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

    /// Puts some of a workout tracker's rows in, or in place of those under the
    /// same keys, takes others out, and adds to its heart rate.
    func changeWorkouts(_ trackerURI: String, adding rows: [EntryRef] = [], removing gone: Set<String> = [],
                        heartRate cells: [String: [JSONValue]] = [:]) {
        guard !rows.isEmpty || !gone.isEmpty || !cells.isEmpty else { return }
        let new = gone.union(rows.map(\.rkey)), held = entriesByTracker[trackerURI] ?? []
        let all = (held.filter { !new.contains($0.rkey) } + rows).inEntryOrder()
        change {
            entriesByTracker[trackerURI] = all.isEmpty ? nil : all
            if !cells.isEmpty { heartRate[trackerURI, default: [:]].merge(cells) { _, own in own } }
        }
    }

    /// Every day of a tracker's from `day` on has been read; nil: its past is
    /// read again.
    func setReadFrom(_ trackerURI: String, _ day: String?) {
        guard readFrom[trackerURI] != day else { return }
        change { readFrom[trackerURI] = day }
    }

    func setReadFor(_ trackerURI: String, _ now: HealthReadFor) {
        guard readFor[trackerURI] != now else { return }
        change { readFor[trackerURI] = now }
    }

    /// Takes a tracker's rows out, those `isKept` doesn't name.
    ///
    /// - Returns: whether there were any.
    @discardableResult
    func keepRows(of trackerURI: String, where isKept: (EntryRef) -> Bool) -> Bool {
        guard let rows = entriesByTracker[trackerURI] else { return false }
        let kept = rows.filter(isKept)
        guard kept.count != rows.count else { return false }
        change { entriesByTracker[trackerURI] = kept.isEmpty ? nil : kept }
        return true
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
        let kept = [Array(file.entries.keys), Array(file.knownFrom.keys), Array(file.heartRate.keys), Array(file.routes.keys),
                    Array(file.readFrom.keys), Array(file.readFor.keys)].joined()
        return !kept.contains { HealthDeviceState.isOwn($0, did) }
    }

    /// Writes a change still waiting: the app is leaving the screen.
    public func persistNow() {
        guard timer != nil else { return }
        write()
    }

    /// The same, off the main actor.
    ///
    /// - Returns: whether all there is now is in the file.
    func persist() async -> Bool {
        guard url != nil, timer != nil || writer.written < version else { return true }
        guard let write = nextWrite() else { return true }
        let failed = await writer.write(write.contents, to: write.url, version: write.version)
        report(failed)
        return !failed
    }

    /// Gone from the file before this returns: it says what the person tracks.
    private func forget(where isGone: (String) -> Bool) {
        let gone = Set(entriesByTracker.keys).union(knownFrom.keys).union(heartRate.keys).union(routes.keys)
            .union(readFrom.keys).union(readFor.keys).filter(isGone)
        guard !gone.isEmpty else { return }
        for uri in gone {
            entriesByTracker[uri] = nil
            knownFrom[uri] = nil
            heartRate[uri] = nil
            routes[uri] = nil
            readFrom[uri] = nil
            readFor[uri] = nil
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
        let file = HealthOverlayFile(entries: entriesByTracker, knownFrom: knownFrom, heartRate: heartRate, routes: routes,
                                     readFrom: readFrom, readFor: readFor)
        return (file, url, version)
    }

    private func report(_ failed: Bool) {
        if failed { log(.warning, "health overlay: not written") }
    }
}

/// What a tracker is as far as what Apple Health gives it goes: its type and
/// measure, or a workout tracker's sport, columns and routes.
struct HealthReadFor: Sendable, Hashable {
    /// As the file has it: only what is set.
    var raw: JSONObject

    /// - Parameter routes: where a workout tracker's routes go now.
    init(_ linked: HealthLinked, routes: RouteVisibility?) {
        let tracker = linked.tracker
        raw = [:]
        raw["metric"] = linked.link.metric.map(JSONValue.string)
        guard linked.isWorkout else {
            for key in ["unit", "scale", "dimension"] where tracker.value[key] != .null { raw[key] = tracker.value[key] }
            return
        }
        raw["sport"] = Workout.storedSportOf(tracker).map(JSONValue.string)
        raw["columns"] = .array(Workout.orderedColumns(tracker).compactMap { $0["key"] })
        raw["routes"] = routes.map { .string($0.rawValue) }
    }

    init(raw: JSONObject) { self.raw = raw }

    /// The type and the sport: with another, a workout tracker's rows are
    /// somebody else's.
    func isSameKind(as other: HealthReadFor) -> Bool { raw["metric"] == other.raw["metric"] && raw["sport"] == other.raw["sport"] }
}

/// `health-overlay.json`.
private struct HealthOverlayFile: Sendable {
    static let version = 1

    var entries: [String: [EntryRef]] = [:]
    var knownFrom: [String: String] = [:]
    var heartRate: [String: [String: [JSONValue]]] = [:]
    var routes: [String: RouteVisibility] = [:]
    var readFrom: [String: String] = [:]
    var readFor: [String: HealthReadFor] = [:]

    var isEmpty: Bool {
        entries.isEmpty && knownFrom.isEmpty && heartRate.isEmpty && routes.isEmpty && readFrom.isEmpty && readFor.isEmpty
    }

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
        file.readFrom = (object["readFrom"]?.objectValue ?? [:]).compactMapValues { $0.stringValue.flatMap { LocalDay.isValid($0) ? $0 : nil } }
        file.readFor = (object["readFor"]?.objectValue ?? [:]).compactMapValues { $0.objectValue.map(HealthReadFor.init(raw:)) }
        return file
    }

    func encoded() throws -> Data {
        var file: JSONObject = [
            "version": .int(Self.version),
            "entries": .object(entries.mapValues { .array($0.map(Self.json)) }),
            "knownFrom": .object(knownFrom.mapValues(JSONValue.string)),
            "heartRate": .object(heartRate.mapValues { .object($0.mapValues(JSONValue.array)) }),
            "routes": .object(routes.mapValues { .string($0.rawValue) }),
        ]
        if !readFrom.isEmpty { file["readFrom"] = .object(readFrom.mapValues(JSONValue.string)) }
        if !readFor.isEmpty { file["readFor"] = .object(readFor.mapValues { .object($0.raw) }) }
        return try TrackerJSON.encode(.object(file))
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

    /// The version the file has.
    nonisolated var written: Int { last.withLock { $0 } }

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
