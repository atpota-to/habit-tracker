// The one tap a tracker's row offers, bound to the store, the clock and the
// sheets (docs/ios/port/12-screens-trackers.md §2.5; `src/hooks/useOneTap.js`):
// Trackers, its board and Home's Today press through here. What the button says
// is TrackerKit's `OneTap`; the clock's words are `ClockActions`'.
//
//     @OneTapModel private var oneTap
//     if let tap = oneTap.action(for: tracker, now: now) { Button(tap.ariaLabel) { oneTap.press(tap, on: tracker) } }

import SwiftUI
import TrackerKit

@MainActor struct OneTapViewModel {
    let store: TrackerStore
    let clocks: ClockActions
    let router: AppRouter
    let clock: any StoreClock
    /// This device's Apple Health links; nil without them.
    var health: HealthDeviceStore?

    /// nil for one that takes nothing from a row: archived, or filled in by
    /// another app or by Apple Health.
    func action(for t: TrackerRef, now: Date) -> OneTapAction? {
        OneTap.action(for: t, entries: store.readEntries(for: t.uri), running: store.runningTimer, device: health?.entry(t.uri),
                      now: now, cal: clock.cal, locale: clock.locale)
    }

    /// The store plays the haptic; the clock says what it logged.
    func press(_ tap: OneTapAction, on t: TrackerRef) {
        switch tap.kind {
        case .toggle: store.tapToggle(t, entries: store.readEntries(for: t.uri))
        case .step: store.stepCounter(t, delta: tap.step ?? 1)
        // One running elsewhere is stopped and logged first.
        case .start: clocks.start(t)
        case .stop: clocks.stop()
        case .sheet: openLog(t)
        case .library: router.overlays.openLibrarySheet(t.uri)
        case .open: router.openTracker(t.uri)
        }
    }

    /// The log sheet, whatever the row's own tap is.
    func openLog(_ t: TrackerRef) { router.overlays.openLogSheet(trackerUri: t.uri) }
}

/// `OneTapViewModel` over what the app put in the environment.
@propertyWrapper struct OneTapModel: DynamicProperty {
    @Environment(TrackerStore.self) private var store
    @Environment(ClockActions.self) private var clocks
    @Environment(AppRouter.self) private var router
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(\.storeClock) private var clock

    var wrappedValue: OneTapViewModel {
        OneTapViewModel(store: store, clocks: clocks, router: router, clock: clock, health: health)
    }
}
