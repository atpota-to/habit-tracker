// What the store needs from outside it (docs/ios/port/00-conventions.md §3.7,
// §3.8; 02-store.md §3.3, §3.6): the clock, record ids, whether the device is
// online, every network call it makes, and where its files live. The app
// passes the live ones (`AppContainer.live()`); tests and previews pass
// fixed ones, so no store code reads a hidden clock, zone or random source
// (C-31).

import Foundation
import Synchronization

// MARK: - Clock

/// The time, and how this device reads it.
public protocol StoreClock: Sendable {
    /// JS `new Date()`.
    func now() -> Date
    /// The device's zone at the time of the call: every local day.
    var cal: JSCalendar { get }
    /// The device's locale: the units viewer's region (02 §2.27) and
    /// formatting only; the app's words are English.
    var locale: Locale { get }
}

/// The device's own clock, zone and locale. With `SystemIDSource` and
/// `TIDGenerator.shared`, the only TrackerKit code that reads them (C-31).
public struct SystemStoreClock: StoreClock {
    public init() {}

    public func now() -> Date { Date() }
    public var cal: JSCalendar { JSCalendar.current }
    public var locale: Locale { .current }
}

/// A clock that stands still: tests and previews.
public struct FixedStoreClock: StoreClock {
    private let instant: Date
    public let cal: JSCalendar
    public let locale: Locale

    public init(now: Date, timeZone: TimeZone, locale: Locale) {
        instant = now
        cal = JSCalendar(timeZone: timeZone)
        self.locale = locale
    }

    public func now() -> Date { instant }
}

// MARK: - Ids

/// Record keys and outbox op ids.
public protocol IDSource: Sendable {
    /// `utils/tid.js#generateTid`: strictly increasing.
    func tid() -> String
    /// `trackerStore.js#newOpId`: unique; nothing reads its shape.
    func opId() -> String
}

/// The device's ids: `TIDGenerator.shared` for records, and op ids as the web
/// writes them.
public struct SystemIDSource: IDSource {
    /// JS `_opSeq`, counted per source.
    private final class Sequence: Sendable {
        private let last = Mutex<Int>(0)

        func next() -> Int {
            last.withLock { last in
                last += 1
                return last
            }
        }
    }

    private let sequence = Sequence()

    public init() {}

    public func tid() -> String { TIDGenerator.shared.next() }

    /// `` `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}` ``:
    /// the milliseconds, a count and six random digits, in base 36.
    public func opId() -> String {
        let digits = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let random = String((0 ..< 6).map { _ in digits[Int.random(in: 0 ..< digits.count)] })
        return "\(String(JSEpoch.ms(Date()), radix: 36))-\(String(sequence.next(), radix: 36))-\(random)"
    }
}

// MARK: - Connectivity

/// JS `navigator.onLine`: the app's `NetworkMonitor` (`NWPathMonitor`).
@MainActor public protocol ConnectivityProvider: AnyObject, Sendable {
    /// true until the device says otherwise.
    var isOnline: Bool { get }
}

// MARK: - The network

/// Every network call the store makes (C-6). 03's `LiveStoreServices`
/// implements it; `PreviewStoreServices` and the tests' fakes answer from
/// memory. A call that throws throws 03's `XRPCError`, whose `status` is nil
/// when no answer came.
///
/// A write goes out as the `did` it names, with that account's own token,
/// never whichever account is active by then (C-128).
public protocol StoreServices: Sendable {
    /// Whether anything of the account may be sent or read: waited for while
    /// the check a launch opened ahead of is out, and false once that has said
    /// its session is over (`BFFClient.settled`).
    func sessionStands(did: String) async -> Bool
    /// What one load of `did` reads through.
    func forOneLoad(of did: String) async -> OneLoad
    // trackerService.js
    /// Every page of one substrate's collection, newest first.
    func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord]
    /// Every entry, each tracker's in entry-time order.
    func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]
    /// One of the account's own collections, sorted as its JS loader sorts it
    /// (newest first; `checkin` by occurrence).
    func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord]
    /// `loadOwnCollection` of the occurrences. `setup`: the same load's read of
    /// the check-ins' record, which says how the list may be cut; nil for none.
    func loadCheckinRecords(did: String, setup: @escaping @Sendable () async -> JSONObject?) async throws -> [RepoRecord]
    /// nil: the host says there is none (a failed read throws).
    func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord?
    /// The account's `app.bsky.actor.profile`; nil when there is none.
    func loadBskyProfileRecord(did: String) async throws -> JSONObject?
    // Raw repo reads and writes: the drain and `confirmSingleton`.
    /// The record, with the `cid` of the version it is; nil when the host has
    /// none.
    func getRecord(did: String, collection: String, rkey: String) async throws -> RepoRecord?
    /// `swap`: the version it replaces; nil replaces whatever is there. Both
    /// puts give back where the account's limit at its host stands after them,
    /// nil when nobody says: past copies from Apple Health leave a tenth of it
    /// (26-health-history.md §5.4).
    @discardableResult
    func putRecord(did: String, collection: String, rkey: String, record: JSONObject, swap: SwapRecord?) async throws -> RateLimit?
    func deleteRecord(did: String, collection: String, rkey: String) async throws
    /// As `getRecord`, of the account's own record in a space.
    func spaceGetRecord(space: String, did: String, collection: String, rkey: String) async throws -> RepoRecord?
    @discardableResult
    func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> RateLimit?
    func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws
    // connectionService.js
    /// Another app's records, newest first, at most `maxPages` pages;
    /// `capped` when there were more.
    func listForeignRecords(did: String, collection: String, maxPages: Int) async throws
        -> (records: [JSONValue], capped: Bool)
    func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview
    /// The repo's collections; nil when it couldn't be read.
    func listRepoCollections(did: String) async -> [String]?
    /// Never fails: `fields` empty and `count` nil when nothing was read.
    func fetchSampleFields(did: String, collection: String) async -> SampleFields
    // spaceService.js
    /// Never fails: what couldn't be read is named in `SpaceBundle.failed`.
    func loadSpaceBundle(did: String, space: String) async -> SpaceBundle
    // postService.js
    func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult
    // didResolver.js
    func resolveHandleToDid(_ handle: String) async throws -> String?
    // bskyGraphService.js
    /// Whom the account follows, or blocks, on Bluesky, the latest first;
    /// throws unless the whole list came back.
    func readBskyList(did: String, kind: BskyGraph.Kind) async throws -> [String]
    /// Those of `dids` who use this app; nil when the AppView can't say.
    func accountsHere(_ dids: [String]) async -> [String]?
}

