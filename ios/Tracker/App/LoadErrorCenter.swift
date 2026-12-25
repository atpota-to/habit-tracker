// Which of the two says that the account didn't load
// (docs/ios/port/11-screens-home-checkin.md §2.16; `state/loadErrorStore.js`):
// the app's toast, unless a screen is showing its own card for it.

import Observation

@MainActor @Observable final class LoadErrorCenter {
    /// A flow's screens count on their own: the page under one keeps its card,
    /// and a card that is covered says nothing.
    @ObservationIgnored private let over: LoadErrorCenter?
    /// Counted: one screen may go as another comes.
    private var cards = 0

    init() { over = LoadErrorCenter(over: nil) }
    private init(over: LoadErrorCenter?) { self.over = over }

    /// The one for what a flow draws.
    var flow: LoadErrorCenter { over ?? self }

    /// Some screen's own failed-load card is up.
    var cardShown: Bool { cards > 0 }

    func register() { cards += 1 }
    func unregister() { cards = max(0, cards - 1) }
}
