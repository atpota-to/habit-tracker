// One card of the feed, past its words (docs/ios/port/13-screens-social-you.md
// §2.6; `src/screens/friends/FriendCard.jsx`): whose it is, what its More menu
// offers on yours and on someone else's, and what stands at its foot: the like
// and the replies, or why there are none. `FriendsFeed.cardWords` has the words
// above them.

import Foundation

/// How a card's replies open.
public enum CardThread: Sendable, Hashable {
    /// On the entry's own page: a phone's feed.
    case link
    /// Under the card, which `expanded` says is open: iPad's feed.
    case toggle(expanded: Bool)
    /// Always open under the card: the entry's own page.
    case open
}

/// What an open thread knows that the card over it shows too.
public struct ThreadWord: Sendable, Hashable {
    public var allowed: Bool
    /// Its gate has what it needs.
    public var ready: Bool
    public var reason: String
    public var liked: Bool
    public var likeCount: Int
    public var replies: Int
    /// Its read has come back.
    public var loaded: Bool
    public var failed: Bool
    public var readOnline: Bool

    public init(allowed: Bool = false, ready: Bool = false, reason: String = "", liked: Bool = false, likeCount: Int = 0,
                replies: Int = 0, loaded: Bool = false, failed: Bool = false, readOnline: Bool = false) {
        self.allowed = allowed
        self.ready = ready
        self.reason = reason
        self.liked = liked
        self.likeCount = likeCount
        self.replies = replies
        self.loaded = loaded
        self.failed = failed
        self.readOnline = readOnline
    }
}

public enum FriendCard {
    // MARK: Whose it is

    /// Their name, else "@handle", else "Someone".
    public static func personName(_ card: FeedCardModel?) -> String {
        if let name = present(card?.actorName) { return name }
        return present(card?.actorHandle).map { "@\($0)" } ?? "Someone"
    }

    public static func isMine(_ card: FeedCardModel, viewerDid: String?) -> Bool {
        present(viewerDid).map { $0 == card.actorDid } ?? false
    }

    /// What the card knows of them, for their profile's head and a block.
    public static func person(_ card: FeedCardModel) -> PersonRef {
        PersonRef(did: card.actorDid, handle: present(card.actorHandle), name: present(card.actorName), avatar: present(card.actorAvatar))
    }

    /// Whom the reply field names, "Reply to Mira"; nil on your own.
    public static func replyTo(_ card: FeedCardModel, viewerDid: String?) -> String? {
        isMine(card, viewerDid: viewerDid) ? nil : String(personName(card).prefix { $0 != " " })
    }

    /// Every entry of the card, the one its likes and replies hang off first.
    private static func leadFirst(_ card: FeedCardModel) -> [FeedItem] {
        [card.lead] + card.items.filter { $0 != card.lead }
    }

    // MARK: More, on yours

    /// Your entry behind one of a card's items, as this device has it.
    public struct OwnEntry: Sendable, Hashable, Identifiable {
        public var item: FeedItem
        public var tracker: TrackerRef
        public var entry: EntryRef
        /// Whether it shows on your profile and in the feeds now
        /// (`FeedItem.entryOnProfile`).
        public var isPublic: Bool
        /// Its tracker is off your profile, so it is too, whatever it says
        /// itself, and only the tracker's setting can bring it back (D-38).
        public var trackerIsOff: Bool
        /// What the menu calls it.
        public var name = EntryName(short: "", long: "")
        public var id: String { item.uri ?? item.id }

        /// "Take it off your profile", "Make Water public": by its name where
        /// the card has several of yours.
        public func visibilityLabel(single: Bool) -> String {
            let who = single ? "it" : name.short
            return isPublic ? "Take \(who) off your profile" : "Make \(who) public"
        }

        public var deleteLabel: String { "Delete \(name.long)" }

