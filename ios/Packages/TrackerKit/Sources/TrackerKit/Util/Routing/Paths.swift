// app/nav.js, the pure half, and the redirects of app/routes.jsx (11 §1.2,
// §1.3, §2.2, §2.15; 00 §3.14): what a link's address is, and what an
// address the app is handed names.
//
// The app shares links, cards and reminders in the web's form, and takes
// universal links in it, so the paths are built and read here as the web
// builds and reads them. `Permalinks` (06) holds the record permalinks; this
// file is everything around them.
//
// A path here is a URL's path as it is written, still percent-encoded
// (`location.pathname`). Like `Permalinks`, everything cuts and compares
// UTF-8 bytes, which gives the JS's answer for any string: Swift's `==`,
// `hasPrefix` and `split` go by character, and an accent typed after a `/`
// would join it.

// MARK: - Route names (00 §3.14)

/// The four places (ui/shell/navIcons.jsx#DESTINATIONS).
public enum Place: String, Sendable, Hashable, Codable, CaseIterable { case home, trackers, friends, you }

/// What may follow a tracker's permalink and still be its page.
public enum TrackerSuffix: String, Sendable, Hashable, Codable { case history, log }

/// The sections of a tracker's settings, `…/edit/<section>`
/// (screens/tracker/settings/Sections.jsx#SECTION_IDS).
public enum TrackerSettingsSection: String, Sendable, Hashable, Codable, CaseIterable {
    case details, input, goal, checkins, sharing, connection, health, more   // health: native only (25 §3.3)
}

// MOVE(2j2): owed to this enum, not moved from it. 00 §3.14 gives
// `NewTrackerStep` a member
//     public var formStep: FormStep? { FormStep(rawValue: rawValue) }
// (nil for `.all`, the one page). `FormStep` is 05's
// (Util/Forms/TrackerForm.swift, the unit that builds `TrackerForm`: 2j2,
// which was 2j before the plan was cut again) and is not in the tree yet.
// The unit that adds `FormStep` adds this member here, with a case in
// PathsTests.routeNames.

/// New tracker's steps, and the one page with every setting:
/// `/trackers/new[/details|goal|who|all]` (utils/trackerForm.js#STEPS and
/// ONE_PAGE).
public enum NewTrackerStep: String, Sendable, Hashable, Codable, CaseIterable {
    case kind, details, goal, who, all

    /// What follows `/trackers/new` for this step: nothing for the first
    /// (trackerForm.js#pathForStep; pageTransition.js#NEW_TRACKER_STEPS).
    public var pathSegment: String {
        self == .kind ? "" : rawValue
    }

    /// The step a path segment names, as `pathSegment` writes it.
    public init?(pathSegment: String) {
        guard let step = Self.allCases.first(where: { JSText.utf8Equal($0.pathSegment, pathSegment) }) else { return nil }
        self = step
    }
}

/// A flow, of the ones drawn full screen (nav.js#flowOf).
public enum FlowKind: String, Sendable, Hashable, Codable, CaseIterable {
    /// A check-in's cards.
    case checkin
    /// A check-in's summary.
    case summary
    /// New tracker, a new challenge or a new group.
    case form
}

/// The screen a visitor who is not signed in reads at an address
/// (nav.js#publicPageOf; D-22).
public enum PublicPage: String, Sendable, Equatable { case profile, tracker, challenge, activity }

/// What a record's collection opens as (nav.js#recordKind).
public enum RecordKind: String, Sendable, Hashable, CaseIterable {
    /// One of the six tracker collections.
    case tracker
    case challenge
    /// One logged entry: the activity screen.
    case entry
    /// No screen of its own (D-13).
    case folder
}

