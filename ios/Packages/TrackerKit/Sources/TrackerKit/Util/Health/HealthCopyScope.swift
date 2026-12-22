// What a copied workout puts where (docs/ios/port/25-health-opt-in.md §2.6,
// C-230): the columns in the entry, the columns in the row's private part, and
// the route. Worked out from the tracker, shown in the copy confirmation and
// kept in its receipt, so a setting changed later that would copy more, or
// further, waits until the person agrees again.
//
// Heart rate is never in a scope: Apple Health's `hr` and `hrMax` are shown on
// this device only, whatever the column's own visibility.

import Foundation

/// How far a workout's route goes: nowhere, the row's private part, or the
/// public entry.
public enum HealthCopyRoute: String, Sendable, Hashable, Codable, Comparable {
    case off, part, entry

    private var reach: Int {
        switch self {
        case .off: 0
        case .part: 1
        case .entry: 2
        }
    }

    public static func < (a: HealthCopyRoute, b: HealthCopyRoute) -> Bool { a.reach < b.reach }
}

/// What a workout tracker's link reads beyond the workout itself, which the
/// app turns into the types it asks Apple Health for.
public struct HealthWorkoutReads: Sendable, Hashable {
    /// `Workout.sports`' id.
    public var sport: String
    /// The columns turned on that Apple Health fills, heart rate included
    /// (read and shown here, never copied).
    public var columns: [String]
    /// Its routes are on.
    public var route: Bool

    public init(sport: String, columns: [String], route: Bool) {
        self.sport = sport
        self.columns = columns
        self.route = route
    }

    /// Does it ask for the heart rate type?
    public var readsHeartRate: Bool { columns.contains { WorkoutKey(rawValue: $0).map(HealthCopyScope.isHeartRate) ?? false } }
}

public struct HealthCopyScope: Sendable, Hashable, Codable {
    /// The columns whose figures go into the entry, in `Workout.keys` order.
    public var entry: [String]
    /// The columns that go to the row's private part, in the same order.
    public var part: [String]
    public var route: HealthCopyRoute

    public init(entry: [String], part: [String], route: HealthCopyRoute) {
        self.entry = entry
        self.part = part
        self.route = route
    }

    static func isHeartRate(_ key: WorkoutKey) -> Bool { key == .hr || key == .hrMax }

    /// The columns a copy carries for this sport: distance, moving time,
    /// elevation, calories, and a ride's cadence (a run's, in steps, isn't
    /// read). Never heart rate.
    public static func copied(sport: String) -> [String] {
        filled(sport: sport).filter { !isHeartRate($0) }.map(\.rawValue)
    }

    /// The columns Apple Health fills for this sport, in `Workout.keys` order.
    private static func filled(sport: String) -> [WorkoutKey] {
        Workout.keys.filter { $0 != .cadence || JSText.utf8Equal(sport, SportID.ride.rawValue) }
    }

    /// The scope of a tracker as it is now; nil for anything but a workout
    /// tracker. In a space every copied column is in the entry (which is in
    /// the space), and there is no route.
    public static func of(tracker: TrackerRef) -> HealthCopyScope? {
        guard let on = columnsOn(tracker) else { return nil }
        let copied = on.filter { !isHeartRate($0) }.map(\.rawValue)
        let hidden = Set(FieldPrivacy.privateFieldKeys(tracker))
        let route: HealthCopyRoute = switch FieldPrivacy.routeVisibility(tracker) {
        case .public: .entry
        case .private: .part
        case nil: .off
        }
        return HealthCopyScope(entry: copied.filter { !hidden.contains($0) }, part: copied.filter(hidden.contains),
                               route: route)
    }

    /// What its link reads; nil for anything but a workout tracker.
    public static func reads(tracker: TrackerRef) -> HealthWorkoutReads? {
        guard let on = columnsOn(tracker) else { return nil }
        return HealthWorkoutReads(sport: Workout.storedSportOf(tracker) ?? "", columns: on.map(\.rawValue),
                                  route: FieldPrivacy.routeVisibility(tracker) != nil)
    }

    /// A workout tracker's columns that Apple Health fills, in `Workout.keys`
    /// order whatever order the record has them in.
    private static func columnsOn(_ tracker: TrackerRef) -> [WorkoutKey]? {
        guard Workout.isWorkout(tracker) else { return nil }
        let on = Set(Workout.orderedColumns(tracker).compactMap { $0["key"]?.stringValue })
        return filled(sport: Workout.storedSportOf(tracker) ?? "").filter { on.contains($0.rawValue) }
    }

    /// Does this scope, which was agreed, cover `now`? Only when `now` puts
    /// nothing anywhere this didn't: a column made private or turned off is
    /// covered, one made public or turned on isn't.
    public func covers(_ now: HealthCopyScope) -> Bool {
        let agreed = Set(entry)
        return now.route <= route && agreed.isSuperset(of: now.entry) && agreed.union(part).isSuperset(of: now.part)
    }
}
