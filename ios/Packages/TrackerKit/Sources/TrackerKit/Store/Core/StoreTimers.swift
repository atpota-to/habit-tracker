// The small stores' timers: JS `setTimeout`, `clearTimeout` and the clock a
// held toast measures itself by (`toastStore.js`, `syncStore.js`,
// `checkinDevice.js#settleDeviceSignOut`). Everything runs on the main
// actor, as the page's timers run on its one thread: a timer cancelled
// before it fires never fires. A test passes a clock it moves by hand.

import Foundation

/// A pending timer.
@MainActor struct StoreTimer {
    /// `clearTimeout`: nothing after it has fired, or twice.
    let cancel: @MainActor () -> Void
}

@MainActor protocol StoreTimers: AnyObject {
    /// A steady reading that never goes back; only differences mean anything.
    var now: Duration { get }
    /// `Math.random()`: how far over its time a wait may run, so that many
    /// phones don't ask at once.
    var spread: Double { get }
    /// `setTimeout(fire, delay)`.
    func after(_ delay: Duration, _ fire: @escaping @MainActor () -> Void) -> StoreTimer
}

/// Real time. The clock runs on while the device sleeps, so a toast whose
/// time passed in the background is gone when the app comes back.
@MainActor final class SystemStoreTimers: StoreTimers {
    private let start = ContinuousClock.now

    var now: Duration { start.duration(to: .now) }
    var spread: Double { .random(in: 0 ..< 1) }

    func after(_ delay: Duration, _ fire: @escaping @MainActor () -> Void) -> StoreTimer {
        let task = Task { @MainActor in
            try? await Task.sleep(for: delay, clock: .continuous)
            // Cancelled while asleep, or after waking and before its turn.
            guard !Task.isCancelled else { return }
            fire()
        }
        return StoreTimer { task.cancel() }
    }
}
