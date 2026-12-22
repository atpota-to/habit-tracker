// The store's plain types (docs/ios/port/02-store.md §3.2).

import Foundation

/// The running clock: the `to.atpota.tracker.timer/self` record's value, or,
/// for a tracker in a space, this device's own. `category` and `note` are nil
/// for none.
public struct RunningClock: Codable, Sendable, Hashable {
    public var trackerUri: String
    /// When it started, as `toISOString` prints it.
    public var startedAt: String
    public var category: String?
    public var note: String?

    public init(trackerUri: String, startedAt: String, category: String? = nil, note: String? = nil) {
        self.trackerUri = trackerUri
        self.startedAt = startedAt
        self.category = category
        self.note = note
    }
}
