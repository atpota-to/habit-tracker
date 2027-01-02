// Where each collection's records live in the store (docs/ios/port/02-store.md
// §1.1, §2.2, §2.6; `src/state/trackerStore.js` `LIST_SLICE`,
// `SINGLETON_SLICE`, `SUBSTRATE_OF` and its constants), and one load's (or one
// snapshot's) record slices as a value the pure store logic works on.
//
// `SUBSTRATE_OF` is `Substrate(collection:)` and `TRACKER_RECORD_COLLECTIONS`
// is "`Substrate(collection:)` isn't nil"; the words the store says are
// `StoreRefusal`'s (Store/Core/StoreTypes.swift).

import Foundation

// MARK: - Slices

/// A list the store keeps for one collection: the JS `LIST_SLICE` values,
/// which are also the state's and the snapshot's keys. The trackers (six
/// collections) and the entries (grouped by tracker) are their own slices.
public enum ListSlice: String, Sendable, CaseIterable {
    case folders, challenges, participations, follows, likes, blocks, dashboards, widgets, checkinRecords
    /// The private parts of form rows (D-26) and of areas (D-27).
    case entryParts, folderParts

    /// The collection whose records it holds.
    public var collection: TrackerCollection {
        switch self {
        case .folders: .folder
        case .challenges: .challenge
        case .participations: .challengeParticipant
        case .follows: .follow
        case .likes: .like
        case .blocks: .block
        case .dashboards: .dashboard
        case .widgets: .dashboardWidget
        case .checkinRecords: .checkin
        case .entryParts: .entryPart
        case .folderParts: .folderPart
        }
    }

    /// `LIST_SLICE[collection]`.
    public init?(collection: TrackerCollection) {
        guard let match = ListSlice.allCases.first(where: { $0.collection == collection }) else { return nil }
        self = match
    }
}

public extension SingletonSlice {
    /// The collection whose one record (rkey `self`) it holds.
    var collection: TrackerCollection {
        switch self {
        case .preferences: .preferences
        case .progress: .progress
        case .referral: .referral
        case .profile: .profile
        case .checkins: .checkins
        }
    }

    /// `SINGLETON_SLICE[collection]`: nil for the running clock's record too,
    /// which is resolved on its own (`ClockResolution`).
    init?(collection: TrackerCollection) {
        guard let match = SingletonSlice.allCases.first(where: { $0.collection == collection }) else { return nil }
        self = match
    }
}

/// Every record the store holds, by slice: what a load read, a snapshot
/// painted, or the state itself. The overlay (`LocalOverlay`) and the space
/// merge (`SpaceMerge`) are functions over it.
public struct RecordSlices: Sendable, Equatable {
    public var trackers: [RepoRecord] = []
    /// Each tracker's entries by its URI, in entry-time order. A tracker with
    /// none has no key.
    public var entriesByTracker: [String: [RepoRecord]] = [:]
    public var folders: [RepoRecord] = []
    public var challenges: [RepoRecord] = []
    public var participations: [RepoRecord] = []
    public var follows: [RepoRecord] = []
    public var likes: [RepoRecord] = []
    public var blocks: [RepoRecord] = []
    public var dashboards: [RepoRecord] = []
    public var widgets: [RepoRecord] = []
    public var checkinRecords: [RepoRecord] = []
    public var entryParts: [RepoRecord] = []
    public var folderParts: [RepoRecord] = []
    public var preferences: RepoRecord?
    public var progress: RepoRecord?
    public var referral: RepoRecord?
    public var profile: RepoRecord?
    public var checkins: RepoRecord?

    /// Nothing held.
    public init() {}

    public subscript(slice: ListSlice) -> [RepoRecord] {
        get { self[keyPath: Self.path(slice)] }
        set { self[keyPath: Self.path(slice)] = newValue }
    }

    public subscript(slice: SingletonSlice) -> RepoRecord? {
        get { self[keyPath: Self.path(slice)] }
        set { self[keyPath: Self.path(slice)] = newValue }
    }

