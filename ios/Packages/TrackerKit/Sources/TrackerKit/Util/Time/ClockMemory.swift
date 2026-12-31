// The running clock's small readers and the "last clock" device memory
// (`src/utils/clock.js`; docs/ios/port/04-utils-core.md §1.14, §2.16.1, §3.8,
// vectors §5.15). The clock itself is the store's (`runningTimer`); the
// memory only holds, per account and on this device, which time tracker was
// last put on the clock, so "Start" can arm it again. It never leaves the
// device.

import Foundation

/// `readLastClock` and `writeLastClock`: one JSON object `{ [did]: trackerUri }`
/// under the web's key. An account switch reads the new account's entry, and
/// a sign-out keeps every entry, as the web does (P9.1).
public struct ClockMemory: Sendable {
    /// `LAST_CLOCK_KEY`.
    public static let key = "tracker-last-clock"

    private let store: any KeyValueStore

    public init(store: any KeyValueStore) {
        self.store = store
    }

    /// The tracker URI this account last started a clock on, here, or nil: no
    /// DID, nothing remembered, or a memory that can't be read.
    public func readLastClock(did: String?) -> String? {
        guard let did, !did.isEmpty else { return nil }
        return map()[did]?.stringValue
    }

    /// Remember the tracker a clock was started on, beside the other
    /// accounts' (a memory that can't be read starts again). Nothing for no
    /// DID or no URI.
    public func writeLastClock(did: String?, uri: String?) {
        guard let did, !did.isEmpty, let uri, !uri.isEmpty else { return }
        var next = map()
        next[did] = .string(uri)
        guard let data = try? TrackerJSON.encode(.object(next)) else { return }
        store.setString(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }

    /// An account was erased from this device: its entry goes, the others stay.
    public func forget(did: String) {
        var next = map()
        guard next.removeValue(forKey: did) != nil else { return }
        guard !next.isEmpty, let data = try? TrackerJSON.encode(.object(next)) else { return store.setString(nil, forKey: Self.key) }
        store.setString(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }

    private func map() -> JSONObject {
        guard let raw = store.string(forKey: Self.key),
              let parsed = try? TrackerJSON.decode(Data(raw.utf8)) else { return [:] }
        return parsed.objectValue ?? [:]
    }
}

/// `clock.js`'s pure readers.
public enum Clocks {
    /// `elapsedSeconds(startedAt, now)`: whole seconds since an ISO start,
    /// never below 0; 0 when the start isn't a date. A start with no offset
    /// (the app writes none: every start is `toISOString`'s) is read in UTC;
    /// pass `cal` to read it as local time, as the JS does.
    public static func elapsedSeconds(_ startedAt: String?, now: Date) -> Int {
        elapsedSeconds(startedAt, now: now, cal: JSCalendar(timeZone: .gmt))
    }

    /// `elapsedSeconds(startedAt, now)`, a start with no offset read in
    /// `cal`'s zone.
    public static func elapsedSeconds(_ startedAt: String?, now: Date, cal: JSCalendar) -> Int {
        guard let startedAt, !startedAt.isEmpty, let t = JSDate.parseMs(startedAt, cal: cal) else { return 0 }
        return max(0, JSEpoch.floorDiv(JSEpoch.ms(now) - Int(t), 1000))
    }

    /// `timeTrackers(trackers)`: the time trackers that can be logged to
    /// (not archived, nor past the free limit), in store order.
    public static func timeTrackers(_ t: [TrackerRef]) -> [TrackerRef] {
        t.filter { $0.substrate == .time && !$0.isReadOnly }
    }

    /// `armedClockTracker(trackers, running, lastUri)`: which tracker "Start"
    /// puts on the clock: the one already running (archived or not), else the
    /// one this device used last, else the only time tracker there is. nil
    /// when the person has to choose, or has none.
    public static func armedClockTracker(_ t: [TrackerRef], running: RunningClock?, lastUri: String?) -> TrackerRef? {
        if let running, !running.trackerUri.isEmpty,
           let found = t.first(where: { JSText.utf8Equal($0.uri, running.trackerUri) }) {
            return found
        }
        let times = timeTrackers(t)
        if let lastUri, let last = times.first(where: { JSText.utf8Equal($0.uri, lastUri) }) { return last }
        return times.count == 1 ? times[0] : nil
    }
}
