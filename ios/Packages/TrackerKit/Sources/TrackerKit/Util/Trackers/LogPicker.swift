// The log sheet opened on no tracker (docs/ios/port/11-screens-home-checkin.md
// §8.1; `src/screens/log/LogSheet.jsx#pickerEmpty`, `emptyWords`): the
// trackers that take an entry by hand, or why there are none, and the way on.

import Foundation

/// The sheet opened on no tracker: which one? (11 §8.1)
public struct LogPicker: Sendable, Hashable {
    /// Why there is nothing to pick.
    public enum Empty: String, Sendable, Hashable, CaseIterable {
        /// The first load failed.
        case failed
        /// Offline, and this device has never read the account.
        case unloaded
        /// The live ones log themselves, are projects or are added on their
        /// pages.
        case itself
        /// Every tracker is put away.
        case archived
        /// There are no trackers (`'none'`).
        case noTrackers = "none"
    }

    /// The ones that take an entry by hand.
    public private(set) var trackers: [TrackerRef] = []
    /// nil when there is something to pick.
    public private(set) var empty: Empty?
    /// The list is known, so an empty one can be said; until then rows load.
    public private(set) var ready = false
    /// The line in place of the list.
    public private(set) var words = ""
    public private(set) var online = true

    init() {}

    public init(_ r: LogSheetState.Reading) {
        let all = r.context.trackers
        let loadedOnce = r.load.settledAt != nil || r.load.loadedAt != nil || !all.isEmpty || r.checkinsKnown
        trackers = TrackerPageLog.loggableTrackers(all, device: { r.health[$0] })
        online = r.online
        ready = r.load.status == .ready && (loadedOnce || !online)
        empty = Self.empty(all, health: r.health, failed: r.load.status == .error,
                           unloaded: r.load.status == .ready && !loadedOnce && !online)
        words = empty.map { Self.words($0, all, online: online) } ?? ""
    }

    /// The first load is out, so rows will come.
    public var isLoading: Bool { trackers.isEmpty && !ready && empty != .failed && empty != .unloaded }
    /// The sheet's description; none when the line below says why instead.
    var detail: String { empty != nil && (ready || empty == .failed) ? "" : "Pick a tracker." }

    public var offersRetry: Bool { empty == .failed && online }
    public var offersArchived: Bool { empty == .archived }
    public var offersNew: Bool { ready && (empty == .noTrackers || empty == .itself) }

    /// `pickerEmpty(trackers, { failed, unloaded })`.
    static func empty(_ trackers: [TrackerRef], health: [String: HealthDeviceEntry] = [:], failed: Bool,
                      unloaded: Bool) -> Empty? {
        if !TrackerPageLog.loggableTrackers(trackers, device: { health[$0] }).isEmpty { return nil }
        if failed { return .failed }
        if unloaded { return .unloaded }
        if trackers.contains(where: { !jsTruthy($0.value["archivedAt"]) }) { return .itself }
        return trackers.isEmpty ? .noTrackers : .archived
    }

    /// `emptyWords(reason, trackers, { online })`.
    static func words(_ empty: Empty, _ trackers: [TrackerRef], online: Bool = true) -> String {
        switch empty {
        case .failed:
            return online ? "Your trackers didn’t load. Check the connection and try again."
                : "Your trackers didn’t load. They load when you’re back online."
        case .unloaded: return "Your trackers haven’t loaded on this device yet. Connect once to load them."
        case .archived:
            return "\(trackers.count == 1 ? "Your tracker is" : "Every tracker is") archived. Unarchive one to log it here again."
        case .itself:
            let live = trackers.filter { !jsTruthy($0.value["archivedAt"]) }
            let projects = live.count { $0.substrate == .project }, libraries = live.count { Library.libraryOf($0) != nil }
            if projects == live.count { return "Your projects are ticked step by step on their pages, so there’s nothing to log here." }
            if libraries == live.count { return "Your books and films are added on their own pages, so there’s nothing to log here." }
            if libraries > 0 { return "Your trackers log themselves, or are kept on their own pages, so there’s nothing to log here." }
            if projects > 0 { return "Your trackers log themselves, or are projects ticked on their pages, so there’s nothing to log by hand." }
            return "Your trackers log themselves, so there’s nothing to log by hand."
        case .noTrackers: return "No tracker takes an entry by hand yet. Make one, then log it here."
        }
    }
}
