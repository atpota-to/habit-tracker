// `Your week` on You (docs/ios/port/22-foundation-models.md §11.3): the last
// whole week in figures, and the sentences the on-device model wrote of it,
// kept on this device so they are written once. Nothing of either is a record.

import Foundation

public extension TrackerStore {
    /// Last week, as it is now. nil until the first load has settled: what this
    /// device held may be short of what another has logged, and of the private
    /// values. One that failed leaves what is held.
    func lastWeek() -> WeekFacts? {
        guard did != nil, settledAt != nil else { return nil }
        return WeekFacts(
            ProjectContext(trackers: trackers, entriesByTracker: typedEntriesByTracker, partsState: partsState),
            checkins: checkins?.checkins, occurrences: checkinRecords.map(OccurrenceRecord.init), now: clock.now(), cal: clock.cal,
            locale: clock.locale, viewer: unitsViewer)
    }

    /// What was written of it; nil when nothing was, or its figures have
    /// changed since.
    func keptReflection(of facts: WeekFacts) -> WeekReflection? {
        guard let did, let kept = snapshots.week(did: did), kept.isOf(facts) else { return nil }
        return kept.reflection
    }

    func keep(_ reflection: WeekReflection, of facts: WeekFacts) {
        guard let did, mayWrite(did) else { return }
        snapshots.keepWeek(KeptReflection(reflection, of: facts), did: did)
    }
}
