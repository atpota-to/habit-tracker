// trackerStore.js#overlayLocalWrites (02 §2.6, §5.5): a load's reads laid
// under the local writes it must keep.
//
// A load's reads leave before a write made meanwhile reaches the PDS, so
// what they bring back can lack it. `LoadJournal.localWrites(for:queued:)`
// says which writes the load must keep; this lays them over the slices the
// load read, oldest first, so the result is what the PDS will hold once the
// outbox has drained. A write still queued always wins, since the drain
// will write it over the PDS anyway. One that reached the PDS after the
// load began yields only to a copy there with a strictly later `updatedAt`
// (another device edited the record after it), so a record without one
// (an entry, a follow, a like, the referral) never yields.
//
// On launch the store lays the queued ops over the painted snapshot the
// same way (00 C-43). The running clock is resolved on its own
// (`ClockResolution`), and comments are not kept: an op of either, or of
// any collection the store keeps no slice of, is passed over.

/// The overlay over a load's slices.
public enum LocalOverlay {
    /// The slices a load sets and the overlay changes: the store's state
    /// keys, the running clock and the derived ones aside.
    public struct Slices: Sendable, Hashable {
        public var trackers: [TrackerRef]
        /// Each tracker's entries, by the tracker's URI, each list
        /// `byEntryTime`. A tracker with no entries has no key.
        public var entriesByTracker: [String: [EntryRef]]
        public var folders: [FolderRef]
        public var challenges: [ChallengeRef]
        public var participations: [ParticipantRef]
        public var follows: [FollowRef]
        public var likes: [LikeRef]
        public var blocks: [BlockRef]
        public var dashboards: [DashboardRef]
        public var widgets: [WidgetRef]
        /// Check-in occurrences, `byOccurrence`.
        public var checkinRecords: [OccurrenceRef]
        public var preferences: PreferencesRef?
        public var progress: ProgressRef?
        public var referral: ReferralRef?
        public var profile: ProfileRef?
        public var checkins: CheckinsRef?

        public init(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], folders: [FolderRef] = [],
                    challenges: [ChallengeRef] = [], participations: [ParticipantRef] = [], follows: [FollowRef] = [],
                    likes: [LikeRef] = [], blocks: [BlockRef] = [], dashboards: [DashboardRef] = [], widgets: [WidgetRef] = [],
                    checkinRecords: [OccurrenceRef] = [], preferences: PreferencesRef? = nil, progress: ProgressRef? = nil,
                    referral: ReferralRef? = nil, profile: ProfileRef? = nil, checkins: CheckinsRef? = nil) {
            self.trackers = trackers
            self.entriesByTracker = entriesByTracker
            self.folders = folders
            self.challenges = challenges
            self.participations = participations
            self.follows = follows
            self.likes = likes
            self.blocks = blocks
            self.dashboards = dashboards
            self.widgets = widgets
            self.checkinRecords = checkinRecords
            self.preferences = preferences
            self.progress = progress
            self.referral = referral
            self.profile = profile
            self.checkins = checkins
        }

        /// The list `LIST_SLICE` names, as the JS reads `slices[key]`.
        public subscript(list slice: ListSlice) -> [RepoRecord] {
            get {
                switch slice {
                case .folders: folders
                case .challenges: challenges
                case .participations: participations
                case .follows: follows
                case .likes: likes
                case .blocks: blocks
                case .dashboards: dashboards
                case .widgets: widgets
                case .checkinRecords: checkinRecords
                }
            }
            set {
                switch slice {
                case .folders: folders = newValue
                case .challenges: challenges = newValue
                case .participations: participations = newValue
                case .follows: follows = newValue
                case .likes: likes = newValue
                case .blocks: blocks = newValue
                case .dashboards: dashboards = newValue
                case .widgets: widgets = newValue
                case .checkinRecords: checkinRecords = newValue
                }
            }
        }