/// What one load of an account reads through (`forOneLoad`): one reader for all
/// of its reads, so that the answer which makes it stop asking the account's
/// host is the whole load's.
public struct OneLoad: Sendable {
    public var services: any StoreServices
    /// Whether the session the reads are made for still stands. nil when they
    /// carry it themselves: a session that ended then fails them.
    public var stands: (@Sendable () async -> Bool)?

    public init(services: any StoreServices, stands: (@Sendable () async -> Bool)? = nil) {
        self.services = services
        self.stands = stands
    }
}

public extension StoreServices {
    /// One with no launch to wait for.
    func sessionStands(did: String) async -> Bool { true }
    func forOneLoad(of did: String) async -> OneLoad { OneLoad(services: self) }

    func loadCheckinRecords(did: String, setup: @escaping @Sendable () async -> JSONObject?) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .checkin)
    }

    @discardableResult
    func putRecord(did: String, collection: String, rkey: String, record: JSONObject) async throws -> RateLimit? {
        try await putRecord(did: did, collection: collection, rkey: rkey, record: record, swap: nil)
    }
}

// MARK: - Files

/// Where the store's files live (C-18; 00 §2's App Group row): under one root,
/// the App Group container's `Library/Application Support/TrackerStore/` in
/// the app, a temporary folder in a test. Only the app writes them; they are
/// left out of backups, since the PDS is the source of truth.
public struct StoreFiles: Sendable, Hashable {
    public let root: URL

    /// The store's own folder, `root` itself.
    public init(root: URL) {
        self.root = root
    }

    /// The store's folder inside a container (the App Group's:
    /// `SharedContainer.url()`).
    public init(container: URL) {
        self.init(root: container.appendingPathComponent("Library/Application Support/TrackerStore", isDirectory: true))
    }

    /// One snapshot per account.
    public var snapshotsFolder: URL { root.appendingPathComponent("snapshots", isDirectory: true) }

    /// `snapshots/<percent-encoded did>.json` (`encodeURIComponent`, so
    /// `did:plc:a` is the file `did%3Aplc%3Aa.json`).
    public func snapshot(did: String) -> URL {
        snapshotsFolder.appendingPathComponent("\(URIComponent.encode(did)).json", isDirectory: false)
    }

    /// `weeks/<percent-encoded did>.json`: what was written of an account's
    /// last week (`KeptReflection`).
    public func week(did: String) -> URL { root.appendingPathComponent("weeks/\(URIComponent.encode(did)).json", isDirectory: false) }

    /// `outbox/outbox.jsonl`: every account's queued ops, each naming its DID.
    public var outboxLog: URL { root.appendingPathComponent("outbox/outbox.jsonl", isDirectory: false) }

    /// `outbox/outbox.unread-<seconds>.jsonl`: where a log that can't be read
    /// goes, so the app can queue again. It is the only copy of the changes in
    /// it, so nothing deletes it but the deletion of the account they are of
    /// (`eraseSetAside`).
    public func setAsideOutbox(at seconds: Int) -> URL {
        outboxLog.deletingLastPathComponent().appendingPathComponent("\(Self.setAsidePrefix)\(seconds).jsonl", isDirectory: false)
    }

    static let setAsidePrefix = "outbox.unread-"

    /// `inbox/intents.jsonl`: what an intent in another process asked for.
    public var intentInbox: URL { root.appendingPathComponent("inbox/intents.jsonl", isDirectory: false) }

    /// `widgets/widget-snapshot.json`: the one file the widgets read.
    public var widgetSnapshot: URL { root.appendingPathComponent("widgets/widget-snapshot.json", isDirectory: false) }

    /// Makes the folders the files go in, leaves the root out of backups, and
    /// clears away what a write cut short left behind, but the inbox's, which a
    /// widget may be writing now (`CoordinatedInboxFile`). For the app to call
    /// at each launch, before it opens the outbox or writes a snapshot.
    public func prepare() throws {
        let manager = FileManager.default
        for file in [snapshot(did: ""), outboxLog, intentInbox, widgetSnapshot] {
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Self.leaveOutOfBackups(root)
        clearHalfWritten(in: snapshotsFolder) { $0.pathExtension == "json" }
        clearHalfWritten(in: outboxLog.deletingLastPathComponent()) { $0.pathExtension == outboxLog.pathExtension }
        clearHalfWritten(in: widgetSnapshot.deletingLastPathComponent()) { $0.pathExtension == widgetSnapshot.pathExtension }
    }

    /// A file is replaced by writing another beside it, then renaming that. The
    /// process killed between the two leaves the other for good, private values
    /// and all, under a name nothing reads and signing out doesn't delete.
    private func clearHalfWritten(in folder: URL, but isOurs: (URL) -> Bool) {
        let manager = FileManager.default
        for url in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !isOurs(url) {
            try? manager.removeItem(at: url)
        }
    }
}
