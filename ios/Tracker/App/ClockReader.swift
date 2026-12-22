// The one running clock and how long it has run (docs/ios/port/
// 12-screens-trackers.md §1.4; `src/hooks/useTrackerClock.js`): it ticks each
// second while a clock runs and not at all otherwise.
//
//     ClockReader { clock in
//         Text(DurationText.formatDuration(today + Double(clock.liveFor(tracker.uri))))
//     }
//
// Keep it round the reading that ticks, not the page. `ClockActions` has the
// clock's writes.

import SwiftUI
import TrackerKit

/// The clock at one second.
nonisolated struct ClockReading: Sendable, Hashable {
    /// nil: none runs.
    var running: RunningClock?
    /// Whole seconds since it was started; 0 when none runs.
    var liveSeconds: Int

    /// The seconds to count toward this tracker's day: 0 unless the clock runs
    /// on it.
    func liveFor(_ uri: String?) -> Int { running != nil && running?.trackerUri == uri ? liveSeconds : 0 }
}

struct ClockReader<Content: View>: View {
    /// Reads the clock of this tracker alone: one running elsewhere doesn't tick
    /// here. nil reads whichever runs.
    private let uri: String?
    private let content: (ClockReading) -> Content
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    init(of uri: String? = nil, @ViewBuilder content: @escaping (ClockReading) -> Content) {
        self.uri = uri
        self.content = content
    }

    var body: some View {
        let running = store.runningTimer
        let ticks = running != nil && (uri == nil || running?.trackerUri == uri)
        // One shape for both, so a clock that starts or stops never makes the
        // content over.
        TimelineView(ClockTicks(isRunning: ticks)) { _ in
            content(ClockReading(running: running, liveSeconds: running.map {
                Clocks.elapsedSeconds($0.startedAt, now: clock.now(), cal: clock.cal)
            } ?? 0))
        }
    }
}

/// Every second while a clock runs, once when none does.
nonisolated private struct ClockTicks: TimelineSchedule {
    let isRunning: Bool

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var next: Date? = start
        // In Always On and Low Power the system asks for fewer.
        let step: TimeInterval = mode == .lowFrequency ? 60 : 1
        return AnyIterator {
            defer { next = isRunning ? next?.addingTimeInterval(step) : nil }
            return next
        }
    }
}
