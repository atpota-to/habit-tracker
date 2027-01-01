// Someone's profile in words (docs/ios/port/13-screens-social-you.md §5;
// `src/screens/profile/Profile.jsx`, `FollowButton.jsx`, `PublicTiles.jsx`):
// what a block hides, how far an empty answer can be trusted, the head, each
// tab's empty and failed states, and the followers and following lists. The
// reads, the tiles and the cards are elsewhere.
//
// AN EMPTY ANSWER PROVES NOTHING until the AppView is known to be up, so every
// empty state is worded by `Trust` and no count prints a false 0.
//
// A BLOCKED PAIR sees only that the other is blocked, and nothing of theirs is
// read until the block read has answered.

import Foundation

public enum ProfilePage {
    // MARK: How much an empty answer means

    /// `avState`.
    public typealias Trust = AppViewState

    /// `found` is the page's own proof: any count, row or level it read.
    public static func trust(configured: Bool, live: Bool, found: Bool, online: Bool) -> Trust {
        guard configured else { return .dark }
        return live || found ? .live : online ? .unknown : .offline
    }

    /// Whether this page's own reads prove it (they also mark the AppView live).
    public static func found(followers: Int, following: Int, feed: Int, trackers: Int, xp: Double?) -> Bool {
        followers > 0 || following > 0 || feed > 0 || trackers > 0 || (xp ?? 0) > 0
    }

    // MARK: Blocks

    /// What a block between the two of you leaves of the page.
    public struct Blocks: Sendable, Hashable {
        public var iBlocked: Bool
        public var theyBlocked: Bool
        /// Nothing hidden, and the read said so: the level and the streak are read.
        public var open: Bool
        /// The block read is on its way: the tabs keep their loading shape.
        public var held: Bool
        /// It failed: every tab says so, with Try again.
        public var failed: Bool
        /// Try again is reading it.
        public var busy: Bool
        /// A moderator stopped showing the account (web D-65): the same for
        /// everyone but its owner.
        public var down: Bool

        /// Your half is the store's, and the AppView's row of it while your own
        /// blocks haven't loaded.
        ///
        /// - Parameter taken: the index's word on what a moderator took
        ///   down; the page waits for it as it does for the block read.
        public init(stored: Bool, own: OwnRecordsState, by: BlockSet.BlockedBy, taken: TakenDown = .nothing) {
            let by = by.with(taken)
            iBlocked = stored || (own != .known && by.iBlocked)
            theyBlocked = !iBlocked && by.blocked
            down = !iBlocked && !theyBlocked && by.known && taken.down
            open = by.known && !iBlocked && !theyBlocked && !down
            held = !by.known && !by.failed
            failed = !by.known && by.failed
            busy = failed && by.busy
        }

        public var hidden: Bool { iBlocked || theyBlocked || down }
    }

    /// A blocked pair's page. `unblock`: it is yours to undo.
    public static func blocked(_ blocks: Blocks, _ person: PersonRef) -> (words: Words, unblock: Bool) {
        if blocks.theyBlocked {
            return (Words("This profile isn’t available", "You and this account can’t see each other’s trackers, check-ins or replies here."), false)
        }
        return (Words("You blocked \(Moderation.personWords(person))", "You won’t see each other’s check-ins, likes or replies here."), true)
    }

    // MARK: The head

    public static func title(displayName: String, handle: String) -> String {
        !displayName.isEmpty ? displayName : handle.isEmpty ? "An account" : "@\(handle)"
    }

    /// The line under the name; nil while the read is out, never the DID then.
    public static func handleLine(did: String, handle: String, loading: Bool) -> String? {
        handle.isEmpty ? loading ? nil : did : "@\(handle)"
    }

    /// What the head of a page shows under the name.
    public enum HandleLine: Sendable, Hashable {
        case line(String)
        /// The read is out: its place waits.
        case waiting
        /// An account a moderator stopped showing, to anyone but a moderator:
        /// no handle, and never the DID (web D-65).
        case none
    }

    public static func handleLine(did: String, handle: String, loading: Bool, nameless: Bool) -> HandleLine {
        if nameless { return HandleLine.none }
        return handleLine(did: did, handle: handle, loading: loading).map(HandleLine.line) ?? .waiting
    }

    /// Who a sentence names: their first name, else their handle, else nobody
    /// (it then says "they").
    public static func who(displayName: String, handle: String) -> String {
        guard displayName.isEmpty else {
            return displayName.components(separatedBy: " ")[0]
        }
        return handle.isEmpty ? "" : "@\(handle)"
    }

