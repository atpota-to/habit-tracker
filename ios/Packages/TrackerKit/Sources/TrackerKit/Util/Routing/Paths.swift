// The app's paths (docs/ios/port/11-screens-home-checkin.md §2.2, §2.15,
// §10.3; 00-conventions.md §3.14; `src/app/nav.js`, `app/routes.jsx`'s
// redirects, `constants/legal.js`): what a link's address is, what record or
// public page an address names, and which of the four places it belongs to.
//
// The movers (`openTracker`, `goBack`, …) and the routes themselves are the
// app's (`App/AppRoute.swift`, `App/AppRouter.swift`); `areaPath` is 08's
// `Areas`. A path keeps the web's form, so links, share cards and App Intents
// compare equal with the web's: every segment is `encodeURIComponent`'s
// (a DID's colons are `%3A`), and a record's permalink is not encoded at all.

import Foundation

// MARK: - Names

/// The four places: Home · Trackers · Friends · You.
public enum Place: String, Sendable, Hashable, Codable, CaseIterable { case home, trackers, friends, you }

/// What a tracker's permalink may end with: its whole history, or the page
/// with the log sheet over it.
public enum TrackerSuffix: String, Sendable, Hashable, Codable { case history, log }

/// A tracker's settings sections (`Sections.jsx#SECTION_IDS`), in order.
/// `health` is native only (25 §3.3).
public enum TrackerSettingsSection: String, Sendable, Hashable, Codable, CaseIterable {
    case details, input, goal, metrics, checkins, sharing, connection, health, more
}

/// `/trackers/new[/details|goal|who|all]`: New tracker's steps, and every
/// setting on one page.
public enum NewTrackerStep: String, Sendable, Hashable, Codable, CaseIterable {
    case kind, details, goal, who, all

    /// The form's step; nil for `.all`, the one-page form.
    public var formStep: FormStep? {
        switch self {
        case .kind: .kind
        case .details: .details
        case .goal: .goal
        case .who: .who
        case .all: nil
        }
    }
}

// MARK: - Paths

/// Path builders, and the constants they start from.
public enum Paths {
    public static let homePath = "/"
    /// Trackers, the list: the place's other view, and the only one that
    /// draws archived trackers and where areas are made.
    public static let listPath = "/trackers"
    /// The Trackers place's own page, where its tab and every plain way to
    /// Trackers go: the board (web D-39; it was the list). Both views keep the
    /// address they had.
    public static let trackersPath = boardPath
    /// `AREAS_PATH`: Trackers grouped by area, where an area's page goes back to.
    public static let areasPath = "/trackers?group=folder"
    public static let boardPath = "/trackers/board"
    public static let newTrackerPath = "/trackers/new"
    public static let friendsPath = "/friends"
    public static let groupsPath = "/friends/groups"
    public static let newChallengePath = "/friends/groups/new"
    public static let newGroupPath = "/friends/groups/new-group"
    public static let youPath = "/profile"
    public static let editProfilePath = "/profile/edit"
    public static let checkinsPath = "/check-ins"
    public static let settingsPath = "/settings"
    public static let blockedPath = "/settings/blocked"
    /// A moderator's page (web D-66).
    public static let moderationPath = "/settings/moderation"
    public static let spacesPath = "/settings/spaces"
    public static let invitesPath = "/settings/invites"
    public static let deleteAccountPath = "/settings/delete-account"
    public static let notificationsPath = "/notifications"
    public static let achievementsPath = "/achievements"
    public static let leaderboardPath = "/leaderboard"
    public static let signInPath = "/sign-in"
    public static let createAccountPath = "/create-account"
    public static let privacyPath = "/privacy"
    public static let termsPath = "/terms"
    public static let contactPath = "/contact"

    /// A tracker's page, public or in a space; Trackers when the URI is no
    /// record's. `suffix` is `history`, `log` or `edit[/section]`.
    public static func trackerPath(_ uri: String?, suffix: String? = nil) -> String {
        Permalinks.recordPath(forUri: uri, suffix: suffix) ?? trackersPath
    }

    /// A tracker's settings, or one section of them.
    public static func trackerSettingsPath(_ uri: String?, section: TrackerSettingsSection? = nil) -> String {
        trackerPath(uri, suffix: section.map { "edit/\($0.rawValue)" } ?? "edit")
    }

    /// A tracker's whole history.
    public static func trackerHistoryPath(_ uri: String?) -> String {
        trackerPath(uri, suffix: TrackerSuffix.history.rawValue)
    }

    /// A check-in in progress.
    public static func checkinPath(_ id: String) -> String { "/check-in/\(URIComponent.encode(id))" }

