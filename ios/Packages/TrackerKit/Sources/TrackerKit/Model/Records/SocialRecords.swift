// The social and organising records (01 §2.5, §4.7): folder, challenge and
// its template, challenge participant, comment, follow, like and block.

// MARK: - Folder

/// `to.atpota.tracker.folder`: an ordered group of trackers and challenges
/// of the owner's own repo, by AT-URI in `members`.
///
/// A group space also keeps its name in one: a descriptor folder written
/// into the space, with no members (spaceService.js#writeSpaceDescriptor).
public struct FolderValue: LexiconRecord {
    public static let collection = TrackerCollection.folder

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The name, or `""` for a record without one.
    public var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
    /// The record's `description`.
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    /// The members' URIs, in display order.
    public var members: [String]? { get { read("members") } set { write("members", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var archivedAt: String? { get { read("archivedAt") } set { write("archivedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }

    /// `visibility`, or the lexicon's default: off the profile.
    public var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }

    /// JS `!!value.archivedAt`.
    public var isArchived: Bool { jsTruthy(raw["archivedAt"]) }
}

// MARK: - Challenge

/// `to.atpota.tracker.challenge`: a goal a group of people work toward,
/// each with a tracker of their own.
///
/// `substrate` is the kind of tracker it counts. The lexicon lists five:
/// no new challenge is a game's (`CHALLENGE_SUBSTRATES`), so read one
/// leniently and never write `game` there (01 §2.11). `goal` is what the
/// standings rank by, and a challenge without one only tracks together.
/// `template` is what a joiner's new tracker is cloned from. `allowlist`
/// is the DIDs invited, and advisory. `startDate` and `endDate` are
/// datetime strings.
public struct ChallengeValue: LexiconRecord {
    public static let collection = TrackerCollection.challenge

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The name, or `""` for a record without one.
    public var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
    /// The record's `description`.
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var substrate: Substrate? { get { read("substrate") } set { write("substrate", newValue) } }
    public var goal: Goal? { get { read("goal") } set { write("goal", newValue) } }
    public var template: ChallengeTemplate? { get { read("template") } set { write("template", newValue) } }
    public var startDate: String? { get { read("startDate") } set { write("startDate", newValue) } }
    public var endDate: String? { get { read("endDate") } set { write("endDate", newValue) } }
    public var allowlist: [String]? { get { read("allowlist") } set { write("allowlist", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }

    /// `visibility`, or the lexicon's default, which for a challenge is
    /// public.
    public var effectiveVisibility: TrackerVisibility { visibility ?? .public }
}

/// A challenge's `template` (`#template`): the part of a tracker's record
/// that says what it measures, for a joiner's tracker to be cloned from.
///
/// `inputMethod` is any substrate's; the lexicon's list has no `scorecard`.
/// `icon` is in no lexicon: the web writes it when the template is lifted
/// off a tracker, and a clone takes it when the challenge has no icon of
/// its own (01 §2.10). The lists hold more here than on a tracker (64
/// fields, 32 rollups, 200 milestones).
public struct ChallengeTemplate: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var inputMethod: InputMethod? { get { read("inputMethod") } set { write("inputMethod", newValue) } }
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    public var rating: RatingDef? { get { read("rating") } set { write("rating", newValue) } }
    public var vocabulary: [String]? { get { read("vocabulary") } set { write("vocabulary", newValue) } }
    public var categories: [String]? { get { read("categories") } set { write("categories", newValue) } }
    public var fields: [FieldDef]? { get { read("fields") } set { write("fields", newValue) } }
    public var rollups: [RollupDef]? { get { read("rollups") } set { write("rollups", newValue) } }
    public var milestones: [Milestone]? { get { read("milestones") } set { write("milestones", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }

    /// The number of decimal places, 0...6, as `TrackerValue.effectiveScale`.
    public var effectiveScale: Int { Scale.clamp(raw["scale"]) }

    /// `TEMPLATE_KEYS` (utils/challenge.js): the keys copied between a
    /// tracker and a template, in the JS's order. `icon` is not one of
    /// them; `buildTemplate` adds it beside them.
    public static let templateKeys = ["inputMethod", "unit", "scale", "rating", "vocabulary", "categories", "fields", "rollups", "milestones"]
}

/// `to.atpota.tracker.challengeParticipant`: one account's joining of a
/// challenge, with the tracker of theirs that counts for it. `trackerKind`
/// is a copy of that tracker's substrate (five of the six, as
/// `ChallengeValue.substrate`), and `displayName` a copy of the joiner's
/// name. The record key is made from the joiner and the challenge
/// (`participantRkey`), so joining again writes over the same record.
public struct ChallengeParticipantValue: LexiconRecord {
    public static let collection = TrackerCollection.challengeParticipant

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The challenge's URI.
    public var challenge: String? { get { read("challenge") } set { write("challenge", newValue) } }
    /// The joiner's own tracker's URI.
    public var tracker: String? { get { read("tracker") } set { write("tracker", newValue) } }
    public var trackerKind: Substrate? { get { read("trackerKind") } set { write("trackerKind", newValue) } }
    public var joinedVia: JoinedVia? { get { read("joinedVia") } set { write("joinedVia", newValue) } }
    public var displayName: String? { get { read("displayName") } set { write("displayName", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

// MARK: - Comment, follow, like, block

/// `to.atpota.tracker.comment`: a note on a challenge or a tracker, or a
/// reply to an entry. `subject` is the URI commented on, and `subjectDid`
/// and `subjectCollection` are copies of its author and collection.
public struct CommentValue: LexiconRecord {
    public static let collection = TrackerCollection.comment

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var subjectDid: String? { get { read("subjectDid") } set { write("subjectDid", newValue) } }
    public var subjectCollection: String? { get { read("subjectCollection") } set { write("subjectCollection", newValue) } }
    /// The text, or `""` for a record without one.
    public var text: String { get { read("text") ?? "" } set { write("text", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }

    /// `visibility`, or the lexicon's default, which for a comment is
    /// public. A comment in a space is written `unlisted`.
    public var effectiveVisibility: TrackerVisibility { visibility ?? .public }
}

/// `to.atpota.tracker.follow`: this app's own follow. `subject` is the DID
/// followed. The record key is made from the two accounts (`followRkey`),
/// one record per subject.
public struct FollowValue: LexiconRecord {
    public static let collection = TrackerCollection.follow

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

/// `to.atpota.tracker.like`. `subject` is the URI liked, and `subjectDid`
/// and `subjectCollection` are copies of its author and collection. One
/// record per subject (`likeRkey`).
public struct LikeValue: LexiconRecord {
    public static let collection = TrackerCollection.like

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var subjectDid: String? { get { read("subjectDid") } set { write("subjectDid", newValue) } }
    public var subjectCollection: String? { get { read("subjectCollection") } set { write("subjectCollection", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}

/// `to.atpota.tracker.block`: a block within this app. `subject` is the
/// DID blocked. One record per subject (`blockRkey`). The record is public,
/// like every record of the repo.
public struct BlockValue: LexiconRecord {
    public static let collection = TrackerCollection.block

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var subject: String? { get { read("subject") } set { write("subject", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
}
