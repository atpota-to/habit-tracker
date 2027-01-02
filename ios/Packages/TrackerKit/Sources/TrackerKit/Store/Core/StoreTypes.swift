// The store's plain value types (docs/ios/port/02-store.md §1.2, §2.21, §3.2;
// 00-conventions.md §3.7, §3.16; `src/state/trackerStore.js`): what its state
// holds beside the records, what its actions answer, and why it refuses one.
// No store state and no behaviour beyond the refusals' words.
//
// Declared elsewhere, never here: `RecordPatch` (Model/Lens), `SessionConflict`
// (Util/Analytics), `ToastKind` (Store/ToastCenter), `HapticIntent`
// (Util/Platform), `PartsState` and `PartsHold` (Util/Privacy), the outbox's
// `PartVersion` family (Store/Pure/PartVersions).

import Foundation

// MARK: - State

/// `state.status`.
public enum LoadStatus: String, Codable, Sendable { case idle, loading, ready, error }

/// The singletons the store keeps as records, by their state key: what
/// `known` names (§2.7). The running clock is not one of them.
public enum SingletonSlice: String, Codable, Sendable, CaseIterable {
    case preferences, progress, referral, profile, checkins
}

/// `state.runningTimer`: the one running clock, in memory, in the snapshot
/// and (public trackers only) in the `…timer/self` record.
public struct RunningClock: Codable, Sendable, Hashable {
    public var trackerUri: String
    /// ISO 8601, as stored.
    public var startedAt: String
    public var category: String?
    public var note: String?

    public init(trackerUri: String, startedAt: String, category: String? = nil, note: String? = nil) {
        self.trackerUri = trackerUri
        self.startedAt = startedAt
        self.category = category
        self.note = note
    }
}

/// `state.pendingReferrer`: who shared the link this account came by, until
/// it is accepted or declined.
public struct PendingReferrer: Codable, Sendable, Hashable {
    public var did: String
    /// The `?ref=` as given (a handle or a DID).
    public var ref: String

    public init(did: String, ref: String) {
        self.did = did
        self.ref = ref
    }
}

// MARK: - Refusals

/// Why the store refused an action (C-74), with the exact words the web's
/// toast says (§2.21). The app shows the toast; an intent speaks the message.
public enum StoreRefusal: Sendable, Hashable {
    case archived
    /// Past the free limit, which it carries (D-43).
    case readOnly(Int)
    case trackersFull(LimitsRoom)
    case boardReadOnly(Int), boardsFull(Int)
    /// A tracker that pulls its own data takes no manual log.
    case connected
    /// So does one Apple Health fills in on some device: its name (C-8).
    case logsItself(String)
    /// `checkGuardrail(...).message`.
    case guardrail(String)
    case linkedMilestone
    case clockOrphaned, clockNotLoaded, clockArchived
    case leak(LeakRefusal)
    case notLoaded(NotLoadedRefusal)
    case checkinSpaceTracker
    case checkinCap
    /// A space action's own words (§2.21's spaceStore row).
    case space(String)
    /// The private-part backstops (P8.3): a public record that would have
    /// carried a private value, or a part bound outside the personal space.
    case privateLeak
    /// A private value that couldn't be kept: `unsavedPrivateWords`.
    case unsavedPrivate(String)

    public var message: String {
        switch self {
        case .archived: "This tracker is archived. Unarchive it to log."
        case .readOnly(let limit): LimitsWords.readOnly(limit)
        case .trackersFull(let room): LimitsWords.trackersFull(room)
        case .boardReadOnly(let limit): LimitsWords.boardReadOnly(limit)
        case .boardsFull(let limit): LimitsWords.boardsFull(limit)
        case .connected: "It logs itself from another app, so there’s nothing to log by hand."
        case .logsItself(let name): HealthWords.logsItself(name)
        case .guardrail(let words), .space(let words), .unsavedPrivate(let words): words
        case .linkedMilestone: "This milestone completes automatically from its linked tracker."
        case .clockOrphaned: "This clock’s tracker is gone, so its session wasn’t saved."
        case .clockNotLoaded: "This clock’s tracker hasn’t loaded yet. Try again in a moment."
        case .clockArchived: "Unarchive this tracker to save the running session"
        case .leak(let what): what.message
        case .notLoaded(let slice): slice.message
        case .checkinSpaceTracker: "Trackers in a private space can’t be in a check-in."
        case .checkinCap: "You can have up to 32 check-ins."
        case .privateLeak: "A change that would have made private space data public wasn’t saved."
        }
    }
}

/// `LEAK_REFUSED`: a record that would have named a private space's record
/// from outside that space.
public enum LeakRefusal: String, Sendable, Hashable, CaseIterable {
    case folder, widget, milestone, challenge, like, comment

    public var message: String {
        switch self {
        case .folder: "A tracker in a group or circle can’t be in an area."
        case .widget: "Trackers in a private space can’t be added to a dashboard yet."
        case .milestone: "A project can only link to a private tracker kept in the same space."
        case .challenge: "Only a tracker kept in the same place as the challenge can join it."
        case .like: "Likes aren’t available in a private space yet."
        case .comment: "Replies aren’t available in a private space yet."
        }
    }
}

