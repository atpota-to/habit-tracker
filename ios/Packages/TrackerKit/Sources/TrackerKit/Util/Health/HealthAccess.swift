// The seam to HealthKit's status calls (25 §9.4, §9.7; 00 §3.17).
//
// TrackerKit knows nothing of HealthKit (00 §6.3), so what the link sheet,
// the tracker's Apple Health section and the store need to know of Apple
// Health's permission comes through this protocol. The app's
// `HealthAccessProbe` implements it (`Platform/Health/`); tests and
// previews pass a fake.

/// What Apple Health says of this app's access, asked by metric id
/// (`HealthMetric`), never by a HealthKit type.
///
/// It can answer for saving and cannot for reading: iOS does not say
/// whether a read was allowed, and a refused read looks the same as no
/// data (25 §2.1). So there is no "may read" here.
public protocol HealthAccess: Sendable {
    /// Whether this device has Apple Health at all. False on a Mac running
    /// the iPad app, where every entry point is hidden (25 §8).
    func isAvailable() -> Bool

    /// Whether Apple Health would show its sheet if the app asked to read
    /// and save these metrics now. `unknown` when the question itself
    /// failed, which the link sheet treats as "it would" (25 §4.5).
    func requestStatus(read: Set<String>, save: Set<String>) async -> HealthRequestStatus

    /// Whether the app may save these metrics: `notApplicable` when none
    /// of them has a type to save, `allowed` when every such type is
    /// allowed, else `denied` when any is refused, else `notDetermined`
    /// (25 §9.7).
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus

    /// For each metric whose history the person limited, the first whole
    /// local day Apple Health shares, as a day key in `cal`'s zone. A
    /// metric with no limit, and one that was refused, has no entry: the
    /// two cannot be told apart (25 §9.7).
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String]
}