        /// The singleton `SINGLETON_SLICE` names.
        public subscript(singleton slice: SingletonSlice) -> RepoRecord? {
            get {
                switch slice {
                case .preferences: preferences
                case .progress: progress
                case .referral: referral
                case .profile: profile
                case .checkins: checkins
                }
            }
            set {
                switch slice {
                case .preferences: preferences = newValue
                case .progress: progress = newValue
                case .referral: referral = newValue
                case .profile: profile = newValue
                case .checkins: checkins = newValue
                }
            }
        }
    }

    /// trackerStore.js#overlayLocalWrites: `slices` with the writes of
    /// `local` laid over them, oldest `ts` first (writes of one `ts` in the
    /// order given, as the JS sort is stable). `did` is the signed-in
    /// account, whose repo the writes are in.
    ///
    /// For each write, a record is the op's when its `rkey` is the op's and
    /// it is in the op's space (`LeakRule.spaceOf`, nil for the public
    /// repo), and a put makes `{ uri, cid, rkey, space, value }`: the URI
    /// built from `did` (in the op's space when it has one), the `cid` of
    /// the record it replaces, the op's record as the value.
    /// - A tracker (a substrate's collection) is taken out and, for a put,
    ///   added at the end; then the trackers are sorted `byNewest`, as they
    ///   are whenever a tracker op was laid, even one that found nothing.
    /// - An entry put goes into the list of the tracker its record names
    ///   (`tracker`, any truthy value as `String` spells it; none, passed
    ///   over) in place of the one it replaces, and the list is sorted
    ///   `byEntryTime`. An entry delete takes it out of every list that has
    ///   it; a list it empties loses its key. An entry put elsewhere under
    ///   another tracker is left there.
    /// - A record of a `ListSlice` is replaced where it is, or put first;
    ///   a delete takes it out.
    /// - A singleton is set, or for a delete cleared, only for the key
    ///   `self` in the public repo; any other is passed over. Its `cid` is
    ///   the old one unless that was empty.
    /// The check-in occurrences are then sorted `byOccurrence`. With no
    /// writes the slices come back as they were, unsorted.
    ///
    /// Before a put is laid, a write that has reached the PDS (`queued`
    /// false) yields to the record it would replace when that record's
    /// `updatedAt` is later than the op record's, both read as JS
    /// `String(x || '')` and compared by code unit. A delete never yields.
    ///
    /// One difference from the JS: where the JS's URI of a write in a space
    /// is null (`buildSpaceRecordUri` refuses an empty part, here only an
    /// empty `rkey` can be one), the record's URI is the public form, since
    /// a `RepoRecord` always has one; its `space` still says where it is.
    public static func overlayLocalWrites(_ slices: Slices, local: [LoadJournal.LocalWrite], did: String) -> Slices {
        // `[...local.values()].sort((a, b) => (a.op.ts || 0) - (b.op.ts || 0))`
        let writes = local.stableSorted { $0.op.ts < $1.op.ts }
        if writes.isEmpty { return slices }
        var out = slices
        var trackersMoved = false
        for write in writes {
            let op = write.op
            let space = op.space.flatMap { $0.isEmpty ? nil : $0 }
            let put = op.type == .put
            let uri = space.flatMap { SpaceURI.buildRecord(spaceUri: $0, authorDid: did, collection: op.collection, rkey: op.rkey) }
                ?? buildAtUri(did: did, collection: op.collection, rkey: op.rkey)
            let record = op.record ?? [:]
            func isIt(_ r: RepoRecord) -> Bool {
                JSText.utf8Equal(r.rkey, op.rkey) && sameSpace(LeakRule.spaceOf(r), space)
            }
            func yields(_ r: RepoRecord?) -> Bool {
                guard !write.queued, let r else { return false }
                return jsTextAfter(jsTruthyText(r.value["updatedAt"]) ?? "", jsTruthyText(record["updatedAt"]) ?? "")
            }
            func rec(_ prev: RepoRecord?) -> RepoRecord {
                RepoRecord(uri: uri, rkey: op.rkey, cid: prev?.cid, collection: op.collection, space: space, value: record)
            }

            if TrackerCollection(nsid: op.collection)?.substrate != nil {
                let at = out.trackers.firstIndex(where: isIt)
                let prev = at.map { out.trackers[$0] }
                if put, yields(prev) { continue }
                if let at { out.trackers.remove(at: at) }
                if put { out.trackers.append(rec(prev)) }
                trackersMoved = true
            } else if JSText.utf8Equal(op.collection, TrackerCollection.entry.nsid) {
                if put {
                    guard let tracker = jsTruthyText(record["tracker"]) else { continue }
                    let list = out.entriesByTracker[tracker] ?? []
                    let prev = list.first(where: isIt)
                    if yields(prev) { continue }
                    out.entriesByTracker[tracker] = (list.filter { !isIt($0) } + [rec(prev)]).stableSorted(by: byEntryTime)
                } else {
                    for (tracker, list) in out.entriesByTracker where list.contains(where: isIt) {
                        let next = list.filter { !isIt($0) }
                        out.entriesByTracker[tracker] = next.isEmpty ? nil : next
                    }
                }
            } else if let slice = ListSlice(nsid: op.collection) {
                var list = out[list: slice]
                let at = list.firstIndex(where: isIt)
                if put, yields(at.map { list[$0] }) { continue }
                if put {
                    if let at { list[at] = rec(list[at]) } else { list.insert(rec(nil), at: 0) }
                } else if let at {
                    list.remove(at: at)
                }
                out[list: slice] = list
            } else if let slice = SingletonSlice(nsid: op.collection), JSText.utf8Equal(op.rkey, singletonRkey), space == nil {
                let prev = out[singleton: slice]
                if put, yields(prev) { continue }
                // `cid: prev?.cid || null`: an empty cid is none here.
                out[singleton: slice] = put
                    ? RepoRecord(uri: uri, rkey: singletonRkey, cid: prev?.cid.flatMap { $0.isEmpty ? nil : $0 },
                                 collection: op.collection, value: record)
                    : nil
            }
        }
        if trackersMoved { out.trackers = out.trackers.stableSorted(by: byNewest) }
        out.checkinRecords = out.checkinRecords.stableSorted(by: byOccurrence)
        return out
    }

    /// `(spaceOf(r) || null) === space`, by code unit.
    private static func sameSpace(_ a: String?, _ b: String?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): JSText.utf8Equal(a, b)
        default: false
        }
    }
}
