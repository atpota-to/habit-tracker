// What Discover says round its tiles (docs/ios/port/13-screens-social-you.md
// §2.10; `src/screens/friends/Discover.jsx`): its two choices, the card in
// place of the tiles when there are none, which says why, and whose each
// tile's tracker is.

import Foundation

public enum DiscoverPage {
    public static let heading = "Trackers to discover"
    public static let search = "Search public trackers"
    public static let prompt = "Search by name"
    public static let loading = "Loading trackers to discover"
    public static let showMore = "Show more"
    public static let loadingMore = "Loading more trackers"
    public static let report = "Report this tracker"

    public static func sortLabel(_ sort: DiscoverySort) -> String {
        switch sort {
        case .popular: "Most saved"
        case .recent: "Newest"
        }
    }

    public static func menuLabel(_ name: String) -> String { "More: report \(name)" }

    // MARK: Under its choices

    public enum Body: Sendable, Hashable { case loading, tiles, empty(Empty) }

    /// In place of the tiles.
    public struct Empty: Sendable, Hashable {
        public enum Icon: Sendable, Hashable { case globe, offline, alert, search }

        public var icon: Icon
        public var title: String
        public var message: String
        /// It took the place of what was there, so it is said aloud.
        public var announced = false
        public var triesAgain = false
    }

    /// There is something to ask, so its choices are drawn.
    public static func showsTools(_ status: DiscoverModel.Status) -> Bool { status != .dark }

    /// The first that is so.
    ///
    /// - Parameters:
    ///   - isSearching: What was typed hasn't been asked for yet.
    ///   - count: The tiles it has.
    ///   - isNarrowed: By a name or a kind.
    ///   - live: The AppView has been seen to answer with something.
    public static func body(_ status: DiscoverModel.Status, isSearching: Bool, count: Int, isNarrowed: Bool, live: Bool) -> Body {
        switch status {
        case .dark:
            return .empty(Empty(
                icon: .globe, title: "Discover is coming online",
                message: "Public trackers other people made will show here once the social feed is switched on, each one ready to track too."))
        case .offline:
            return .empty(Empty(icon: .offline, title: "You’re offline", message: "Discover loads when you’re back online.", announced: true))
        case .failed:
            return .empty(Empty(icon: .alert, title: "Couldn’t load Discover",
                                message: "The list didn’t come back. It may be a moment’s hiccup.", announced: true, triesAgain: true))
        case .loading, .ready:
            if count > 0 { return .tiles }
            if status == .loading || isSearching { return .loading }
            if isNarrowed {
                return .empty(Empty(icon: .search, title: "No trackers match", message: "Try another name, or any kind.", announced: true))
            }
            return .empty(live
                ? Empty(icon: .globe, title: "Nothing to discover yet", message: "When people make public trackers, they show here.")
                : Empty(icon: .globe, title: "Nothing to show yet", message: "Discover may still be coming online."))
        }
    }

    // MARK: A tile

    /// Whose a tile's tracker is, at its foot: "@jonas.bsky.social". The
    /// tile itself is `FriendsProfile.discoverTile`: its name and its kind.
    public static func byline(_ row: DiscoveryRow) -> String? { row.handle.flatMap { $0.isEmpty ? nil : "@\($0)" } }

    // MARK: A tile's sheet

    /// The tile as a button, which opens its sheet (`FriendsProfile.
    /// discoverDetails`): "Run by @jonas.bsky.social. See what it tracks". The
    /// tile's own words follow as its value: its kind, and whose it is.
    public static func opens(_ name: String) -> String { "\(name). See what it tracks" }

    /// The sheet's rows.
    public static let about = "About this tracker"
    public static let whoseItIs = "Whose it is"

    /// What each tile's action and dots call it: several people's Run side by
    /// side say whose each is.
    public static func names(_ rows: [DiscoveryRow]) -> [String] { FriendsProfile.tileNames(rows, ownerOf: { byline($0) ?? "" }) }

    public static func reportTarget(_ row: DiscoveryRow, title: String) -> ReportTarget {
        ReportTarget(type: ReportType.tracker.rawValue, did: row.did, uri: row.uri, collection: Permalinks.splitAtUri(row.uri)?.collection,
                     handle: row.handle, label: title)
    }
}
