// trackerStore.js#mergeSpaceData and withHeldSpaceRecords (02 §2.10): a
// public-repo load with every reachable space's records folded in, as pure
// steps over what the load and the store hold.
//
// Records from a space look like public ones downstream (the same shape,
// the same order); they carry a `space` and a space-form URI. The JS reads
// every space's bundle in parallel between two steps of one function; here
// the store does that read (unit 3o) between `plan` and `merge`, and the
// fail streaks (`_spaceFailStreak`) are a value it holds and hands in.
//
// A collection whose read failed in a space keeps the records the store
// already holds for it there, and a failed tracker or folder read marks the
// load partial (so `loadedAt` does not move and first run cannot take an
// account whose space trackers did not read for an empty one), until the
// space has failed `SPACE_FAIL_LIMIT` loads in a row: then the load is
// taken for that space as it read, so a space gone for good cannot hold
// stale records forever. Any load that reads the space whole resets its
// count.

/// The space half of a load.
public enum SpaceMerge {
    /// The five slices a space can hold records of: the JS `base`, the
    /// store's own (`state`) and the merge's answer.
    public struct Slices: Sendable, Hashable {
        public var trackers: [TrackerRef]
        /// Each tracker's entries, by the tracker's URI.
        public var entriesByTracker: [String: [EntryRef]]
        public var folders: [FolderRef]
        public var challenges: [ChallengeRef]
        public var participations: [ParticipantRef]