    /// A check-in's summary.
    public static func checkinDonePath(_ id: String) -> String { "/check-in/\(URIComponent.encode(id))/done" }

    /// A check-in's setup; `new` makes one.
    public static func checkinSetupPath(_ id: String) -> String { "\(checkinsPath)/\(URIComponent.encode(id))" }

    /// Someone's profile (a DID or a handle), or You for nobody. `tab` is a
    /// `ProfileTab`'s value; none is Trackers.
    public static func profilePath(_ actor: String?, tab: String? = nil) -> String {
        guard let actor, !actor.isEmpty else { return youPath }
        guard let tab, !tab.isEmpty else { return "/profile/\(URIComponent.encode(actor))" }
        return "/profile/\(URIComponent.encode(actor))/\(URIComponent.encode(tab))"
    }

    /// One logged entry with its thread, from its address: its space
    /// permalink in a space; Friends when there is no entry.
    public static func activityPath(_ uri: String?) -> String {
        guard SpaceURI.isAtURI(uri), let p = Permalinks.splitAtUri(uri) else { return friendsPath }
        if p.space != nil { return Permalinks.recordPath(forUri: uri) ?? friendsPath }
        return activityPath(did: p.did, rkey: p.rkey)
    }

    /// One logged entry with its thread; Friends when either part is missing.
    public static func activityPath(did: String?, rkey: String?) -> String {
        guard let did, let rkey, !did.isEmpty, !rkey.isEmpty else { return friendsPath }
        return "/activity/\(URIComponent.encode(did))/\(URIComponent.encode(rkey))"
    }

    /// A challenge, or its space permalink; Groups when the URI is no record's.
    public static func challengePath(_ uri: String?) -> String {
        guard let p = Permalinks.splitAtUri(uri) else { return groupsPath }
        if p.space != nil { return Permalinks.recordPath(forUri: uri) ?? groupsPath }
        return "/challenge/\(URIComponent.encode(p.did))/\(URIComponent.encode(p.rkey))"
    }

    /// A group's own page: the Groups screen with `?group=<space uri>`.
    public static func groupPagePath(_ uri: String?) -> String {
        guard let uri, !uri.isEmpty else { return groupsPath }
        return "\(groupsPath)?group=\(URIComponent.encode(uri))"
    }
}

// MARK: - The legal pages

/// The legal pages (P6.19, C-194): the app draws none of them, it opens the
/// web's in a Safari sheet.
public enum LegalPage: String, Sendable, Hashable, Codable, CaseIterable {
    case privacy, terms, contact

    public var path: String {
        switch self {
        case .privacy: Paths.privacyPath
        case .terms: Paths.termsPath
        case .contact: Paths.contactPath
        }
    }

    /// The link's words, and the sheet's name.
    public var title: String {
        switch self {
        case .privacy: "Privacy policy"
        case .terms: "Terms of use"
        case .contact: "Contact"
        }
    }

    /// The legal page at an address, as the router reads it (`publicPageOf`'s
    /// rule): in any case and escape, a trailing slash, a query and a hash
    /// allowed; nothing under one.
    public static func of(path: String) -> LegalPage? {
        let segs = PathText.segments(PathText.routed(PathText.beforeQuery(path)))
        guard segs.count == 1, let word = URIComponent.decode(segs[0]) else { return nil }
        let lower = GoalText.jsLowerCase(word)
        return allCases.first { PathText.same($0.rawValue, lower) }
    }

    /// The web page to show; nil where none is set up, and the link is then
    /// left out.
    public func url(_ config: AppConfig) -> URL? {
        switch self {
        case .privacy: return config.privacyPolicyURL
        case .terms: return config.termsURL
        case .contact:
            guard let base = config.webAppURL?.absoluteString else { return nil }
            var bytes = base.utf8[...]
            while bytes.last == UInt8(ascii: "/") { bytes.removeLast() }
            return URL(string: String(decoding: bytes, as: UTF8.self) + path)
        }
    }
}

// MARK: - Reading an address

/// The screen a visitor who is not signed in can read at an address (D-22).
public enum PublicPage: String, Sendable, Equatable { case profile, tracker, challenge, activity, legal }

/// What a record's collection opens as.
public enum RecordKind: String, Sendable, Hashable {
    /// The six tracker lexicons.
    case tracker
    case challenge
    /// One logged entry: the activity screen.
    case entry
    /// An area: its page (D-27).
    case folder
}