/// Where a record permalink goes (nav.js#recordTarget).
public enum RecordTarget: Sendable, Hashable {
    /// A tracker's page, its history, or its page with the log sheet over it.
    case tracker(suffix: TrackerSuffix?)
    /// `…/edit[/:section]`. `section` is what the path says, whatever it
    /// is: the settings screen shows the whole page for a name that is no
    /// `TrackerSettingsSection`.
    case trackerSettings(section: String?)
    case challenge
    case activity
    /// A folder: no screen of its own, so Trackers grouped by folder.
    case redirect(String)
    case notFound
}

// MARK: - Paths

/// What a link's address is (nav.js's path builders). Every part a builder
/// puts in is written with `encodeURIComponent`, so a DID's colons are
/// `%3A`; a record permalink is `Permalinks`' and is not encoded.
public enum Paths {
    public static let homePath = "/"
    public static let trackersPath = "/trackers"
    public static let boardPath = "/trackers/board"
    public static let newTrackerPath = "/trackers/new"
    public static let friendsPath = "/friends"
    public static let groupsPath = "/friends/groups"
    public static let newChallengePath = "/friends/groups/new"
    public static let newGroupPath = "/friends/groups/new-group"
    public static let youPath = "/profile"
    public static let checkinsPath = "/check-ins"
    public static let settingsPath = "/settings"
    public static let spacesPath = "/settings/spaces"
    public static let invitesPath = "/settings/invites"

    // nav.js writes these five where its movers use them.
    public static let notificationsPath = "/notifications"
    public static let achievementsPath = "/achievements"
    public static let leaderboardPath = "/leaderboard"
    public static let editProfilePath = "/profile/edit"
    public static let blockedAccountsPath = "/settings/blocked"

    /// A tracker's page: its permalink, in the public repo or in a space.
    /// Trackers for a URI that is no record's.
    public static func trackerPath(_ uri: String?, suffix: TrackerSuffix? = nil) -> String {
        Permalinks.recordPath(forUri: uri, suffix: suffix?.rawValue) ?? trackersPath
    }

    /// A tracker's settings, or one section of them (`…/edit/:section`).
    /// No section is the whole page. Takes the section as a route carries
    /// it (`AppRoute.trackerSettings(uri:section:)`, 00 §3.14).
    public static func trackerSettingsPath(_ uri: String?, section: TrackerSettingsSection? = nil) -> String {
        trackerSettingsPath(uri, sectionNamed: section?.rawValue)
    }

    /// trackerSettingsPath as nav.js takes it: the section by the word a
    /// path spells, whatever it is (`RecordTarget.trackerSettings` keeps a
    /// name that is no `TrackerSettingsSection`). nil and `""` are the
    /// whole page.
    public static func trackerSettingsPath(_ uri: String?, sectionNamed section: String?) -> String {
        let suffix = if let section, !section.isEmpty { "edit/\(URIComponent.encode(section))" } else { "edit" }
        return Permalinks.recordPath(forUri: uri, suffix: suffix) ?? trackersPath
    }

    /// A tracker's whole history.
    public static func trackerHistoryPath(_ uri: String?) -> String {
        trackerPath(uri, suffix: .history)
    }

    /// A check-in in progress.
    public static func checkinPath(_ id: String) -> String {
        "/check-in/\(URIComponent.encode(id))"
    }

    /// A check-in's summary.
    public static func checkinDonePath(_ id: String) -> String {
        "/check-in/\(URIComponent.encode(id))/done"
    }

    /// A check-in's setup; `new` makes one.
    public static func checkinSetupPath(_ id: String) -> String {
        "\(checkinsPath)/\(URIComponent.encode(id))"
    }

    /// Someone's profile. `tab` is `check-ins` or `badges` (none is
    /// Trackers) or a list of people, `followers` or `following`. No actor
    /// is You.
    public static func profilePath(_ actor: String?, tab: String? = nil) -> String {
        guard let actor, !actor.isEmpty else { return youPath }
        var path = "/profile/\(URIComponent.encode(actor))"
        if let tab, !tab.isEmpty { path += "/\(URIComponent.encode(tab))" }
        return path
    }