    /// What a count says: the listed people less anyone in a block, as the list
    /// it opens shows. Followers of 0 beside your own follow of them aren't known.
    public static func followers(_ count: Int, listed: [String], blocked: Set<String>, trust: Trust, known: Bool,
                                 youFollow: Bool, locale: Locale) -> CountWords {
        let n = max(0, count - listed.count { blocked.contains($0) })
        return FriendsProfile.countWords(Double(n), known: trust == .live && known && !(youFollow && n == 0), noun: "followers", locale: locale)
    }

    public static func following(_ count: Int, listed: [String], blocked: Set<String>, trust: Trust, known: Bool,
                                 locale: Locale) -> CountWords {
        let n = max(0, count - listed.count { blocked.contains($0) })
        return FriendsProfile.countWords(Double(n), known: trust == .live && known, noun: "following", locale: locale)
    }

    /// More's label, naming every choice behind it.
    public static func menuLabel(_ person: PersonRef, signedOut: Bool, report: Bool, blocks: Blocks) -> String {
        let actions = signedOut ? ["open on Bluesky"]
            : [report ? "report" : nil, blocks.iBlocked ? "unblock" : "block", blocks.hidden ? nil : "invite to a challenge", "open on Bluesky"]
                .compactMap(\.self)
        return "More for \(Moderation.personWords(person)): \(JSFormat.orWords(actions))"
    }

    /// `encodeURIComponent` on the handle, or the DID.
    public static func blueskyURL(did: String, handle: String) -> String {
        "https://bsky.app/profile/\(URIComponent.encode(handle.isEmpty ? did : handle))"
    }

    /// What the share sheet calls it.
    public static func shareTitle(displayName: String, handle: String) -> String {
        !displayName.isEmpty ? displayName : handle.isEmpty ? "A profile" : "@\(handle)"
    }

    // MARK: Unblock with Undo

    /// - Parameter onBluesky: Bluesky's own list still has the block, so it
    ///   changed only here (`TrackerStore.blueskyHas`, asked before it goes).
    public static func unblockedToast(_ person: PersonRef, onBluesky: Bool = false) -> String {
        let who = Moderation.personWords(person)
        return onBluesky ? BskyGraph.still(.block, who) : "Unblocked \(who)."
    }
    public static let unblockFailed = "Couldn’t unblock. Try again."
    public static let reblockFailed = "Couldn’t block again. Try again."
    public static let undoTTL: Duration = .seconds(6)

    // MARK: The follow button

    public enum Follow: Sendable, Hashable {
        /// Your follows haven't loaded, so not following proves nothing: never
        /// offers Follow. `why` is a press's toast; nil while they load (busy).
        case waits(why: String?)
        case blocked, following, follow

        public var text: String {
            switch self {
            case .waits, .follow: "Follow"
            case .blocked: "Blocked"
            case .following: "Following"
            }
        }

        /// `who`: their name or handle, nil for "this account".
        public func label(_ who: String?) -> String {
            let who = Self.words(who)
            return switch self {
            case .waits, .follow: "Follow \(who)"
            case .blocked: "You blocked \(who)"
            case .following: "Following \(who). Unfollow"
            }
        }

        static func words(_ who: String?) -> String { who.flatMap { $0.isEmpty ? nil : $0 } ?? "this account" }
    }

    /// nil signed out: there is no account to follow from.
    public static func follow(blocked: Bool, following: Bool, own: OwnRecordsState, signedOut: Bool) -> Follow? {
        if signedOut { return nil }
        if blocked { return .blocked }
        if following { return .following }
        return own == .known ? .follow : .waits(why: Engagement.followWaits[own])
    }

    // MARK: Empty and failed

    public struct Words: Sendable, Hashable {
        public var title: String
        public var text: String

        public init(_ title: String, _ text: String) {
            self.title = title
            self.text = text
        }
    }

    /// Nothing to show: the words, and what they came from.
    public struct Empty: Sendable, Hashable {
        public var words: Words
        /// A read failed and can be tried again.
        public var retry: Bool
        /// The offline icon, announced.
        public var offline: Bool

        public init(words: Words, retry: Bool = false, offline: Bool = false) {
            self.words = words
            self.retry = retry
            self.offline = offline
        }

        /// Said aloud when it comes up.
        public var live: Bool { retry || offline }
    }

    static let hedge = "The social feed may still be coming online."
    static let noAnswer = "The social feed didn’t answer just now."
    public static let retryBusy = "Loading"

    /// `StateEmpty`: a failed read online says so with Try again; offline, or
    /// with nothing failed, the words its trust allows.
    private static func empty(failed: String?, trust: Trust, online: Bool, dark: Words, offline: String, unknown: Words, live: Words) -> Empty {
        if let failed, online { return Empty(words: Words(failed, noAnswer), retry: true) }
        switch failed == nil ? trust : .offline {
        case .dark: return Empty(words: dark)
        case .offline: return Empty(words: Words("You’re offline", "\(offline) when you’re back online."), offline: true)
        case .unknown: return Empty(words: unknown)
        case .live: return Empty(words: live)
        }
    }

