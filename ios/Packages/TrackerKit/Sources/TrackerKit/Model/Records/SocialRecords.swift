// Folders (areas), challenges, participants, comments, follows, likes and
// blocks (docs/ios/port/01-model.md §2.5, §4.7), and the challenge's
// `#template` (+ the off-lexicon `icon`, §2.10).

import Foundation

/// `app.ethogram.folder` (an area in the UI, D-27). `members` holds
/// public URIs only (§3.4); an area's personal-space members are in its
/// `…folderPart`.
public struct FolderValue: LexiconRecord {
    public static let collection = TrackerCollection.folder
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var members: [String]? { get { read("members") } set { write("members", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var archivedAt: String? { get { read("archivedAt") } set { write("archivedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `app.ethogram.challenge`. `substrate`'s lexicon enum omits `game`
/// (§2.11 item 2): decoded leniently, never written there.
public struct ChallengeValue: LexiconRecord {
    public static let collection = TrackerCollection.challenge
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var substrate: Substrate? { get { read("substrate") } set { write("substrate", newValue) } }
    public var goal: Goal? { get { read("goal") } set { write("goal", newValue) } }
    /// The longest run, or how many count (web D-67): kept, not acted on yet.
    public var winBy: ChallengeWinBy? { get { read("winBy") } set { write("winBy", newValue) } }
    /// One target everyone reaches together (web D-81 §14): kept, not acted on yet.
    public var sharedTarget: Int? { get { read("sharedTarget") } set { write("sharedTarget", newValue) } }
    public var template: ChallengeTemplate? { get { read("template") } set { write("template", newValue) } }
    public var startDate: String? { get { read("startDate") } set { write("startDate", newValue) } }
    public var endDate: String? { get { read("endDate") } set { write("endDate", newValue) } }
    /// Advisory DIDs (invites).
    public var allowlist: [String]? { get { read("allowlist") } set { write("allowlist", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }

    /// A challenge without one is public.
    public var effectiveVisibility: TrackerVisibility { visibility ?? .public }
}

/// The challenge's `#template` (+ the off-lexicon `icon`): what a clone is
/// built from. Its `inputMethod` enum omits `scorecard` (§2.11 item 3).
public struct ChallengeTemplate: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var inputMethod: InputMethod? { get { read("inputMethod") } set { write("inputMethod", newValue) } }
    /// A workout's template only (never a game's mode).
    public var entryMode: FormEntryMode? { get { read("entryMode") } set { write("entryMode", newValue) } }
    public var sport: SportID? { get { read("sport") } set { write("sport", newValue) } }
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    public var dimension: MeasureDimension? { get { read("dimension") } set { write("dimension", newValue) } }
    public var rating: RatingDef? { get { read("rating") } set { write("rating", newValue) } }
    public var vocabulary: [String]? { get { read("vocabulary") } set { write("vocabulary", newValue) } }
    public var categories: [String]? { get { read("categories") } set { write("categories", newValue) } }
    public var fields: [FieldDef]? { get { read("fields") } set { write("fields", newValue) } }
    public var rollups: [RollupDef]? { get { read("rollups") } set { write("rollups", newValue) } }
    public var milestones: [Milestone]? { get { read("milestones") } set { write("milestones", newValue) } }
    /// What a joiner's new tracker counts from another app (web D-57). The app
    /// keeps it and doesn't act on it yet (00 §8, I-158).
    public var connection: ConnectionConfig? { get { read("connection") } set { write("connection", newValue) } }
    /// Off-lexicon (§2.10).
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }

    public var entryModeRaw: String? { read("entryMode") }
    public var sportRaw: String? { read("sport") }
    public var dimensionRaw: String? { read("dimension") }
    public var effectiveEntryMode: FormEntryMode { entryMode ?? .generic }

    /// challenge.js `TEMPLATE_KEYS` (ddecb23), in order. A workout's template
    /// also carries `entryMode` and `sport` right after `inputMethod` (06
    /// `challenge.pickTemplate`); `icon` is added, first, only by 06
    /// `challenge.buildTemplate` when the tracker has one.
    public static let templateKeys = ["inputMethod", "unit", "scale", "dimension", "rating", "vocabulary",
                                      "categories", "fields", "rollups", "milestones"]
}

/// `app.ethogram.challengeParticipant`: joining a challenge.
public struct ChallengeParticipantValue: LexiconRecord {
    public static let collection = TrackerCollection.challengeParticipant
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var challenge: String? { get { read("challenge") } set { write("challenge", newValue) } }
    public var tracker: String? { get { read("tracker") } set { write("tracker", newValue) } }
    public var trackerKind: Substrate? { get { read("trackerKind") } set { write("trackerKind", newValue) } }
    public var joinedVia: JoinedVia? { get { read("joinedVia") } set { write("joinedVia", newValue) } }
    public var displayName: String? { get { read("displayName") } set { write("displayName", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

/// `app.ethogram.comment`: a reply on an entry, or a note on a challenge.
public struct CommentValue: LexiconRecord {
    public static let collection = TrackerCollection.comment
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var subjectDid: String? { get { read("subjectDid") } set { write("subjectDid", newValue) } }
    public var subjectCollection: String? { get { read("subjectCollection") } set { write("subjectCollection", newValue) } }
    public var text: String { get { read("text") ?? "" } set { write("text", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }

    public var effectiveVisibility: TrackerVisibility { visibility ?? .public }
}

/// `app.ethogram.follow` (`subject` is a DID).
public struct FollowValue: LexiconRecord {
    public static let collection = TrackerCollection.follow
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

/// `app.ethogram.like` (`subject` is an AT-URI).
public struct LikeValue: LexiconRecord {
    public static let collection = TrackerCollection.like
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var subjectDid: String? { get { read("subjectDid") } set { write("subjectDid", newValue) } }
    public var subjectCollection: String? { get { read("subjectCollection") } set { write("subjectCollection", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

/// `app.ethogram.block` (`subject` is a DID).
public struct BlockValue: LexiconRecord {
    public static let collection = TrackerCollection.block
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}
