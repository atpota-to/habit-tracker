// Try again on a card that says something didn't load
// (docs/ios/port/11-screens-home-checkin.md §2.16; `hooks/useLoadRetry.js`).
// A screen holds one while it can show such a card, says each time whether the
// card is up, and keys the card by `attempt`, so one that fails again is a new
// card and is announced again.

import Observation
import SwiftUI
import TrackerKit

@MainActor @Observable final class LoadRetry {
    /// The read this Try again asked for is running.
    private(set) var pressing = false
    /// How many of them have come back.
    private(set) var attempt = 0
    @ObservationIgnored private let center: LoadErrorCenter
    @ObservationIgnored private let retry: @MainActor () async throws -> Void
    @ObservationIgnored private var isRegistered = false
    /// The button that was pressed has gone, or will: focus goes to what comes.
    @ObservationIgnored private var holdsFocus = false

    /// - Parameter retry: usually `store.refresh()`. What it throws is the
    ///   card's to say: it is still up.
    init(center: LoadErrorCenter, retry: @escaping @MainActor () async throws -> Void) {
        self.center = center
        self.retry = retry
    }

    convenience init(center: LoadErrorCenter, store: TrackerStore) {
        self.init(center: center) { [weak store] in await store?.refresh() }
    }

    /// Busy while the store's own load runs again too: the button stays, and
    /// keeps focus.
    func isBusy(storeRetrying: Bool) -> Bool { pressing || storeRetrying }

    func press() {
        guard !pressing else { return }
        pressing = true
        holdsFocus = true
        Task {
            try? await retry()
            pressing = false
            attempt += 1
        }
    }

    /// Whether focus is still to be put somewhere after a press: on Try again
    /// if its card is up again, on the page's title when it isn't. Once a press.
    func takeFocus() -> Bool {
        defer { holdsFocus = false }
        return holdsFocus
    }

    /// The toast stands aside while the card is up, and while its read runs again.
    func cardShown(_ shown: Bool, storeRetrying: Bool) {
        let holds = shown || isBusy(storeRetrying: storeRetrying)
        guard holds != isRegistered else { return }
        isRegistered = holds
        if holds { center.register() } else { center.unregister() }
    }

    isolated deinit {
        if isRegistered { center.unregister() }
    }
}

private struct LoadErrorCard: ViewModifier {
    @Environment(LoadErrorCenter.self) private var center
    let shown: Bool
    @State private var isRegistered = false

    func body(content: Content) -> some View {
        content
            .onAppear { set(shown) }
            .onChange(of: shown) { set(shown) }
            .onDisappear { set(false) }
    }

    private func set(_ holds: Bool) {
        guard holds != isRegistered else { return }
        isRegistered = holds
        if holds { center.register() } else { center.unregister() }
    }
}

extension View {
    /// This screen says itself that the account didn't load, while `shown`
    /// (`useLoadErrorCard`): the app's toast stands aside.
    func saysLoadError(_ shown: Bool) -> some View { modifier(LoadErrorCard(shown: shown)) }
}
