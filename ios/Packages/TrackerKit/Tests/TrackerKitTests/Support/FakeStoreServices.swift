import Foundation
import Synchronization
@testable import TrackerKit

/// The store's network for the tests (00 §4.6): TrackerKit's
/// `PreviewStoreServices` (records in memory, every call recorded, rules
/// that fail a call, a script of the drain's write answers, holds that keep
/// a call in flight), handed to the store as it is, with the helpers the
/// store's suites read it through. Not a suite.
final class FakeStoreServices: StoreServices {
    /// One write's answer, as a script gives it.
    enum WriteAnswer: Sendable {
        case ok
        case fail(any Error)
    }

    let preview: PreviewStoreServices

    init(cal: JSCalendar = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)) {
        preview = PreviewStoreServices(cal: cal)
    }

    /// The next writes answer these, in order (`PreviewStoreServices.script(writes:)`).
    func script(_ answers: [WriteAnswer]) {
        preview.script(writes: answers.map { answer in
            if case .fail(let error) = answer { return error }
            return nil
        })
    }

    // MARK: What the tests read

    var calls: [PreviewStoreServices.Request] { preview.calls }
    var writes: [PreviewStoreServices.Request] { preview.writes }

    /// The writes made, as `put collection/rkey` or `delete …`, with the
    /// space in brackets when there is one.
    var writeLines: [String] {
        writes.map { write in
            let verb = write.kind == .putRecord || write.kind == .spacePutRecord ? "put" : "delete"
            let space = write.space.map { " [\($0)]" } ?? ""
            return "\(verb) \(write.collection ?? "")/\(write.rkey ?? "")\(space)"
        }
    }

    /// How many calls of `kind` were made.
    func count(_ kind: PreviewStoreServices.Request.Kind) -> Int {
        calls.filter { $0.kind == kind }.count
    }

    // MARK: Errors as the BFF gives them

    static func status(_ status: Int, code: String? = nil, message: String = "refused") -> XRPCError {
        XRPCError(status: status, code: code, message: message)
    }

    /// A request that got no answer (offline, a dropped connection).
    static let noAnswer = XRPCError(status: nil, code: nil, message: "Network request failed")

    // MARK: StoreServices, as the preview answers

    func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        try await preview.loadTrackers(did: did, substrate: substrate)
    }

    func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        try await preview.loadEntriesByTracker(did: did)
    }

    func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        try await preview.loadOwnCollection(did: did, collection: collection)
    }

    func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        try await preview.loadSingleton(did: did, collection: collection)
    }

    func loadBskyProfileRecord(did: String) async -> JSONObject? {
        await preview.loadBskyProfileRecord(did: did)
    }

    func getRecord(did: String, collection: String, rkey: String) async throws -> JSONObject? {
        try await preview.getRecord(did: did, collection: collection, rkey: rkey)
    }

    func putRecord(did: String, collection: String, rkey: String, record: JSONObject) async throws {
        try await preview.putRecord(did: did, collection: collection, rkey: rkey, record: record)
    }

    func deleteRecord(did: String, collection: String, rkey: String) async throws {
        try await preview.deleteRecord(did: did, collection: collection, rkey: rkey)
    }

    func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws {
        try await preview.spacePutRecord(space: space, did: did, collection: collection, rkey: rkey, record: record)
    }

    func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try await preview.spaceDeleteRecord(space: space, did: did, collection: collection, rkey: rkey)
    }

    func listForeignRecords(did: String, collection: String, maxPages: Int) async throws -> (records: [JSONValue], capped: Bool) {
        try await preview.listForeignRecords(did: did, collection: collection, maxPages: maxPages)
    }

    func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview {
        try await preview.previewConnection(did: did, connection: connection, scale: scale)
    }

    func listRepoCollections(did: String) async -> [String]? {
        await preview.listRepoCollections(did: did)
    }

    func fetchSampleFields(did: String, collection: String) async -> SampleFields {
        await preview.fetchSampleFields(did: did, collection: collection)
    }

    func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        await preview.loadSpaceBundle(did: did, space: space)
    }

    func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        try await preview.sendComposedPost(did: did, post: post)
    }

    func resolveHandleToDid(_ handle: String) async throws -> String? {
        try await preview.resolveHandleToDid(handle)
    }
}

/// `navigator.onLine` as a test sets it.
@MainActor final class FakeConnectivity: ConnectivityProvider {
    var isOnline = true
}

