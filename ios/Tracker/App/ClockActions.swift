// The clock's two writes with their words (docs/ios/port/12-screens-trackers.md
// §1.4, C-76; `hooks/useTrackerClock.js#startClockWithToast`,
// `#stopClockWithToast`): every stop says what it logged. Home, a tracker's
// row, its page, the check-in's time card and the strip all start and stop
// through here.

import Observation
import TrackerKit

@MainActor @Observable final class ClockActions {
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let clock: any StoreClock
<<<<<<< HEAD
    /// Told of each clock started and stopped by hand: Siri learns from them,
    /// and the Live Activity follows (21 §9, C-73).
    @ObservationIgnored var didStart: ((_ tracker: RepoRecord, _ category: String?) -> Void)?
    @ObservationIgnored var didStop: (() -> Void)?
=======
    /// Which timer this device started last.
    @ObservationIgnored private let memory: ClockMemory
>>>>>>> claude/ios-app-build

    init(store: TrackerStore, toasts: ToastCenter, clock: any StoreClock, memory: ClockMemory) {
        self.store = store
        self.toasts = toasts
        self.clock = clock
        self.memory = memory
    }

    /// Stops the running clock: "Logged 1h 06m of Reading". nil when none runs
    /// or it had nothing to log.
    @discardableResult
    func stop() -> OkResult? {
        guard let running = store.runningTimer else { return nil }
        let seconds = elapsed(running)
        let result = store.stopClock()
        if store.runningTimer != running { didStop?() }
        if result?.ok == true {
            toasts.push("Logged \(DurationText.formatDurationPadded(Double(seconds))) of \(name(of: running))", .success, ttl: .milliseconds(2500))
        }
        return result
    }

    /// Starts a tracker's clock in its last session's category. One clock runs
    /// at a time, so one running on another tracker is stopped and logged first.
    @discardableResult
    func start(_ tracker: RepoRecord) -> OkResult? { start(tracker, category: lastCategory(of: tracker)) }

    /// The same in `category`; nil is no category.
    @discardableResult
    func start(_ tracker: RepoRecord, category: String?) -> OkResult? {
        guard !tracker.uri.isEmpty else { return nil }
        let other = store.runningTimer.flatMap { $0.trackerUri == tracker.uri ? nil : $0 }
        let seconds = other.map(elapsed) ?? 0
        let prior = store.startClock(tracker, category: category)
        if store.runningTimer?.trackerUri == tracker.uri { didStart?(tracker, category) }
        if let other, prior?.ok == true {
            let name = tracker.tracker.name.isEmpty ? "This tracker" : tracker.tracker.name
            toasts.push("Logged \(DurationText.formatDurationPadded(Double(seconds))) of \(self.name(of: other)). \(name) is running now.",
                        .success, ttl: .milliseconds(3500))
        }
        return prior
    }

    /// `lastCategoryFor`: the tracker's last session's category, if it still
    /// has it.
    func lastCategory(of tracker: RepoRecord) -> String? {
        let categories = tracker.tracker.categories ?? []
        guard !categories.isEmpty else { return nil }
        return store.entries(for: tracker.uri).lazy.reversed()
            .compactMap { $0.value["choice"]?.stringValue }.first { !$0.isEmpty && categories.contains($0) }
    }

    /// Remembers `tracker` as the timer started last on this device, as Start on
    /// its own page does.
    func remember(_ tracker: RepoRecord) { memory.writeLastClock(did: store.did, uri: tracker.uri) }

    private func elapsed(_ running: RunningClock) -> Int {
        Clocks.elapsedSeconds(running.startedAt, now: clock.now(), cal: clock.cal)
    }

    private func name(of running: RunningClock) -> String {
        let name = store.tracker(byUri: running.trackerUri)?.tracker.name ?? ""
        return name.isEmpty ? "the other tracker" : name
    }
}
