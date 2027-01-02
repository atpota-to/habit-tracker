// What the Trackers tab draws, worked out from its groups, its search and how
// the load stands (docs/ios/port/12-screens-trackers.md §2.2, §2.7, §4.2, §4.5;
// `src/screens/trackers/Trackers.jsx`, `Board.jsx`): what folds, what is counted,
// and which card stands in for trackers that aren't there. The groups are
// `BoardGroups`', a row's words `BoardTiles`'.

import Foundation

/// The states before there is a list, first match wins (`ListState`).
public enum ListState: Sendable, Hashable {
    /// The first load failed, and nothing is kept here or was made since.
    case failed
    /// The same with no connection.
    case offline
    case loading
    /// No trackers at all.
    case empty
    /// Nothing matches the search.
    case noMatch(String)

    /// nil when there is a list. `total`: every tracker, archived ones too.
    public init?(status: LoadStatus?, total: Int, online: Bool) {
        guard total == 0 else { return nil }
        switch status {
        case .error?: self = online ? .failed : .offline
        case .ready?: self = .empty
        default: self = .loading
        }
    }

    /// nil while it loads, which `loadingLabel` says.
    public var title: String? {
        switch self {
        case .failed, .offline: "Your trackers didn’t load"
        case .loading: nil
        case .empty: "No trackers yet"
        case .noMatch: "No trackers match"
        }
    }

    public var message: String? {
        switch self {
        case .failed: "Check the connection and try again."
        case .offline: "They load when you’re back online."
        case .loading: nil
        case .empty: "Make one from scratch, or start from a few ideas."
        case .noMatch(let query): "Nothing called “\(JSText.trim(query))” in a name or description."
        }
    }

    /// Said aloud when it comes up: it replaced what was there.
    public var isAnnounced: Bool {
        switch self {
        case .failed, .offline, .noMatch: true
        case .loading, .empty: false
        }
    }

    public static let loadingLabel = "Loading your trackers"
    public static let newTracker = "New tracker"
    public static let ideas = "Show me ideas"
    public static let clearSearch = "Clear search"
}

/// Every tracker archived: nothing to group or chart.
public struct AllArchivedWords: Sendable, Hashable {
    public let title: String
    /// The board's way to them, on the list.
    public let seeThem: String

    public init(count: Int) {
        title = count == 1 ? "Your tracker is archived" : "Every tracker is archived"
        seeThem = count == 1 ? "See it in the list" : "See them in the list"
    }

    public static let list = "Unarchive one to log it again, or make a new one."
    public static let board = "Unarchive one to see it here."
}

public struct TrackersList: Sendable, Equatable {
    /// It stands in for the list, its tools and all.
    public let state: ListState?
    /// The line over a list that didn't load whole.
    public let notice: LoadNotice?
    public let isSearching: Bool
    /// "10 trackers"; the live ones, each once. "2 matches" while searching,
    /// archived ones too.
    public let count: String
    /// The finished check-ins, which fold into a row each at the top; none
    /// while searching, so every match shows.
    public let folded: [BoardGroup]
    /// Every other group, as a section. With every tracker archived, the areas
    /// alone: each heading is still the way to its page.
    public let sections: [BoardGroup]
    /// The archived trackers the search matches, the latest first.
    public let archived: [TrackerRef]
    /// What stands under the tools when nothing matches the search.
    public let noMatch: ListState?
    /// The card over the archived ones when there are no others.
    public let allArchived: AllArchivedWords?

    /// - Parameters:
    ///   - groups: by check-in, or by area with the empty ones.
    ///   - trackers: every tracker, as the store holds them.
    ///   - isOver: the account's session has ended.
    public init(groups: [BoardGroup], trackers: [TrackerRef], query: String, facts: LoadFacts, online: Bool, isOver: Bool = false) {
        let all = TrackerList.archivedTracks(trackers)
        let live = BoardGroups.countTrackers(groups), total = live + all.count
        let words = JSText.trim(query), searches = !words.isEmpty
        let shown = BoardGroups.filterGroups(groups, words), archived = all.filter { TrackerList.matchesQuery($0, words) }
        let state = ListState(status: facts.status, total: total, online: online)
        let onlyArchived = state == nil && !searches && live == 0 && !archived.isEmpty

        self.state = state
        self.archived = archived
        isSearching = searches
        notice = state == nil ? LoadNotice.make(facts, total: total, online: online, isOver: isOver) : nil
        count = searches ? JSFormat.pluralize(BoardGroups.countTrackers(shown) + archived.count, "match", "matches")
            : JSFormat.pluralize(live, "tracker", "trackers")
        noMatch = state == nil && searches && shown.isEmpty && archived.isEmpty ? .noMatch(query) : nil
        allArchived = onlyArchived ? AllArchivedWords(count: archived.count) : nil
        folded = searches ? [] : shown.filter { $0.state == .done }
        sections = onlyArchived ? groups.filter { $0.kind == .folder } : searches ? shown : shown.filter { $0.state != .done }
    }

