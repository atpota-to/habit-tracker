// A tracker record (01 §2.3, §4.7): one lens for the six tracker
// collections, `number`, `time`, `list`, `dataset`, `game` and `project`.
//
// One type and not six, because the web reads a tracker the same way
// whatever its substrate: the store keeps every tracker in one list, the
// utils read `tracker.value.x` without asking the substrate, and the web
// writes keys a substrate's own lexicon does not declare (`share` on a
// number, a list or a dataset, 01 §2.10). So every key of the six lexicons
// is here. Which keys each lexicon declares is `Kinds.allowedKeys`; a
// writer may look there, and no reader filters by it.
//
// The record does not say its substrate: that is the collection it was read
// from, and `RepoRecord.substrate` has it.

/// The value of a tracker record of any substrate.
///
/// `name` is the one key every lexicon requires besides `visibility` and
/// `createdAt`. The datetimes (`archivedAt`, `createdAt`, `updatedAt`,
/// `startDate`, `targetDate`) stay strings: they are sorted as text, and a
/// reformat would change bytes another client wrote.
public struct TrackerValue: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    // MARK: All six

    /// `$type`: the NSID of the tracker's collection. Writers set it through
    /// `stampType(_:)`.
    public var lexType: String? { get { read("$type") } set { write("$type", newValue) } }
    /// The name, or `""` for a record without one.
    public var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
    /// The record's `description`.
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    /// The question a check-in asks for this tracker. At most 120 code
    /// points, and removed when empty (the store's `cleanPrompt`).
    public var prompt: String? { get { read("prompt") } set { write("prompt", newValue) } }
    /// How an entry is put in. Number and list require it; time, dataset
    /// and game have one each (`effectiveInputMethod(_:)`); a project has
    /// none.
    public var inputMethod: InputMethod? { get { read("inputMethod") } set { write("inputMethod", newValue) } }
    /// A label id (`brick`, `slate`, ...), read through `TrackerLabel`.
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    /// An emoji. It is never drawn: with the name it only picks the glyph.
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    /// The goal. Not on a project, which has none. Removing a goal removes
    /// the key: an object with no `type` is an open tracker's leftover, not
    /// a goal (`Goal.isActive`).
    public var goal: Goal? { get { read("goal") } set { write("goal", newValue) } }
    public var source: TrackerSource? { get { read("source") } set { write("source", newValue) } }
    /// Posting to Bluesky. Declared by time, game and project, and written
    /// by the web on a tracker of any substrate.
    public var share: ShareConfig? { get { read("share") } set { write("share", newValue) } }
    /// Who may like and reply. A tracker without one is open to everyone
    /// (`effectiveEngagement`).
    public var engagement: Engagement? { get { read("engagement") } set { write("engagement", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var archivedAt: String? { get { read("archivedAt") } set { write("archivedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
    /// Number, time and game declare it. These only store an intent
    /// (`Reminder`).
    public var reminders: [Reminder]? { get { read("reminders") } set { write("reminders", newValue) } }

    // MARK: Number

    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    /// The decimal places of the tracker's scaled integers, when the record
    /// holds a whole number there. For arithmetic use `effectiveScale`.
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    /// The bounds and labels of a rating tracker.
    public var rating: RatingDef? { get { read("rating") } set { write("rating", newValue) } }
    public var presets: [Preset]? { get { read("presets") } set { write("presets", newValue) } }
    /// The record's `entry`: how the tracker is logged.
    public var entryConfig: EntryConfig? { get { read("entry") } set { write("entry", newValue) } }
    /// Number only (R7): the collection the tracker takes its days from.
    public var connection: ConnectionConfig? { get { read("connection") } set { write("connection", newValue) } }

    // MARK: Time

    /// The categories a session can be put in. A session names its own in
    /// the entry's `choice`.
    public var categories: [String]? { get { read("categories") } set { write("categories", newValue) } }

    // MARK: List

    /// The choices of a list in choice mode.
    public var vocabulary: [String]? { get { read("vocabulary") } set { write("vocabulary", newValue) } }

    // MARK: Dataset (and a game's rollups)

    /// A dataset's columns.
    public var fields: [FieldDef]? { get { read("fields") } set { write("fields", newValue) } }
    public var rollups: [RollupDef]? { get { read("rollups") } set { write("rollups", newValue) } }

    // MARK: Game

    public var format: GameFormat? { get { read("format") } set { write("format", newValue) } }
    public var entryMode: GameEntryMode? { get { read("entryMode") } set { write("entryMode", newValue) } }
    /// The columns of a round.
    public var roundFields: [FieldDef]? { get { read("roundFields") } set { write("roundFields", newValue) } }
    public var scoring: ScoringRule? { get { read("scoring") } set { write("scoring", newValue) } }
    /// Where a match's result comes from. Compare `effectiveResultMode`,
    /// never this with `.none`: for an Optional that means "no value"
    /// (`GameResultMode`).
    public var resultMode: GameResultMode? { get { read("resultMode") } set { write("resultMode", newValue) } }

    // MARK: Project

    /// A project's steps, the objects among them. A chokepoint that has to
    /// pass every item through reads `milestonesRaw`.
    public var milestones: [Milestone]? { get { read("milestones") } set { write("milestones", newValue) } }
    public var startDate: String? { get { read("startDate") } set { write("startDate", newValue) } }
    public var targetDate: String? { get { read("targetDate") } set { write("targetDate", newValue) } }

    // MARK: Apple Health (00 C-8)

    /// The record's `health` object as it is held: the link to an Apple
    /// Health data type. No lexicon declares the key and the web never
    /// writes it; a web edit keeps it, as it keeps any key it does not
    /// know. The typed lens over this object is `HealthLink`.
    public var healthRaw: JSONObject? {
        get { raw["health"]?.objectValue }
        set { raw["health"] = newValue.map(JSONValue.object) }
    }

    // MARK: Readings (never written)

    /// `visibility`, or the lexicon's default: off the profile.
    public var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }

    /// engagement.js#effectiveEngagement: the tracker's own mode, or
    /// `everyone` for a tracker with none, or with one this app does not
    /// know. A viewer cannot read the owner's account default, so a tracker
    /// without the key is open.
    public var effectiveEngagement: Engagement { engagement ?? .everyone }

    /// The decimal places, 0...6: JS `clampScale(v.scale)`. A missing key
    /// and a value that is not a number (`"2"`) are 0.
    public var effectiveScale: Int { Scale.clamp(raw["scale"]) }

    /// `format`, or the lexicon's default: against an opponent.
    public var effectiveFormat: GameFormat { format ?? .versus }

    /// `entryMode`, or the lexicon's default: a plain scorecard.
    public var effectiveEntryMode: GameEntryMode { entryMode ?? .generic }

    /// game.js#resultModeOf: the tracker's own mode, else derived for a
    /// versus game and none for a solo one. A game with no `format` reads
    /// as versus.
    ///
    /// Where the record holds a mode this app does not know, the JS hands
    /// that string on and this reads the format's.
    public var effectiveResultMode: GameResultMode {
        resultMode ?? (format == .solo ? GameResultMode.none : GameResultMode.derived)
    }

    /// JS `!!value.archivedAt`.
    public var isArchived: Bool { jsTruthy(raw["archivedAt"]) }

    /// `inputMethod`, or the one the substrate's lexicon gives a tracker
    /// that names none (`Substrate.lexiconDefaultInputMethod`).
    public func effectiveInputMethod(_ substrate: Substrate) -> InputMethod? {
        inputMethod ?? substrate.lexiconDefaultInputMethod
    }

    /// The record's `milestones` list as it is held, items that are not
    /// objects included: `stripLinkedDone` and `keepReachableLinks` pass
    /// those through untouched, and `milestones` leaves them out.
    public var milestonesRaw: [JSONValue]? { raw["milestones"]?.arrayValue }

    /// Sets `$type` to the substrate's collection. A writer calls it last,
    /// after every other change (01 §3.8).
    public mutating func stampType(_ substrate: Substrate) {
        raw["$type"] = .string(substrate.collection.nsid)
    }
}

public extension Kinds {
    /// The keys each tracker lexicon declares, and `$type`. For a writer
    /// that wants to know, and for the tests: nothing strips a record by
    /// it, and the web itself writes `share` where this does not list it.
    static let allowedKeys: [Substrate: Set<String>] = [
        .number: sharedKeys.union(["inputMethod", "unit", "scale", "rating", "presets", "entry", "reminders", "goal", "connection"]),
        .time: sharedKeys.union(["inputMethod", "categories", "goal", "reminders", "share"]),
        .list: sharedKeys.union(["inputMethod", "vocabulary", "goal"]),
        .dataset: sharedKeys.union(["inputMethod", "fields", "rollups", "goal"]),
        .game: sharedKeys.union([
            "inputMethod", "format", "entryMode", "roundFields", "scoring", "resultMode", "rollups", "goal", "reminders", "share",
        ]),
        .project: sharedKeys.union(["milestones", "startDate", "targetDate", "share"]),
    ]

    /// The keys all six declare.
    private static let sharedKeys: Set<String> = [
        "$type", "name", "description", "prompt", "color", "icon", "source", "engagement", "visibility", "archivedAt", "createdAt",
        "updatedAt",
    ]
}
