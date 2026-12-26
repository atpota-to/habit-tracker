// What the app's intent service reads of the store that no screen does
// (docs/ios/port/21-appintents-siri.md §3.5, §7.8, §11.2).

import Foundation

public extension TrackerStore {
    /// The running clock as the Live Activity, the controls and Siri have it;
    /// nil when none runs, or one whose tracker isn't here to name.
    var clockSnapshot: RunningClockSnapshot? {
        guard let running = runningTimer, let tracker = tracker(byUri: running.trackerUri),
              let startedAt = JSDate.parse(running.startedAt, cal: clock.cal) else { return nil }
        return RunningClockSnapshot(trackerID: tracker.uri, trackerName: tracker.tracker.name, category: running.category,
                                    startedAt: startedAt, labelID: TrackerLabels.colorIdOf(tracker))
    }

    /// The streak a tracker's goal is on, from what may be said without
    /// unlocking.
    func streakReading(of tracker: RepoRecord, now: Date) -> StreakReading {
        StreakReading(tracker, entries: glanceEntriesByTracker[tracker.uri] ?? [], now: now, cal: clock.cal)
    }

    /// The trackers of the area a Focus shows on Home; nil shows every one: with
    /// no area, one that is gone or another account's, or one with nothing in
    /// it to log.
    func trackers(inFocusArea uri: String?) -> Set<String>? {
        guard let uri, let folder = folders.first(where: { $0.uri == uri }), Areas.isAreaFolder(folder, did: did) else { return nil }
        let live = Set(trackers.lazy.filter { !$0.tracker.isArchived }.map(\.uri))
        let shown = live.intersection(FolderSnapshot(folder, areaMembers(of: folder)).memberIDs)
        return shown.isEmpty ? nil : shown
    }

    /// Another app fills it in, rather than Apple Health.
    func isFilledByApp(_ tracker: RepoRecord) -> Bool { isConnected(tracker) }
}