    /// "2 trackers", beside Archived.
    public var archivedMeta: String { JSFormat.pluralize(archived.count, "tracker", "trackers") }

    /// Archived starts open where it holds what was looked for, and where it
    /// holds everything.
    public var opensArchived: Bool { isSearching || allArchived != nil }

    /// The one group's name when it has no heading.
    public static let untitled = "Your trackers"
    public static let archivedTitle = "Archived"
    /// Under an area that says no more.
    public static let nothingYet = "Nothing in it yet."

    /// Coming from an area's Open on Trackers (§2.8).
    public enum Arrival: Sendable, Hashable {
        /// The groups are still being drawn.
        case wait
        /// Its heading is drawn, under this group's key.
        case show(String)
        /// It isn't there, and a load has settled.
        case letGo
    }

    /// - Parameter area: the folder's URI.
    public func arrival(at area: String, status: LoadStatus?) -> Arrival {
        if state == nil, let group = sections.first(where: { $0.kind == .folder && $0.key == area }) { return .show(group.key) }
        return status == .ready || status == .error ? .letGo : .wait
    }
}

/// The Board: Your trackers as tiles, one of your boards, or why neither is
/// here (§4.2, §4.5; `Board.jsx`).
public struct TrackersBoard: Sendable, Equatable {
    public enum Content: Sendable, Equatable {
        case state(ListState)
        /// A linked board that hasn't loaded, in place of the tools too.
        case pending(MissingState)
        /// One of your boards, with its own tools.
        case board(DashboardRef)
        case noMatch(ListState)
        case allArchived(AllArchivedWords)
        case groups([BoardGroup])
    }

    public let content: Content
    public let notice: LoadNotice?
    /// With every tracker archived there is nothing to group, show or chart:
    /// the tools are the board picker alone, once there is a board.
    public let onlyPicksBoards: Bool

    /// - Parameters:
    ///   - groups: the groups without the empty areas.
    ///   - shown: which board (`TrackersViewState.shown`).
    ///   - isOver: the account's session has ended.
    public init(groups: [BoardGroup], trackers: [TrackerRef], shown board: TrackersViewState.BoardShown, query: String,
                facts: LoadFacts, online: Bool, isOver: Bool = false) {
        let archived = TrackerList.archivedTracks(trackers).count, live = BoardGroups.countTrackers(groups)
        let words = JSText.trim(query), shown = BoardGroups.filterGroups(groups, words)
        onlyPicksBoards = live == 0 && archived > 0 && words.isEmpty
        if let state = ListState(status: facts.status, total: live + archived, online: online) {
            content = .state(state)
            notice = nil
            return
        }
        switch board {
        case .pending(let why):
            content = .pending(why)
            notice = nil
            return
        case .board(let dashboard): content = .board(dashboard)
        case .trackers:
            if !words.isEmpty, shown.isEmpty {
                content = .noMatch(.noMatch(query))
            } else if live == 0, archived > 0 {
                content = .allArchived(AllArchivedWords(count: archived))
            } else {
                content = .groups(shown)
            }
        }
        notice = LoadNotice.make(facts, total: live + archived, online: online, isOver: isOver)
    }

    /// The trackers with a tile now, which an open inspector must be one of.
    public var tiles: [String] {
        if case .groups(let groups) = content { groups.flatMap { $0.trackers.map(\.uri) } } else { [] }
    }

    /// What a heading reads beside its name: a finished check-in's time as
    /// the list's fold says it, "Done 07:12" ("Done" when it kept none),
    /// without the fold's count, since its tiles are all here.
    public static func meta(_ group: BoardGroup) -> String {
        guard group.state == .done else { return group.meta }
        return group.doneAt.isEmpty ? "Done" : "Done \(group.doneAt)"
    }
}
