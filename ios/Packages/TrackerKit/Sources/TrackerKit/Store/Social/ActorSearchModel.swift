// Finding people as you type (docs/ios/port/13-screens-social-you.md §2.9;
// `src/hooks/useActorSearch.js`). `ActorSearch` has the rules; this does its
// waiting and its asking.

import Foundation
import Observation

@MainActor @Observable public final class ActorSearchModel {
    @ObservationIgnored private let bsky: BskyService
    @ObservationIgnored private let timers: any StoreTimers
    @ObservationIgnored private var waiting: StoreTimer?
    /// What has been typed and what came back.
    public private(set) var search: ActorSearch

    /// - Parameter minLength: 2 for the header's search and the sign-in field,
    ///   1 for a picker.
    public convenience init(_ bsky: BskyService, limit: Int = 8, minLength: Int = 1) {
        self.init(bsky, limit: limit, minLength: minLength, timers: SystemStoreTimers())
    }

    public convenience init(_ cx: SocialContext, limit: Int = 8, minLength: Int = 1) {
        self.init(cx.services.bsky, limit: limit, minLength: minLength, timers: cx.timers)
    }

    init(_ bsky: BskyService, limit: Int, minLength: Int, timers: any StoreTimers) {
        self.bsky = bsky
        self.timers = timers
        search = ActorSearch(limit: limit, minLength: minLength)
    }

    /// The field's text, as it is typed.
    public func type(_ text: String) {
        let before = search.query
        let next = search.type(text)
        // The same words with a space more are the same question, still on its way.
        guard next != nil || !JSText.utf8Equal(before, search.query) else { return }
        ask(next)
    }

    /// Asks again: what failed stays, busy, until the answer lands.
    public func retry() { ask(search.retry()) }

    private func ask(_ next: ActorSearch.Search?) {
        waiting?.cancel()
        waiting = nil
        guard let next else { return }
        waiting = timers.after(ActorSearch.delay) { [weak self] in
            guard let self else { return }
            waiting = nil
            Task { [bsky] in
                let failure = HeardError()
                let people = await bsky.searchActorsTypeahead(next.query, limit: next.limit, onError: failure.note)
                self.search.answered(next, people, failed: failure.failed)
            }
        }
    }
}
