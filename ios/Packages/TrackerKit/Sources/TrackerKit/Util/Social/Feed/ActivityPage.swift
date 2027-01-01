// One check-in's own page (docs/ios/port/13-screens-social-you.md §2.8;
// `src/screens/friends/Activity.jsx`): the card it shows, whose lead is the
// entry the address names, and what stands in its place when there is none to
// show. `ActivityPageModel` reads what it is made from.

import Foundation

public enum ActivityPage {
    /// What the page shows.
    public enum State: Sendable, Hashable {
        case loading
        /// By their name or handle.
        case blockedByYou(who: String)
        case blockedByThem
        /// A moderator hid it or its tracker, or stopped showing its owner (web D-65).
        case takenDown(stopped: Bool)
        case missing(MissingRecord, Again?)
        case card(GatedCard)
    }

    /// What Try again reads.
    public enum Again: Sendable, Hashable { case blocks, item }

    public static let loadingLabel = "Loading the check-in"
    public static let unavailable = "This check-in isn’t available"
    public static let blockedByThemLine = "You and this account can’t see each other’s check-ins, likes or replies here."
    public static let blockedByYouLine = "You won’t see each other’s check-ins, likes or replies here."
    /// The noun its link's card uses, `MissingRecord.unresolved(_:what:)`.
    public static let noun = "check-in"

    public static func title(_ state: State, viewerDid: String?) -> String {
        guard case .card(let shown) = state else { return "Check-in" }
        return FriendCard.isMine(shown.card, viewerDid: viewerDid) ? "Your check-in" : "\(FriendCard.personName(shown.card))’s check-in"
    }

    /// The first that is so.
    ///
    /// - Parameters:
    ///   - youBlocked: by the store's own blocks.
    ///   - blocks: the AppView's word on the pair; `known` for your own.
    ///   - taken: the index's word on what a moderator took down; nothing
    ///     of theirs is shown until it has answered, as with `blocks`.
    ///   - person: whose it is, as far as the page knows.
    public static func state(card: GatedCard?, isMine: Bool, youBlocked: Bool, blocks: BlockSet.BlockedBy, taken: TakenDown = .nothing,
                             own: OwnRecordsState, signedIn: Bool, person: PersonRef, isLoading: Bool, hasFailed: Bool,
                             online: Bool) -> State {
        let blocks = blocks.with(taken)
        let you = signedIn && !isMine && (youBlocked || (own != .known && blocks.iBlocked))
        if you { return .blockedByYou(who: Moderation.personWords(person)) }
        if !isMine {
            if blocks.blocked { return .blockedByThem }
            if blocks.known, taken.down { return .takenDown(stopped: taken.stopped) }
            if !blocks.known {
                guard blocks.failed else { return .loading }
                return online ? .missing(.unresolved(.failed, what: noun), .blocks) : .missing(.unresolved(.offline, what: noun), nil)
            }
        }
        if let card { return .card(card) }
        if isLoading { return .loading }
        guard hasFailed else {
            return .missing(MissingRecord(.gone, "This check-in is gone", "It may have been deleted, or the link is wrong.", announced: true), nil)
        }
        return online
            ? .missing(MissingRecord(.failed, "This check-in didn’t load", "Its owner’s server didn’t answer. Try again in a moment."), .item)
            : .missing(.unresolved(.offline, what: noun), nil)
    }

    // MARK: The card

    /// Your own side of it: what your entries carry and the check-ins they
    /// answered.
    public struct Mine {
        public var name: String
        public var avatar: String
        public var trackers: [TrackerRef]
        public var defaultEngagement: String
        /// Your public entries, as feed items.
        public var items: [FeedItem]
        public var occurrenceOf: (FeedItem) -> FeedOccurrence?

        public init(name: String, avatar: String, trackers: [TrackerRef], defaultEngagement: String, items: [FeedItem],
                    occurrenceOf: @escaping (FeedItem) -> FeedOccurrence?) {
            self.name = name
            self.avatar = avatar
            self.trackers = trackers
            self.defaultEngagement = defaultEngagement
            self.items = items
            self.occurrenceOf = occurrenceOf
        }
    }

    /// The card round `item`, which is its lead whatever the feed's was. The
    /// rest of it is the card the page was opened from (`given`), or for your
    /// own the other public entries of the same check-in: one off your profile
    /// shows on its own page only.
    ///
    /// - Parameter mine: nil for someone else's.
    public static func card(_ item: FeedItem, given: FeedCardModel?, mine: Mine?, cal: JSCalendar) -> FeedCardModel? {
        var shown = item
        if given == nil {
            if let mine {
                if shown.actorName?.isEmpty ?? true { shown.actorName = mine.name }
                if shown.actorAvatar.isEmpty { shown.actorAvatar = mine.avatar }
                let tracker = mine.trackers.first { $0.uri == item.trackerUri }
                shown = FriendsFeed.decorateOwnItem(shown, tracker: tracker.map { TrackerValue(raw: $0.value) },
                                                    defaultEngagement: mine.defaultEngagement)
            } else {
                shown = FriendsFeed.decorateAppItem(shown)
            }
        }
        var items = [shown], carried = false
        if let given, given.items.contains(where: { $0.uri == shown.uri }) {
            items = given.items.map { $0.uri == shown.uri ? shown : $0 }
            carried = true
        } else if given == nil, let mine, let occurrence = mine.occurrenceOf(shown) {
            items += mine.items.filter { $0.uri != shown.uri && FeedItem.entryOnProfile($0.tracker, $0.entry) && mine.occurrenceOf($0)?.key == occurrence.key }
        }
        // A card's own entries stay together here, however far apart they were logged.
        let cards = FriendsFeed.clusterItems(items, occurrenceOf: { mine?.occurrenceOf($0) },
                                             gapMin: carried ? .infinity : FriendsFeed.sessionGapMin,
                                             leads: shown.uri.map { [$0] }, cal: cal)
        guard var card = cards.first(where: { $0.items.contains { $0.uri == shown.uri } })
            ?? FriendsFeed.clusterItems([shown], cal: cal).first else { return nil }
        card.lead = card.items.first { $0.uri == shown.uri } ?? shown
        return card
    }
}
