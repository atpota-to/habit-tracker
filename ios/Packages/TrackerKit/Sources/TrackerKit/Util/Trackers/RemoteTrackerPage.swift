// Someone else's tracker, read only (docs/ios/port/12-screens-trackers.md §9.2,
// §9.3; `src/screens/tracker/RemoteTracker.jsx`): what its page shows, what
// stands in its place, and what Track this too offers. The words are
// `RemoteTrackerWords`, `MissingRecord.someoneElses` and
// `SpacesView.remoteSpaceWhy`.

public enum RemoteTrackerPage {
    /// Where the read of the record is. One that has it keeps it through a
    /// lost connection and a read that fails.
    public enum Read: Sendable, Hashable {
        case loading
        case ready(TrackerRef)
        /// Its owner's server: no connection, no answer, or an answer without it.
        case offline, failed, missing
        /// It is in a space, and can't be shown.
        case space(RemoteSpaceReason)
    }

    /// What Try again reads.
    public enum Again: Sendable, Hashable { case blocks, record }

    public enum State: Sendable, Hashable {
        case loading
        /// By their name or handle.
        case blockedByYou(who: String)
        case blockedByThem
        /// A moderator hid it, or stopped showing its owner (web D-66).
        case takenDown(stopped: Bool)
        /// `Again` for a read that didn't answer.
        case missing(MissingRecord, Again?)
        case page(TrackerRef)
    }

    /// The first that is so. A blocked pair never sees each other's, so what
    /// could be shown waits until the block read has answered.
    ///
    /// - Parameters:
    ///   - youBlocked: by the store's own blocks, or the AppView's row until those are known.
    ///   - eitherBlocked: `BlockSet.both` has them.
    ///   - blocks: the AppView's word on the pair.
    ///   - taken: the index's word on what a moderator took down; what could
    ///     be shown waits for it as it does for `blocks`.
    public static func state(_ read: Read, isMine: Bool, youBlocked: Bool, eitherBlocked: Bool, blocks: BlockSet.BlockedBy,
                             taken: TakenDown = .nothing, person: PersonRef, inSpace: Bool, online: Bool) -> State {
        if !isMine, youBlocked { return .blockedByYou(who: Moderation.personWords(person)) }
        if !isMine, eitherBlocked { return .blockedByThem }
        let blocks = blocks.with(taken)
        if !isMine, blocks.known, taken.down { return .takenDown(stopped: taken.stopped) }
        switch read {
        case .loading: return .loading
        case .offline: return .missing(.someoneElses(.offline), nil)
        case .failed: return .missing(.someoneElses(.failed), .record)
        case .missing: return .missing(.someoneElses(.missing), nil)
        case .space(let reason): return cantBeShown(reason)
        case .ready(let tracker):
            // A record with nothing in it is no tracker either.
            guard tracker.substrate != nil, !tracker.value.isEmpty else {
                return inSpace ? .missing(.someoneElses(.space(.other, why: SpacesView.remoteSpaceWhy(nil))), nil)
                    : .missing(.someoneElses(.otherKind), nil)
            }
            if isMine || blocks.known { return .page(tracker) }
            guard blocks.failed else { return .loading }
            return .missing(.someoneElses(.blocksUnread(online: online)), online ? .blocks : nil)
        }
    }

    private static func cantBeShown(_ reason: RemoteSpaceReason) -> State {
        let why = SpacesView.remoteSpaceWhy(reason)
        return switch reason {
        case .offline: .missing(.someoneElses(.space(.offline, why: why)), nil)
        case .error, .partial: .missing(.someoneElses(.space(.failed, why: why)), .record)
        case .unsupported, .personal, .refused, .signin, .signedOut, .missing: .missing(.someoneElses(.space(.other, why: why)), nil)
        }
    }

    // MARK: Track this too

    public enum Copying: Sendable, Hashable {
        /// Nothing about copying: nobody is signed in, or it is in a space this
        /// account can't add a tracker to.
        case notOffered
        /// Yours already: the way to it.
        case have(TrackerRef)
        /// `note` over the button. `waits`: why it holds, until your trackers
        /// are read; `isLoading` while they are on their way.
        case offer(note: String, waits: TrackThisToo.Wait?, isLoading: Bool)
    }

    /// - Parameters:
    ///   - inYourGroup: the space it is in is one of your groups or circles.
    ///   - kind: which of the two that space is.
    public static func copying(_ t: TrackerRef, yours: [TrackerRef], inYourGroup: Bool, kind: GroupKind? = nil, own: OwnRecordsState, signedIn: Bool) -> Copying {
        guard signedIn else { return .notOffered }
        if let copy = yours.first(where: { ($0.value["source"]?.objectValue?["uri"]?.stringValue).map { JSText.utf8Equal($0, t.uri) } ?? false }) {
            return .have(copy)
        }
        // A copy of one in a space stays in it.
        guard t.spaceURI == nil || inYourGroup && spaceAcceptsCollection(SpaceType.group.nsid, t.collection) else { return .notOffered }
        let waits = TrackThisToo.waits(own)
        return .offer(note: RemoteTrackerWords.copyNote(in: t.spaceURI == nil ? nil : kind ?? .circle, waits: waits, own: own), waits: waits, isLoading: own == .wait)
    }
}
