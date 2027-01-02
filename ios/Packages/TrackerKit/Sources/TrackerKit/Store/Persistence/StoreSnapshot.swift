// What the store keeps of an account between launches (docs/ios/port/
// 02-store.md §3.6, vectors §5.21; `src/state/trackerStore.js#persist`,
// `#initTrackers`): every record it holds, so the next launch draws before the
// network answers. The keys are `persist()`'s own, so a web snapshot decodes
// here (the preview fixture's is a test resource).
//
// Private values are in it in clear, in the joined rows and in `entryParts`,
// as they are in the web's `localStorage`: the account's own copy on its own
// device. What this session alone knows is never in it: whether the parts were
// read, what was refused, when a load last came back.

import Foundation

public struct StoreSnapshot: Codable, Sendable, Equatable {
    public var trackers: [RepoRecord]?
    /// The rows as held: a joined one keeps its `part`.
    public var entriesByTracker: [String: [RepoRecord]]?
    public var entryParts: [RepoRecord]?
    public var folderParts: [RepoRecord]?
    public var folders: [RepoRecord]?
    public var challenges: [RepoRecord]?
    public var participations: [RepoRecord]?
    public var follows: [RepoRecord]?
    public var likes: [RepoRecord]?
    public var blocks: [RepoRecord]?
    public var dashboards: [RepoRecord]?
    public var widgets: [RepoRecord]?
    public var preferences: RepoRecord?
    public var progress: RepoRecord?
    public var referral: RepoRecord?
    public var profile: RepoRecord?
    public var runningTimer: RunningClock?
    public var checkins: RepoRecord?
    public var checkinRecords: [RepoRecord]?
    /// The singletons read at least once (`SingletonSlice` raw values): one
    /// that is `null` and known is known to be absent.
    public var known: [String]?
    /// The connected trackers told to count another way, by URI, and not
    /// counted again yet.
    public var recount: [String]?
    /// The highest level this device has said (`LevelClaim`): yours whole,
    /// private spaces included, so it is never in a record.
    public var levelSaid: Int?

    /// The state as it is.
    public init(_ slices: RecordSlices, runningTimer: RunningClock?, known: Set<SingletonSlice>, recounts: Set<String> = [],
                levelSaid: Int? = nil) {
        trackers = slices.trackers
        entriesByTracker = slices.entriesByTracker
        entryParts = slices.entryParts
        folderParts = slices.folderParts
        folders = slices.folders
        challenges = slices.challenges
        participations = slices.participations
        follows = slices.follows
        likes = slices.likes
        blocks = slices.blocks
        dashboards = slices.dashboards
        widgets = slices.widgets
        preferences = slices.preferences
        progress = slices.progress
        referral = slices.referral
        profile = slices.profile
        self.runningTimer = runningTimer
        checkins = slices.checkins
        checkinRecords = slices.checkinRecords
        self.known = SingletonSlice.allCases.filter(known.contains).map(\.rawValue)
        recount = recounts.sorted()
        self.levelSaid = levelSaid
    }

    // MARK: Painting

    /// Does it draw the first screen? With a list of trackers, an empty one
    /// too; without, the launch waits for its first load.
    public var paints: Bool { trackers != nil }

    /// Everything in it, a missing slice as empty.
    public var slices: RecordSlices {
        var out = RecordSlices()
        out.trackers = trackers ?? []
        out.entriesByTracker = entriesByTracker ?? [:]
        out.entryParts = entryParts ?? []
        out.folderParts = folderParts ?? []
        out.folders = folders ?? []
        out.challenges = challenges ?? []
        out.participations = participations ?? []
        out.follows = follows ?? []
        out.likes = likes ?? []
        out.blocks = blocks ?? []
        out.dashboards = dashboards ?? []
        out.widgets = widgets ?? []
        out.preferences = preferences
        out.progress = progress
        out.referral = referral
        out.profile = profile
        out.checkins = checkins
        out.checkinRecords = checkinRecords ?? []
        return out
    }

    /// `known`, less any name this version doesn't have.
    public var knownSlices: Set<SingletonSlice> {
        Set((known ?? []).compactMap(SingletonSlice.init(rawValue:)))
    }

    /// Whether the file `other` was read from or written to says all of this.
    /// Only ever yes where it is sure: the long lists are told by their
    /// storage, which a load that brought the same records keeps
    /// (`RecordSlices.sharing`), and the rest by the bytes it would write,
    /// since to Swift two spellings of one letter are one.
    func isSaved(as other: StoreSnapshot) -> Bool {
        func isHeld(_ a: [RepoRecord]?, _ b: [RepoRecord]?) -> Bool {
            guard let a, let b else { return a == nil && b == nil }
            return a.count == b.count && a.withUnsafeBufferPointer { a in b.withUnsafeBufferPointer { a.baseAddress == $0.baseAddress } }
        }
        func short(_ whole: StoreSnapshot) -> Data? {
            var rest = whole
            (rest.entriesByTracker, rest.entryParts, rest.checkinRecords) = (nil, nil, nil)
            return try? TrackerJSON.encode(.object(rest.json))
        }
        guard isHeld(entryParts, other.entryParts), isHeld(checkinRecords, other.checkinRecords),
              let mine = entriesByTracker, let theirs = other.entriesByTracker, mine.count == theirs.count,
              mine.allSatisfy({ isHeld($0.value, theirs[$0.key]) }), let rest = short(self) else { return false }
        return rest == short(other)
    }

