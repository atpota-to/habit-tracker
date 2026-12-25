// Pause check-ins (docs/ios/port/11-screens-home-checkin.md §6;
// `Checkins.jsx#PauseAll`): the day they come back, and the two buttons.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class PauseCheckinsViewModel {
    /// The day picked: a week from the day the page was opened, at first.
    var day: Date { didSet { error = nil } }
    private(set) var error: String?
    private(set) var isBusy = false

    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let clock: any StoreClock

    init(store: TrackerStore, toasts: ToastCenter, clock: any StoreClock) {
        self.store = store
        self.toasts = toasts
        self.clock = clock
        day = clock.cal.addingDays(7, to: clock.cal.startOfDay(clock.now()))
    }

    private var setup: CheckinSetup { CheckinSetup(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)) }

    /// The first day they can come back.
    func firstDay(at now: Date) -> Date { clock.cal.addingDays(1, to: clock.cal.startOfDay(now)) }

    /// "All of them are paused until Sunday 26 October."; nil while they aren't.
    func pausedLine(at now: Date) -> String? {
        let state = setup.pauseState(store.checkins.map { CheckinsValue(raw: $0.value) }, now: now)
        return state.paused ? "All of them are paused until \(setup.untilWords(state.until, now: now))." : nil
    }

    func pause() async {
        let now = clock.now(), key = clock.cal.dayKey(day)
        // A page left open overnight can still offer today.
        guard key >= setup.dayAfter(now), let end = setup.pauseEnd(for: key) else { return error = "Pick a day after today." }
        error = nil
        isBusy = true
        defer { isBusy = false }
        if await store.pauseCheckins(until: end).ok {
            toasts.push("Check-ins are paused until \(setup.untilWords(end, now: now)).")
        }
    }

    func resume() async {
        isBusy = true
        defer { isBusy = false }
        let did = store.did
        await store.resumeCheckins()
        // Another account came in meanwhile: this one's news isn't theirs.
        guard store.did == did else { return }
        toasts.push("Check-ins are back on.")
    }
}
