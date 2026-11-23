// The store's offline snapshot: what trackerStore.js `persist()` writes
// (02 §3.6).
//
// For now this file holds only the value type, which 05's `ExportData`
// takes (unit 2w). K3.3 adds its `Codable` pair, which reads each slice
// through `RepoRecord.init(persisted:defaultCollection:did:)` (00 §3.3).
// `SnapshotCache` is K3.3's too, in its own file.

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