/// `NOT_LOADED`: a singleton written before the host's copy was seen. The
/// other two singletons refuse without a word.
public enum NotLoadedRefusal: String, Sendable, Hashable, CaseIterable {
    case preferences, profile, checkins

    public var message: String {
        switch self {
        case .preferences: "Your settings haven’t loaded yet. Try again in a moment."
        case .profile: "Your profile hasn’t loaded yet. Try again in a moment."
        case .checkins: "Your check-ins haven’t loaded yet. Try again in a moment."
        }
    }
}

// MARK: - Answers

/// `{ ok, rkey? }`: most actions. `refusal` is why it is not ok, when the
/// store refused it.
public struct OkResult: Sendable, Equatable {
    public var ok: Bool
    /// The entry written, for an action that writes one.
    public var rkey: String?
    public var refusal: StoreRefusal?
    /// The entries deleted, for a day cleared (`clearDay`).
    public var removed: [RepoRecord]

    public init(ok: Bool, rkey: String? = nil, refusal: StoreRefusal? = nil, removed: [RepoRecord] = []) {
        self.ok = ok
        self.rkey = rkey
        self.refusal = refusal
        self.removed = removed
    }
}

/// `stepCounter`'s `{ ok, value }`: the day's new stored value.
public struct CounterResult: Sendable, Equatable {
    public var ok: Bool
    public var value: Int?

    public init(ok: Bool, value: Int? = nil) {
        self.ok = ok
        self.value = value
    }
}

/// A connected tracker's sync or import: `capped` when the source held more
/// than was read, `changed` how many days were written or removed.
public struct ConnectionSyncResult: Sendable, Equatable {
    public var ok: Bool
    public var capped: Bool?
    public var changed: Int?

    public init(ok: Bool, capped: Bool? = nil, changed: Int? = nil) {
        self.ok = ok
        self.capped = capped
        self.changed = changed
    }
}

/// Why `acceptReferral` or `recordReferral` wrote nothing. The JS `'none'`
/// (nothing pending) is `noPending`: a case called `none` would read as nil
/// inside `ReferralReason?`.
public enum ReferralReason: String, Sendable {
    case attributed, `self`, unconfirmed, signedOut
    case noPending = "none"
}

public struct ReferralResult: Sendable, Equatable {
    public var ok: Bool
    public var reason: ReferralReason?

    public init(ok: Bool, reason: ReferralReason? = nil) {
        self.ok = ok
        self.reason = reason
    }
}

/// `importBskyProfile`: `empty` when there was nothing to copy, `refused`
/// when the profile hadn't loaded.
public struct ProfileImportResult: Sendable, Equatable {
    public var ok: Bool
    public var empty: Bool
    public var refused: Bool

    public init(ok: Bool, empty: Bool = false, refused: Bool = false) {
        self.ok = ok
        self.empty = empty
        self.refused = refused
    }
}

/// `likeSubject`: `reason` is `"space"` when the subject is in a space.
public struct LikeResult: Sendable, Equatable {
    public var ok: Bool
    public var reason: String?

    public init(ok: Bool, reason: String? = nil) {
        self.ok = ok
        self.reason = reason
    }
}

/// How `stepCounter` reads its amount.
public enum CounterOp: String, Sendable { case set, add }

// MARK: - Projects

/// A step of `projectMilestoneStatus`: a manual one's own `done`, or a linked
/// one's, worked out from its tracker's goal and never stored.
public struct MilestoneStatus: Sendable, Hashable {
    public var milestone: Milestone
    public var done: Bool
    public var linked: Bool
    /// A linked step's goal; nil for a manual one.
    public var goalStatus: GoalStatus?
    /// The linked tracker is missing, or has no goal.
    public var broken: Bool
    public var indeterminate: Bool
    /// Why the goal waits for its private parts (D-26); nil when it doesn't.
    public var held: PartsHold?

    public init(milestone: Milestone, done: Bool, linked: Bool, goalStatus: GoalStatus? = nil, broken: Bool = false,
                indeterminate: Bool = false, held: PartsHold? = nil) {
        self.milestone = milestone
        self.done = done
        self.linked = linked
        self.goalStatus = goalStatus
        self.broken = broken
        self.indeterminate = indeterminate
        self.held = held
    }
}

/// `projectPercent`: `percent` 0…1, `done` and `total` weighted.
public struct ProjectPercent: Sendable, Equatable {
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

// MARK: - Areas (P8.4)

/// `getAreaPartsState()`: whether an area's private part can be written now.
/// 08's `AreaPartGate` is worked out from it.
public struct AreaPartsState: Sendable, Hashable {
    /// Where a part goes; nil where it can't.
    public var partSpace: String?
    /// The parts were read whole this session.
    public var read: Bool
    /// The personal space can be read here, or may yet be.
    public var reachable: Bool
    /// The personal space's trackers were read whole.
    public var privateRead: Bool