    /// One logged entry with its thread, from its at-uri or from its
    /// author's DID and its record key.
    ///
    /// Anything that starts with `at://` is read as a URI and `rkey` is not
    /// looked at: an entry in a space keeps its permalink (the activity
    /// screen reads it there), and one that is no record's goes to Friends.
    /// So does a missing DID or key.
    public static func activityPath(_ didOrUri: String?, _ rkey: String? = nil) -> String {
        guard let didOrUri, !didOrUri.isEmpty else { return friendsPath }
        if PathText.starts(didOrUri, with: "at://") {
            guard let parts = Permalinks.splitAtUri(didOrUri) else { return friendsPath }
            if parts.space != nil { return Permalinks.recordPath(forUri: didOrUri) ?? friendsPath }
            return "/activity/\(URIComponent.encode(parts.did))/\(URIComponent.encode(parts.rkey))"
        }
        guard let rkey, !rkey.isEmpty else { return friendsPath }
        return "/activity/\(URIComponent.encode(didOrUri))/\(URIComponent.encode(rkey))"
    }

    /// A group's own page: the Groups screen with `?group=<space uri>`.
    public static func groupPagePath(_ uri: String?) -> String {
        guard let uri, !uri.isEmpty else { return groupsPath }
        return "\(groupsPath)?group=\(URIComponent.encode(uri))"
    }

    /// A challenge: `/challenge/:did/:rkey`, or its permalink in a space.
    /// Groups and challenges for a URI that is no record's.
    public static func challengePath(_ uri: String?) -> String {
        guard let parts = Permalinks.splitAtUri(uri) else { return groupsPath }
        if parts.space != nil { return Permalinks.recordPath(forUri: uri) ?? groupsPath }
        return "/challenge/\(URIComponent.encode(parts.did))/\(URIComponent.encode(parts.rkey))"
    }

    /// A step of New tracker: `/trackers/new`, then the step's own segment.
    public static func newTrackerPath(step: NewTrackerStep) -> String {
        step == .kind ? newTrackerPath : "\(newTrackerPath)/\(step.pathSegment)"
    }

    /// A place's own page (pageTransition.js#PLACE_PATHS).
    public static func placePath(_ place: Place) -> String {
        switch place {
        case .home: homePath
        case .trackers: trackersPath
        case .friends: friendsPath
        case .you: youPath
        }
    }
}

// MARK: - Reading an address

/// What an address names (nav.js's readers, and the redirects of
/// routes.jsx). `path` is a URL's path as written (`location.pathname`).
public enum RouteParser {
    /// The signed-in account, by the two names a link may use for it.
    public struct Me: Sendable, Hashable {
        public var did: String?
        public var handle: String?

        public init(did: String?, handle: String? = nil) {
            self.did = did
            self.handle = handle
        }
    }

    /// recordKind: what a collection opens as, or nil for one with no
    /// screen (the check-ins record, another app's lexicon).
    public static func recordKind(_ nsid: String?) -> RecordKind? {
        guard let nsid, let collection = TrackerCollection(nsid: nsid) else { return nil }
        if collection.substrate != nil { return .tracker }
        switch collection {
        case .challenge: return .challenge
        case .entry: return .entry
        case .folder: return .folder
        default: return nil
        }
    }