    // MARK: JSON

    private enum Key: String, CaseIterable {
        case trackers, entriesByTracker, entryParts, folderParts, folders, challenges, participations, follows, likes
        case blocks, dashboards, widgets, preferences, progress, referral, profile, runningTimer, checkins
        case checkinRecords, known, recount, levelSaid
    }

    /// Reads a snapshot's JSON. A slice of another shape reads as missing, and
    /// a record that can't be read is left out: a cache with one bad row is
    /// still worth drawing, and the load that follows puts it right.
    ///
    /// - Parameter did: whose it is, to rebuild the URI of an entry the web
    ///   saved without one.
    public init(json: JSONObject, did: String?) {
        func record(_ value: JSONValue?, _ collection: TrackerCollection) -> RepoRecord? {
            value?.objectValue.flatMap {
                try? RepoRecord(persisted: $0, defaultCollection: collection.nsid, did: did)
            }
        }
        func records(_ value: JSONValue?, _ collection: TrackerCollection) -> [RepoRecord]? {
            value?.arrayValue?.compactMap { record($0, collection) }
        }
        func list(_ key: Key, _ slice: ListSlice) -> [RepoRecord]? {
            records(json[key.rawValue], slice.collection)
        }
        func single(_ key: Key, _ slice: SingletonSlice) -> RepoRecord? {
            record(json[key.rawValue], slice.collection)
        }
        // A tracker's own record says which of the six it is.
        trackers = records(json[Key.trackers.rawValue], .number)
        entriesByTracker = json[Key.entriesByTracker.rawValue]?.objectValue?.compactMapValues { records($0, .entry) }
        entryParts = list(.entryParts, .entryParts)
        folderParts = list(.folderParts, .folderParts)
        folders = list(.folders, .folders)
        challenges = list(.challenges, .challenges)
        participations = list(.participations, .participations)
        follows = list(.follows, .follows)
        likes = list(.likes, .likes)
        blocks = list(.blocks, .blocks)
        dashboards = list(.dashboards, .dashboards)
        widgets = list(.widgets, .widgets)
        preferences = single(.preferences, .preferences)
        progress = single(.progress, .progress)
        referral = single(.referral, .referral)
        profile = single(.profile, .profile)
        checkins = single(.checkins, .checkins)
        checkinRecords = list(.checkinRecords, .checkinRecords)
        known = json[Key.known.rawValue]?.arrayValue?.compactMap(\.stringValue)
        recount = json[Key.recount.rawValue]?.arrayValue?.compactMap(\.stringValue)
        levelSaid = json[Key.levelSaid.rawValue]?.intValue
        runningTimer = json[Key.runningTimer.rawValue]?.objectValue.flatMap { clock in
            guard let tracker = clock["trackerUri"]?.stringValue, !tracker.isEmpty else { return nil }
            return RunningClock(trackerUri: tracker, startedAt: clock["startedAt"]?.stringValue ?? "",
                                category: clock["category"]?.stringValue, note: clock["note"]?.stringValue)
        }
    }

    /// The account's DID rides in `userInfo[.trackerDid]`.
    public init(from decoder: any Decoder) throws {
        self.init(json: try JSONObject(from: decoder), did: decoder.userInfo[.trackerDid] as? String)
    }

    /// Every key, one with nothing in it as null.
    public var json: JSONObject {
        func record(_ r: RepoRecord?) -> JSONValue { r.map { .object($0.persisted) } ?? .null }
        func list(_ rows: [RepoRecord]?) -> JSONValue { rows.map { .array($0.map(record)) } ?? .null }
        var out: JSONObject = [:]
        for key in Key.allCases {
            out[key.rawValue] = switch key {
            case .trackers: list(trackers)
            case .entriesByTracker: entriesByTracker.map { .object($0.mapValues(list)) } ?? .null
            case .entryParts: list(entryParts)
            case .folderParts: list(folderParts)
            case .folders: list(folders)
            case .challenges: list(challenges)
            case .participations: list(participations)
            case .follows: list(follows)
            case .likes: list(likes)
            case .blocks: list(blocks)
            case .dashboards: list(dashboards)
            case .widgets: list(widgets)
            case .preferences: record(preferences)
            case .progress: record(progress)
            case .referral: record(referral)
            case .profile: record(profile)
            case .runningTimer: runningTimer.map { clock in
                .object(["trackerUri": .string(clock.trackerUri), "startedAt": .string(clock.startedAt),
                         "category": clock.category.map(JSONValue.string), "note": clock.note.map(JSONValue.string)]
                    .compactMapValues(\.self))
            } ?? .null
            case .checkins: record(checkins)
            case .checkinRecords: list(checkinRecords)
            case .known: known.map { .array($0.map(JSONValue.string)) } ?? .null
            case .recount: recount.map { .array($0.map(JSONValue.string)) } ?? .null
            case .levelSaid: levelSaid.map(JSONValue.int) ?? .null
            }
        }
        return out
    }

    /// `json`. The file is written with `TrackerJSON.encode` instead, which
    /// takes a record nested as deep as a host may send it: `JSONEncoder` goes
    /// down one level a call, past the end of a secondary thread's stack.
    public func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }
}