    public static func noTrackers(failed: Bool, trust: Trust, online: Bool, who: String, signedOut: Bool) -> Empty {
        empty(failed: failed ? "Couldn’t load their trackers" : nil, trust: trust, online: online,
              dark: Words("Their trackers are coming online", signedOut ? "Public trackers show here once the social feed is switched on."
                  : "Public trackers show here once the social feed is switched on, each one ready to track too."),
              offline: "Their public trackers load",
              unknown: Words("No public trackers to show", hedge),
              live: Words("No public trackers yet", who.isEmpty ? "When they make a tracker public, it shows here."
                  : "When \(who) makes a tracker public, it shows here."))
    }

    public static func noCheckins(failed: Bool, trust: Trust, online: Bool) -> Empty {
        empty(failed: failed ? "Couldn’t load their check-ins" : nil, trust: trust, online: online,
              dark: Words("Their check-ins are coming online", "Public check-ins show here once the social feed is switched on."),
              offline: "Their public check-ins load",
              unknown: Words("No public check-ins to show", hedge),
              live: Words("No public check-ins yet", "What they share in public shows here."))
    }

    public static func noLevel(failed: Bool, trust: Trust, online: Bool, who: String) -> Empty {
        empty(failed: failed ? "Couldn’t load their level" : nil, trust: trust, online: online,
              dark: Words("Levels and badges are coming online", "A level and the badge someone wears show here once the social feed is switched on."),
              offline: "Their level and badge load",
              unknown: Words("No level to show yet", "Levels may still be coming online."),
              live: Words("No level yet", who.isEmpty ? "They haven’t earned a level from public activity yet."
                  : "\(who) hasn’t earned a level from public activity yet."))
    }

    /// Under a level with no badge worn.
    public static func noBadge(who: String) -> String {
        who.isEmpty ? "They haven’t chosen a badge to wear." : "\(who) hasn’t chosen a badge to wear."
    }

    // MARK: What a tab draws

    /// A tab, from what its reads have said.
    public enum Tab: Sendable, Hashable { case loading, empty, items }

    /// `week`: this week's figures are still being read, so the tiles would
    /// change under a reader.
    public static func trackersTab(_ blocks: Blocks, loading: Bool, failed: Bool, count: Int, weekLoading: Bool) -> Tab {
        if !blocks.failed, blocks.held || (loading && count == 0 && !failed) || (count > 0 && weekLoading) { return .loading }
        return blocks.failed || count == 0 ? .empty : .items
    }

    /// `count`: the feed's items; `cards`: what they make.
    public static func checkinsTab(_ blocks: Blocks, loading: Bool, failed: Bool, count: Int, cards: Int) -> Tab {
        if !blocks.failed, blocks.held || (loading && count == 0 && !failed) { return .loading }
        return blocks.failed || cards == 0 ? .empty : .items
    }

    public static func badgesTab(_ blocks: Blocks, loading: Bool, failed: Bool, trust: Trust, level: Bool) -> Tab {
        if !blocks.failed, blocks.held || loading { return .loading }
        return !blocks.failed && !failed && trust == .live && level ? .items : .empty
    }

    // MARK: Who the page is about

    /// What paints the head until their profile lands: the person whoever
    /// opened the page had drawn, and the handle in the address. nil when
    /// neither names anyone, so the head knows it is still loading.
    public static func hint(did: String, actor: String, person: PersonRef?) -> ActorSummary? {
        let typed = actor.unicodeScalars.first == "@" ? String(actor.unicodeScalars.dropFirst()) : actor
        let known = person?.handle ?? ""
        let handle = !known.isEmpty ? known : actor.hasPrefix("did:") ? "" : typed
        let hint = ActorSummary(did: did, handle: handle, displayName: person?.name ?? "", avatar: person?.avatar ?? "")
        return hint == ActorSummary(did: did) ? nil : hint
    }

    // MARK: An actor nobody has

    /// `resolving`: whose the handle is isn't known: it is still being looked
    /// up, or nothing answered.
    public static func missingTitle(_ actor: String, resolving: Bool) -> String {
        resolving ? asker(actor) : "Can’t find this account"
    }

    public static func missing(_ actor: String, online: Bool) -> Words {
        Words("\(asker(actor)) can’t be found", online ? "The handle may have changed, or the account may be gone."
            : "Finding someone needs a connection. Try again once you’re back online.")
    }