    /// The same records, in `held`'s own storage wherever `held` has them
    /// already. A load reads the whole account again and mostly finds what is
    /// here: whoever watches the store then sees at once that a list is the one
    /// it read, where each of them would compare thousands of records.
    public func sharing(_ held: RecordSlices) -> RecordSlices {
        var out = self
        if trackers == held.trackers { out.trackers = held.trackers }
        for slice in ListSlice.allCases where self[slice] == held[slice] { out[slice] = held[slice] }
        var isSame = entriesByTracker.count == held.entriesByTracker.count
        for (uri, list) in entriesByTracker {
            if let was = held.entriesByTracker[uri], was == list { out.entriesByTracker[uri] = was } else { isSame = false }
        }
        if isSame { out.entriesByTracker = held.entriesByTracker }
        return out
    }

    private static func path(_ slice: ListSlice) -> WritableKeyPath<RecordSlices, [RepoRecord]> {
        switch slice {
        case .folders: \.folders
        case .challenges: \.challenges
        case .participations: \.participations
        case .follows: \.follows
        case .likes: \.likes
        case .blocks: \.blocks
        case .dashboards: \.dashboards
        case .widgets: \.widgets
        case .checkinRecords: \.checkinRecords
        case .entryParts: \.entryParts
        case .folderParts: \.folderParts
        }
    }

    private static func path(_ slice: SingletonSlice) -> WritableKeyPath<RecordSlices, RepoRecord?> {
        switch slice {
        case .preferences: \.preferences
        case .progress: \.progress
        case .referral: \.referral
        case .profile: \.profile
        case .checkins: \.checkins
        }
    }
}

// MARK: - Constants

/// The store's own limits and waits (§1.1), under their JS names' meaning.
public enum StoreLimits {
    /// `FOREGROUND_RESYNC_MIN_MS`: the least time between two resyncs the
    /// foreground asks for.
    public static let foregroundResync: Duration = .seconds(30)
    /// How long a resync that is out stands for the one a return to the front
    /// would begin (C-330).
    static let resyncStands: Duration = .seconds(120)
    /// The drain waits this long after an enqueue, so a burst goes as one pass.
    public static let flushDelay: Duration = .milliseconds(200)
    /// `RETRY_MIN_MS`: what a pass couldn't send is tried again after this
    /// long, and twice as long each time nothing lands.
    public static let retryFirst: Duration = .seconds(3)
    /// `RETRY_MAX_MS`: the longest it waits by itself.
    public static let retryMost: Duration = .seconds(120)
    /// `RETRY_ASKED_MAX_MS`: the longest it waits because a host asked.
    public static let retryAskedMost: Duration = .seconds(60 * 60)
    /// `UNCLEAR_LIMIT`: this many answers in a row that say nothing
    /// (`isUnclear`) end a pass.
    public static let unclearAnswers = 3
    /// `SPACE_FAIL_LIMIT`: a space whose reads fail in this many loads in a
    /// row is taken as it read.
    public static let spaceFailLimit = 3
    /// `MAX_CHECKINS`.
    public static let checkins = 32
    /// `MAX_CHECKIN_TRACKERS`: the trackers one check-in asks for.
    public static let checkinTrackers = 64
    /// `MAX_OCCURRENCE_ENTRIES`: the entries one occurrence lists.
    public static let occurrenceEntries = OccurrenceMerge.maxEntries
    /// `MAX_PAUSES`: the newest this many are kept.
    public static let pauses = 64
    /// `CHECKIN_NAME_MAX`, in code points.
    public static let checkinName = 64
    /// `PROMPT_MAX`, in code points.
    public static let prompt = 120
    /// An area's name and description (`AREA_NAME_MAX` and its neighbours, the
    /// folder lexicon's), in graphemes and in bytes.
    public static let areaName = 100, areaNameBytes = 200
    public static let areaDescription = 1000, areaDescriptionBytes = 2000
    /// `DELETED_ROWS_MAX`: the deleted form rows an Undo can put back whole.
    public static let deletedRows = 50
}
