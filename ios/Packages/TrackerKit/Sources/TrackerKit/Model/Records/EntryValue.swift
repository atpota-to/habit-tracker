// `to.atpota.tracker.entry` (docs/ios/port/01-model.md §2.4, §3.7, §4.7):
// one datapoint, session, journal entry, form row or match, whatever the
// substrate. `value` is substrate-conditional (R15): a number entry's scaled
// figure, a time session's whole seconds, a list entry's `1`, a game's
// optional total, and ABSENT on a dataset row (`hasValueKey`), whose figures
// are its `fields`.

import Foundation

/// `to.atpota.tracker.entry`.
public struct EntryValue: LexiconRecord {
    public static let collection = TrackerCollection.entry
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var tracker: String? { get { read("tracker") } set { write("tracker", newValue) } }
    /// The substrate string (§3.2), despite the name.
    public var trackerKind: Substrate? { get { read("trackerKind") } set { write("trackerKind", newValue) } }
    public var date: String? { get { read("date") } set { write("date", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    public var choice: String? { get { read("choice") } set { write("choice", newValue) } }
    public var startedAt: String? { get { read("startedAt") } set { write("startedAt", newValue) } }
    public var endedAt: String? { get { read("endedAt") } set { write("endedAt", newValue) } }
    public var fields: [FieldValue]? { get { read("fields") } set { write("fields", newValue) } }
    public var rounds: [GameRound]? { get { read("rounds") } set { write("rounds", newValue) } }
    public var opponent: String? { get { read("opponent") } set { write("opponent", newValue) } }
    public var result: GameResult? { get { read("result") } set { write("result", newValue) } }
    /// An imported workout's public route (P8.6).
    public var route: RouteValue? { get { read("route") } set { write("route", newValue) } }
    public var title: String? { get { read("title") } set { write("title", newValue) } }
    public var note: String? { get { read("note") } set { write("note", newValue) } }
    public var images: [EntryImage]? { get { read("images") } set { write("images", newValue) } }
    public var visibility: TrackerVisibility? { get { read("visibility") } set { write("visibility", newValue) } }
    public var auto: Bool? { get { read("auto") } set { write("auto", newValue) } }
    public var backfill: Bool? { get { read("backfill") } set { write("backfill", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }

    /// JS `'value' in record` / `value !== undefined`: a `null` counts.
    public var hasValueKey: Bool { raw["value"] != nil }
    /// A store-written row always has it, `[]` when every value is private.
    public var hasFieldsKey: Bool { raw["fields"] != nil }
    /// `utils/feedItem.js`: an entry without a known kind reads as number.
    public var substrateOrNumber: Substrate { trackerKind ?? .number }
    public var effectiveVisibility: TrackerVisibility { visibility ?? .unlisted }
}
