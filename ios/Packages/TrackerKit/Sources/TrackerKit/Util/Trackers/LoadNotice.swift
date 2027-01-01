// The line over a list that didn't load whole
// (docs/ios/port/12-screens-trackers.md §1.5;
// `src/screens/shared/LoadNotice.jsx#loadNotice`). The view is the app's
// `LoadNoticeView`.

import Foundation

public struct LoadNotice: Sendable, Hashable {
    public let text: String
    /// Try again can help.
    public let retry: Bool
    /// The offline icon.
    public let offline: Bool

    public init(text: String, retry: Bool, offline: Bool) {
        self.text = text
        self.retry = retry
        self.offline = offline
    }

    /// `loadNotice`: what to say beside `total` rows, or nil. With no rows the
    /// screen's own empty or failed card says it. `stale` is the words for a
    /// refresh that failed over this device's copy; without them, `isOver`
    /// (the session has ended, which the sign-in toast says) leaves out that
    /// the server didn't answer, since it did.
    public static func make(_ facts: LoadFacts, total: Int, online: Bool, isOver: Bool = false, stale: String? = nil) -> LoadNotice? {
        guard total != 0 else { return nil }
        // The first load failed, but trackers were made since.
        if facts.status == .error {
            return online
                ? LoadNotice(text: "Your other trackers didn’t load.", retry: true, offline: false)
                : LoadNotice(text: "Your other trackers load once you’re back online.", retry: false, offline: true)
        }
        if facts.status == .ready, facts.settledAt != nil, facts.loadedAt == nil, online {
            let words = isOver ? "These may be out of date." : "These may be out of date. The server didn’t answer."
            return LoadNotice(text: stale ?? words, retry: true, offline: false)
        }
        return nil
    }
}