        /// Said once it is `visible` to everyone, or no longer.
        public func visibilityToast(public visible: Bool) -> String {
            visible ? "\(name.long) is public: on your profile and in friends’ feeds."
                : "\(name.long) is off your profile. It can still be looked up."
        }
    }

    public static let visibilityToastTTL: Duration = .seconds(4)

    /// `ownEntryOf`: nil for a step, the running clock, one in a space, and one
    /// that isn't here.
    public static func ownEntry(_ item: FeedItem?, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]]) -> OwnEntry? {
        guard let item, let uri = present(item.uri), item.type != .milestone, !item.live,
              let tracker = trackers.first(where: { $0.uri == item.trackerUri }), LeakRule.spaceOf(tracker) == nil else { return nil }
        let rkey = uri.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        guard let entry = (entriesByTracker[tracker.uri] ?? []).first(where: { $0.uri == uri || $0.rkey == rkey }) else { return nil }
        return OwnEntry(item: item, tracker: tracker, entry: entry, isPublic: FeedItem.entryOnProfile(tracker, entry),
                        trackerIsOff: !FeedItem.isPublic(tracker.value))
    }

    /// Yours on the card, the lead first, each with the name that tells it from
    /// the others. None on someone else's.
    public static func ownEntries(_ card: FeedCardModel, viewerDid: String?, trackers: [TrackerRef],
                                  entriesByTracker: [String: [EntryRef]], locale: Locale, viewer: UnitsViewer) -> [OwnEntry] {
        guard isMine(card, viewerDid: viewerDid) else { return [] }
        var owns = leadFirst(card).compactMap { ownEntry($0, trackers: trackers, entriesByTracker: entriesByTracker) }
        for (at, name) in FriendsFeed.entryNames(owns.map(\.item), locale: locale, viewer: viewer).enumerated() { owns[at].name = name }
        return owns
    }

    /// Those More can take off your profile or make public.
    public static func choosable(_ owns: [OwnEntry]) -> [OwnEntry] { owns.filter { !$0.trackerIsOff } }

    /// "More: who can see or delete Run 8.4 km and Water 6"; "More: delete …"
    /// where there is nothing to choose.
    public static func ownMenuLabel(_ owns: [OwnEntry]) -> String {
        "More: \(choosable(owns).isEmpty ? "delete" : "who can see or delete") \(FriendsFeed.listWords(owns.map(\.name.long)))"
    }

    /// The sentence over the reply field on your own card, naming what of it is
    /// off your profile; nil when nothing is.
    public static func privacy(_ card: FeedCardModel, owns: [OwnEntry]) -> String? {
        FriendsFeed.offProfileWords(owns.filter { !$0.isPublic }.map(\.name.short), total: card.items.count)
    }

    // MARK: More, on someone else's

    public struct Report: Sendable, Hashable, Identifiable {
        public var target: ReportTarget
        /// "Report this check-in", "Report Run 8.4 km".
        public var label: String
        public var id: String { target.uri ?? "" }
    }

    /// One for each entry on the card that is a record, the lead first.
    public static func reports(_ card: FeedCardModel, locale: Locale, viewer: UnitsViewer) -> [Report] {
        let theirs = leadFirst(card).filter { present($0.uri) != nil && $0.type != .milestone && !$0.live }
        let names = FriendsFeed.entryNames(theirs, locale: locale, viewer: viewer)
        return zip(theirs, names).map { item, name in
            Report(target: ReportTarget(type: ReportType.entry.rawValue, did: card.actorDid, uri: item.uri,
                                        collection: FeedService.subjectCollection, handle: card.actorHandle,
                                        name: present(card.actorName), label: name.long),
                   label: theirs.count == 1 ? reportOne : "Report \(name.long)")
        }
    }

    private static let reportOne = "Report this check-in"

    /// "More: report or block Mira Okafor"; only the block where nothing can be
    /// reported.
    public static func theirMenuLabel(_ card: FeedCardModel, canReport: Bool) -> String {
        "More: \(canReport ? "report or block" : "block") \(personName(card))"
    }

    public static func blockLabel(_ person: PersonRef) -> String { "Block \(Moderation.personWords(person))" }

    // MARK: The foot

    public struct Foot: Sendable, Hashable {
        public enum Likes: Sendable, Hashable {
            case button(count: Int?, isPressed: Bool)
            /// For a visitor, who can only read it.
            case figure(count: Int?)
        }

        public enum Replies: Sendable, Hashable {
            case button(count: Int?)
            case figure(count: Int?)
        }

        /// nil draws none: nothing here can be answered, or not by you.
        public var likes: Likes?
        public var replies: Replies?
        /// Who can answer, in place of the buttons.
        public var note: String?
        /// The thread is drawn under the card.
        public var showsThread: Bool

        /// Whether a tap on the like is allowed, and what it says if not.
        public var isAllowed: Bool
        public var refusal: String
        /// The entries of yours a second tap unlikes.
        public var likedUris: [String]
    }

    /// - Parameters:
    ///   - gate: the feed's, or the page's.
    ///   - word: the thread's, while it is open: from once its gate is ready it
    ///     is the card's, so the buttons agree with the thread under them.
    ///   - known: the AppView has answered this session (`AppViewTrust.live`).
    ///     Until it has, a figure would be made up.
    ///   - countsReady: the other entries' counts have been read.
    ///   - threadCount: the replies its thread showed, while it was open.
    public static func foot(_ card: FeedCardModel, gate: CardGate, thread: CardThread, signedOut: Bool, word: ThreadWord? = nil,
                            likes: [LikeRef], known: Bool, own: OwnRecordsState, unliked: Set<String>, countsReady: Bool = true,
                            threadCount: Int = 0) -> Foot {
        let isOpen = thread == .open || thread == .toggle(expanded: true)
        let word = isOpen ? word : nil
        let live = word.flatMap { $0.ready ? $0 : nil }
        let allowed = live?.allowed ?? gate.allowed, reason = live?.reason ?? gate.reason
        // A read that failed comes back as nobody, and one made offline never
        // left the device; one made online stands afterwards.
        let reading = word.flatMap { word in
            word.loaded && !word.failed && word.readOnline
                ? ThreadReading(loaded: true, likeCount: word.likeCount, replies: word.replies, liked: word.liked) : nil
        }
        let figures = FriendsFeed.cardFigures(
            card, likes: likes, known: known, likesKnown: own == .known, unliked: unliked, thread: reading,
            needThread: thread == .open && !FriendsFeed.hasCounts(card.lead), countsReady: countsReady, threadCount: threadCount)
        // Nothing to count reads as no figure, never a 0.
        func figure(_ n: Int?) -> Int? { n.flatMap { $0 > 0 ? $0 : nil } }

        let answerable = FriendsFeed.answerableItem(card.lead)
        let note = answerable && !allowed && !reason.isEmpty ? reason : nil
        let reads = answerable && (allowed || signedOut)
        var foot = Foot(note: nil, showsThread: thread == .open, isAllowed: allowed,
                        refusal: reason.isEmpty ? ThreadGate.limited : reason, likedUris: figures.likedUris)
        if answerable, signedOut {
            foot.likes = .figure(count: figure(figures.likes))
        } else if answerable, allowed {
            foot.likes = .button(count: figure(figures.likes), isPressed: figures.liked)
        }
        if reads {
            foot.replies = thread == .open && signedOut ? .figure(count: figure(figures.replies)) : .button(count: figure(figures.replies))
        }
        // An open page's thread says it itself.
        if thread != .open {
            foot.note = note
            foot.showsThread = note == nil && thread == .toggle(expanded: true) && reads
        }
        return foot
    }

    private static func present(_ s: String?) -> String? { s?.isEmpty == false ? s : nil }
}
