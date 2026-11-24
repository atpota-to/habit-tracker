import Foundation

// utils/clock.js (04 §1.14, §2.16.1; 00 C-27): the running clock's small
// readers, and the "last clock" device memory, which remembers per account
// which time tracker this device last put on the clock so that a Start with
// no tracker named (`StartTimerIntent`, the timer controls) arms it again.
// The memory never leaves the device.
//
// The memory is the web's localStorage key `tracker-last-clock`, read and
// written through 02's `KeyValueStore` (UserDefaults in the app, a
// `MemoryKeyValueStore` in tests), as the same JSON text: `{ [did]: uri }`.
//
// How the text is read, as `readMap` reads it: missing, empty, not JSON (a
// byte order mark before it included), or JSON that is no object (a number,
// a string, `true`, `null`) is `{}`. A
// list is an object to JS, so `["a","b"]` reads as `{"0":"a","1":"b"}`, and
// a write spreads it into one. A write keeps every other key and its value,
// with the keys in the order `JSON.stringify` writes them (array-index keys
// first, by number, then the rest in the order first written), and a DID
// already there keeps its place. Two DIDs are the same by their code units.
//
// One narrowing, on purpose: a text nested deeper than `TrackerJSON.maxDepth`
// is not JSON here (JS reads it), so it reads as `{}` and a write leaves
// only the DID it writes.

/// The DID → tracker memory of the last clock started on this device
/// (`readLastClock` / `writeLastClock`).
public struct ClockMemory: Sendable {
    /// `LAST_CLOCK_KEY`.
    public static let key = "tracker-last-clock"

    private let store: any KeyValueStore

    public init(store: any KeyValueStore) {
        self.store = store
    }

    /// `readLastClock(did)`: the tracker URI this account last started a
    /// clock on, here, or nil (no DID, nothing remembered, or a value that
    /// is not a string).
    public func readLastClock(did: String?) -> String? {
        guard let did, !did.isEmpty else { return nil }
        guard case .string(let uri)? = readMap().first(where: { JSText.utf8Equal($0.key, did) })?.value else { return nil }
        return uri
    }

    /// `writeLastClock(did, uri)`: remembers the tracker a clock was started
    /// on, `{ ...readMap(), [did]: uri }`. Nothing is written without a DID
    /// and a URI (an empty one is none).
    public func writeLastClock(did: String?, uri: String?) {
        guard let did, !did.isEmpty, let uri, !uri.isEmpty else { return }
        var members = readMap()
        if let at = members.firstIndex(where: { JSText.utf8Equal($0.key, did) }) {
            members[at].value = .string(uri)
        } else if let index = OrderedJSON.arrayIndex(did) {
            // An array-index key goes among the others of its kind, by number.
            let at = members.firstIndex { OrderedJSON.arrayIndex($0.key).map { $0 > index } ?? true } ?? members.count
            members.insert(OrderedJSON.Member(did, .string(uri)), at: at)
        } else {
            members.append(OrderedJSON.Member(did, .string(uri)))
        }
        store.setString(OrderedJSON.object(members).stringify(), forKey: Self.key)
    }

    /// `readMap()`: the stored object's members in the order JS lists them;
    /// none for anything that is no object.
    private func readMap() -> [OrderedJSON.Member] {
        // `JSON.parse` refuses a byte order mark, which the package's reader
        // skips (as `response.json()` does).
        guard let raw = store.string(forKey: Self.key), !raw.isEmpty, raw.unicodeScalars.first != "\u{FEFF}",
              let parsed = try? OrderedJSON.parse(Data(raw.utf8))
        else { return [] }
        switch parsed {
        case .object(let members):
            return members
        case .array(let items):
            // `{ ...list }`: one key per index.
            return items.enumerated().map { OrderedJSON.Member(String($0.offset), $0.element) }
        default:
            return []
        }
    }
}

/// clock.js's readers of the running clock and of the time trackers.
public enum Clocks {
    /// `elapsedSeconds(startedAt, now)`: whole seconds from an ISO start to
    /// `now`, never below 0; 0 when the start is not a date.
    ///
    /// `cal` reads a start with no offset as local time, as `Date.parse`
    /// does (the app writes every start with one).
    public static func elapsedSeconds(_ startedAt: String?, now: Date, cal: JSCalendar) -> Int {
        guard let startedAt, let start = JSDate.parse(startedAt, cal: cal) else { return 0 }
        let seconds = ((JSTime.ms(now) - JSTime.ms(start)) / 1000).rounded(.down)
        return jsInt(saturating: max(0, seconds))
    }

    /// `timeTrackers(trackers)`: the time trackers that are not archived,
    /// in the store's order.
    public static func timeTrackers(_ t: [TrackerRef]) -> [TrackerRef] {
        t.filter { $0.substrate == .time && !jsTruthy($0.value["archivedAt"]) }
    }

    /// `armedClockTracker(trackers, running, lastUri)`: the tracker a Start
    /// with none named puts on the clock. The running clock's tracker when
    /// it is in the list (archived or not); else the live time tracker this
    /// device used last (`lastUri`, `readLastClock`); else the only live
    /// time tracker there is; else nil, and the person chooses.
    public static func armedClockTracker(_ t: [TrackerRef], running: RunningClock?, lastUri: String?) -> TrackerRef? {
        if let running, !running.trackerUri.isEmpty,
           let tracker = t.first(where: { JSText.utf8Equal($0.uri, running.trackerUri) }) {
            return tracker
        }
        let times = timeTrackers(t)
        if let lastUri, let tracker = times.first(where: { JSText.utf8Equal($0.uri, lastUri) }) { return tracker }
        return times.count == 1 ? times[0] : nil
    }
}