    /// recordTarget: where a record permalink goes.
    ///
    /// A folder goes to Trackers grouped by folder whatever follows it. A
    /// challenge and an entry have a page only at their plain permalink. A
    /// tracker has its page (plain, `/history`, `/log`) and its settings
    /// (`/edit[/:section]`). A profile's path, another lexicon, an unknown
    /// suffix and a path that is no permalink are not found.
    public static func recordTarget(_ path: String) -> RecordTarget {
        let nsid: String
        var suffix: String?
        var settings = false
        var section: String?
        switch Permalinks.parseRecordRoute(path) {
        case .record(_, let collection, _, _, let tail)?:
            nsid = collection
            suffix = tail
        case .recordEdit(_, let collection, _, _, let named)?:
            nsid = collection
            settings = true
            section = named
        case .profile?, nil:
            return .notFound
        }
        let plain = !settings && suffix == nil
        switch recordKind(nsid) {
        case .folder?:
            return .redirect("\(Paths.trackersPath)?group=folder")
        case .challenge?:
            return plain ? .challenge : .notFound
        case .entry?:
            return plain ? .activity : .notFound
        case .tracker?:
            if settings { return .trackerSettings(section: section) }
            guard let suffix else { return .tracker(suffix: nil) }
            for known in [TrackerSuffix.history, .log] where JSText.utf8Equal(suffix, known.rawValue) {
                return .tracker(suffix: known)
            }
            return .notFound
        case nil:
            return .notFound
        }
    }

    /// publicPageOf: the screen a visitor who is not signed in reads at an
    /// address, or nil when the address is not public and keeps the gate's
    /// own page (`GatePhase.signedOutView`).
    ///
    /// - `.profile`: `/profile/:actor` (not `edit`, in any case or escape:
    ///   that is your own profile's editor), and `/profile/:actor/:tab` for
    ///   a tab the profile knows.
    /// - `.tracker`: a tracker's permalink, plain or `/history`.
    /// - `.challenge`, `.activity`: `/challenge/:did/:rkey` and
    ///   `/activity/:did/:rkey`, or the record's permalink.
    /// - nil: `/profile`, a tracker's `/log` and `/edit`, a folder, the
    ///   `/space/…` form (a space read needs a session), any other lexicon,
    ///   an unknown tab or suffix, an empty segment inside the path, a
    ///   segment that does not percent-decode, and every other route.
    ///
    /// The query and the hash are dropped first, then one leading slash and
    /// any trailing ones.
    public static func publicPageOf(_ path: String) -> PublicPage? {
        var bytes = PathText.beforeQuery(path).utf8[...]
        if bytes.first == PathText.slash { bytes = bytes.dropFirst() }
        while bytes.last == PathText.slash { bytes = bytes.dropLast() }
        let segs = PathText.pieces(bytes)
        guard let first = segs.first, !segs.contains(where: \.isEmpty) else { return nil }
        var words: [String] = []
        for seg in segs {
            guard let word = URIComponent.decode(seg) else { return nil }
            words.append(word)
        }
        if JSText.utf8Equal(first, "challenge") { return segs.count == 3 ? .challenge : nil }
        if JSText.utf8Equal(first, "activity") { return segs.count == 3 ? .activity : nil }
        guard JSText.utf8Equal(first, "profile"), segs.count >= 2 else { return nil }
        if segs.count == 2 { return PathText.lowers(words[1], to: "edit") ? nil : .profile }
        if segs.count == 3 { return ProfileTabName.resolve(words[2]) != nil ? .profile : nil }
        switch recordTarget("/\(segs.joined(separator: "/"))") {
        case .tracker(let suffix): return suffix == .log ? nil : .tracker
        case .challenge: return .challenge
        case .activity: return .activity
        case .trackerSettings, .redirect, .notFound: return nil
        }
    }

    /// isMe: whether a link's actor (a DID, or a handle with or without its
    /// `@`) is the signed-in account. A handle is compared in lower case.
    public static func isMe(_ actor: String?, _ me: Me?) -> Bool {
        guard let actor, !actor.isEmpty, let me else { return false }
        if let did = me.did, !did.isEmpty, JSText.utf8Equal(actor, did) { return true }
        guard let handle = me.handle, !handle.isEmpty else { return false }
        func norm(_ text: String) -> String {
            JSText.lowercased(PathText.dropping(leading: UInt8(ascii: "@"), from: text))
        }
        return JSText.utf8Equal(norm(actor), norm(handle))
    }

