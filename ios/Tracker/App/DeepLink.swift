// Where an address opens the app (docs/ios/port/11-screens-home-checkin.md
// §1.3, §2.2; 12-screens-trackers.md §1.2, 13-screens-social-you.md §1.2;
// `src/app/routes.jsx`). An address is a web path with its query: a universal
// link, a reminder's tap, a push's `url`, the launch argument `-route`. The
// router's rules are kept: words match in any case and escape, a trailing slash
// changes nothing, and an address it has no page for is "not found".
//
// A page further in is opened over the page its Back goes to on the web, so the
// system's back button always leads into the app.

import TrackerKit

nonisolated struct DeepLink: Sendable, Equatable {
    /// What the Trackers tab shows, where the address says (12 §1.3).
    enum TrackersPage: Sendable, Equatable {
        case list(TrackersViewState.Grouping)
        /// Your trackers for no key.
        case board(key: String?, TrackersViewState.Grouping)
    }

    /// The place to stand on; nil for a page of no place, which opens on the
    /// one you are in.
    var place: Place?
    /// The place's stack from its root.
    var stack: [AppRoute] = []
    /// The flow over it.
    var flow: FlowRoute?
    /// Edit profile, a sheet over You.
    var editsProfile = false
    var trackers: TrackersPage?
    /// `…/edit/goal?add=checkpoint`: the settings page's seed (P9.2).
    var addCheckpoint: String?
    /// `/friends/groups/new-group?kind=own`: the kind New group opens on.
    var newGroupKind: AtGroupKind?
    /// A legal page: the web's, in a sheet over whatever is showing.
    var legal: LegalPage?

    // MARK: Signed in

    static func resolve(_ address: String, me: RouteParser.Me?) -> DeepLink {
        let (path, query) = split(address)
        if let legal = LegalPage.of(path: path) { return DeepLink(legal: legal) }
        guard let words = words(path) else { return missing(path, me: me) }
        if let to = RouteParser.redirect(path) { return resolve(to, me: me) }
        guard let first = words.first else { return DeepLink(place: .home) }
        let rest = words.dropFirst().map(\.lower)
        switch (first.lower, rest.count) {
        case ("check-ins", 0): return DeepLink(place: .you, stack: [.checkins])
        case ("check-ins", 1): return DeepLink(place: .you, stack: [.checkins, .checkinSetup(id: words[1].text)])
        case ("check-in", 1): return flow(.checkin(id: words[1].text))
        case ("check-in", 2) where rest[1] == "done": return flow(.checkinDone(id: words[1].text, rkey: nil))
        case ("trackers", 0):
            return DeepLink(place: .trackers, trackers: .list(grouping(query)))
        case ("trackers", 1) where rest[0] == "board":
            return DeepLink(place: .trackers, trackers: .board(key: value("board", query), grouping(query)))
        case ("trackers", _) where rest[0] == "new":
            return flow(.newTracker(step: step(words.dropFirst(2).map(\.text)), kind: kind(query),
                                    startIn: value("in", query) == "personal" ? .personal : nil))
        case ("friends", 0): return DeepLink(place: .friends)
        case ("friends", 1) where rest[0] == "groups":
            // A sign-in as the group ends in a sheet here, never in an address:
            // a link's `group-signin` and `error` say nothing.
            guard let group = value("group", query) else { return DeepLink(place: .friends, stack: [.groups]) }
            return DeepLink(place: .friends, stack: [.groups, .group(uri: group)])
        case ("friends", 2) where rest == ["groups", "new"]: return flow(.newChallenge)
        case ("friends", 2) where rest == ["groups", "new-group"]:
            var link = flow(.newGroup)
            link.newGroupKind = value("kind", query) == AtGroupKind.own.rawValue ? .own : nil
            return link
        case ("challenge", 2):
            guard let uri = recordURI(words, .challenge) else { return missing(path, me: me) }
            return DeepLink(place: .friends, stack: [.groups, .challenge(uri: uri)])
        case ("activity", 2):
            guard let uri = recordURI(words, .entry) else { return missing(path, me: me) }
            return DeepLink(place: .friends, stack: [.activity(uri: uri)])
        case ("profile", 0): return DeepLink(place: .you)
        case ("profile", 1):
            if rest[0] == "edit" { return DeepLink(place: .you, editsProfile: true) }
            return profile(words[1].text, tab: .trackers, path: path, me: me)
        case ("profile", 2): return profile(words[1].text, tab: FriendsProfile.profileTab(words[2].text), path: path, me: me)
        case ("profile", _), ("space", 6...): return record(path, query: query, me: me)
        case ("settings", 0): return DeepLink(place: .you, stack: [.settings])
        case ("settings", 1) where rest[0] == "blocked": return DeepLink(place: .you, stack: [.settings, .blockedAccounts])
        case ("settings", 1) where rest[0] == "moderation": return DeepLink(place: .you, stack: [.settings, .moderation])
        case ("settings", 1) where rest[0] == "spaces": return DeepLink(place: .you, stack: [.settings, .spaces])
        case ("settings", 1) where rest[0] == "invites": return DeepLink(place: .you, stack: [.settings, .invites])
        case ("settings", 1) where rest[0] == "delete-account": return DeepLink(place: .you, stack: [.settings, .deleteAccount])
        case ("notifications", 0): return DeepLink(place: .you, stack: [.notifications])
        case ("achievements", 0): return DeepLink(place: .you, stack: [.achievements])
        case ("leaderboard", 0): return DeepLink(place: .you, stack: [.achievements, .leaderboard])
        default: return missing(path, me: me)
        }
    }

    private static func flow(_ route: FlowRoute) -> DeepLink {
        DeepLink(place: route.place, stack: route.parent, flow: route)
    }

    /// Someone's profile at a tab nobody has: a page of its own (`NoSuchPage`
    /// in `src/screens/profile/Profile.jsx`), with the profile under it.
    static func isUnknownProfileTab(_ path: String) -> Bool {
        guard let words = words(split(path).path), words.count == 3, words[0].lower == "profile" else { return false }
        return FriendsProfile.profileTab(words[2].text) == nil && !RecordUriRule.actor(words[1].text).isEmpty
    }

    private static func missing(_ path: String, me: RouteParser.Me?) -> DeepLink {
        DeepLink(place: RouteParser.tabForPath(path, me: me), stack: [.notFound(path: path)])
    }

    /// Your own profile is You, except its lists of people, which You links to.
    private static func profile(_ written: String, tab: ProfileTab?, path: String, me: RouteParser.Me?) -> DeepLink {
        let actor = RecordUriRule.actor(written)
        if actor.isEmpty { return missing(path, me: me) }
        let people = FriendsProfile.isPeopleTab(tab)
        if RouteParser.isMe(actor, me) {
            return DeepLink(place: .you, stack: people ? [.profile(actor: actor, tab: tab)] : [])
        }
        let head = AppRoute.profile(actor: actor, tab: people || tab == .trackers ? nil : tab)
        guard let tab else { return DeepLink(place: .friends, stack: [head, .notFound(path: path)]) }
        return DeepLink(place: .friends, stack: people ? [head, .profile(actor: actor, tab: tab)] : [head])
    }

    /// `/profile/:actor/:nsid/:rkey[/…]` and its `/space/…` form.
    private static func record(_ path: String, query: String, me: RouteParser.Me?) -> DeepLink {
        let target = RouteParser.recordTarget(path)
        guard target != .notFound, let route = Permalinks.parseRecordRoute(path), let uri = uri(of: route) else {
            return missing(path, me: me)
        }
        let place = RouteParser.tabForPath(path, me: me)
        switch target {
        case .tracker(.history?) where place != .friends:
            return DeepLink(place: place, stack: [.tracker(uri: uri, suffix: nil), .tracker(uri: uri, suffix: .history)])
        // Someone else's has no history page of its own: it draws their tracker.
        case .tracker(let suffix):
            return DeepLink(place: place, stack: above(uri, in: place) + [.tracker(uri: uri, suffix: suffix)])
        case .settings(let written):
            let section = written.flatMap(TrackerSettingsSection.init(rawValue:))
            let adds = section == .goal && value("add", query) == "checkpoint"
            // A section's Back is the whole page, and the whole page's the
            // tracker (`TrackerSettings.jsx`'s two `useBack`s).
            let whole: [AppRoute] = [.tracker(uri: uri, suffix: nil), .trackerSettings(uri: uri, section: nil)]
            return DeepLink(place: place, stack: section == nil ? whole : whole + [.trackerSettings(uri: uri, section: section)],
                            addCheckpoint: adds ? uri : nil)
        case .challenge: return DeepLink(place: place, stack: [.groups, .challenge(uri: uri)])
        case .activity: return DeepLink(place: place, stack: [.activity(uri: uri)])
        case .area:
            // Its Back is Trackers grouped by area.
            return DeepLink(place: place, stack: [.area(uri: uri)], trackers: place == .trackers ? .list(.folder) : nil)
        case .notFound: return missing(path, me: me)
        }
    }

    /// What someone else's tracker opens over (`RemoteTracker.jsx`'s
    /// `useBack`): the group whose space it is in, else its owner's profile.
    /// Yours is over Trackers.
    private static func above(_ uri: String, in place: Place?) -> [AppRoute] {
        guard place == .friends else { return [] }
        if let space = SpaceURI.parse(uri), space.type == SpaceType.group.nsid { return [.groups, .group(uri: space.spaceUri)] }
        return Permalinks.splitAtUri(uri).map { [.profile(actor: $0.did, tab: nil)] } ?? []
    }

    // MARK: Signed out

    /// What a visitor who opens an address reads (`GatePhase.signedOutView`,
    /// 11 §2.15), from its root. A tracker or a check-in is opened over its
    /// owner's profile (a tracker's history is the tracker's page); a profile
    /// and a challenge are the root of their link.
    static func visitor(_ address: String) -> [VisitorRoute] {
        let from = AuthWords.returnPathFor(address)
        switch GatePhase.signedOutView(address) {
        case .landing: return [.landing(from: from)]
        case .createAccount: return [.createAccount(from: Paths.homePath)]
        case .signIn: return [.signIn(from: from)]
        case .publicPage:
            let page = resolve(address, me: nil)
            // The legal pages are a sheet over the landing.
            guard page.legal == nil, let last = page.stack.last, last.isPublic else { return [.landing(from: Paths.homePath)] }
            switch last {
            case .tracker(let uri, _), .activity(let uri):
                guard let owner = Permalinks.splitAtUri(uri)?.did else { return [.page(last)] }
                return [.page(.profile(actor: owner, tab: nil)), .page(last)]
            case .challenge: return [.page(last)]
            default: return page.stack.map(VisitorRoute.page)
            }
        }
    }

    // MARK: Reading an address

    /// A path segment as the router reads it.
    private struct Word {
        /// Decoded, as a parameter takes it.
        var text: String
        /// Its A to Z lowered, as the router compares its own words.
        var lower: String
    }

    /// The path, and the query without its `?`; the hash is nobody's.
    private static func split(_ address: String) -> (path: String, query: String) {
        let whole = address.utf8.prefix { $0 != UInt8(ascii: "#") }
        guard let mark = whole.firstIndex(of: UInt8(ascii: "?")) else { return (String(decoding: whole, as: UTF8.self), "") }
        return (String(decoding: whole[..<mark], as: UTF8.self),
                String(decoding: whole[whole.index(after: mark)...], as: UTF8.self))
    }

    /// The path's segments; none at all for the root. Nil when one inside is
    /// empty or doesn't percent-decode: such an address matches no page and
    /// names nobody.
    private static func words(_ path: String) -> [Word]? {
        var bytes = path.utf8[...]
        guard bytes.first == UInt8(ascii: "/") else { return bytes.isEmpty ? [] : nil }
        bytes = bytes.dropFirst()
        while bytes.last == UInt8(ascii: "/") { bytes = bytes.dropLast() }
        if bytes.isEmpty { return path.utf8.count == 1 ? [] : nil }
        var out: [Word] = []
        for part in bytes.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false) {
            guard !part.isEmpty, let text = URIComponent.decode(String(decoding: part, as: UTF8.self)) else { return nil }
            let lower = String(decoding: text.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }, as: UTF8.self)
            out.append(Word(text: text, lower: lower))
        }
        return out
    }

    /// The first value of a query item, nil when it is absent or empty.
    private static func value(_ name: String, _ query: String) -> String? {
        FormURLEncoding.decodeForm(query).first { $0.0 == name }.flatMap { $0.1.isEmpty ? nil : $0.1 }
    }

    /// By area unless the link says `?group=checkin` (web D-53, C-320).
    private static func grouping(_ query: String) -> TrackersViewState.Grouping {
        TrackersViewState.Grouping(address: value("group", query))
    }

    /// New tracker's step; an unknown one starts at the first.
    private static func step(_ rest: [String]) -> NewTrackerStep {
        rest.count == 1 ? NewTrackerStep(rawValue: rest[0]) ?? .kind : .kind
    }

    /// The kinds a link may start on: `auto`, `books` and `films` on the web,
    /// and Apple Health here (25 §3).
    private static func kind(_ query: String) -> KindID? {
        guard let kind = value("kind", query).flatMap(KindID.init(rawValue:)) else { return nil }
        return [.auto, .books, .films, .health].contains(kind) ? kind : nil
    }

    /// `/challenge/:did/:rkey` and `/activity/:did/:rkey`.
    private static func recordURI(_ words: [Word], _ collection: TrackerCollection) -> String? {
        uri(of: .record(actor: words[1].text, nsid: collection.nsid, rkey: URIComponent.encode(words[2].text), space: nil, suffix: nil))
    }

    /// A record route's at:// URI, naming the account as the link does (a
    /// handle stays one until its page looks it up); nil when a part holds a
    /// slash, which would read as another record's.
    private static func uri(of route: RecordRoute) -> String? {
        let actor = switch route {
        case .profile(let actor, _), .record(let actor, _, _, _, _), .recordEdit(let actor, _, _, _, _): RecordUriRule.actor(actor)
        }
        return actor.isEmpty ? nil : RecordUriRule.facts(route, lookup: .ready(did: actor)).uri
    }
}

/// A page of the signed-out app, all on one stack (11 §2.15).
nonisolated enum VisitorRoute: Hashable, Sendable {
    /// `from`: where a sign-in started here returns to.
    case landing(from: String)
    case createAccount(from: String)
    case signIn(from: String)
    /// A public page, read only.
    case page(AppRoute)
}
