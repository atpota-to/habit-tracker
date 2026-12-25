// Which of the two says that the account didn't load
// (docs/ios/port/11-screens-home-checkin.md §2.16; `state/loadErrorStore.js`):
// the app's toast, unless a screen is showing its own card for it.

import Observation

@MainActor @Observable final class LoadErrorCenter {
    /// A flow's screens count on their own: the page under one keeps its card,
    /// and a card that is covered says nothing.
    @ObservationIgnored private let over: LoadErrorCenter?
    /// Counted, by the page each is on: one screen may go as another comes.
    /// No page is a flow's, or a sheet's.
    private var cards: [AppRouter.PageOfPlace?: Int] = [:]

    init() { over = LoadErrorCenter(over: nil) }
    private init(over: LoadErrorCenter?) { self.over = over }

    /// The one for what a flow draws.
    var flow: LoadErrorCenter { over ?? self }

    /// The page in front has its own failed-load card up, or what is over it
    /// has. The system keeps the pages behind (under a push, and on an iPad in
    /// the other places), and tells them of a load that fails: their cards are
    /// up where nobody sees them.
    func cardShown(on page: AppRouter.PageOfPlace?) -> Bool { cards[nil] != nil || cards[page] != nil }

    func register(on page: AppRouter.PageOfPlace? = nil) { cards[page, default: 0] += 1 }
    func unregister(on page: AppRouter.PageOfPlace? = nil) {
        let left = (cards[page] ?? 0) - 1
        cards[page] = left > 0 ? left : nil
    }
}
