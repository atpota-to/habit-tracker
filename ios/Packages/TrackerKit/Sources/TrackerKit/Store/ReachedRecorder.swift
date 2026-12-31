// Writes down what a tracker reached (docs/ios/port/02-store.md §2.24;
// `src/app/effects/GoalWatcher.jsx`, D-44), each time the account's records
// change: what is new since the last look is worked out by `Reached`. The web
// does it in the watcher that says it; here that one runs only while there is a
// window, and a goal can be reached by a log Siri makes with none.
//
// Where things stand at the first look is never written down. What a load
// brought in is, unless whoever logged it has done it: a log made by an agent
// reaches a goal like any other.
//
// It reads the stored entries, not what Apple Health adds to a page: the list is
// public, and those figures stay on this device (00 C-305).

import Foundation

@MainActor public final class ReachedRecorder {
    private let store: TrackerStore
    private let watch = SocialWatch()
    private let memory = Completions.Memory()
    /// Where things stood at the last look, and whose they were.
    private var latest: (did: String, snapshot: CompletionSnapshot)?

    public init(_ store: TrackerStore) { self.store = store }

    private struct Seen: Equatable {
        var did: String?, status: LoadStatus, trackers: [RepoRecord], entries: Int, partsState: PartsState, viewer: UnitsViewer
    }

    /// From here on, for as long as the app runs.
    public func follow() {
        guard !watch.isRunning else { return }
        watch.follow({ [store] in
            _ = store.entriesByTracker
            return Seen(did: store.did, status: store.status, trackers: store.trackers, entries: store.entriesRevision,
                        partsState: store.partsState, viewer: store.unitsViewer)
        }) { [weak self] _ in self?.look() }
    }

    private func look() {
        guard let did = store.did else { return latest = nil }
        guard store.status == .ready else { return }
        let before = latest.flatMap { $0.did == did ? $0.snapshot : nil }
        let cal = store.clock.cal, now = store.clock.now(), trackers = store.trackers, entries = store.entriesByTracker
        let engine = GoalEngine(cal: cal, viewer: store.unitsViewer)
        let after = Completions(engine: engine, project: ProjectModel(engine: engine, log: .silent), metrics: Metrics(cal: cal))
            .snapshot(trackers, entries, now: now, partsState: store.partsState, prev: before, memory: memory)
        latest = (did, after)
        for change in Reached(engine: engine).changes(before: before, after: after, trackers: trackers, entries: entries, now: now) {
            store.recordReached(change.uri, change.reached)
        }
    }
}