    /// tabForPath: which of the four places a path belongs to, or nil for a
    /// flow and for an address that is nowhere.
    ///
    /// `me` tells your own profile and trackers (You, Trackers) from someone
    /// else's (Friends). With no DID known a tracker's permalink is
    /// Trackers. `/profile/:actor` whose actor does not percent-decode is
    /// Friends (a profile that cannot be found), and `/profile/edit` in any
    /// case or escape is You. Slashes at either end are passed over.
    public static func tabForPath(_ path: String, me: Me?) -> Place? {
        let p = PathText.rooted(path)
        if PathText.same(p, "/") { return .home }
        // p is "/" and something: there is a first part, and under
        // `/profile/…` a second.
        let parts = PathText.pieces(p)
        let first = parts.count > 1 ? parts[1] : ""
        func isFirst(_ names: String...) -> Bool {
            names.contains { JSText.utf8Equal(first, $0) }
        }
        let knowsMe = !(me?.did ?? "").isEmpty

        if isFirst("trackers") { return PathText.starts(p, with: Paths.newTrackerPath) ? nil : .trackers }
        if isFirst("check-in") { return nil }
        if isFirst("friends", "challenge", "activity") { return .friends }
        if isFirst("check-ins", "settings", "notifications", "achievements", "leaderboard") { return .you }
        if isFirst("space") {
            let route = Permalinks.parseRecordRoute(p)
            let kind = route.flatMap(collection(of:)).flatMap(recordKind)
            if kind == .challenge || kind == .entry { return .friends }
            // Another member's tracker in a group is a friend's, as on a profile.
            guard knowsMe, let route else { return .trackers }
            return isMe(actor(of: route), me) ? .trackers : .friends
        }
        if isFirst("profile") {
            if PathText.same(p, Paths.youPath) || PathText.same(p, Paths.editProfilePath) { return .you }
            guard let route = Permalinks.parseRecordRoute(p) else {
                // No record: your profile's editor (matched in any case), or
                // an actor that does not decode, someone who cannot be found.
                return URIComponent.decode(parts.count > 2 ? parts[2] : "") == nil ? .friends : .you
            }
            if case .profile(let actor, _) = route { return isMe(actor, me) ? .you : .friends }
            switch collection(of: route).flatMap(recordKind) {
            case .challenge?, .entry?: return .friends
            case .tracker?, .folder?: return !knowsMe || isMe(actor(of: route), me) ? .trackers : .friends
            case nil: return nil
            }
        }
        return nil
    }

    /// flowOf: which flow a path is, or nil. The boot screen takes its
    /// shape from it, so a flow never boots inside the tabs.
    ///
    /// `/check-in/:id` is the check-in and `/check-in/:id/done` its summary;
    /// `/trackers/new` and everything under it, `/friends/groups/new` and
    /// `/friends/groups/new-group` are forms. Slashes at either end are
    /// passed over.
    public static func flowOf(_ path: String) -> FlowKind? {
        let p = PathText.rooted(path)
        let parts = PathText.pieces(p)
        if parts.count >= 3, JSText.utf8Equal(parts[1], "check-in"), !parts[2].isEmpty {
            if parts.count == 3 { return .checkin }
            if parts.count == 4, JSText.utf8Equal(parts[3], "done") { return .summary }
        }
        if PathText.same(p, Paths.newTrackerPath) || PathText.starts(p, with: "\(Paths.newTrackerPath)/") { return .form }
        if PathText.same(p, Paths.newChallengePath) || PathText.same(p, Paths.newGroupPath) { return .form }
        return nil
    }

    // MARK: Redirects

    /// routes.jsx#REDIRECTS, a pattern and where it goes. A pattern that
    /// ends in `/*` takes the path itself and everything under it.
    static let redirects: [(pattern: String, target: String)] = [
        ("feed", "/friends"),
        ("feed/*", "/friends"),
        ("challenges", "/friends/groups"),
        ("challenges/new", "/friends/groups/new"),
        ("challenges/*", "/friends/groups"),
        ("insights", "/trackers/board"),
        ("insights/*", "/trackers/board"),
        ("folder/*", "/trackers"),
        ("log", "/"),
        ("log/*", "/"),
        ("quick-log", "/"),
        ("quick-log/*", "/"),
        ("record", "/"),
        // Signed in, the two ways in go Home.
        ("sign-in", "/"),
        ("create-account", "/"),
    ]

