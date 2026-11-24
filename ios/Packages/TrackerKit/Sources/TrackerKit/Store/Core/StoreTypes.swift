// The store's small value types (02 §3.2, 00 §3.16, §4.1).
//
// `LoadStatus`, `RunningClock` and `CounterOp` came first, for Phase 2's
// utils (unit 2w). The rest are unit 3i's: `SingletonSlice`,
// `PendingReferrer`, the result structs with `OkResult` and its
// `StoreRefusal`, `ReferralReason`, `SpaceBundle` and `ProjectPercent`.
// `MilestoneStatus` holds 04's `GoalStatus` and comes with the project
// actions (unit 3n, K3.5). The slice maps are in `StoreCollections.swift`.

/// trackerStore.js `state.status`: where the store's first load stands.
///
/// `idle` before an account is bound, `loading` with nothing to paint yet,
/// `ready` once a snapshot or a load has painted, `error` when the first
/// load failed with nothing painted.
public enum LoadStatus: String, Codable, Sendable {
    case idle, loading, ready, error
}

/// trackerStore.js `state.runningTimer`: the one running clock, as the
/// store and its snapshot hold it. The keys are the JS's.
///
/// `trackerUri` is the time tracker's URI (the timer record calls it
/// `tracker`, `TimerValue`). `startedAt` is the ISO instant the clock
/// started, kept as written: two stops of one clock are matched by it.
///
/// The JS holds `null` for no category and no note; here that is nil. A
/// clock is written with all four keys, a nil as `null`, because every
/// clock the store makes has them (`category ?? null`, `note ?? null`) and
/// the snapshot and the account's export write the clock as it is held:
/// through `Codable`, or as `json` where a document is built by hand. A
/// clock with either key missing is still read.
public struct RunningClock: Codable, Sendable, Hashable {
    public var trackerUri: String
    public var startedAt: String
    public var category: String?
    public var note: String?

    public init(trackerUri: String, startedAt: String, category: String? = nil, note: String? = nil) {
        self.trackerUri = trackerUri
        self.startedAt = startedAt
        self.category = category
        self.note = note
    }

    /// The clock as the JS holds it, for a document that is built as JSON
    /// and not through `Codable` (the snapshot, the account's export): all
    /// four keys, a nil as `null`. `encode(to:)` writes the same object.
    public var json: JSONObject {
        [
            "trackerUri": .string(trackerUri), "startedAt": .string(startedAt),
            "category": category.map(JSONValue.string) ?? .null, "note": note.map(JSONValue.string) ?? .null,
        ]
    }

    // The synthesized form would leave a nil's key out.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(trackerUri, forKey: .trackerUri)
        try container.encode(startedAt, forKey: .startedAt)
        try container.encode(category, forKey: .category)
        try container.encode(note, forKey: .note)
    }
}

/// `logNumber`'s `opts.op`: whether a logged value replaces the day's
/// datapoint (`set`, the default) or is added to it (`add`).
public enum CounterOp: String, Sendable {
    case set, add
}

// MARK: - Singletons

/// The five merge-written singletons the store holds (`SINGLETON_SLICE`'s
/// values), each at the record key `self`. The raw value is the slice's
/// name, as the snapshot's `known` lists it.
///
/// The running clock's record (`timer/self`) is a singleton of the repo
/// but no slice: the store holds it as `runningTimer`.
public enum SingletonSlice: String, Codable, Sendable, CaseIterable {
    case preferences, progress, referral, profile, checkins
}

/// trackerStore.js `state.pendingReferrer`: the account a `?ref=` link
/// named, waiting for the person to say whether it invited them. `ref` is
/// the code as the link had it.
public struct PendingReferrer: Codable, Sendable, Hashable {
    public var did: String
    public var ref: String

    public init(did: String, ref: String) {
        self.did = did
        self.ref = ref
    }
}

// MARK: - Results

/// What most store actions answer: `{ ok }`, `{ ok, rkey }` for a write
/// that made a record, and, where the JS only says why in a toast, the
/// reason as data (`refusal`), so an App Intent can say the same words
/// (02 §3.4).
///
/// `ok: false` with no refusal is a refusal the JS says nothing about (no
/// account, a tracker of another substrate, an id that is not there).
public struct OkResult: Sendable, Hashable {
    public var ok: Bool
    public var rkey: String?
    public var refusal: StoreRefusal?

