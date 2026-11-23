// app/pageTransition.js (11 §2.18; design spec §3.5; 00 C-101): which way a
// route change moves. It reads the two paths and how the router got from
// one to the other, and nothing else. 10 §5.5 maps each kind to what the
// platform runs (a push, a pop, the tab switch, a cover, a step's slide);
// the web's View Transitions drawing is not ported.

/// The way a route change moves.
public enum PageTransitionKind: String, Sendable, Equatable {
    /// A page further in: a tracker from Trackers, Settings from You, and
    /// one flow to another (a check-in to its summary).
    case forward
    /// Back, or up to a page this one sits under, or a place's own page
    /// from deeper in the same place.
    case back
    /// Another place's own page: never a slide.
    case tab
    /// Into a flow.
    case present
    /// Out of a flow.
    case dismiss
    /// New tracker's next step.
    case stepForward
    /// New tracker's step before.
    case stepBack
}

/// How the router got from one path to the other (its history action).
public enum NavAction: Sendable { case push, replace, pop }

public enum PageTransition {
    /// PLACE_PATHS: the four places' own pages.
    public static let placePaths = Place.allCases.map(Paths.placePath)

    /// NEW_TRACKER_STEPS: New tracker's steps in order, by what follows
    /// `/trackers/new`. The one page with every setting counts as after
    /// them.
    public static let newTrackerSteps = NewTrackerStep.allCases.map(\.pathSegment)

    /// sameScreen: whether two paths draw one screen, so nothing should
    /// move between them.
    ///
    /// The paths are compared without their query or hash and without the
    /// slashes at their ends. Trackers and the board are one screen. A
    /// profile's views (none, `trackers`, `check-ins`, `checkins`,
    /// `activity`, `badges`) of one actor are one screen; its lists of
    /// people are pages. Two settings paths of one tracker are one screen.
    public static func sameScreen(_ from: String, _ to: String) -> Bool {
        let a = norm(from)
        let b = norm(to)
        if PathText.same(a, b) { return true }
        let views = [Paths.trackersPath, Paths.boardPath]
        func isView(_ path: String) -> Bool { views.contains { PathText.same($0, path) } }
        if isView(a), isView(b) { return true }
        if let actor = profileView(a), let other = profileView(b), PathText.same(actor, other) { return true }
        if let settings = settingsOf(a), let other = settingsOf(b), PathText.same(settings, other) { return true }
        return false
    }

    /// transitionFor: the transition from one path to another, or nil for
    /// none (the same screen, or a path that is missing).
    ///
    /// Two steps of New tracker step forward when the later one is further
    /// on, else back. Into a flow presents and out of one dismisses. A
    /// place's own page is a tab change from another place and a way back
    /// from deeper in its own (`me` tells your profile and trackers from
    /// someone else's, as `RouteParser.tabForPath` does). A pop goes back,
    /// and so does a move up to a page this one sits under. Anything else
    /// goes forward.
    public static func kind(from: String?, to: String?, action: NavAction, me: RouteParser.Me?) -> PageTransitionKind? {
        guard let from, let to else { return nil }
        let a = norm(from)
        let b = norm(to)
        if sameScreen(a, b) { return nil }

        // A flow covers the places. One flow to another is a page further in.
        let inFlow = RouteParser.flowOf(a) != nil
        let toFlow = RouteParser.flowOf(b) != nil
        if let stepA = newTrackerStep(a), let stepB = newTrackerStep(b) { return stepB > stepA ? .stepForward : .stepBack }
        if !inFlow, toFlow { return .present }
        if inFlow, !toFlow { return .dismiss }

        if placePaths.contains(where: { PathText.same($0, b) }) {
            return RouteParser.tabForPath(a, me: me) != RouteParser.tabForPath(b, me: me) ? .tab : .back
        }
        if action == .pop { return .back }
        if PathText.starts(a, with: "\(b)/") { return .back }
        return .forward
    }

    // MARK: Reading a path

    /// The path without its query and hash, with one slash in front and
    /// none at its end.
    private static func norm(_ path: String) -> String {
        PathText.rooted(PathText.beforeQuery(path))
    }

    /// The place of a path among New tracker's steps, or nil when it is
    /// none of them.
    private static func newTrackerStep(_ p: String) -> Int? {
        let root = Paths.newTrackerPath
        guard PathText.same(p, root) || PathText.starts(p, with: "\(root)/") else { return nil }
        let rest = String(decoding: p.utf8.dropFirst(root.utf8.count + 1), as: UTF8.self)
        return newTrackerSteps.firstIndex { PathText.same($0, rest) }
    }

    /// A profile's three views are one screen: the actor whose profile a
    /// path shows a view of, or nil.
    private static func profileView(_ p: String) -> String? {
        guard case .profile(let actor, let tab)? = Permalinks.parseRecordRoute(p), !actor.isEmpty else { return nil }
        guard let tab else { return actor }
        let views = ["trackers", "check-ins", "checkins", "activity", "badges"]
        return views.contains { PathText.same($0, tab) } ? actor : nil
    }

    /// The tracker whose settings a path is, as one string, or nil.
    private static func settingsOf(_ p: String) -> String? {
        guard case .recordEdit(let actor, let nsid, let rkey, let space, _)? = Permalinks.parseRecordRoute(p) else { return nil }
        let prefix = space.map { "\($0.authority)/\($0.skey)/" } ?? ""
        return "\(prefix)\(actor)/\(nsid)/\(rkey)"
    }
}