    /// Where the route table sends an address that has no screen of its own
    /// (routes.jsx): an old path that has public links or a near equivalent
    /// goes there, the old in-app ones and, signed in, `/sign-in` and
    /// `/create-account` go Home. nil for every other address.
    ///
    /// Read as the web's router reads it: the query and the hash are
    /// dropped, each segment is percent-decoded (none is, when one does not
    /// decode), letters match in either case, and trailing slashes are
    /// passed over. `/challenges/new` is the new challenge flow; anything
    /// else under `/challenges` is Groups and challenges.
    public static func redirect(_ path: String) -> String? {
        let pathname = PathText.beforeQuery(path)
        let decoded = Array(decodedForMatching(pathname.isEmpty ? "/" : pathname).utf8)
        // A whole path outranks one that only starts so.
        for whole in [true, false] {
            for (pattern, target) in redirects {
                let splat = PathText.ends(pattern, with: "/*")
                guard splat != whole else { continue }
                let stem = Array("/\(splat ? String(pattern.dropLast(2)) : pattern)".utf8)
                guard decoded.count >= stem.count, zip(decoded, stem).allSatisfy({ PathText.sameLetter($0, $1) }) else { continue }
                let rest = decoded[stem.count...]
                if rest.allSatisfy({ $0 == PathText.slash }) { return target }
                // `\/(.+)$`: a slash, then anything but a line break.
                if splat, rest.first == PathText.slash, !hasLineBreak(rest.dropFirst()) { return target }
            }
        }
        return nil
    }

    /// The router's own reading of a path before it matches: every segment
    /// decoded, with a `/` an escape spelled written back as `%2F`; the
    /// path as it is when a segment does not decode.
    private static func decodedForMatching(_ pathname: String) -> String {
        var out: [String] = []
        for piece in PathText.pieces(pathname) {
            guard let word = URIComponent.decode(piece) else { return pathname }
            out.append(String(decoding: word.utf8.flatMap { $0 == PathText.slash ? Array("%2F".utf8) : [$0] }, as: UTF8.self))
        }
        return out.joined(separator: "/")
    }

    /// LF, CR, U+2028 or U+2029, which `.` in a pattern does not match.
    private static func hasLineBreak(_ bytes: ArraySlice<UInt8>) -> Bool {
        String(decoding: bytes, as: UTF8.self).unicodeScalars.contains { $0.value == 0x0A || $0.value == 0x0D || $0.value == 0x2028 || $0.value == 0x2029 }
    }

    // MARK: Parts of a record's route

    private static func collection(of route: RecordRoute) -> String? {
        switch route {
        case .profile: nil
        case .record(_, let nsid, _, _, _), .recordEdit(_, let nsid, _, _, _): nsid
        }
    }

    private static func actor(of route: RecordRoute) -> String {
        switch route {
        case .profile(let actor, _), .record(let actor, _, _, _, _), .recordEdit(let actor, _, _, _, _): actor
        }
    }
}

// MARK: - A profile's tabs

// MOVE(2m): belongs in Util/Social/Friends/FriendsProfile.swift
// (`FriendsProfile.profileTab(_:) -> ProfileTab?` and `isPeopleTab(_:)`,
// 06 §3). `publicPageOf` and `GatePhase.bootShape` need the rule before
// that file exists, so it is here by name, with no `ProfileTab` type.
enum ProfileTabName {
    static let views = ["trackers", "check-ins", "badges"]
    static let people = ["followers", "following"]
    private static let legacy = ["activity": "check-ins", "people": "followers", "checkins": "check-ins"]