    public init(ok: Bool, rkey: String? = nil, refusal: StoreRefusal? = nil) {
        self.ok = ok
        self.rkey = rkey
        self.refusal = refusal
    }
}

/// `stepCounter`'s answer: `{ ok, value }`, the day's value after the tap
/// (scaled, never below 0), or `{ ok: false }`.
public struct CounterResult: Sendable, Hashable {
    public var ok: Bool
    public var value: Int?

    public init(ok: Bool, value: Int? = nil) {
        self.ok = ok
        self.value = value
    }
}

/// `syncConnectedTracker`'s answer and its kin: `{ ok, capped, changed }`.
/// `capped` says the source collection was read only up to the page cap;
/// `changed` counts the entry writes the sync queued. Both are nil where
/// the JS answers `{ ok }` alone.
public struct ConnectionSyncResult: Sendable, Hashable {
    public var ok: Bool
    public var capped: Bool?
    public var changed: Int?

    public init(ok: Bool, capped: Bool? = nil, changed: Int? = nil) {
        self.ok = ok
        self.capped = capped
        self.changed = changed
    }
}

/// Why `recordReferral` or `acceptReferral` wrote nothing: the JS
/// `reason` strings.
///
/// `noPending` is the JS `'none'` (nothing pending to accept). A case named
/// `none` would compare as nil inside a `ReferralReason?` (00 §6.4
/// pitfall 2).
public enum ReferralReason: String, Sendable {
    /// The account already names who invited it.
    case attributed
    /// The link was the person's own.
    case `self`
    /// The referral record could not be read, so a write might replace one.
    case unconfirmed
    /// No account is signed in, or no referrer was given.
    case signedOut
    /// There is no pending referrer to accept.
    case noPending = "none"
}

/// `recordReferral` / `acceptReferral`: `{ ok }`, or `{ ok: false, reason }`.
public struct ReferralResult: Sendable, Hashable {
    public var ok: Bool
    public var reason: ReferralReason?

    public init(ok: Bool, reason: ReferralReason? = nil) {
        self.ok = ok
        self.reason = reason
    }
}

/// `importBskyProfile`: `{ ok: false, empty: true }` when there is no
/// Bluesky profile to copy, else `{ ok, refused }` from the save
/// (`refused` when the save said no).
public struct ProfileImportResult: Sendable, Hashable {
    public var ok: Bool
    public var empty: Bool
    public var refused: Bool

    public init(ok: Bool, empty: Bool = false, refused: Bool = false) {
        self.ok = ok
        self.empty = empty
        self.refused = refused
    }
}

/// `likeSubject`: `{ ok }`, or `{ ok: false, reason: 'space' }` for a
/// subject in a private space, where likes are not offered.
public struct LikeResult: Sendable, Hashable {
    public var ok: Bool
    public var reason: String?

    public init(ok: Bool, reason: String? = nil) {
        self.ok = ok
        self.reason = reason
    }
}

/// `projectPercent`: how much of a project is done, by milestone weight
/// (a weight that is not above 0 counts as 1). A linked milestone whose
/// goal cannot be judged yet is indeterminate: it counts in `total` and not
/// in `done`, and `indeterminate` says one did. No milestones is all zeros.
public struct ProjectPercent: Sendable, Hashable {
    /// `done / total`, 0 to 1; 0 when `total` is 0.
    public var percent: Double
    public var indeterminate: Bool
    public var done: Double
    public var total: Double

    public init(percent: Double, indeterminate: Bool, done: Double, total: Double) {
        self.percent = percent
        self.indeterminate = indeterminate
        self.done = done
        self.total = total
    }
}

// MARK: - Refusals

