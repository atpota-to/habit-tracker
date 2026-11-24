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
    ///
    /// The entry lists give the JS's answer without its work per write (a
    /// filter and a whole sort of the list for every put, which a backfill
    /// draining a put a day would pay for each queued day): see
    /// `EntryLists`.
    public static func overlayLocalWrites(_ slices: Slices, local: [LoadJournal.LocalWrite], did: String) -> Slices {
        // `[...local.values()].sort((a, b) => (a.op.ts || 0) - (b.op.ts || 0))`
        let writes = local.stableSorted { $0.op.ts < $1.op.ts }
        if writes.isEmpty { return slices }
        var out = slices
        var trackersMoved = false
        var entries = EntryLists()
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
                let key = EntryKey(rkey: op.rkey, space: space)
                if put {
                    guard let tracker = jsTruthyText(record["tracker"]) else { continue }
                    let prev = entries.first(key, in: tracker, of: out.entriesByTracker)
                    if yields(prev) { continue }
                    entries.put(rec(prev), key: key, in: tracker, of: out.entriesByTracker)
                } else {
                    entries.delete(key, of: out.entriesByTracker)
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
        entries.write(into: &out.entriesByTracker)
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

    /// An entry as the JS's `isIt` tells entries apart: its record key and
    /// its space (`spaceOf(r) || null`), each by code unit.
    private struct EntryKey: Hashable {
        let rkey: OutboxKey
        let space: OutboxKey?

        init(rkey: String, space: String?) {
            self.rkey = OutboxKey(rkey)
            self.space = space.flatMap { $0.isEmpty ? nil : OutboxKey($0) }
        }

        init(_ entry: EntryRef) {
            self.init(rkey: entry.rkey, space: LeakRule.spaceOf(entry))
        }
    }

    /// The entry lists the writes change, each indexed by `EntryKey` once,
    /// so that a write costs no pass over its list and a list is sorted
    /// once, at the end.
    ///
    /// The JS, for each put into tracker T, takes `prev = list.find(isIt)`,
    /// then `[...list.filter((e) => !isIt(e)), rec(prev)].sort(byEntryTime)`;
    /// a delete filters every list and sorts none. Since the sort is stable
    /// and `byEntryTime` a strict weak order, a list a put has sorted is,
    /// after any further puts and deletes, the stable sort of what is left
    /// in it taken in the order it came in: the list as the overlay found
    /// it, then each record put, oldest first. So each list here is that
    /// sequence (`slots`, with a hole where a record was taken out), sorted
    /// once by `write(into:)` when a put has sorted it, and left in its
    /// order when only deletes have touched it.
    ///
    /// `prev` must still be the first record of its key in the list's order
    /// at that write, which matters only for a key the list holds twice (a
    /// load can bring back two rows with one rkey): in a list no put has
    /// sorted, the earlier slot; in one a put has sorted, the one first by
    /// `byEntryTime`, a tie going to the earlier slot.
    private struct EntryLists {
        /// One tracker's entries.
        struct List {
            /// The list as the overlay found it, then each record put; nil
            /// where a record was taken out.
            var slots: [EntryRef?]
            /// The slots of each key still in the list, in slot order.
            var byKey: [EntryKey: [Int]] = [:]
            var count = 0
            /// Whether a put has sorted the list.
            var sorted = false
            var changed = false

            init(_ list: [EntryRef]) {
                slots = list
                count = list.count
                for (at, entry) in list.enumerated() { byKey[EntryKey(entry), default: []].append(at) }
            }

            /// `list.find(isIt)`.
            func first(_ key: EntryKey) -> EntryRef? {
                let found = (byKey[key] ?? []).compactMap { at in slots[at] }
                guard var best = found.first else { return nil }
                if sorted {
                    for entry in found.dropFirst() where byEntryTime(entry, best) { best = entry }
                }
                return best
            }

            func holds(_ key: EntryKey) -> Bool {
                !(byKey[key]?.isEmpty ?? true)
            }

            /// Takes out every record of `key`; whether there was one.
            mutating func remove(_ key: EntryKey) -> Bool {
                guard let held = byKey.removeValue(forKey: key), !held.isEmpty else { return false }
                for at in held { slots[at] = nil }
                count -= held.count
                changed = true
                return true
            }

            mutating func append(_ entry: EntryRef, key: EntryKey) {
                byKey[key, default: []].append(slots.count)
                slots.append(entry)
                count += 1
                sorted = true
                changed = true
            }

            var entries: [EntryRef] {
                let kept = slots.compactMap(\.self)
                return sorted ? kept.stableSorted(by: byEntryTime) : kept
            }
        }

        /// The lists a write has read, by tracker URI as `entriesByTracker`
        /// keys them.
        private var lists: [String: List] = [:]
        /// Which trackers' lists hold each key, kept from the first delete
        /// on (a delete looks in every list, as the JS's does).
        private var holders: [EntryKey: [String]]?

        /// The list of `tracker`, read from `found` the first time.
        private mutating func list(_ tracker: String, of found: [String: [EntryRef]]) -> List {
            if let list = lists[tracker] { return list }
            let list = List(found[tracker] ?? [])
            lists[tracker] = list
            return list
        }

        mutating func first(_ key: EntryKey, in tracker: String, of found: [String: [EntryRef]]) -> EntryRef? {
            list(tracker, of: found).first(key)
        }

        /// The put: every record of `key` in the tracker's list replaced by
        /// `entry`, which goes after every record already there. The record
        /// is filed under the key a later write's `isIt` reads off it (the
        /// op's own, as the record is built from the op).
        mutating func put(_ entry: EntryRef, key: EntryKey, in tracker: String, of found: [String: [EntryRef]]) {
            var list = list(tracker, of: found)
            lists[tracker] = nil
            let filed = EntryKey(entry)
            let held = list.holds(filed)
            _ = list.remove(key)
            list.append(entry, key: filed)
            lists[tracker] = list
            if !held { holders?[filed, default: []].append(tracker) }
        }

        /// The delete: every record of `key` taken out of every list.
        mutating func delete(_ key: EntryKey, of found: [String: [EntryRef]]) {
            if holders == nil {
                var all: [EntryKey: [String]] = [:]
                for tracker in found.keys { _ = list(tracker, of: found) }
                for (tracker, list) in lists {
                    for (held, at) in list.byKey where !at.isEmpty { all[held, default: []].append(tracker) }
                }
                holders = all
            }
            for tracker in holders?.removeValue(forKey: key) ?? [] {
                guard var list = lists.removeValue(forKey: tracker) else { continue }
                _ = list.remove(key)
                lists[tracker] = list
            }
        }

        /// The lists the writes changed, written back: a list a delete
        /// emptied loses its key.
        func write(into entriesByTracker: inout [String: [EntryRef]]) {
            for (tracker, list) in lists where list.changed {
                entriesByTracker[tracker] = list.count == 0 ? nil : list.entries
            }
        }
    }
}
