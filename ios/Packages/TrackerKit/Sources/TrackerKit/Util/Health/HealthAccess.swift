// The seam to HealthKit's status calls (docs/ios/port/25-health-opt-in.md
// §9.4): the app's `HealthAccessProbe` implements it. Metric ids go in, never
// HealthKit types, and no figure comes out.

import Foundation

public protocol HealthAccess: Sendable {
    /// Is there Apple Health here at all? (false on a Mac)
    func isAvailable() -> Bool

    /// Would Apple Health show its sheet for these? `.unknown` when it can't
    /// say. `workouts` names what each workout tracker reads beyond the
    /// workout itself.
    func requestStatus(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads]) async -> HealthRequestStatus

    /// May the app save these? What it may read is never known.
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus

    /// The first whole local day shared, by metric id, for each metric whose
    /// history is limited.
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String]
}
