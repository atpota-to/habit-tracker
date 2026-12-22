// What Friends shows and says round its cards (docs/ios/port/
// 13-screens-social-you.md §2.1, §2.5; `src/screens/friends/Friends.jsx`,
// `useOlder.js`): the scope this device was left on, the line over the cards,
// Show older, and an empty feed's words, which say what is so: offline, not
// answering, not switched on yet, nobody followed, or quiet.

import Foundation

public enum FriendsScope: String, Sendable, CaseIterable, Identifiable {
    case following, all, discover

    /// Where the device keeps it.
    public static let key = "tracker-friends-scope"

    /// Following for none kept, and for one this app doesn't know.
    public init(stored: String?) { self = stored.flatMap(Self.init(rawValue:)) ?? .following }

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .following: "Following"
        case .all: "All"
        case .discover: "Discover"
        }
    }

    /// The feed it shows; nil for Discover, which shows trackers.
    public var feed: FriendsFeedModel.Scope? {
        switch self {
        case .following: .following
        case .all: .all
        case .discover: nil
        }
    }
}

public enum FriendsPage {
    public static let refreshing = "Refreshing check-ins"
    /// `AWAY_MS`: how long the app is away before the feed is read again.
    public static let away: TimeInterval = 2 * 60

    /// Over the cards when they are all yours.
    public static func ownOnlyNote(configured: Bool) -> String {
        configured ? "Only your own check-ins show here so far."
            : "Only your own public check-ins show here until the social feed comes online."
    }

    /// Over the cards of an earlier read, when the last one failed.
    public static let staleNote = "Couldn’t load other people’s check-ins."
    public static let staleOffline = "You’re offline. These are from earlier."

    /// The feed round its cards.
    public struct Section: Sendable, Hashable {
        public enum Body: Sendable, Hashable { case loading, cards, empty }

        public var body: Body
        /// `ownOnlyNote`, over the cards.
        public var note: String?
        /// The last read failed, over the cards of an earlier one.
        public var showsStale: Bool
        public var showsOlder: Bool
    }

    public static func section(cards: Int, isSettled: Bool, ownOnly: Bool, hasFailed: Bool, configured: Bool, hasMore: Bool) -> Section {
        Section(body: !isSettled ? .loading : cards > 0 ? .cards : .empty, note: ownOnly && cards > 0 ? ownOnlyNote(configured: configured) : nil,
                showsStale: hasFailed && cards > 0, showsOlder: hasMore && cards > 0)
    }

    // MARK: Show older

    public struct Older: Sendable, Hashable {
        /// Over the button; nil while there is nothing to say.
        public var note: String?
        /// The button's words.
        public var label: String
        /// It can only fail: it stays where it is, and says why.
        public var waitsForNet: Bool
    }

    public static let loadingOlder = "Loading older check-ins"

    public static func older(online: Bool, hasFailed: Bool, needsNet: Bool) -> Older {
        let waits = !online && needsNet
        return Older(note: hasFailed || waits ? (online ? "Couldn’t load older check-ins." : "Older check-ins need a connection.") : nil,
                     label: hasFailed && online ? MissingRecord.tryAgain : "Show older", waitsForNet: waits)
    }

    /// Said when a page of `added` cards lands over the button; nil when none did.
    public static func olderWords(_ added: Int) -> String? {
        added > 0 ? "\(added) older \(added == 1 ? "check-in" : "check-ins")" : nil
    }
}

/// The card in place of the feed when it has none to show.
public struct FeedEmpty: Sendable, Hashable {
    public enum Icon: Sendable, Hashable { case offline, alert, people }
    public enum Action: Sendable, Hashable { case tryAgain, findPeople }

    public var icon: Icon
    public var title: String
    public var message: String
    /// It took the place of what was there, so it is said aloud.
    public var announced = false
    public var action: Action?
    /// People to follow come right under it.
    public var findsPeople = false

    /// The first that is so.
    public static func of(_ scope: FriendsFeedModel.Scope, online: Bool, failed: Bool, configured: Bool, live: Bool,
                          followingCount: Int) -> FeedEmpty {
        if !online {
            return FeedEmpty(icon: .offline, title: "You’re offline", message: "Friends’ check-ins load when you’re back online.",
                             announced: true)
        }
        if failed {
            return FeedEmpty(icon: .alert, title: "Couldn’t load check-ins", message: "The social feed didn’t answer just now.",
                             announced: true, action: .tryAgain)
        }
        let nobody = scope == .following && followingCount == 0
        if !configured {
            let shows = "Their public check-ins will show here once the social feed is switched on."
            return FeedEmpty(
                icon: .people, title: "Friends’ check-ins are coming online",
                message: followingCount > 0
                    ? "You follow \(followingCount) \(followingCount == 1 ? "person" : "people"). \(shows)" : "Find people to follow now. \(shows)",
                action: nobody ? nil : .findPeople, findsPeople: nobody)
        }
        if nobody {
            return FeedEmpty(icon: .people, title: "You don’t follow anyone yet",
                             message: "Find people by name or handle, or see everyone’s check-ins in All.", findsPeople: true)
        }
        return FeedEmpty(
            icon: .people, title: "Nothing here yet",
            message: !live ? "Check-ins show here once people share them. The social feed may still be coming online."
                : scope == .following ? "The people you follow haven’t shared a check-in lately."
                : "No one has shared a public check-in lately.")
    }
}
