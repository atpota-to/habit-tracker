// The store's offline snapshot: what trackerStore.js `persist()` writes and
// `readCache` reads back (02 §3.6, 00 §3.3).
//
// The value came first, for 05's `ExportData` (unit 2w); its coding is unit
// 3i's: `init(json:did:)` is the reader, `json` the writer, and `Codable`
// goes through the two as one value. `painted` is what `initTrackers` paints
// from a snapshot. The file itself is `SnapshotCache`'s.

/// The slices `persist()` writes, under its own keys. Each is nil when the
/// snapshot does not have it; the store paints from a snapshot whose
/// `trackers` is there, an empty list included.
///
/// `known` names the singleton slices a load has confirmed, by slice name
/// (`preferences`, `progress`, `referral`, `profile`, `checkins`).
public struct StoreSnapshot: Sendable, Hashable {
    public var trackers: [RepoRecord]?
    /// Each tracker's entries, by the tracker's URI.
    public var entriesByTracker: [String: [RepoRecord]]?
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
    public var known: [String]?

    public init(trackers: [RepoRecord]? = nil, entriesByTracker: [String: [RepoRecord]]? = nil, folders: [RepoRecord]? = nil,
                challenges: [RepoRecord]? = nil, participations: [RepoRecord]? = nil, follows: [RepoRecord]? = nil,
                likes: [RepoRecord]? = nil, blocks: [RepoRecord]? = nil, dashboards: [RepoRecord]? = nil,
                widgets: [RepoRecord]? = nil, preferences: RepoRecord? = nil, progress: RepoRecord? = nil,
                referral: RepoRecord? = nil, profile: RepoRecord? = nil, runningTimer: RunningClock? = nil,
                checkins: RepoRecord? = nil, checkinRecords: [RepoRecord]? = nil, known: [String]? = nil) {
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
        self.preferences = preferences
        self.progress = progress
        self.referral = referral
        self.profile = profile
        self.runningTimer = runningTimer
        self.checkins = checkins
        self.checkinRecords = checkinRecords
        self.known = known
    }
}

// MARK: - Reading and writing

public extension StoreSnapshot {
    /// trackerStore.js `readCache`'s answer as `initTrackers` reads it: a
    /// snapshot of this app, or one the JS `persist()` wrote (records with no
    /// `collection`, and optimistic entries with no `uri`).
    ///
    /// It reads loosely, keeping what a Swift value can hold of what the JS
    /// would paint, since only the store writes the file:
    /// - A value that is not an object has no slices, as `cached.trackers`
    ///   of one is undefined.
    /// - `trackers` is there whenever the JS's is truthy (`cached &&
    ///   cached.trackers`), so a snapshot paints exactly when the JS's does;
    ///   one that is truthy but no list is an empty list.
    /// - Every other slice is nil unless it is a list (an object for
    ///   `entriesByTracker`, with a list under each key it keeps), and a
    ///   singleton or the clock unless it is an object.
    /// - A row is read through `RepoRecord.init(persisted:defaultCollection:did:)`
    ///   with its slice's collection; a row that is no object, or no record
    ///   (neither an rkey nor a URI to take one from; no URI and no `did`),
    ///   is left out. A tracker has no one collection: a row that names none
    ///   (no `substrate` or `kind`, no `$type`, no URI) is left out too.
    /// - An entry with no `uri` and no `space` (a JS optimistic entry) is in
    ///   the space of the tracker it is listed under, as an entry follows its
    ///   tracker (`inferSpace`), so its URI is built in that space.
    /// - The clock needs `trackerUri` and `startedAt` as text; a `category`
    ///   or `note` that is not text is none.
    /// - `known` keeps the names of the five slices, each once, in its
    ///   order: the JS's `new Set(cached.known.filter((k) =>
    ///   SINGLETON_LOADERS[k]))`. The JS filter also lets through the names
    ///   `Object.prototype` has (`toString`) and a list holding a slice name;
    ///   neither is a slice, so neither is kept.
    ///
    /// `did` builds the URI a cached row lacks (00 §3.3).
    init(json: JSONValue, did: String?) {
        self.init()
        guard let top = json.objectValue else { return }
        if jsTruthy(top["trackers"]) {
            trackers = Self.rows(top["trackers"], collection: nil, did: did) ?? []
        }
        if let lists = top["entriesByTracker"]?.objectValue {
            var byTracker: [String: [RepoRecord]] = [:]
            for (trackerUri, list) in lists {
                let space = SpaceURI.spaceOf(trackerUri)
                guard let entries = Self.rows(list, collection: TrackerCollection.entry.nsid, did: did, space: space) else { continue }
                byTracker[trackerUri] = entries
            }
            entriesByTracker = byTracker
        }
        folders = Self.rows(top, .folders, did: did)
        challenges = Self.rows(top, .challenges, did: did)
        participations = Self.rows(top, .participations, did: did)
        follows = Self.rows(top, .follows, did: did)
        likes = Self.rows(top, .likes, did: did)
        blocks = Self.rows(top, .blocks, did: did)
        dashboards = Self.rows(top, .dashboards, did: did)
        widgets = Self.rows(top, .widgets, did: did)
        checkinRecords = Self.rows(top, .checkinRecords, did: did)
        preferences = Self.singleton(top, .preferences, did: did)
        progress = Self.singleton(top, .progress, did: did)
        referral = Self.singleton(top, .referral, did: did)
        profile = Self.singleton(top, .profile, did: did)
        checkins = Self.singleton(top, .checkins, did: did)
        runningTimer = top["runningTimer"]?.objectValue.flatMap(Self.clock)
        known = top["known"]?.arrayValue.map { names in Self.confirmed(names.compactMap(\.stringValue)) }
    }

