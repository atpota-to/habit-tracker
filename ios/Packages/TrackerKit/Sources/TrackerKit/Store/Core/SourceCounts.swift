// Which connected trackers are being counted, and what was asked of one
// meanwhile (docs/ios/port/02-store.md §2.11; `src/state/trackerStore.js#_syncing`,
// `#_countNext`, `#syncOver`). A tracker is counted once at a time. A count
// handed its records while another ran (a library's page read its books, a
// book was saved) would be lost if it were only turned away: that one may have
// read its source before the book was there.

import Foundation

struct SourceCounts {
    /// A count asked for with its records.
    struct Waiting {
        /// What the tracker counted then.
        var connection: ConnectionConfig
        var history: Bool
        var records: [JSONValue]
        var capped: Bool
        /// The records as they were before a save here changed them
        /// (`TrackerStore.syncConnectedTracker`); nil for a read's.
        var before: [JSONValue]?
        /// When the read they came by began.
        var began: Date
        /// When what a save wrote was on the host; nil for a read's.
        var saved: Date?
    }

    /// By tracker, when the read being counted began: long ago for a save's
    /// count, made over records read before.
    private var running: [String: Date] = [:]
    private var waiting: [String: Waiting] = [:]

    var isEmpty: Bool { running.isEmpty }
    func contains(_ uri: String) -> Bool { running[uri] != nil }

    mutating func begin(_ uri: String, reading began: Date) { running[uri] = began }

    /// Keeps the newest records given; none from a read begun before the one
    /// being counted, which is newer. A save's count has to make the changes of
    /// one already waiting too: an earlier save's, and a page's read under it,
    /// whose time it keeps.
    mutating func wait(_ next: Waiting, for uri: String) {
        guard let began = running[uri], next.before != nil || next.began >= began else { return }
        var next = next
        if next.before != nil {
            let held = waiting[uri]
            next.before = held?.before ?? next.before
            next.began = held?.began ?? .distantPast
        }
        waiting[uri] = next
    }

    /// The count is over. → what is counted now: whole where its read is no
    /// older than the one just counted, else only the days a save changed, and
    /// none that read has already.
    mutating func end(_ uri: String) -> Waiting? {
        guard let began = running.removeValue(forKey: uri), var next = waiting.removeValue(forKey: uri) else { return nil }
        if next.began >= began {
            next.before = nil
            return next
        }
        return next.saved.map { $0 >= began } == true ? next : nil
    }
}
