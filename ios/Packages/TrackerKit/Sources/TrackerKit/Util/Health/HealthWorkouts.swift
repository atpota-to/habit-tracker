// Workouts from Apple Health (docs/ios/port/20-healthkit.md §7.6). So far the
// one rule the link sheet and the review screen need: which tracker reads a
// sport on this device (C-232). The plan that turns workouts into rows joins
// it with the sync engine.

import Foundation

public enum HealthWorkouts {
    /// The workout tracker that reads Apple Health for `sport` on this device,
    /// so two of one sport never show the same workouts: of the trackers whose
    /// link reads workouts, the one linked first, then the first by URI. A
    /// link with no `linkedAt` goes after every dated one. `links` holds the
    /// links in force here (`HealthGate.effectiveLink`) by tracker URI; leave
    /// out a tracker this device doesn't sync, and an archived one.
    public static func reader(sport: SportID, trackers: [TrackerRef], links: [String: HealthLink]) -> String? {
        var first: (linkedAt: String?, uri: String)?
        for t in trackers {
            guard Workout.storedSportOf(t) == sport.rawValue, let link = links[t.uri],
                  link.metric == HealthMetric.workout.rawValue, link.direction == .read || link.direction == .both
            else { continue }
            let next = (linkedAt: link.linkedAt, uri: t.uri)
            if let f = first, !isBefore(next, f) { continue }
            first = next
        }
        return first?.uri
    }

    /// `linkedAt` is `Date#toISOString`'s text, so byte order is time order.
    private static func isBefore(_ a: (linkedAt: String?, uri: String), _ b: (linkedAt: String?, uri: String)) -> Bool {
        let (x, y) = (a.linkedAt ?? "~", b.linkedAt ?? "~")
        if !JSText.utf8Equal(x, y) { return x.utf8.lexicographicallyPrecedes(y.utf8) }
        return a.uri.utf8.lexicographicallyPrecedes(b.uri.utf8)
    }
}
