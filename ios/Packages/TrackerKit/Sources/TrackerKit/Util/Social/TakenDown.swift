// What a page is told of a moderator's actions (docs/ios/port/28-moderation.md
// §5; `src/hooks/useModerated.js`, `src/screens/moderation/TakenDown.jsx`; web
// D-65): whether its account is no longer shown or one of its records is
// hidden, and the words that stand in its place. `ModeratedReads` asks the
// index; `TakenDownModel` does it for one page.

/// What a page is told.
public struct TakenDown: Sendable, Hashable {
    /// The index has answered about everything asked. False after a failure too.
    public var known: Bool
    /// Nothing of the account is shown to anyone else.
    public var stopped: Bool
    /// One of the records asked about is hidden for everyone.
    public var hidden: Bool
    public var failed: Bool
    /// A read is running, so Try again shows it is reading again.
    public var busy: Bool

    public init(known: Bool = true, stopped: Bool = false, hidden: Bool = false, failed: Bool = false, busy: Bool = false) {
        self.known = known
        self.stopped = stopped
        self.hidden = hidden
        self.failed = failed
        self.busy = busy
    }

    /// Nothing asked, so nothing taken down: your own things, nobody named.
    public static let nothing = TakenDown()

    /// A moderator took it down: the account, or one of the records asked about.
    public var down: Bool { known && (stopped || hidden) }

    // MARK: The words in its place

    /// "This tracker isn’t available".
    public static func title(_ noun: String) -> String { "This \(noun) isn’t available" }
    /// `TAKEN_DOWN_LINE.record`.
    public static let recordLine = "It was hidden by a moderator."
    /// `TAKEN_DOWN_LINE.account`.
    public static let accountLine = "This account was hidden by a moderator."
    public static func line(stopped: Bool) -> String { stopped ? accountLine : recordLine }

    /// What a moderator may undo from the page: the stop on the account, else
    /// the hide on this record; nil where nothing of theirs to undo stands.
    public static func standing(_ index: StandingIndex, _ target: ReportTarget?, stopped: Bool) -> ModerationAction? {
        let (hidden, level) = Moderator.targetState(index, target)
        return stopped ? (level?.action == "stop" ? level : nil) : hidden
    }

    /// The button that undoes it: the choice, and what it is done to.
    public static func undo(_ index: StandingIndex, _ target: ReportTarget, stopped: Bool) -> (choice: ModeratorChoice, target: ReportTarget)? {
        guard let standing = standing(index, target, stopped: stopped) else { return nil }
        var subject = target
        if stopped {
            subject.type = ReportType.account.rawValue
            subject.uri = nil
        }
        return (ModeratorChoice(key: stopped ? "unstop" : "show", label: stopped ? Moderator.Words.unstop : Moderator.Words.show, lift: standing.id),
                subject)
    }
}

public extension BlockSet.BlockedBy {
    /// `withTaken`: a block read and a moderation read as one gate, so a page
    /// that already waits for the one waits for both: `known` once both
    /// answered, `failed` when either didn't.
    func with(_ taken: TakenDown) -> BlockSet.BlockedBy {
        var both = self
        both.known = known && taken.known
        both.failed = !both.known && (failed || taken.failed)
        both.busy = !both.known && (busy || taken.busy)
        return both
    }
}

public extension Moderator {
    /// `itemsShown` over a feed's items.
    static func itemsShown(_ items: [FeedItem], _ index: StandingIndex, feed: Bool = true, viewerDid: String? = nil) -> [FeedItem] {
        itemsShown(items, index, feed: feed, viewerDid: viewerDid, uri: { $0.uri }, trackerUri: { $0.trackerUri }, did: { $0.actorDid })
    }

    /// `trackersShown` over a list of public trackers.
    static func trackersShown(_ rows: [DiscoveryRow], _ index: StandingIndex, feed: Bool = true) -> [DiscoveryRow] {
        trackersShown(rows, index, feed: feed, uri: { $0.uri }, did: { $0.did })
    }
}