        public init(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], folders: [FolderRef] = [],
                    challenges: [ChallengeRef] = [], participations: [ParticipantRef] = []) {
            self.trackers = trackers
            self.entriesByTracker = entriesByTracker
            self.folders = folders
            self.challenges = challenges
            self.participations = participations
        }
    }

    /// `_spaceFailStreak`: how many loads in a row failed to read one of a
    /// space's collections. The store keeps one for the session, starting
    /// empty, and hands it to `merge` and `readsThrew`, which update it.
    public struct FailStreaks: Sendable, Hashable {
        /// `_spaceFailStreak.get('*')`: loads in a row whose reads threw as
        /// a whole.
        public internal(set) var whole = 0
        /// Per space URI. A space whose last load read it whole has no key;
        /// a space no load reads any more keeps its count.
        public internal(set) var bySpace: [String: Int] = [:]

        public init() {}
    }

    /// What the store knows of spaces when a load lands: `getSpaceState()`
    /// and `allSpaceUris()`.
    public struct SpaceState: Sendable, Hashable {
        public var status: SpaceStore.Status
        public var supported: Bool
        public var reason: SpaceStore.Reason?
        /// `allSpaceUris()`: the personal space first, then the groups.
        public var uris: [String]

        public init(status: SpaceStore.Status, supported: Bool, reason: SpaceStore.Reason?, uris: [String]) {
            self.status = status
            self.supported = supported
            self.reason = reason
            self.uris = uris
        }
    }

    /// What a load does about spaces.
    public enum Plan: Sendable, Hashable {
        /// Not known yet whether spaces work (the probe is out, or got no
        /// answer): keep the space records the store holds
        /// (`withHeldSpaceRecords`). Dropping them would empty every space
        /// tracker until the probe settles and reloads.
        case keepHeld
        /// Spaces do not work here, or the account has none: the public
        /// load as it is, with no space records.
        case publicOnly
        /// Read these spaces' bundles, then `merge` them.
        case read([String])
    }

    /// `SPACE_TRACKER_COLLECTIONS`: the six tracker collections, in
    /// substrate order.
    public static let spaceTrackerCollections: [String] = Substrate.allCases.map { $0.collection.nsid }

    /// The first half of mergeSpaceData: whether there is anything to read.
    ///
    /// Unknown is a probe not yet settled (`idle`, `checking`) or one that
    /// got no answer (not supported, with no reason).
    public static func plan(_ state: SpaceState) -> Plan {
        let unknown = state.status == .idle || state.status == .checking || (!state.supported && state.reason == nil)
        if unknown { return .keepHeld }
        if !state.supported || state.uris.isEmpty { return .publicOnly }
        return .read(state.uris)
    }

    /// The merge's answer.
    public struct Result: Sendable, Hashable {
        public var slices: Slices
        /// Whether a read failed for a space that has not yet failed three
        /// loads in a row, so the load is partial. False where the JS
        /// answer has no `partial` key.
        public var partial: Bool
        /// The `read` map: per space, the tracker collections this load
        /// read whole there (`_spaceTrackerReads`, for `stopClock`). Empty
        /// unless bundles were merged.
        public var reads: [String: Set<String>]

        public init(slices: Slices, partial: Bool = false, reads: [String: Set<String>] = [:]) {
            self.slices = slices
            self.partial = partial
            self.reads = reads
        }
    }

    /// trackerStore.js#withHeldSpaceRecords: a public-repo load plus the
    /// space records the store already holds (`store`, the JS `state`).
    ///
    /// Each list gains the store's records that are in a space
    /// (`LeakRule.spaceOf`), after the load's; the trackers are then sorted
    /// `byNewest`. The store's entry lists under a permissioned URI
    /// (`SpaceURI.isSpace`) take the place of the load's.
    public static func withHeldSpaceRecords(_ base: Slices, store: Slices) -> Slices {
        func held(_ list: [RepoRecord]) -> [RepoRecord] {
            list.filter { LeakRule.spaceOf($0) != nil }
        }
        var entries = base.entriesByTracker
        for (uri, list) in store.entriesByTracker where SpaceURI.isSpace(uri) { entries[uri] = list }
        return Slices(trackers: (base.trackers + held(store.trackers)).stableSorted(by: byNewest), entriesByTracker: entries,
                      folders: base.folders + held(store.folders), challenges: base.challenges + held(store.challenges),
                      participations: base.participations + held(store.participations))
    }

    /// The JS's `catch` after `Promise.all` of the bundles: the reads threw
    /// as a whole. Counts the load in `streaks`; from the third in a row the
    /// public load is taken as it is (`partial` false), and before it the
    /// store's space records are kept and the load is partial.
    ///
    /// `StoreServices.loadSpaceBundle` does not throw (00 §3.7: a bundle
    /// names what failed in `failed`), so the store reaches this only if its
    /// read is cut short as a whole; the branch is the JS's, kept.
    public static func readsThrew(base: Slices, store: Slices, streaks: inout FailStreaks) -> Result {
        streaks.whole += 1
        if streaks.whole >= StoreConstants.spaceFailLimit { return Result(slices: base, partial: false) }
        return Result(slices: withHeldSpaceRecords(base, store: store), partial: true)
    }

    /// The rest of mergeSpaceData once every bundle has read (`bundles` in
    /// `plan`'s order): each bundle's records added after the public ones,
    /// with the store's records kept (`store`) for a collection whose read
    /// failed in that space.
    ///
    /// Per bundle: its streak goes up when it names a failed collection and
    /// is cleared when it names none; at three in a row the space is taken
    /// as it read (nothing held, nothing partial). Otherwise the store's
    /// records in that space of each failed collection are kept: trackers
    /// by their collection, folders, challenges and participations, and the
    /// whole entry list of every tracker in the space when `entry` failed.
    /// A failed folder or tracker read makes the load partial; a failed
    /// challenge, participant or entry read only holds. The bundle's own
    /// entry lists then take the place of any under the same tracker. The
    /// trackers are sorted `byNewest` at the end; nothing else is sorted.
    /// The `'*'` streak is cleared.
    public static func merge(base: Slices, bundles: [SpaceBundle], store: Slices, streaks: inout FailStreaks) -> Result {
        streaks.whole = 0
        var out = base
        var partial = false
        var reads: [String: Set<String>] = [:]
        let folder = TrackerCollection.folder.nsid
        let entry = TrackerCollection.entry.nsid
        for bundle in bundles {
            let failed = Set(bundle.failed.map(OutboxKey.init))
            let streak = failed.isEmpty ? 0 : (streaks.bySpace[bundle.space] ?? 0) + 1
            streaks.bySpace[bundle.space] = streak == 0 ? nil : streak
            let accepted = streak >= StoreConstants.spaceFailLimit
            func holding(_ collection: String) -> Bool {
                !accepted && failed.contains(OutboxKey(collection))
            }
            func held(_ list: [RepoRecord], _ collectionOf: (RepoRecord) -> String?) -> [RepoRecord] {
                list.filter { record in
                    guard let space = LeakRule.spaceOf(record), JSText.utf8Equal(space, bundle.space),
                          let collection = collectionOf(record)
                    else { return false }
                    return holding(collection)
                }
            }
            reads[bundle.space] = Set(spaceTrackerCollections.filter { !failed.contains(OutboxKey($0)) })
            if !accepted, failed.contains(OutboxKey(folder)) || spaceTrackerCollections.contains(where: { failed.contains(OutboxKey($0)) }) {
                partial = true
            }
            out.trackers += bundle.trackers + held(store.trackers) { $0.substrate?.collection.nsid }
            out.folders += bundle.folders + held(store.folders) { _ in folder }
            out.challenges += bundle.challenges + held(store.challenges) { _ in TrackerCollection.challenge.nsid }
            out.participations += bundle.participations + held(store.participations) { _ in TrackerCollection.challengeParticipant.nsid }
            if holding(entry) {
                for (uri, list) in store.entriesByTracker {
                    if let space = SpaceURI.spaceOf(uri), JSText.utf8Equal(space, bundle.space) { out.entriesByTracker[uri] = list }
                }
            }
            for (uri, list) in bundle.entriesByTracker { out.entriesByTracker[uri] = list }
        }
        out.trackers = out.trackers.stableSorted(by: byNewest)
        return Result(slices: out, partial: partial, reads: reads)
    }
}
