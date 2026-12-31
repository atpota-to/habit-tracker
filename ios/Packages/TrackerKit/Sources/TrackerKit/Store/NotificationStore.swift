// What others did that concerns you (docs/ios/port/02-store.md §1.17, §2.24,
// §3.8; 13 §4.2; `src/state/notificationStore.js`): the newest rows of the
// AppView's `trackerapp_notifications`, and how far this device has read. The
// AppView takes no writes from the app, so "read" is a time kept here per
// account. Until the consumer runs there is nothing to list.
//
// The read itself is 03's `NotificationService.loadNotificationsResult`,
// passed in as `load` with the store's blocks, so this store knows neither
// Supabase nor `TrackerStore`.
//
// Atmosphere Groups add rows of their own (an invite, being let in, people
// waiting to join), out of `AtGroupStore` as it changes. Those are in spaces,
// which never reach the AppView, so they are here without one too.

import Foundation
import Observation

@MainActor @Observable public final class NotificationStore {
    /// Every row, newest first: the AppView's, and the groups'.
    public private(set) var items: [JSONObject] = []
    /// Milliseconds: rows after it are new.
    public private(set) var lastSeen: Double = 0
    public private(set) var loading = false
    /// The AppView's last read didn't answer (offline, an error), so its rows
    /// are what an earlier read returned, never a fresh "nothing".
    public private(set) var failed = false

    /// The newest rows for an account; `ok` false when the read didn't work.
    public typealias Load = @MainActor (_ did: String) async -> (ok: Bool, items: [JSONObject])

    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let connectivity: any ConnectivityProvider
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let isConfigured: Bool
    @ObservationIgnored private let load: Load
    @ObservationIgnored private var did: String?
    /// The AppView's rows as it gives them, newest first.
    @ObservationIgnored private var appItems: [JSONObject] = []
    @ObservationIgnored private var groupItems: [JSONObject] = []

    /// `isConfigured`: this build has an AppView to ask. Without one a refresh
    /// does nothing and says nothing, and the groups' rows are all there are.
    public init(kv: any KeyValueStore, connectivity: any ConnectivityProvider, clock: any StoreClock = SystemStoreClock(),
                isConfigured: Bool = true, load: @escaping Load) {
        self.kv = kv
        self.connectivity = connectivity
        self.clock = clock
        self.isConfigured = isConfigured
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
            clearRows()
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

    /// The groups' rows as they are now (`AtGroupStore.noticeRows`). The same
    /// ones again change nothing: that store changes far oftener than they do.
    public func setGroupRows(_ rows: [JSONObject]) {
        func names(_ rows: [JSONObject]) -> [[JSONValue?]] { rows.map { [$0["key"], $0["group_name"]] } }
        guard names(rows) != names(groupItems) else { return }
        groupItems = rows
        merge()
    }

    /// `merged`: with no rows of the groups', the AppView's as it ordered them.
    private func merge() {
        func at(_ row: JSONObject) -> Double {
            let ms = Self.ts(of: row)
            return ms.isNaN ? 0 : ms
        }
        items = groupItems.isEmpty ? appItems : (appItems + groupItems).stableSorted { at($0) > at($1) }
    }

    private func clearRows() {
        appItems = []
        groupItems = []
        items = []
    }

    /// Marks everything up to the newest row as seen. A row whose time doesn't
    /// read is passed over (C-45): the web's `Math.max` stores "NaN" and calls
    /// everything new again.
    ///
    /// Whoever writes a group's invite dates it, so one from years ahead marks
    /// nothing past now: it would hide every row until then (C-292).
    public func markAllRead() {
        guard let did else { return }
        func newest(_ rows: [JSONObject]) -> Double { rows.map(Self.ts(of:)).filter { !$0.isNaN }.reduce(lastSeen, max) }
        let newest = max(newest(appItems), min(newest(groupItems), Double(JSEpoch.ms(clock.now()))), lastSeen)
        kv.setString(jsNumberString(newest), forKey: Self.seenKey(did: did))
        lastSeen = newest
    }

    /// Signed out (P9.1): no account, no rows. The read time stays on the
    /// device under its DID.
    public func reset() {
        did = nil
        clearRows()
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
        guard let did, isConfigured else { return nil }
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
        if answer.ok {
            appItems = answer.items
            merge()
        }
        loading = false
        failed = !answer.ok
    }
}