/// Why the store refused an action, where the JS says so in a toast
/// (02 §2.21). `message` is that toast's text, code unit for code unit.
public enum StoreRefusal: Sendable, Hashable {
    /// The tracker is archived.
    case archived
    /// The tracker logs itself from another app.
    case connected
    /// The value is outside the tracker's bounds: `checkGuardrail`'s
    /// message, as it says it.
    case guardrail(String)
    /// A milestone linked to a tracker completes from that tracker.
    case linkedMilestone
    /// A clock kept on this device whose tracker is gone.
    case clockOrphaned
    /// A clock kept on this device whose tracker has not loaded.
    case clockNotLoaded
    /// A clock whose tracker is archived.
    case clockArchived
    /// The write would put a private space's URI in a public record.
    case leak(LeakRefusal)
    /// A singleton the write merges into has not loaded.
    case notLoaded(NotLoadedRefusal)
    /// A check-in cannot ask about a tracker in a private space.
    case checkinSpaceTracker
    /// There are already as many check-ins as there may be.
    case checkinCap
    /// A space action failed: the space store's words, or the server's
    /// message where it gave one.
    case space(String)

    /// The toast's text.
    public var message: String {
        switch self {
        case .archived: "This tracker is archived. Unarchive it to log."
        case .connected: "It logs itself from another app, so there’s nothing to log by hand."
        case .guardrail(let message): message
        case .linkedMilestone: "This milestone completes automatically from its linked tracker."
        case .clockOrphaned: "This clock’s tracker is gone, so its session wasn’t saved."
        case .clockNotLoaded: "This clock’s tracker hasn’t loaded yet. Try again in a moment."
        // No full stop, as in the JS.
        case .clockArchived: "Unarchive this tracker to save the running session"
        case .leak(let refusal): refusal.message
        case .notLoaded(let refusal): refusal.message
        case .checkinSpaceTracker: "Trackers in a private space can’t be in a check-in."
        case .checkinCap: "You can have up to \(StoreConstants.maxCheckins) check-ins."
        case .space(let message): message
        }
    }
}

/// trackerStore.js `LEAK_REFUSED`: a write the leak rule refused, by what
/// it would have tied to a record in a private space. The raw values are
/// the JS keys.
public enum LeakRefusal: String, Sendable, Hashable, CaseIterable {
    case folder, widget, milestone, challenge, like, comment

    /// `LEAK_REFUSED[self]`.
    public var message: String {
        switch self {
        case .folder: "A tracker in a private space can only be in a folder in the same space."
        case .widget: "Trackers in a private space can’t be added to a dashboard yet."
        case .milestone: "A project can only link to a private tracker kept in the same space."
        case .challenge: "Only a tracker kept in the same place as the challenge can join it."
        case .like: "Likes aren’t available in a private space yet."
        case .comment: "Replies aren’t available in a private space yet."
        }
    }
}

/// trackerStore.js `NOT_LOADED`: the singletons whose writers say so when
/// the record has not loaded. The raw values are the JS keys, which are the
/// slices' names; `progress` and `referral` have no words and are no cases.
public enum NotLoadedRefusal: String, Sendable, Hashable, CaseIterable {
    case preferences, profile, checkins

    /// `NOT_LOADED[slice]`: nil for a slice that has no words.
    public init?(slice: SingletonSlice) {
        self.init(rawValue: slice.rawValue)
    }

    /// `NOT_LOADED[self]`.
    public var message: String {
        switch self {
        case .preferences: "Your settings haven’t loaded yet. Try again in a moment."
        case .profile: "Your profile hasn’t loaded yet. Try again in a moment."
        case .checkins: "Your check-ins haven’t loaded yet. Try again in a moment."
        }
    }
}

// MARK: - Spaces

/// spaceService.js#loadSpaceBundle: what one private space holds of the
/// signed-in account's own records, read in one go (00 §3.7).
///
/// `failed` lists the collections whose read failed, each once, in the
/// order they were read; the store keeps what it had for those (02 §2.10).
public struct SpaceBundle: Sendable, Hashable {
    /// The bare space URI.
    public var space: String
    public var trackers: [RepoRecord]
    /// Each tracker's entries, by the tracker's URI.
    public var entriesByTracker: [String: [RepoRecord]]
    public var folders: [RepoRecord]
    public var challenges: [RepoRecord]
    public var participations: [RepoRecord]
    public var failed: [String]

    public init(space: String, trackers: [RepoRecord] = [], entriesByTracker: [String: [RepoRecord]] = [:],
                folders: [RepoRecord] = [], challenges: [RepoRecord] = [], participations: [RepoRecord] = [],
                failed: [String] = []) {
        self.space = space
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.folders = folders
        self.challenges = challenges
        self.participations = participations
        self.failed = failed
    }
}
