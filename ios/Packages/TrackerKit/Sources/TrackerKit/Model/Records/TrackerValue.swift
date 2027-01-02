// The one value type for all six tracker collections (docs/ios/port/
// 01-model.md §4.7): number, time, list, dataset, game and project share it,
// because the store keeps every tracker in one array and every util reads
// `tracker.x` whatever the substrate, and the web writes keys a substrate's
// lexicon doesn't declare (`share` on number, list and dataset).
// `Kinds.allowedKeys` (Model/Kinds.swift) says which keys each lexicon
// declares; readers never filter by it.
//
// `entryMode` is one key with two lists (§2.11 item 11): `formEntryMode` is
// the dataset's reading (known generic/workout), `entryMode` the game's
// (enum generic/cricket). Both read and write the same raw key.

import Foundation

/// A tracker record, any substrate. Not a `LexiconRecord`: its collection is
/// its substrate's (`stampType(_:)`).
public struct TrackerValue: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    // MARK: Shared

    public var lexType: String? { get { read("$type") } set { write("$type", newValue) } }
    public var name: String { get { read("name") ?? "" } set { write("name", newValue) } }
    public var descriptionText: String? { get { read("description") } set { write("description", newValue) } }
    public var prompt: String? { get { read("prompt") } set { write("prompt", newValue) } }
    public var inputMethod: InputMethod? { get { read("inputMethod") } set { write("inputMethod", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    public var icon: String? { get { read("icon") } set { write("icon", newValue) } }
    public var goal: Goal? { get { read("goal") } set { write("goal", newValue) } }
    /// What it has reached, oldest first, at most 500 (web D-46).
    public var reached: [ReachedMark]? { get { read("reached") } set { write("reached", newValue) } }
    /// How its owner has its tile drawn on their board (web D-58).
    public var tile: TilePicture? { get { read("tile") } set { write("tile", newValue) } }
    /// Where its owner put it among their trackers in no area or no check-in (web D-79).
    public var position: Int? { get { read("position") } set { write("position", newValue) } }
    public var source: TrackerSource? { get { read("source") } set { write("source", newValue) } }
    public var share: ShareConfig? { get { read("share") } set { write("share", newValue) } }
    public var engagement: Engagement? { get { read("engagement") } set { write("engagement", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var archivedAt: String? { get { read("archivedAt") } set { write("archivedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
    /// Number, time, game.
    public var reminders: [Reminder]? { get { read("reminders") } set { write("reminders", newValue) } }
    /// Off-lexicon (00 §7 C-8): the Apple Health link, written only by the
    /// iOS app. Spec 20 finishes `HealthLink`.
    public var health: HealthLink? { get { read("health") } set { write("health", newValue) } }

    // MARK: Number

    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    public var rating: RatingDef? { get { read("rating") } set { write("rating", newValue) } }
    public var presets: [Preset]? { get { read("presets") } set { write("presets", newValue) } }
    /// The `entry` key.
    public var entryConfig: EntryConfig? { get { read("entry") } set { write("entry", newValue) } }
    public var connection: ConnectionConfig? { get { read("connection") } set { write("connection", newValue) } }
    public var dimension: MeasureDimension? { get { read("dimension") } set { write("dimension", newValue) } }
    public var dimensionRaw: String? { read("dimension") }
    /// Display only, the owner's pin (D-25).
    public var unitOverride: String? { get { read("unitOverride") } set { write("unitOverride", newValue) } }
    /// How precisely it is read and typed (web D-54).
    public var precision: PrecisionDef? { get { read("precision") } set { write("precision", newValue) } }

    // MARK: Number, time, dataset

    /// At most 8 (P8.2).
    public var metrics: [MetricDef]? { get { read("metrics") } set { write("metrics", newValue) } }

    // MARK: Time

    public var categories: [String]? { get { read("categories") } set { write("categories", newValue) } }

    // MARK: List

    public var vocabulary: [String]? { get { read("vocabulary") } set { write("vocabulary", newValue) } }

    // MARK: Dataset (rollups also game)

    public var fields: [FieldDef]? { get { read("fields") } set { write("fields", newValue) } }
    public var rollups: [RollupDef]? { get { read("rollups") } set { write("rollups", newValue) } }
    /// The dataset's reading of `entryMode` (known generic, workout).
    public var formEntryMode: FormEntryMode? { get { read("entryMode") } set { write("entryMode", newValue) } }
    public var entryModeRaw: String? { read("entryMode") }
    public var sport: SportID? { get { read("sport") } set { write("sport", newValue) } }
    public var sportRaw: String? { read("sport") }
    public var routes: RouteSettings? { get { read("routes") } set { write("routes", newValue) } }

    // MARK: Game

    public var format: GameFormat? { get { read("format") } set { write("format", newValue) } }
    /// The game's reading of `entryMode` (enum generic, cricket).
    public var entryMode: GameEntryMode? { get { read("entryMode") } set { write("entryMode", newValue) } }
    public var roundFields: [FieldDef]? { get { read("roundFields") } set { write("roundFields", newValue) } }
    public var scoring: ScoringRule? { get { read("scoring") } set { write("scoring", newValue) } }
    public var resultMode: GameResultMode? { get { read("resultMode") } set { write("resultMode", newValue) } }

    // MARK: Project

    public var milestones: [Milestone]? { get { read("milestones") } set { write("milestones", newValue) } }
    public var startDate: String? { get { read("startDate") } set { write("startDate", newValue) } }
    public var targetDate: String? { get { read("targetDate") } set { write("targetDate", newValue) } }

    // MARK: Read-side defaults (never written)

    public var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }
    public var effectiveEngagement: Engagement { engagement ?? .everyone }
    /// scale.js `clampScale` over the raw value (`"2"` is 0).
    public var effectiveScale: Int { Scale.clamp(raw["scale"]) }
    public var effectiveFormat: GameFormat { format ?? .versus }
    /// A game's mode.
    public var effectiveEntryMode: GameEntryMode { entryMode ?? .generic }
    /// A dataset's mode; an unknown one reads generic (JS `entryMode ===
    /// 'workout'`). Whether a tracker is a workout is 09's
    /// (`workout.isWorkout` reads the substrate too), never a lens property.
    public var effectiveFormEntryMode: FormEntryMode { formEntryMode ?? .generic }
    /// A solo game without a stored mode has no result; a versus one derives
    /// it. (`GameResultMode.none` spelled out: `.none` would be the optional.)
    public var effectiveResultMode: GameResultMode {
        if let resultMode { return resultMode }
        return format == .solo ? GameResultMode.none : .derived
    }
    /// JS `!!value.archivedAt`.
    public var isArchived: Bool { jsTruthy(raw["archivedAt"]) }
    public func effectiveInputMethod(_ s: Substrate) -> InputMethod? { inputMethod ?? s.lexiconDefaultInputMethod }
    /// The raw milestones array, for chokepoints that must pass non-object
    /// elements through untouched (`RecordBuilders.stripLinkedDone`).
    public var milestonesRaw: [JSONValue]? { raw["milestones"]?.arrayValue }

    /// Writers call this last (the JS stamps `$type` after the spread).
    public mutating func stampType(_ substrate: Substrate) { raw["$type"] = .string(substrate.collection.nsid) }
}
