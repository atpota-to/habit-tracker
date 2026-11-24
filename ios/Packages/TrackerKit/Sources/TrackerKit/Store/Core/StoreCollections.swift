// Where each collection's records live in the store, and the store's
// constants (02 §1.1, 00 §4.1): trackerStore.js `SUBSTRATE_OF`,
// `LIST_SLICE`, `SINGLETON_SLICE` and the numbers at the top of the file.
//
// `SUBSTRATE_OF` is `TrackerCollection.substrate` (Model/Collections.swift):
// the six tracker collections, each kept in `trackers`. Entries are kept in
// `entriesByTracker`. The running clock's record is resolved on its own
// (`resolveClock`), and comments are not kept.

/// `LIST_SLICE`: the lists of records the store keeps beside trackers and
/// entries, one per collection. The raw value is the state key; the cases
/// are in the JS object's order.
public enum ListSlice: String, Sendable, CaseIterable {
    case folders, challenges, participations, follows, likes, blocks, dashboards, widgets
    /// Check-in occurrences (`checkin`, one letter short of the setup).
    case checkinRecords

    /// The collection whose records the list holds.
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
        }
    }

    /// `LIST_SLICE[collection]`: nil for a collection kept in no list.
    public init?(collection: TrackerCollection) {
        guard let slice = Self.allCases.first(where: { $0.collection == collection }) else { return nil }
        self = slice
    }

    /// `LIST_SLICE[nsid]`: nil for an NSID that is not one of this app's,
    /// or one kept in no list.
    public init?(nsid: String) {
        guard let collection = TrackerCollection(nsid: nsid) else { return nil }
        self.init(collection: collection)
    }
}

public extension SingletonSlice {
    /// The singleton collection the slice holds, at the key `self`.
    var collection: TrackerCollection {
        switch self {
        case .preferences: .preferences
        case .progress: .progress
        case .referral: .referral
        case .profile: .profile
        case .checkins: .checkins
        }
    }

    /// `SINGLETON_SLICE[collection]`: nil for every other collection, the
    /// running clock's `timer` included.
    init?(collection: TrackerCollection) {
        guard let slice = Self.allCases.first(where: { $0.collection == collection }) else { return nil }
        self = slice
    }

    /// `SINGLETON_SLICE[nsid]`: nil for an NSID that is not one of this
    /// app's, or is no slice's.
    init?(nsid: String) {
        guard let collection = TrackerCollection(nsid: nsid) else { return nil }
        self.init(collection: collection)
    }
}

/// trackerStore.js's constants (02 §1.1). The patterns of that list
/// (`CHECKIN_ID_RE`, `ISO_DATE_RE`), the schedule kinds and
/// `PARENT_URI_FIELDS` are kept by the code that reads them; the snapshot's
/// key is a file (`StoreFiles.snapshot(did:)`).
public enum StoreConstants {
    /// `PROMPT_MAX`: the longest check-in question, in graphemes (clamped
    /// by code point). The JS exports it, for the setup screen's field.
    public static let promptMax = 120

    /// `FOREGROUND_RESYNC_MIN_MS`: a return to the app reloads at most this
    /// often.
    static let foregroundResyncMinInterval: Duration = .seconds(30)
    /// The flush's debounce: `scheduleFlush` drains this long after the
    /// first write it is asked for.
    static let flushDebounce: Duration = .milliseconds(200)
    /// `SPACE_FAIL_LIMIT`: after this many loads in a row fail to read a
    /// space, what was read is taken as it is.
    static let spaceFailLimit = 3
    /// `MAX_CHECKINS`.
    static let maxCheckins = 32
    /// `MAX_CHECKIN_TRACKERS`: trackers one check-in asks about.
    static let maxCheckinTrackers = 64
    /// `MAX_OCCURRENCE_ENTRIES`: entries one occurrence lists.
    static let maxOccurrenceEntries = 128
    /// `MAX_PAUSES`.
    static let maxPauses = 64
    /// `CHECKIN_NAME_MAX`: a check-in's name, in graphemes (clamped by code
    /// point).
    static let checkinNameMax = 64

    /// `droppedWords(count)`: the one toast a drain says for the writes it
    /// dropped (02 §1.18, §2.21).
    static func droppedWords(_ count: Int) -> String {
        count == 1 ? "A change couldn’t be saved and was reverted." : "\(count) changes couldn’t be saved and were reverted."
    }
}