/// Where a record permalink goes.
public enum RecordTarget: Sendable, Hashable {
    case tracker(suffix: TrackerSuffix?)
    /// `…/edit[/:section]`, the section as written; one that isn't a
    /// `TrackerSettingsSection` shows no section.
    case settings(section: String?)
    case challenge, activity
    /// A folder in a public repo, anyone's (12 sends someone else's on to
    /// their profile).
    case area
    case notFound
}

/// Which flow a path is, of the ones the focus layout draws.
public enum FlowKind: String, Sendable, Hashable {
    /// A check-in.
    case checkin
    /// Its summary.
    case summary
    /// New tracker, a new challenge or a new group.
    case form
}

/// Reads an address. Every rule here takes a path with or without its query
/// and hash and reads the path alone (the web hands most of them a
/// `pathname`, which has neither).
public enum RouteParser {
    /// The signed-in account, as a link may name it.
    public struct Me: Sendable, Hashable {
        public var did: String?
        public var handle: String?

        public init(did: String?, handle: String? = nil) {
            self.did = did
            self.handle = handle
        }
    }

    /// `recordKind`: nil for a collection with no screen of its own.
    public static func recordKind(_ nsid: String?) -> RecordKind? {
        guard let collection = nsid.flatMap(TrackerCollection.init(nsid:)) else { return nil }
        if collection.substrate != nil { return .tracker }
        switch collection {
        case .challenge: return .challenge
        case .entry: return .entry
        case .folder: return .folder
        default: return nil
        }
    }

    /// `recordTarget`: the screen a record permalink opens. An unknown suffix
    /// is not found, and so are a folder's `/edit` or `/history` and a folder
    /// in the `/space/…` form (a group's descriptor is never an area).
    public static func recordTarget(_ pathname: String?) -> RecordTarget {
        switch Permalinks.parseRecordRoute(PathText.beforeQuery(pathname ?? "")) {
        case .record(_, let nsid, _, let space, let suffix)?:
            switch recordKind(nsid) {
            case .folder?: return suffix == nil && space == nil ? .area : .notFound
            case .challenge?: return suffix == nil ? .challenge : .notFound
            case .entry?: return suffix == nil ? .activity : .notFound
            case .tracker?:
                guard let suffix else { return .tracker(suffix: nil) }
                return TrackerSuffix(rawValue: suffix).map { .tracker(suffix: $0) } ?? .notFound
            case nil: return .notFound
            }
        case .recordEdit(_, let nsid, _, _, let section)?:
            return recordKind(nsid) == .tracker ? .settings(section: section) : .notFound
        case .profile?, nil:
            return .notFound
        }
    }

    /// `publicPageOf`: the public page at an address, or nil when it isn't
    /// public and keeps the signed-out gate's own page (`GatePhase.signedOutView`).
    /// It names the screen the router would draw: an empty segment inside the
    /// path, or one that doesn't percent-decode, is no page; a trailing slash,
    /// the query and the hash change nothing. A tracker's `/log` and settings,
    /// an area and every `/space/…` address stay behind the sign-in.
    public static func publicPageOf(_ pathname: String?) -> PublicPage? {
        let segs = PathText.segments(PathText.routed(PathText.beforeQuery(pathname ?? "")))
        var words: [String] = []
        for seg in segs {
            guard !seg.isEmpty, let word = URIComponent.decode(seg) else { return nil }
            words.append(word)
        }
        if segs.count == 1, LegalPage.of(path: segs[0]) != nil { return .legal }
        if PathText.same(segs[0], "challenge") { return segs.count == 3 ? .challenge : nil }
        if PathText.same(segs[0], "activity") { return segs.count == 3 ? .activity : nil }
        guard PathText.same(segs[0], "profile"), segs.count >= 2 else { return nil }
        // The router matches `profile/edit` in any case, escaped or not.
        if segs.count == 2 { return Permalinks.isEdit(words[1]) ? nil : .profile }
        if segs.count == 3 { return FriendsProfile.profileTab(words[2]) == nil ? nil : .profile }
        switch recordTarget("/" + segs.joined(separator: "/")) {
        case .tracker(let suffix): return suffix == .log ? nil : .tracker
        case .challenge: return .challenge
        case .activity: return .activity
        case .settings, .area, .notFound: return nil
        }
    }

    /// `isMe`: is an address's actor (a DID or a handle, `@` optional) the
    /// signed-in account?
    public static func isMe(_ actor: String?, _ me: Me?) -> Bool {
        guard let actor, !actor.isEmpty, let me else { return false }
        if let did = me.did, !did.isEmpty, PathText.same(actor, did) { return true }
        guard let handle = me.handle, !handle.isEmpty else { return false }
        return PathText.same(handleKey(actor), handleKey(handle))
    }