    /// The object `persist()` writes: all 18 of its keys, a slice that is
    /// nil as `null` (as the JS writes a singleton it does not hold). Each
    /// record is `RepoRecord.persisted` (so it also says its `collection`,
    /// and its `cid` and `space` only when it has them), and the clock is
    /// `RunningClock.json`, with all four keys.
    ///
    /// `init(json:did:)` reads it back as this snapshot, `known` aside,
    /// which it reads as the slice names it holds.
    var json: JSONObject {
        func list(_ rows: [RepoRecord]?) -> JSONValue {
            rows.map { .array($0.map { .object($0.persisted) }) } ?? .null
        }
        func one(_ row: RepoRecord?) -> JSONValue {
            row.map { .object($0.persisted) } ?? .null
        }
        return [
            "trackers": list(trackers),
            "entriesByTracker": entriesByTracker.map { .object($0.mapValues(list)) } ?? .null,
            "folders": list(folders),
            "challenges": list(challenges),
            "participations": list(participations),
            "follows": list(follows),
            "likes": list(likes),
            "blocks": list(blocks),
            "dashboards": list(dashboards),
            "widgets": list(widgets),
            "preferences": one(preferences),
            "progress": one(progress),
            "referral": one(referral),
            "profile": one(profile),
            "runningTimer": runningTimer.map { .object($0.json) } ?? .null,
            "checkins": one(checkins),
            "checkinRecords": list(checkinRecords),
            "known": known.map { .array($0.map(JSONValue.string)) } ?? .null,
        ]
    }

    /// `cached && cached.trackers`: whether `initTrackers` paints from this
    /// snapshot (`status: 'ready'`) rather than starting empty and
    /// `loading`. An empty list paints.
    var paints: Bool {
        trackers != nil
    }

    /// The slices a load confirmed, which `initTrackers` restores as
    /// `known`: the names of `known` that are slices.
    var knownSlices: Set<SingletonSlice> {
        Set((known ?? []).compactMap(SingletonSlice.init(rawValue:)))
    }

