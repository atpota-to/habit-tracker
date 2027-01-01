// What a page starts from beyond its address (docs/ios/port/00-conventions.md
// §3.14; 11-screens-home-checkin.md §1.2, 13-screens-social-you.md §1.2): the
// web passes it as the navigation's `location.state`. Each is asked for once,
// by the page as it appears, so nothing here outlives the visit it was for and
// a restored route starts from its record alone.

import TrackerKit

/// What a new challenge starts from: a group's page, or a profile's "Invite to
/// a challenge".
nonisolated struct NewChallengeHint: Sendable, Hashable {
    var group: String?
    var invitees: [PersonRef] = []
}

/// New group's hand-over to the group's page: who it couldn't add, and the name
/// it was given when the space couldn't be named.
nonisolated struct GroupHandoff: Sendable, Hashable {
    var add: [PersonRef] = []
    var name: String?
}

/// One-shot seeds, keyed by the record, person or check-in they are for.
@MainActor final class RouteHints {
    private var checkinStarts: [String: CheckinStart] = [:]
    private var carriedUndos: [String: CarriedUndo] = [:]
    private var summaryCards: [String: String] = [:]
    private var newChallenge: NewChallengeHint?
    private var newGroup: AtGroupKind?
    private var handoffs: [String: GroupHandoff] = [:]
    private var people: [String: PersonRef] = [:]
    private var cards: [String: FeedCardModel] = [:]
    private var challenges: [String: ChallengeValue] = [:]
    private var joining: Set<String> = []
    private var madeToasts: [String: Int] = [:]
    private var reconciling: Set<String> = []
    private var area: String?
    private var idea: String?

    /// The trackers whose Goal section opens with one checkpoint added (P9.2).
    /// The settings page takes its own as it appears:
    /// `hints.addCheckpoint.remove(uri) != nil`.
    var addCheckpoint: Set<String> = []

    // MARK: A check-in

    func startCheckin(_ id: String, _ start: CheckinStart) { checkinStarts[id] = start }
    func takeCheckinStart(_ id: String) -> CheckinStart? { checkinStarts.removeValue(forKey: id) }

    func carryUndo(_ id: String, _ undo: CarriedUndo) { carriedUndos[id] = undo }
    func takeCarriedUndo(_ id: String) -> CarriedUndo? { carriedUndos.removeValue(forKey: id) }

    /// The card the summary had reopened, whose row takes focus coming back.
    func returnToSummary(_ id: String, card: String) { summaryCards[id] = card }
    func takeSummaryCard(_ id: String) -> String? { summaryCards.removeValue(forKey: id) }

    // MARK: People

    func startChallenge(_ hint: NewChallengeHint) { newChallenge = hint }
    func takeNewChallenge() -> NewChallengeHint? {
        defer { newChallenge = nil }
        return newChallenge
    }

    /// The kind New group opens on. nil lets go of one nobody took.
    func startGroup(_ kind: AtGroupKind?) { newGroup = kind }
    func takeNewGroupKind() -> AtGroupKind? {
        defer { newGroup = nil }
        return newGroup
    }

    func handOff(_ group: String, _ handoff: GroupHandoff) { handoffs[group] = handoff }
    func takeHandoff(_ group: String) -> GroupHandoff? { handoffs.removeValue(forKey: group) }

    /// A person as the row that opened them drew them, so the head paints at once.
    func seedProfile(_ actor: String, _ person: PersonRef) { people[actor] = person }
    func takeProfile(_ actor: String) -> PersonRef? { people.removeValue(forKey: actor) }

    func seedActivity(_ uri: String, _ card: FeedCardModel) { cards[uri] = card }
    func takeActivity(_ uri: String) -> FeedCardModel? { cards.removeValue(forKey: uri) }

    func seedChallenge(_ uri: String, _ value: ChallengeValue) { challenges[uri] = value }
    func takeChallenge(_ uri: String) -> ChallengeValue? { challenges.removeValue(forKey: uri) }

    /// The challenge's Join sheet opens with the page.
    func join(_ uri: String) { joining.insert(uri) }
    func takeJoin(_ uri: String) -> Bool { joining.remove(uri) != nil }

    // MARK: A tracker

    /// What New tracker's ideas are searched for as it opens: the words a note
    /// of the day had no tracker for. nil lets go of some nobody took.
    func startIdea(_ words: String?) { idea = words }
    func takeIdea() -> String? {
        defer { idea = nil }
        return idea
    }

    /// The "made" toast, which the tracker's page takes down if it then says the
    /// tracker wasn't saved.
    func made(_ uri: String, toast: Int) { madeToasts[uri] = toast }
    func takeMadeToast(_ uri: String) -> Int? { madeToasts.removeValue(forKey: uri) }

    /// "A timer was stopped on two devices": the page's reconcile card takes focus.
    func reconcile(_ uri: String) { reconciling.insert(uri) }
    func takeReconcile(_ uri: String) -> Bool { reconciling.remove(uri) != nil }

    /// An area's "Open on Trackers": its group is scrolled to, by the folder's URI.
    func showArea(_ folder: String) { area = folder }
    func takeArea() -> String? {
        defer { area = nil }
        return area
    }

    /// Another account, or nobody: every seed goes.
    func clear() {
        checkinStarts = [:]
        carriedUndos = [:]
        summaryCards = [:]
        newChallenge = nil
        newGroup = nil
        handoffs = [:]
        people = [:]
        cards = [:]
        challenges = [:]
        joining = []
        madeToasts = [:]
        reconciling = []
        area = nil
        idea = nil
        addCheckpoint = []
    }
}
