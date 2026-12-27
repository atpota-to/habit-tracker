// A record a page can't show, said plainly: which of your trackers, areas or
// settings isn't here and why, and the link that names nobody
// (docs/ios/port/12-screens-trackers.md §1.5, §3.3, §7.1, §9.2, §10.2, §13.1;
// `src/screens/shared/MissingRecord.jsx`, and the words `Tracker.jsx`,
// `TrackerSettings.jsx`, `RemoteTracker.jsx` and `area/Area.jsx` give it).
// The view is the app's `MissingRecordView`.

import Foundation

public struct MissingRecord: Sendable, Hashable {
    public enum Why: Sendable, Hashable {
        /// A read that didn't answer: an error, whose first action is Try again.
        case failed
        /// It waits for a connection.
        case offline
        /// A whole read came back without it.
        case gone
        /// The server turned its write down for good.
        case refused
    }

    public let why: Why
    public let title: String
    public let line: String
    /// Said aloud when it comes up. A record that is gone is, only when the
    /// card replaced a loading page.
    public let announced: Bool

    public init(_ why: Why, _ title: String, _ line: String? = nil, announced: Bool? = nil) {
        self.why = why
        self.title = title
        self.line = line ?? Self.failedLine
        self.announced = announced ?? (why != .gone)
    }

    /// `FAILED_LINE`: a failed read's line when the page has no better one.
    public static let failedLine = "The server didn’t answer. Check the connection and try again."
    /// `TryAgainButton`'s labels.
    public static let tryAgain = "Try again"
    public static let tryingAgain = "Loading again"
    public static let goneLine = "It may have been deleted, here or on another device."
    private static let opensOnline = "It needs a connection to load. It will open once you are back online."
    private static let itOpens = "It opens once you’re back online."

    /// `isMine(uri, did)`: a record in your repo, so one that is missing is
    /// gone and not someone else's.
    public static func isMine(_ uri: String?, did: String?) -> Bool {
        guard let did, !did.isEmpty, let uri else { return false }
        return Permalinks.splitAtUri(uri)?.did == did
    }

    // MARK: The link

    /// What a page's handle came to.
    public enum Lookup: Sendable, Hashable { case missing, offline, failed }

    /// The page a link names.
    public enum Page: Sendable, Hashable { case tracker, settings, area }

    /// `UNRESOLVED`: the link's handle didn't lead to an account.
    public static func unresolved(_ lookup: Lookup, _ page: Page) -> MissingRecord {
        switch (lookup, page) {
        case (.missing, _): nobody
        case (.offline, .tracker): MissingRecord(.offline, "This tracker needs a connection", itOpens)
        case (.offline, .settings):
            MissingRecord(.offline, "These settings need a connection", "They open once you’re back online.")
        case (.offline, .area): MissingRecord(.offline, "This area needs a connection", itOpens)
        case (.failed, .tracker): MissingRecord(.failed, "This tracker didn’t load")
        case (.failed, .settings): MissingRecord(.failed, "These settings didn’t load")
        case (.failed, .area): MissingRecord(.failed, "This area didn’t load")
        }
    }

    /// `UnresolvedLink`: the same for a "challenge" or a "check-in".
    public static func unresolved(_ lookup: Lookup, what: String) -> MissingRecord {
        switch lookup {
        case .missing: nobody
        case .offline: MissingRecord(.offline, "This \(what) needs a connection", itOpens)
        case .failed: MissingRecord(.failed, "This \(what) didn’t load")
        }
    }

    private static let nobody = MissingRecord(.gone, "No account has that handle",
                                              "The link may be mistyped, or the handle may have changed.", announced: true)

    // MARK: Yours

    /// Your own record the store doesn't hold; nil while the load is out.
    /// `refused` is the store's `wasRefused`, which says more than any reason a
    /// load can give.
    public static func yours(_ state: MissingState, _ page: Page, refused: Bool = false) -> MissingRecord? {
        if refused, page != .area {
            return MissingRecord(.refused, "This tracker wasn’t saved",
                                 "The server refused it, so it isn’t in your account. Make it again.")
        }
        switch (state, page) {
        case (.wait, _): return nil
        case (.gone, .tracker): return MissingRecord(.gone, "This tracker is gone", goneLine)
        case (.gone, .settings):
            return settingsNotHere(yours: true)
        case (.gone, .area): return MissingRecord(.gone, "This area is gone", goneLine)
        case (.offline, .tracker):
            return MissingRecord(.offline, "This tracker isn’t on this device yet", opensOnline)
        case (.offline, .settings):
            return MissingRecord(.offline, "This tracker isn’t on this device yet",
                                 "Its settings need a connection to load. They open once you’re back online.")
        case (.offline, .area): return MissingRecord(.offline, "This area isn’t on this device yet", opensOnline)
        case (.failed, .tracker): return MissingRecord(.failed, "This tracker didn’t load")
        case (.failed, .settings): return MissingRecord(.failed, "These settings didn’t load")
        case (.failed, .area): return MissingRecord(.failed, "This area didn’t load")
        }
    }

    /// Settings that aren't here: yours is gone, or it was never yours.
    public static func settingsNotHere(yours: Bool) -> MissingRecord {
        MissingRecord(.gone, "These settings aren’t here", yours
            ? "This tracker isn’t in your account any more. It may have been deleted, here or on another device."
            : "Only your own trackers have settings, and this one isn’t yours.")
    }

    // MARK: Someone else's

    /// Why someone's tracker can't be shown (§9.2). The card always follows the
    /// loading page, so it is always announced.
    public enum Remote: Sendable, Hashable {
        /// The blocks, read before anything of theirs is shown, didn't load.
        case blocksUnread(online: Bool)
        /// Their own server's read.
        case offline, failed, missing
        /// A record of a kind this app doesn't draw.
        case otherKind
        /// Kept in a private space: `why` the reason's words
        /// (`SpacesView.remoteSpaceWhy`).
        case space(SpaceReason, why: String)
    }

    public enum SpaceReason: Sendable, Hashable { case offline, failed, other }

    public static func someoneElses(_ reason: Remote) -> MissingRecord {
        switch reason {
        case .blocksUnread(online: false), .offline: unresolved(.offline, .tracker)
        case .blocksUnread(online: true): unresolved(.failed, .tracker)
        case .failed:
            MissingRecord(.failed, "This tracker didn’t load", "Its owner’s server didn’t answer. Try again in a moment.")
        case .missing:
            MissingRecord(.gone, "This tracker is gone", "It may have been deleted, or the link is wrong.", announced: true)
        case .otherKind:
            MissingRecord(.gone, "This tracker is gone", "It isn’t a kind of tracker this app can show.", announced: true)
        case .space(.offline, let why): MissingRecord(.offline, "This tracker needs a connection", why)
        case .space(.failed, let why): MissingRecord(.failed, "This tracker didn’t load", why)
        case .space(.other, let why): MissingRecord(.gone, "This tracker can’t be shown", why, announced: true)
        }
    }
}
