// A `TrackerStore` on a phone of its own (docs/ios/port/02-store.md §5): a
// host in memory, a clock and timers moved by hand, the network switched on
// and off, files in a folder that goes when it does. A helper, not a suite.
//
//     let world = StoreWorld()
//     world.host.put(["name": "Run"], did: me, collection: …, rkey: "a")
//     world.store.initialize(did: me, handle: "me.test")
//     await world.settle()

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor final class StoreWorld {
    /// The device's clock, zone and region.
    final class Clock: StoreClock {
        /// In whole milliseconds, so that it never drifts.
        private struct State { var ms: Int; var cal: JSCalendar; var locale: Locale }

        private let state: Mutex<State>

        init(_ now: String, timeZone: String, locale: String) {
            let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
            state = Mutex(State(ms: Int(JSEpoch.ms(JSDate.parse(now, cal: london)!)), cal: JSCalendar(timeZone: TimeZone(identifier: timeZone)!),
                                locale: Locale(identifier: locale)))
        }

        var cal: JSCalendar { state.withLock { $0.cal } }
        var locale: Locale { state.withLock { $0.locale } }
        func now() -> Date { JSEpoch.date(ms: state.withLock { $0.ms }) }
        func advance(ms: Int) { state.withLock { $0.ms += ms } }
        func advance(seconds: Int) { advance(ms: seconds * 1000) }
        func setLocale(_ id: String) { state.withLock { $0.locale = Locale(identifier: id) } }
        func setTimeZone(_ id: String) { state.withLock { $0.cal = JSCalendar(timeZone: TimeZone(identifier: id)!) } }
    }

    final class Network: ConnectivityProvider {
        var isOnline = true
    }

    /// What outlives the app: relaunch with the same one.
    @MainActor final class Device {
        let log = MemoryOutboxLog()
        let kv = MemoryKeyValueStore()
        let files: StoreFiles

        init() {
            files = StoreFiles(root: FileManager.default.temporaryDirectory
                .appendingPathComponent("store-\(UUID().uuidString)", isDirectory: true))
        }

        deinit { try? FileManager.default.removeItem(at: files.root) }
    }

    /// The taps the store asked for, in order.
    @MainActor final class Haptics {
        fileprivate(set) var felt: [HapticIntent] = []
    }

    static let me = StoreVectors.me
    /// Where the links of a post lead.
    static let webApp = "https://app.test"

    let device: Device
    let clock: Clock
    let services: FakeStoreServices
    let network = Network()
    let timers = ManualStoreTimers()
    let ids: SequenceIDSource
    let outbox: Outbox
    let snapshots: SnapshotCache
    let sync: SyncStatus
    let toasts: ToastCenter
    let spaces: SpaceStore
    let shares: ShareLedger
    /// What was asked of the composer waits here until a test takes it.
    let compose = ComposeRequests()
    let haptics = Haptics()
    let store: TrackerStore

    var host: PreviewStoreServices { services.host }

    /// - Parameters:
    ///   - services: the host of an earlier world, kept.
    ///   - launch: which launch this is, so its ids don't repeat an earlier
    ///     one's.
    ///   - webApp: where the links of a post lead; nil in a build with no web
    ///     address.
    ///   - spaces: an account's spaces, for a store that asks its host; none
    ///     says only what a test tells it.
    ///   - health: Apple Health, over this world's timers; none where there is
    ///     no Apple Health.
    init(on device: Device? = nil, services: FakeStoreServices? = nil, now: String = "2026-10-18T19:20:00.000Z",
         timeZone: String = "Europe/London", locale: String = "en_GB", handles: [String: String] = [:],
         launch: Int = 0, webApp: String? = StoreWorld.webApp, spaces service: (@MainActor (_ did: String) -> SpaceService)? = nil,
         health: (@MainActor (ManualStoreTimers) -> StoreHealth)? = nil) {
        let device = device ?? Device()
        self.device = device
        clock = Clock(now, timeZone: timeZone, locale: locale)
        self.services = services ?? FakeStoreServices(clock: clock, handles: handles)
        ids = SequenceIDSource(startMicros: 1_792_351_200_000_000 + launch * 1_000_000, opPrefix: launch == 0 ? "op-" : "op-\(launch)-")
        guard let opened = try? device.log.open() else { preconditionFailure("the outbox didn't open") }
        outbox = opened
        snapshots = SnapshotCache(files: device.files, timers: timers)
        sync = SyncStatus(timers: timers)
        toasts = ToastCenter(timers: timers)
        shares = ShareLedger(kv: device.kv)
        if let service {
            spaces = SpaceStore(kv: device.kv, toasts: toasts, ids: ids, service: service)
        } else {
            spaces = SpaceStore()
        }
        // Spaces don't work here until a test says they do.
        spaces.update { $0.status = .unsupported; $0.reason = .pds }
        store = TrackerStore(services: self.services, outbox: outbox, snapshots: snapshots, kv: device.kv, sync: sync,
                             toasts: toasts, spaces: spaces, device: CheckinDeviceStore(kv: device.kv, clock: clock, timers: timers),
                             shares: shares, compose: compose, links: AppLinks(origin: webApp), clock: clock, ids: ids,
                             connectivity: network, timers: timers, health: health?(timers), haptic: { [haptics] in haptics.felt.append($0) })
    }

    /// Lets everything that can run do so: nothing here waits for real time.
    func settle() async {
        for _ in 0 ..< 400 { await Task.yield() }
    }

    /// The same, for work that leaves the main actor: until `done`, or a
    /// failure when it never is.
    func settle(_ sourceLocation: SourceLocation = #_sourceLocation, until done: () -> Bool) async {
        for turn in 0 ..< 15_000 where !done() {
            if turn < 10_000 { await Task.yield() } else { try? await Task.sleep(for: .milliseconds(1)) }
        }
        #expect(done(), "it never settled", sourceLocation: sourceLocation)
    }

    /// Signs in and reads the account.
    func signIn(_ did: String = StoreWorld.me) async {
        store.initialize(did: did, handle: "me.test")
        await settle()
    }

    /// The flush a write asked for goes, and everything it starts finishes.
    func flush() async {
        await store.flush()
        await settle()
    }

    /// The toasts up, those on their way out left out.
    var messages: [String] { toasts.toasts.filter { !$0.leaving }.map(\.message) }
    func dismissToasts() { toasts.toasts.forEach { toasts.dismiss($0.id) } }
    var queued: [OutboxOp] { outbox.ops(for: StoreWorld.me) }
    var queuedKeys: [String] { queued.map { "\($0.type.rawValue) \($0.collection.dropFirst(StoreVectors.ns.count + 1))/\($0.rkey)" } }

    /// The record the queue holds for `row`; nil for none, or a delete.
    func sent(_ row: RepoRecord?) -> JSONObject? {
        row.flatMap { row in queued.first { $0.collection == row.collection && $0.rkey == row.rkey && $0.space == row.space }?.record }
    }

    /// Signs in to an empty account and takes the network away: what is
    /// written after stays in the queue, to be read.
    func signInThenOffline() async {
        await signIn()
        network.isOnline = false
        sync.set(online: false)
    }

    /// The spaces work, with a personal one and a group.
    func openSpaces() {
        spaces.update {
            $0.status = .ready
            $0.supported = true
            $0.reason = nil
            $0.personal = StoreVectors.personal
            $0.groups = [.init(uri: StoreVectors.group, authority: StoreVectors.me, skey: "3kgrp", mine: true)]
        }
    }

    /// An answer of `status`.
    nonisolated static func error(_ status: Int?, _ message: String = "refused", code: String? = nil) -> XRPCError {
        XRPCError(status: status, code: code, message: message)
    }

    /// Spaces work here and the personal one is made; its parts are read once
    /// a load says so.
    func allowSpaces() {
        spaces.update { $0.status = .ready; $0.supported = true; $0.reason = nil; $0.personal = StoreVectors.personal }
    }

    // MARK: What this device keeps of an account

    /// The per-account keys of the key-value store, by who writes them.
    static let accountKeys = ["tracker-checkin-device-", "tracker-checkin-later-", "tracker-home-letgo-", "tracker-spaces-",
                              "tracker-spaces-support-", "tracker-groups-", "tracker-share-", "tracker-notif-seen-",
                              "tracker-bsky-graph-", "tracker-support-"]

    func seedAccount(_ did: String) {
        for key in Self.accountKeys { device.kv.setString("{}", forKey: key + did) }
    }

    /// Those of an account still here.
    func accountKeys(_ did: String) -> [String] {
        Self.accountKeys.filter { device.kv.string(forKey: $0 + did) != nil }
    }

    /// An account's snapshot, as whatever text.
    func writeSnapshot(_ json: String, for did: String) throws {
        let url = device.files.snapshot(did: did)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: url)
    }

    func hasSnapshot(_ did: String) -> Bool { FileManager.default.fileExists(atPath: device.files.snapshot(did: did).path) }

    // MARK: What the later items' writers do

    /// `createTracker`'s write: in the state, saved, queued.
    @discardableResult
    func create(_ substrate: Substrate, _ rkey: String, name: String? = nil) -> RepoRecord {
        let value: JSONObject = ["$type": .string(substrate.collection.nsid), "name": .string(name ?? rkey),
                                 "createdAt": .string(ISOTime.string(clock.now()))]
        let row = store.record(substrate.collection, rkey, value)
        store.trackers = [row] + store.trackers.filter { $0.uri != row.uri }
        store.persist()
        store.enqueuePut(substrate.collection, rkey, value)
        return row
    }

    /// `createFolder`'s.
    @discardableResult
    func createFolder(_ rkey: String, name: String? = nil) -> RepoRecord {
        let value: JSONObject = ["$type": .string(TrackerCollection.folder.nsid), "name": .string(name ?? rkey),
                                 "members": [], "createdAt": .string(ISOTime.string(clock.now()))]
        let row = store.record(.folder, rkey, value)
        store.folders = [row] + store.folders.filter { $0.uri != row.uri }
        store.persist()
        store.enqueuePut(.folder, rkey, value)
        return row
    }

    /// `deleteTracker`'s, for one with nothing logged.
    func delete(_ tracker: RepoRecord) {
        store.trackers.removeAll { $0.uri == tracker.uri }
        store.forgetRefused(tracker.uri)
        store.persist()
        store.enqueueDelete(tracker.collection, tracker.rkey, space: tracker.spaceURI)
    }

    /// `logNumber`'s, for one day.
    @discardableResult
    func log(_ tracker: RepoRecord, _ value: Int, on date: String = "2026-10-18") -> RepoRecord {
        let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: date)
        let record: JSONObject = ["$type": .string(TrackerCollection.entry.nsid), "tracker": .string(tracker.uri),
                                  "trackerKind": "number", "date": .string(date), "value": .int(value),
                                  "visibility": "unlisted", "createdAt": .string(ISOTime.string(clock.now()))]
        let row = store.record(.entry, rkey, record, space: tracker.spaceURI)
        store.entriesByTracker[tracker.uri] = (store.entries(for: tracker.uri).filter { $0.rkey != rkey } + [row]).inEntryOrder()
        store.persist()
        store.enqueuePut(.entry, rkey, record)
        return row
    }
}
