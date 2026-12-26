// How far back Apple Health fills this account's trackers in (docs/ios/port/
// 26-health-history.md §5.3, §6.1): what the "How far back?" step is asked
// with, and the past being read and copied.
//
// THE CONTRACT FIRST (§6.1). Nothing is asked or held here, and no past is
// read or copied by it: `applyHealth`'s first read and `copyHealthPast` do
// what they did.

import Foundation

public extension TrackerStore {
    /// What the step opens with; nil when Apple Health couldn't be asked, or
    /// didn't answer in three seconds. `first` is nil when it shares nothing
    /// before the start.
    func healthPast(_ choice: HealthChoice, for tracker: TrackerRef) async -> HealthPastStep? { nil }

    /// The workouts from before the start; nil when they couldn't be read.
    func healthPastWorkouts(for tracker: TrackerRef) async -> [HealthPastWorkout]? { nil }

    /// Copies none of a tracker's past while a sheet about it is open: called
    /// before `healthPast`, and let go once the sheet has closed. Holds are
    /// counted.
    func holdHealthPast(_ trackerURI: String) {}
    func releaseHealthPast(_ trackerURI: String) {}

    /// "Stop copying earlier days", with its toast.
    func stopHealthPast(_ trackerURI: String) {}
}
