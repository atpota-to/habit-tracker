// What others did that concerns you (docs/ios/port/02-store.md §1.17, §2.24,
// §3.8; 13 §4.2; `src/state/notificationStore.js`): the newest rows of the
// AppView's `trackerapp_notifications`, and how far this device has read. The
// AppView takes no writes from the app, so "read" is a time kept here per
// account. Until the consumer runs there is nothing to list.
//
// The read itself is 03's `NotificationService.loadNotificationsResult`,
// passed in as `load` with the store's blocks, so this store knows neither
// Supabase nor `TrackerStore`.

import Foundation
import Observation

@MainActor @Observable public final class NotificationStore {
    /// The rows as the AppView gives them, newest first.
    public private(set) var items: [JSONObject] = []
    /// Milliseconds: rows after it are new.
    public private(set) var lastSeen: Double = 0
    public private(set) var loading = false
    /// The last read didn't answer (offline, an error), so `items` is what an
    /// earlier read returned, never a fresh "nothing".
    public private(set) var failed = false

    /// The newest rows for an account; `ok` false when the read didn't work.
    public typealias Load = @MainActor (_ did: String) async -> (ok: Bool, items: [JSONObject])

    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let connectivity: any ConnectivityProvider
    @ObservationIgnored private let load: Load
    @ObservationIgnored private var did: String?

    public init(kv: any KeyValueStore, connectivity: any ConnectivityProvider, load: @escaping Load) {
        self.kv = kv
        self.connectivity = connectivity
        self.load = load
    }

    /// The key an account's read time is kept under (stringified ms).
    public nonisolated static func seenKey(did: String) -> String { "tracker-notif-seen-\(did)" }

    /// `initNotifications(did)`: binds the account and reads. The same one
    /// again, or none, does nothing. Another account's rows go first (P9.1):
    /// the web keeps them, which only its reload makes safe.
    public func initialize(did: String) {
        guard !did.isEmpty, did != self.did else { return }
        if self.did != nil {
            items = []
            loading = false
            failed = false
        }
        self.did = did
        let seen = kv.string(forKey: Self.seenKey(did: did)).map(jsNumber(string:)) ?? 0
        lastSeen = seen.isNaN ? 0 : seen
        guard let forDid = beginRefresh() else { return }
        Task { await finishRefresh(forDid) }
    }

    /// `refreshNotifications()`: reads the list again. Offline it doesn't try,
    /// and a read that fails keeps the rows already here, marking `failed`. An
    /// answer for an account left since is dropped.
    public func refresh() async {
        guard let forDid = beginRefresh() else { return }
        await finishRefresh(forDid)
    }

    /// Marks everything up to the newest row as seen. A row whose time doesn't
    /// read is passed over (C-45): the web's `Math.max` stores "NaN" and calls
    /// everything new again.
    public func markAllRead() {
        guard let did else { return }
        let newest = items.map(Self.ts(of:)).filter { !$0.isNaN }.reduce(lastSeen, max)
        kv.setString(jsNumberString(newest), forKey: Self.seenKey(did: did))
        lastSeen = newest
    }

    /// Signed out (P9.1): no account, no rows. The read time stays on the
    /// device under its DID.
    public func reset() {
        did = nil
        items = []
        lastSeen = 0
        loading = false
        failed = false
    }

    /// `tsOf(n)`: `indexed_at`, else `created_at`, as milliseconds; 0 with
    /// neither, NaN for one that is no date. The AppView's times carry their
    /// offset; one without would read as UTC.
    public nonisolated static func ts(of n: JSONObject) -> Double {
        guard let time = [n["indexed_at"], n["created_at"]].first(where: { jsTruthy($0) }) ?? nil else { return 0 }
        if let ms = time.doubleValue { return ms }
        return JSDate.parseMs(time.stringValue, cal: JSCalendar(timeZone: .gmt)) ?? .nan
    }

    /// How many are new to this device: the count on the You tab and the app's icon.
    public var unread: Int { Self.unreadCount(items, lastSeen: lastSeen) }

    /// How many rows are newer than `lastSeen`.
    public static func unreadCount(_ items: [JSONObject], lastSeen: Double) -> Int {
        items.count(where: { ts(of: $0) > lastSeen })
    }

    /// The account to read for, or nil when there is nothing to try.
    private func beginRefresh() -> String? {
        guard let did else { return nil }
        guard connectivity.isOnline else {
            failed = true
            return nil
        }
        loading = true
        return did
    }

    private func finishRefresh(_ forDid: String) async {
        let answer = await load(forDid)
        guard forDid == did else { return }
        if answer.ok { items = answer.items }
        loading = false
        failed = !answer.ok
    }
}
