// Finding the people a challenge invites or a group adds (docs/ios/port/
// 13-screens-social-you.md §6.8; `src/screens/groups/PeoplePicker.jsx`).
// `PeoplePickerState` has the rules and the words; this does its waiting, its
// asking, and knows whom never to offer.

import Foundation
import Observation

@MainActor @Observable public final class PeoplePickerModel {
    public private(set) var state: PeoplePickerState
    /// Whom not to offer beside you and anyone either side of a block: the
    /// group's own members.
    public var exclude: Set<String>

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private var waiting: StoreTimer?

    public init(_ cx: SocialContext, verb: PeoplePickerState.Verb, chosen: [PickedPerson] = [], exclude: Set<String> = [],
                max: Int = PeoplePickerState.most) {
        self.cx = cx
        self.exclude = exclude
        state = PeoplePickerState(verb: verb, chosen: chosen, max: max)
        blocks = BlocksModel(cx)
    }

    public func start() {
        guard !watch.isRunning else { return }
        blocks.start()
        // Nothing is searched offline; what is typed is, once back.
        watch.follow({ [sync = cx.sync] in sync.online }) { [weak self] online in
            self?.change { $0.reached(online: online) }
        }
    }

    public func stop() {
        watch.stop()
        blocks.stop()
        waiting?.cancel()
        waiting = nil
    }

    // MARK: What it shows

    private var online: Bool { cx.sync.online }

    private var hidden: Set<String> {
        var hidden = exclude.union(blocks.both)
        if let did = cx.store.did { hidden.insert(did) }
        return hidden
    }

    /// The rows under the field.
    public var matches: [ActorSummary] {
        online && !JSText.trim(state.text).isEmpty ? state.matches(hidden: hidden) : []
    }

    /// The line under the field, "" for none.
    public var status: String { state.status(online: online, hidden: hidden) }
    public var searchFailed: Bool { state.searchFailed(online: online) }
    /// Said aloud while the line says nothing.
    public var heard: String { state.heard(online: online, hidden: hidden) }

    // MARK: What a press does

    /// The picks as the page holds them, where it changed them itself: a
    /// sheet that closes lets them go.
    public func hold(_ people: [PickedPerson]) {
        if state.chosen != people { state.chosen = people }
    }

    /// What picking them does, where the page changes it: a new challenge
    /// invites people, or adds them to its group.
    public func change(verb: PeoplePickerState.Verb) {
        if state.verb != verb { state.verb = verb }
    }

    public func type(_ text: String) {
        guard text != state.text else { return }
        change { $0.type(text, online: online) }
    }

    /// Asks again: what failed stays, busy, until the answer lands.
    public func retry() { change { $0.retry() } }

    /// A match tapped. False when it can't be chosen.
    @discardableResult
    public func add(_ person: ActorSummary) -> Bool {
        var added = false
        change { state in
            added = state.add(PickedPerson(person))
            return nil
        }
        return added
    }

    /// Return in the field: the first of the matches.
    @discardableResult
    public func addTopMatch() -> Bool { matches.first.map(add) ?? false }

    /// A chip's Remove: whose chip focus goes to, nil for the field.
    @discardableResult
    public func remove(_ did: String) -> String? {
        guard let i = state.chosen.firstIndex(where: { $0.did == did }) else { return nil }
        return state.remove(at: i).map { state.chosen[$0].did }
    }

    // MARK: Asking

    private func change(_ act: (inout PeoplePickerState) -> ActorSearch.Search?) {
        let before = state.search.query
        let next = act(&state)
        // The same words with a space more are the same question, still on its way.
        guard next != nil || !JSText.utf8Equal(before, state.search.query) else { return }
        waiting?.cancel()
        waiting = nil
        guard let next else { return }
        waiting = cx.timers.after(ActorSearch.delay) { [weak self] in
            guard let self else { return }
            waiting = nil
            Task { [bsky = cx.services.bsky] in
                let failure = HeardError()
                let people = await bsky.searchActorsTypeahead(next.query, limit: next.limit, onError: failure.note)
                self.state.answered(next, people, failed: failure.failed)
            }
        }
    }
}
