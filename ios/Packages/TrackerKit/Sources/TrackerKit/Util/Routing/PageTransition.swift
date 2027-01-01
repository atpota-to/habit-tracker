// Which way a route change moves (docs/ios/port/11-screens-home-checkin.md
// §2.18; `src/app/pageTransition.js`): `transitionFor` and `sameScreen`. 10
// §5.5 maps each kind to a native navigation; the web's View Transitions
// (`app/viewTransitions.js`) are not ported.

import Foundation

/// What kind of navigation takes one path to another.
public enum PageTransitionKind: String, Sendable, Equatable {
    /// A page further in, and one flow to another.
    case forward
    /// Up to a page this one sits under, or to its place's own page.
    case back
    /// Another place's own page.
    case tab
    /// Into a flow.
    case present
    /// Out of a flow.
    case dismiss
    /// New tracker's steps.
    case stepForward, stepBack
}

/// The router's history action.
public enum NavAction: Sendable { case push, replace, pop }

public enum PageTransition {
    /// The four places' own pages; Trackers' is its board.
    public static let placePaths = [Paths.homePath, Paths.trackersPath, Paths.friendsPath, Paths.youPath]

    /// Trackers is one screen with two views, each at its own path: both are
    /// the place's page, so the list is reached as the board is (a tab change
    /// from another place, back from deeper in Trackers).
    private static let trackersViews = [Paths.listPath, Paths.boardPath]
    private static func isPlacePage(_ p: String) -> Bool { placePaths.contains(p) || trackersViews.contains(p) }

    /// New tracker's steps in order, by the path after `/trackers/new`: the
    /// form's (`FormStep`), then the one-page form.
    public static let newTrackerSteps = ["", "details", "goal", "who", "all"]

    /// The path without query, hash or slashes at either end.
    private static func norm(_ path: String) -> String { PathText.rooted(PathText.beforeQuery(path)) }

    /// The step's index; nil for a path that isn't a step.
    private static func newTrackerStep(_ p: String) -> Int? {
        if p == Paths.newTrackerPath { return 0 }
        let under = Paths.newTrackerPath + "/"
        guard PathText.hasPrefix(p, under) else { return nil }
        let rest = String(decoding: p.utf8.dropFirst(under.utf8.count), as: UTF8.self)
        return newTrackerSteps.firstIndex { PathText.same($0, rest) }
    }

    /// Whose profile a path shows, for its three views (today's names and the
    /// older ones); its people lists are pages of their own.
    private static func profileView(_ p: String) -> String? {
        guard case .profile(let actor, let tab)? = Permalinks.parseRecordRoute(p) else { return nil }
        guard let tab else { return actor }
        return ["trackers", "check-ins", "checkins", "activity", "badges"].contains(tab) ? actor : nil
    }

    /// Whose settings a path shows, any section of them.
    private static func settingsOf(_ p: String) -> String? {
        guard case .recordEdit(let actor, let nsid, let rkey, let space, _)? = Permalinks.parseRecordRoute(p) else { return nil }
        let place = space.map { "\($0.authority)/\($0.skey)/" } ?? ""
        return "\(place)\(actor)/\(nsid)/\(rkey)"
    }

    /// `sameScreen`: do two paths draw one screen (so nothing slides between
    /// them)? The same path or a query change, Trackers and the board, a
    /// profile's views, one tracker's settings sections.
    public static func sameScreen(_ from: String, _ to: String) -> Bool {
        let a = norm(from), b = norm(to)
        if PathText.same(a, b) { return true }
        if trackersViews.contains(a), trackersViews.contains(b) { return true }
        if let one = profileView(a), let other = profileView(b), PathText.same(one, other) { return true }
        if let one = settingsOf(a), let other = settingsOf(b), PathText.same(one, other) { return true }
        return false
    }

    /// `transitionFor`: nil for the same screen, and when either end is
    /// unknown. `me` tells your own profile and trackers from others'
    /// (`RouteParser.tabForPath`).
    public static func kind(from: String?, to: String?, action: NavAction, me: RouteParser.Me?) -> PageTransitionKind? {
        guard let from, let to else { return nil }
        let a = norm(from), b = norm(to)
        if sameScreen(a, b) { return nil }

        // A flow covers the places: into one rises, out of one falls away. One
        // flow to another (a check-in to its summary) is a page further in.
        let inFlow = RouteParser.flowOf(a) != nil, toFlow = RouteParser.flowOf(b) != nil
        if let one = newTrackerStep(a), let other = newTrackerStep(b) { return other > one ? .stepForward : .stepBack }
        if !inFlow, toFlow { return .present }
        if inFlow, !toFlow { return .dismiss }

        // A place's own page: from another place it is a tab change; from
        // deeper in the same place it goes back up (a tab tapped twice).
        if isPlacePage(b) {
            return RouteParser.tabForPath(a, me: me) == RouteParser.tabForPath(b, me: me) ? .back : .tab
        }
        if action == .pop { return .back }
        // Up to a page this one sits under (a tracker's history to the tracker).
        if PathText.hasPrefix(a, b + "/") { return .back }
        return .forward
    }
}