    public init(partSpace: String?, read: Bool, reachable: Bool, privateRead: Bool) {
        self.partSpace = partSpace
        self.read = read
        self.reachable = reachable
        self.privateRead = privateRead
    }
}

/// `setAreaMembers`: `refused` are the personal-space trackers it couldn't
/// save, already said.
public struct AreaWriteResult: Sendable, Equatable {
    public var ok: Bool
    public var refused: [String]

    public init(ok: Bool, refused: [String] = []) {
        self.ok = ok
        self.refused = refused
    }
}

/// What deleting an area took away, and what `restoreArea` (Undo) puts back.
public struct AreaDeletion: Sendable, Hashable {
    public var folder: RepoRecord
    /// The part held when it was deleted.
    public var part: RepoRecord?

    public init(folder: RepoRecord, part: RepoRecord? = nil) {
        self.folder = folder
        self.part = part
    }
}

/// `seedArea`: the area, and the trackers it made for it.
public struct AreaSeedResult: Sendable, Equatable {
    public var folder: RepoRecord?
    public var created: [RepoRecord]

    public init(folder: RepoRecord?, created: [RepoRecord] = []) {
        self.folder = folder
        self.created = created
    }
}

// MARK: - Imports and routes (P8.6)

/// Where a workout's routes go now (`routeWriteState`; nil when its routes
/// are off): the public entry, the private part, or nowhere, for good or
/// until the spaces have answered.
public enum RouteWriteState: String, Sendable, Hashable, CaseIterable {
    case `public`, `private`, unavailable, loading
}

/// One workout handed to `importWorkouts`, from a file or from Apple Health.
public struct ImportWorkout: Sendable, Hashable {
    /// 09 `route.importRkey`; one that isn't a TID is skipped as `invalid`.
    public var rkey: String?
    public var startedAt: String?
    public var endedAt: String?
    /// The columns the tracker has on, each `{ key, value }`.
    public var fields: [JSONValue]
    /// 09 `route.storedRoute`: `{ polyline, trimmed? }`. Never points.
    public var route: JSONObject?
    /// true marks it imported history whatever its age (Apple Health, C-211);
    /// nil keeps the 48 h rule. A row already held keeps its own.
    public var backfill: Bool?

    public init(rkey: String?, startedAt: String?, endedAt: String?, fields: [JSONValue], route: JSONObject? = nil,
                backfill: Bool? = nil) {
        self.rkey = rkey
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.fields = fields
        self.route = route
        self.backfill = backfill
    }
}

/// Another tracker already holds the workout, or it can't be written.
public enum ImportSkipReason: String, Sendable, Hashable { case elsewhere, invalid }

public struct ImportSkip: Sendable, Hashable {
    public var rkey: String?
    public var reason: ImportSkipReason
    /// The tracker holding it, when `reason` is `elsewhere`.
    public var trackerUri: String?

    public init(rkey: String?, reason: ImportSkipReason, trackerUri: String? = nil) {
        self.rkey = rkey
        self.reason = reason
        self.trackerUri = trackerUri
    }
}

/// What became of an import's routes. The JS `'none'` (no route came, or
/// routes are off) is `notKept`, for `ReferralReason`'s reason.
public enum ImportRoutes: String, Sendable, Hashable {
    case kept
    case notKept = "none"
    case unavailable, loading
}

/// `importWorkouts`: the rkeys written, in batch order, and what was left out.
public struct ImportResult: Sendable, Equatable {
    public var ok: Bool
    public var written: [String]
    public var skipped: [ImportSkip]
    public var routes: ImportRoutes

    public init(ok: Bool, written: [String] = [], skipped: [ImportSkip] = [], routes: ImportRoutes = .notKept) {
        self.ok = ok
        self.written = written
        self.skipped = skipped
        self.routes = routes
    }
}

// MARK: - Spaces

/// `spaceService.loadSpaceBundle`: everything one space holds of this
/// account's, and the collections that couldn't be read (their NSIDs, in the
/// order read, each once).
public struct SpaceBundle: Sendable, Hashable {
    /// The space's bare URI.
    public var space: String
    public var trackers: [RepoRecord]
    public var entriesByTracker: [String: [RepoRecord]]
    public var folders: [RepoRecord]
    public var challenges: [RepoRecord]
    public var participations: [RepoRecord]
    /// The `…entryPart` records: the personal space only.
    public var parts: [RepoRecord]
    /// The `…folderPart` records: the personal space only.
    public var folderParts: [RepoRecord]
    public var failed: [String]

    public init(space: String, trackers: [RepoRecord] = [], entriesByTracker: [String: [RepoRecord]] = [:],
                folders: [RepoRecord] = [], challenges: [RepoRecord] = [], participations: [RepoRecord] = [],
                parts: [RepoRecord] = [], folderParts: [RepoRecord] = [], failed: [String] = []) {
        self.space = space
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.folders = folders
        self.challenges = challenges
        self.participations = participations
        self.parts = parts
        self.folderParts = folderParts
        self.failed = failed
    }
}