    /// What `initTrackers` paints from this snapshot, or nil when it does
    /// not paint: every list there (one the snapshot lacks is empty, an
    /// absent `entriesByTracker` has no keys), the singletons and the clock
    /// as they are, and `known` as the confirmed slices' names, each once.
    ///
    /// `timerConflicts` is not stored: the store works it out again from
    /// the entries (`Analytics.findSessionConflicts`). `loadedAt`,
    /// `settledAt` and `error` start empty, whatever the snapshot holds.
    var painted: StoreSnapshot? {
        guard let trackers else { return nil }
        return StoreSnapshot(
            trackers: trackers, entriesByTracker: entriesByTracker ?? [:], folders: folders ?? [], challenges: challenges ?? [],
            participations: participations ?? [], follows: follows ?? [], likes: likes ?? [], blocks: blocks ?? [],
            dashboards: dashboards ?? [], widgets: widgets ?? [], preferences: preferences, progress: progress, referral: referral,
            profile: profile, runningTimer: runningTimer, checkins: checkins, checkinRecords: checkinRecords ?? [],
            known: Self.confirmed(known ?? []))
    }
}

/// One value through either coder: `init(json:did:)` and `json`. The DID
/// for rows with no URI is `decoder.userInfo[.trackerDid]`; no default
/// collection is handed in, since each slice knows its own (00 §3.3).
extension StoreSnapshot: Codable {
    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(JSONValue.self)
        self.init(json: value, did: decoder.userInfo[.trackerDid] as? String)
    }

    public func encode(to encoder: any Encoder) throws {
        // As one value, so that no key strategy of the encoder touches a key.
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }
}

// MARK: - The reader's parts

private extension StoreSnapshot {
    /// A list slice's rows, or nil when the value under its key is no list.
    static func rows(_ top: JSONObject, _ slice: ListSlice, did: String?) -> [RepoRecord]? {
        rows(top[slice.rawValue], collection: slice.collection.nsid, did: did)
    }

    /// The records of a list, each read with `collection` as the one it is
    /// of when it says none; nil when the value is no list. With no
    /// `collection` (trackers), a row that says none is left out. `space`
    /// is the space a row with no URI and no space of its own is in.
    static func rows(_ value: JSONValue?, collection: String?, did: String?, space: String? = nil) -> [RepoRecord]? {
        guard let list = value?.arrayValue else { return nil }
        return list.compactMap { row in
            guard var envelope = row.objectValue else { return nil }
            if let space, text(envelope["uri"]) == nil, text(envelope["space"]) == nil {
                envelope["space"] = .string(space)
            }
            // "" is a collection no record names (the reader takes "" as
            // none), so a tracker that names none comes out with it.
            guard let record = try? RepoRecord(persisted: envelope, defaultCollection: collection ?? "", did: did),
                  !record.collection.isEmpty
            else { return nil }
            return record
        }
    }

    /// A singleton slice: the record, when the value is an object that
    /// holds one.
    static func singleton(_ top: JSONObject, _ slice: SingletonSlice, did: String?) -> RepoRecord? {
        guard let envelope = top[slice.rawValue]?.objectValue else { return nil }
        return try? RepoRecord(persisted: envelope, defaultCollection: slice.collection.nsid, did: did)
    }

    /// The running clock, as the store holds one.
    static func clock(_ object: JSONObject) -> RunningClock? {
        guard let trackerUri = object["trackerUri"]?.stringValue, let startedAt = object["startedAt"]?.stringValue else { return nil }
        return RunningClock(trackerUri: trackerUri, startedAt: startedAt, category: object["category"]?.stringValue,
                            note: object["note"]?.stringValue)
    }

    /// The names that are singleton slices, each once, in their order: the
    /// JS's `new Set(names.filter(...))` as `[...known]` writes it back.
    static func confirmed(_ names: [String]) -> [String] {
        var seen: Set<SingletonSlice> = []
        return names.filter { name in
            guard let slice = SingletonSlice(rawValue: name) else { return false }
            return seen.insert(slice).inserted
        }
    }

    /// JS `x || undefined` for text, as `RepoRecord`'s reader takes a key:
    /// nil for a missing key, a value that is not text, and `""`.
    static func text(_ value: JSONValue?) -> String? {
        guard let text = value?.stringValue, !text.isEmpty else { return nil }
        return text
    }
}
