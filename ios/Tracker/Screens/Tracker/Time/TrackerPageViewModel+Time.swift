// A timer's own part of its page (docs/ios/port/12-screens-trackers.md §8.1;
// `TimeParts.jsx`, `ReconcileCard.jsx`, `TimeFoot.jsx`): what its sessions and
// the running clock come to, and what each press writes. The figures and words
// are `TimeTracking`'s and `ClockWords`'.

import SwiftUI
import TrackerKit

extension TrackerPageViewModel {
    private var time: TimeTracking {
        TimeTracking(cal: clock.cal, dates: Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)))
    }

    // MARK: - The running clock

    /// Whichever clock runs, as this timer's page says it; nil with none.
    func clockModel(_ reading: ClockReading, on t: TrackerRef) -> ClockModel? {
        guard var model = time.clockModel(reading.running, trackers: store.trackers, trackerUri: t.uri, now: clock.now()) else { return nil }
        model.seconds = reading.liveSeconds
        return model
    }

    /// Drops the clock without logging it. Its section goes with it, so Start
    /// takes VoiceOver.
    func discardClock(_ running: RunningClock, seconds: Int) {
        store.cancelClock()
        toasts.push(ClockWords.discarded(seconds: seconds), .info, ttl: .seconds(6),
                    action: ToastAction(label: "Undo") { [store] in store.restoreClock(running) })
        router.focus.focusFoot()
    }

    // MARK: - A clock stopped on two devices

    /// This timer's double stops, read from its sessions as they are now: one
    /// deleted from Today leaves its card, or ends it.
    func conflicts(of t: TrackerRef) -> [ConflictChoice] {
        TimeTracking.liveConflicts(store.timerConflicts, trackerUri: t.uri, entries: entries(of: t)).map(time.conflictChoice)
    }

    /// Keeps one stop of a session and deletes the others. False when the one
    /// picked has gone since: then nothing is written.
    func keep(_ option: ConflictOption, of conflict: ConflictChoice, on t: TrackerRef) -> Bool {
        guard entries(of: t).contains(where: { JSText.utf8Equal($0.rkey, option.value) }),
              store.resolveTimerConflict(trackerUri: t.uri, drop: conflict.dropFor(option.value), keep: option.value).ok
        else { return false }
        toasts.push(ClockWords.kept(option), .success, ttl: .seconds(3))
        return true
    }

    // MARK: - Its sessions

    /// This week's time by category, the running session counted as it runs.
    func weekByCategory(_ t: TrackerRef, _ entries: [EntryRef], clock reading: ClockReading) -> [HBarSegment] {
        time.weekByCategory(entries, now: clock.now(), running: reading.running, trackerUri: t.uri)
            .map { HBarSegment(title: $0.label, value: $0.seconds, display: $0.display) }
    }

    func todaySessions(_ entries: [EntryRef], now: Date) -> [SessionRow] { time.todaySessions(entries, now: now) }

    // MARK: - The foot

    /// The category control and the button beside it.
    struct TimeFoot: Hashable {
        /// Its clock runs.
        var isRunning: Bool
        /// Empty for a timer without categories.
        var choices: [CategoryChoice]
        /// The running session's category, or the next one's; "" is none.
        var category: String
        var categoryLabel: String
        var pressLabel: String
        var addPastLabel: String
    }

    /// - Parameter picked: The category chosen here for the next session.
    func timeFoot(_ t: TrackerRef, picked: String?) -> TimeFoot {
        let name = t.tracker.name, categories = t.tracker.categories ?? []
        let running = store.runningTimer.flatMap { JSText.utf8Equal($0.trackerUri, t.uri) ? $0 : nil }
        let category = running.map { $0.category ?? "" }
            ?? TimeTracking.startCategory(categories, picked: picked, last: clocks.lastCategory(of: t))
        return TimeFoot(
            isRunning: running != nil,
            choices: categories.isEmpty ? [] : TimeTracking.categoryChoices(categories, current: running?.category),
            category: category, categoryLabel: ClockWords.categoryLabel(name, isRunning: running != nil),
            pressLabel: ClockWords.pressLabel(name, isRunning: running != nil, category: category),
            addPastLabel: "Add past session for \(name.isEmpty ? "this tracker" : name)")
    }

    /// Start or Stop. One started here is the timer this device started last.
    func press(_ foot: TimeFoot, on t: TrackerRef) {
        if foot.isRunning {
            clocks.stop()
        } else {
            clocks.remember(t)
            clocks.start(t, category: foot.category.isEmpty ? nil : foot.category)
        }
    }
}