    /// friendsProfile.js#profileTab: a `:tab` route param as one of today's
    /// five tabs. No tab is `trackers`; an older name maps onto today's;
    /// the param is read in lower case; anything unknown is nil.
    static func resolve(_ param: String?) -> String? {
        guard let param, !param.isEmpty else { return views[0] }
        let lowered = JSText.lowercased(param)
        let known = legacy.first { JSText.utf8Equal($0.key, lowered) }?.value ?? lowered
        return (views + people).first { JSText.utf8Equal($0, known) }
    }

    /// friendsProfile.js#isPeopleTab: a list of people, which is a page of
    /// its own and not a view of the profile.
    static func isPeople(_ tab: String?) -> Bool {
        guard let tab else { return false }
        return people.contains { JSText.utf8Equal($0, tab) }
    }
}

// MARK: - Bytes of a path

/// The arithmetic nav.js, gate.js, overlays.js and pageTransition.js do on
/// a path, over UTF-8 bytes. Every cut is at an ASCII byte, which never
/// falls inside a character's UTF-8.
enum PathText {
    static let slash = UInt8(ascii: "/")

    /// `` `/${String(pathname || '').replace(/^\/+|\/+$/g, '')}` ``: the
    /// path with one slash in front and none at its end.
    static func rooted(_ pathname: String?) -> String {
        var bytes = (pathname ?? "").utf8[...]
        while bytes.first == slash { bytes = bytes.dropFirst() }
        while bytes.last == slash { bytes = bytes.dropLast() }
        return "/\(String(decoding: bytes, as: UTF8.self))"
    }

    /// `String(pathname || '').split(/[?#]/)[0]`: what stands before the
    /// query and the hash.
    static func beforeQuery(_ pathname: String?) -> String {
        let bytes = (pathname ?? "").utf8
        return String(decoding: bytes.prefix { $0 != UInt8(ascii: "?") && $0 != UInt8(ascii: "#") }, as: UTF8.self)
    }

    /// JS `text.split('/')`: every piece, the empty ones kept.
    static func pieces(_ text: Substring.UTF8View) -> [String] {
        text.split(separator: slash, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }

    static func pieces(_ text: String) -> [String] {
        pieces(text.utf8[...])
    }

    /// `text.startsWith(prefix)`.
    static func starts(_ text: String, with prefix: String) -> Bool {
        text.utf8.starts(with: prefix.utf8)
    }

    /// JS `a === b`: the same code units. Swift's `==` goes by canonical
    /// equivalence, which reads the Kelvin sign as "K".
    static func same(_ a: String, _ b: String) -> Bool {
        JSText.utf8Equal(a, b)
    }

    /// `text.endsWith(suffix)`.
    static func ends(_ text: String, with suffix: String) -> Bool {
        text.utf8.reversed().starts(with: suffix.utf8.reversed())
    }

    /// Two bytes that are one letter to a match made without regard to
    /// case. Only the ASCII letters fold: a route's pattern has no other.
    static func sameLetter(_ a: UInt8, _ b: UInt8) -> Bool {
        func lower(_ byte: UInt8) -> UInt8 { byte >= 65 && byte <= 90 ? byte | 0x20 : byte }
        return lower(a) == lower(b)
    }

    /// `text.toLowerCase() === word`, for a word of lower-case ASCII letters
    /// with no "k" in it. Only the same letters in either case lower to
    /// those: the Kelvin sign lowers to "k", and a dotted capital I becomes
    /// two code points, never "i". Told by the bytes, so a long text is not
    /// lowered whole to be told from a short word.
    static func lowers(_ text: String, to word: String) -> Bool {
        text.utf8.elementsEqual(word.utf8, by: sameLetter)
    }

    /// `text.replace(/^X/, '')` for one byte `X`.
    static func dropping(leading byte: UInt8, from text: String) -> String {
        text.utf8.first == byte ? String(decoding: text.utf8.dropFirst(), as: UTF8.self) : text
    }
}