    /// `h.replace(/^@/, '').toLowerCase()`.
    private static func handleKey(_ handle: String) -> String {
        let bytes = handle.utf8
        return GoalText.jsLowerCase(bytes.first == UInt8(ascii: "@")
            ? String(decoding: bytes.dropFirst(), as: UTF8.self) : handle)
    }

    /// `tabForPath`: the place a path belongs to, or nil for a flow or
    /// nowhere. `me` tells your own profile and trackers (You, Trackers) from
    /// someone else's (Friends), whether the link names you by DID or handle.
    public static func tabForPath(_ pathname: String?, me: Me?) -> Place? {
        let p = PathText.rooted(PathText.beforeQuery(pathname ?? ""))
        if p == Paths.homePath { return .home }
        let unknown = (me?.did ?? "").isEmpty
        let segs = PathText.segments(p)
        switch segs[1] {
        case "trackers": return PathText.hasPrefix(p, Paths.newTrackerPath) ? nil : .trackers
        case "friends", "challenge", "activity": return .friends
        case "check-ins", "settings", "notifications", "achievements", "leaderboard": return .you
        case "space":
            let route = record(p)
            switch route.flatMap({ recordKind($0.nsid) }) {
            case .challenge?, .entry?: return .friends
            default:
                // Another member's tracker in a group is a friend's, as on a profile.
                guard !unknown, let route else { return .trackers }
                return isMe(route.actor, me) ? .trackers : .friends
            }
        case "profile":
            if p == Paths.youPath || p == Paths.editProfilePath { return .you }
            guard let parsed = Permalinks.parseRecordRoute(p) else {
                // Your profile's editor in another case or escape, or an actor
                // that doesn't decode: someone's profile that can't be found.
                return segs.count > 2 && URIComponent.decode(segs[2]) == nil ? .friends : .you
            }
            if case .profile(let actor, _) = parsed { return isMe(actor, me) ? .you : .friends }
            guard let route = record(p) else { return nil }
            switch recordKind(route.nsid) {
            case .challenge?, .entry?: return .friends
            case .tracker?, .folder?: return unknown || isMe(route.actor, me) ? .trackers : .friends
            case nil: return nil
            }
        default: return nil
        }
    }

    /// Whose record a path names and its collection, with or without `/edit`.
    private static func record(_ p: String) -> (actor: String, nsid: String)? {
        switch Permalinks.parseRecordRoute(p) {
        case .record(let actor, let nsid, _, _, _)?, .recordEdit(let actor, let nsid, _, _, _)?: (actor, nsid)
        case .profile?, nil: nil
        }
    }

    /// `flowOf`: the flow at a path, or nil. The boot screen takes its shape
    /// from it, so a flow never boots inside the tabs.
    public static func flowOf(_ pathname: String?) -> FlowKind? {
        let p = PathText.rooted(PathText.beforeQuery(pathname ?? ""))
        let segs = PathText.segments(p)
        if segs[1] == "check-in", segs.count > 2, !segs[2].isEmpty {
            if segs.count == 3 { return .checkin }
            if segs.count == 4, segs[3] == "done" { return .summary }
        }
        if p == Paths.newTrackerPath || PathText.hasPrefix(p, Paths.newTrackerPath + "/") { return .form }
        if p == Paths.newChallengePath || p == Paths.newGroupPath { return .form }
        return nil
    }

    /// Where an old address leads now (`routes.jsx` REDIRECTS, and the two
    /// ways in once signed in), or nil when it isn't one. As the router
    /// matches: A to Z in any case, a trailing slash allowed, and the address
    /// decoded whole, or not at all when any escape in it is malformed.
    public static func redirect(_ pathname: String?) -> String? {
        let path = PathText.beforeQuery(pathname ?? "")
        guard PathText.hasPrefix(path, "/") else { return nil }
        let written = PathText.segments(PathText.routed(path)), decoded = written.compactMap(URIComponent.decode)
        let segs = (decoded.count == written.count ? decoded : written).map { seg in
            String(decoding: seg.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }, as: UTF8.self)
        }
        let alone = segs.count == 1
        switch segs[0] {
        case "feed": return Paths.friendsPath
        case "challenges": return segs.count == 2 && segs[1] == "new" ? Paths.newChallengePath : Paths.groupsPath
        case "insights": return Paths.boardPath
        case "folder": return Paths.listPath
        case "log", "quick-log": return Paths.homePath
        case "record", "sign-in", "create-account": return alone ? Paths.homePath : nil
        default: return nil
        }
    }
}