/// A clock a test moves by hand, in the tests' zone and locale.
final class MovingStoreClock: StoreClock {
    private let moment: Mutex<Date>
    let cal: JSCalendar
    let locale: Locale

    init(_ start: Date, timeZone: TimeZone = TimeZone(identifier: "Europe/London")!, locale: Locale = Locale(identifier: "en_US")) {
        moment = Mutex(start)
        cal = JSCalendar(timeZone: timeZone)
        self.locale = locale
    }

    func now() -> Date {
        moment.withLock { $0 }
    }

    func advance(by seconds: TimeInterval) {
        moment.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

/// A `TrackerStore` over fakes of everything it is handed, for the store's
/// suites: the services above, an outbox over a log in memory, snapshots in
/// a folder of the rig's own, connectivity and a clock the test sets, and
/// timers the test moves (`timers`, the flush's debounce). The toasts and
/// the sync words have timers of their own, which move only when a test
/// moves them (`toastTimers`), so a toast stays up until it is dismissed,
/// as check-shell.mjs's toast stub keeps it. Not a suite.
@MainActor struct StoreRig {
    static let me = "did:plc:me"
    /// 2026-10-18T19:20:00.000Z, 20:20 in London (02 §5's moment).
    static let start = Date(timeIntervalSince1970: 1_792_351_200)

    let services: FakeStoreServices
    let store: TrackerStore
    let outbox: Outbox
    let log: MemoryOutboxLog
    let snapshots: SnapshotCache
    let files: StoreFiles
    let toasts: ToastCenter
    let sync: SyncStatus
    let network: FakeConnectivity
    let clock: MovingStoreClock
    let timers: ManualStoreTimers
    let device: CheckinDeviceStore
    let spaces: SpaceStore
    let haptics: Haptics
    /// The device's key-value store, which the space store's cache is in.
    let kv: MemoryKeyValueStore
    /// The toasts' timers: a toast's life runs out only when they move.
    let toastTimers: ManualStoreTimers

    @MainActor final class Haptics {
        var fired: [HapticIntent] = []
    }

    init(tids: [String] = [], online: Bool = true, outboxText: String? = nil, root: URL? = nil) throws {
        services = FakeStoreServices()
        log = MemoryOutboxLog(outboxText)
        outbox = try Outbox(log: OutboxLog(storage: log))
        files = StoreFiles(root: root ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("trackerkit-tests-\(UUID().uuidString)", isDirectory: true))
        snapshots = SnapshotCache(files: files)
        toastTimers = ManualStoreTimers()
        toasts = ToastCenter(timers: toastTimers)
        sync = SyncStatus(timers: ManualStoreTimers())
        network = FakeConnectivity()
        network.isOnline = online
        clock = MovingStoreClock(Self.start)
        timers = ManualStoreTimers()
        let kv = MemoryKeyValueStore()
        self.kv = kv
        device = CheckinDeviceStore(kv: kv, clock: clock, reminders: nil)
        spaces = SpaceStore(kv: kv)
        let haptics = Haptics()
        self.haptics = haptics
        store = TrackerStore(services: services, outbox: outbox, snapshots: snapshots, kv: kv, sync: sync, toasts: toasts,
                             spaces: spaces, device: device, shares: ShareLedger(kv: kv), compose: ComposeRequests(),
                             clock: clock, ids: SequenceIDSource(tids), connectivity: network, log: .silent, timers: timers,
                             haptic: { haptics.fired.append($0) })
    }

    /// `initTrackers(agent, ME)` and the resync it starts, waited for.
    func signIn(_ did: String = me, handle: String? = "me.test") async {
        store.initialize(did: did, handle: handle)
        await store.backgroundWork()
    }

    /// The messages of the toasts up, oldest first.
    var toastLines: [String] {
        toasts.toasts.map(\.message)
    }

    /// The keys queued for the account, in the drain's order.
    func queued(_ did: String = me) -> [String] {
        outbox.ops(for: did).map(\.key)
    }

    /// The flush's debounce runs out, and the drain it starts is waited for.
    func tick() async {
        timers.advance(by: StoreConstants.flushDebounce)
        await store.backgroundWork()
    }

    /// Lets everything the store has going run as far as it can, a call
    /// held in flight aside: the main actor is given up `turns` times, as
    /// the JS exporters let the event loop turn. Use it where
    /// `backgroundWork()` would wait for a held call.
    func settle(turns: Int = 200) async {
        for _ in 0..<turns { await Task.yield() }
    }
}
