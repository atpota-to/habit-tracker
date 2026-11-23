// `to.atpota.tracker.entry` (01 §2.4, §3.7, §4.7): one datapoint, session,
// page, row or match of any tracker but a project.

/// The value of an entry record.
///
/// What an entry holds goes by its tracker's substrate (R15, 01 §3.7):
///
/// - number: `value`, a scaled integer at the tracker's scale (a toggle is
///   1 or 0), one entry per local day at the day's own record key; `auto`
///   and `backfill` when a connection made it.
/// - time: `value` in whole seconds, `startedAt` and `endedAt`, and the
///   category in `choice`.
/// - list: `value` is always 1; the text in `note`, with an optional
///   `title`, `choice` and `images`.
/// - dataset: **no `value` key**, and the row in `fields`. A `value` of 1
///   there would be added into totals that sum `value`, so a writer leaves
///   the key out (`hasValueKey`); it does not write 0 or `null`.
/// - game: `rounds`, `startedAt`, and `endedAt` once the match is over;
///   `opponent` and `result`; `value` only when the scoring gives a total.
///
/// `date` is the local civil day, `YYYY-MM-DD`; a session that crosses
/// midnight belongs to the day it started. `visibility` is a copy of the
/// tracker's at the time of writing. The lexicon declares no `updatedAt`,
/// and no writer adds one to an entry (01 §3.8).
public struct EntryValue: LexiconRecord {
    public static let collection = TrackerCollection.entry

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The parent tracker's URI: the space form for a tracker in a space.
    /// The store files an entry under this exact string.
    public var tracker: String? { get { read("tracker") } set { write("tracker", newValue) } }
    /// The parent tracker's substrate (R3: the key kept its old name).
    public var trackerKind: Substrate? { get { read("trackerKind") } set { write("trackerKind", newValue) } }
    public var date: String? { get { read("date") } set { write("date", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    /// A list's pick, or a time session's category.
    public var choice: String? { get { read("choice") } set { write("choice", newValue) } }
    public var startedAt: String? { get { read("startedAt") } set { write("startedAt", newValue) } }
    /// A match with none is still in play.
    public var endedAt: String? { get { read("endedAt") } set { write("endedAt", newValue) } }
    /// A dataset row's cells.
    public var fields: [FieldValue]? { get { read("fields") } set { write("fields", newValue) } }
    public var rounds: [GameRound]? { get { read("rounds") } set { write("rounds", newValue) } }
    public var opponent: String? { get { read("opponent") } set { write("opponent", newValue) } }
    public var result: GameResult? { get { read("result") } set { write("result", newValue) } }
    public var title: String? { get { read("title") } set { write("title", newValue) } }
    public var note: String? { get { read("note") } set { write("note", newValue) } }
    /// At most four. List and dataset entries only.
    public var images: [EntryImage]? { get { read("images") } set { write("images", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    /// Made by a connection, not logged by hand.
    public var auto: Bool? { get { read("auto") } set { write("auto", newValue) } }
    /// Brought in as history from before the connection was made. Kept
    /// when the day is later edited by hand, where `auto` is dropped.
    public var backfill: Bool? { get { read("backfill") } set { write("backfill", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }

    /// Whether the record has a `value` key at all, whatever it holds. A
    /// dataset row has none (R15).
    public var hasValueKey: Bool { raw["value"] != nil }

    /// utils/feedItem.js: `trackerKind || 'number'`. An entry from before
    /// the key, or another app's, is a number entry.
    public var substrateOrNumber: Substrate { trackerKind ?? .number }

    /// `visibility`, or the lexicon's default: off the profile.
    public var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }
}