    /// Nothing answered for the handle, which never reads as an account that is
    /// gone (00 C-98).
    public static let unanswered = MissingRecord.unresolved(.failed, what: "profile")

    /// An address with a tab nobody has.
    public static let noSuchPage = Words("This page doesn’t exist", "Go back to the profile to see their trackers, check-ins and badges.")

    /// `^@` off, one @ on.
    private static func asker(_ actor: String) -> String {
        actor.isEmpty ? "This account" : "@\(actor.unicodeScalars.first == "@" ? String(actor.unicodeScalars.dropFirst()) : actor)"
    }

    // MARK: Followers and following

    /// One of the two lists.
    public struct People: Sendable, Hashable {
        public var following: Bool
        /// Yours.
        public var mine: Bool

        public init(following: Bool, mine: Bool) {
            self.following = following
            self.mine = mine
        }

        /// Your own following is your follow records: it reads offline and at once.
        public var fromStore: Bool { following && mine }
        public var title: String { following ? "Following" : "Followers" }
        public var loadingLabel: String { following ? "Loading following" : "Loading followers" }
        var failedTitle: String {
            following ? "Couldn’t load who they follow" : mine ? "Couldn’t load your followers" : "Couldn’t load their followers"
        }
    }

    public enum PeopleState: Sendable, Hashable {
        case loading, people
        case empty(Empty)
        /// The read worked and there is nobody.
        case nobody(Words)
    }

    /// What a list draws when no block hides it. `sayName`: their name or
    /// handle, `""` for "this account".
    public static func people(_ list: People, blocks: Blocks, count: Int, loading: Bool, failed: Bool, trust: Trust, online: Bool,
                              sayName: String) -> PeopleState {
        let held = !list.mine && blocks.held && !blocks.iBlocked, blockFailed = !list.mine && blocks.failed && !blocks.iBlocked
        if blockFailed || (!held && !list.fromStore && (trust != .live || failed) && count == 0 && (!loading || failed)) {
            let dark = list.following ? "Who they follow is coming online"
                : list.mine ? "Your followers are coming online" : "Followers are coming online"
            let unknown = Words("No one to show yet", hedge)
            // Live here only after a failure, which never reaches these words.
            return .empty(empty(failed: blockFailed || failed ? list.failedTitle : nil, trust: trust, online: online,
                                dark: Words(dark, "Who follows whom shows here once the social feed is switched on."),
                                offline: "This list loads", unknown: unknown, live: unknown))
        }
        if held || (loading && count == 0) { return .loading }
        guard count == 0 else { return .people }
        let name = sayName.isEmpty ? "this account" : sayName
        if list.following {
            return .nobody(Words("Not following anyone yet", list.mine ? "People you follow show here." : "People \(name) follows show here."))
        }
        return .nobody(Words("No followers yet", list.mine ? "When people follow you, they show here." : "When people follow \(name), they show here."))
    }

    /// Your own following for as long as the page is up: everyone it showed
    /// stays, so an unfollow flips the button and not the row.
    public static func keeping(_ shown: [String], _ live: [String]) -> [String] {
        var seen = Set(shown)
        return shown + live.filter { seen.insert($0).inserted }
    }

    /// Someone on a list. `named` is what Follow calls them, "" for nobody.
    public static func personRow(did: String, displayName: String, handle: String) -> (title: String, subtitle: String, named: String) {
        let named = !displayName.isEmpty ? displayName : handle.isEmpty ? "" : "@\(handle)"
        // With no handle the DID tells one account from the next.
        let subtitle = handle.isEmpty ? did : displayName.isEmpty ? "" : "@\(handle)"
        return (named.isEmpty ? "An account" : named, subtitle, named)
    }

    // MARK: A tile's action

    public enum TrackAction: Sendable, Hashable {
        /// You have a copy: a way to it.
        case open
        case track
        /// Your trackers haven't loaded, so having no copy proves nothing. Busy
        /// while they load, else held with a toast.
        case waits(TrackThisToo.Wait, busy: Bool)

        public var text: String { self == .open ? "Tracking it" : "Track this too" }

        public func label(_ name: String) -> String {
            switch self {
            case .open: "Tracking it. Open your copy of \(name)"
            case .track: "Track this too: \(name)"
            case .waits(let wait, _): "Track this too: \(name) (\(wait.label))"
            }
        }
    }

    /// nil signed out.
    public static func tileAction(copied: Bool, own: OwnRecordsState, signedOut: Bool) -> TrackAction? {
        if signedOut { return nil }
        if copied { return .open }
        return TrackThisToo.waits(own).map { .waits($0, busy: own == .wait) } ?? .track
    }
}
