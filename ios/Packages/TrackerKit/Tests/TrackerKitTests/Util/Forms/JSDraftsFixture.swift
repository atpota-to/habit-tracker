import Foundation
import Testing
@testable import TrackerKit

/// Reads the `js-drafts-*.json` fixtures: drafts, spec texts and presets, and
/// what the web's own trackerDraft.js answered for them, written by
/// `ios/Tools/trackerkit-data/drafts.mjs` (Fixtures/README.md). Not a suite;
/// TrackerDraftTests runs every row, with `Mismatches`.
enum JSDraftsFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`drafts.mjs#build`). The committed files are a
    /// few hundred rows each; this is how thousands are compared without
    /// committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_DRAFTS_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    static let enUS = Locale(identifier: "en_US")

    /// The id the JS's `generateRkey()` made, as the fixtures write it, and
    /// what `newId` hands out here.
    static let new = "*new*"
    static func newId() -> String { new }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// A JSON value as the text it is written as, keys sorted. `JSONValue`'s
    /// `==` is Swift's, which calls two spellings of one character the same
    /// string; the JS tells them apart, and so does this.
    static func written(_ value: JSONValue?) -> String {
        guard let value else { return "undefined" }
        return (try? TrackerJSON.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "not JSON: \(value)"
    }

    // MARK: JS drafts as Swift drafts

    /// A draft as the JS writes one (the keys of `EMPTY_DRAFT`), read into a
    /// `TrackerDraft` the way `DraftConfig(json:)` reads a config.
    static func draft(_ json: JSONValue?) -> TrackerDraft {
        let o = json?.objectValue ?? [:]
        return TrackerDraft(
            substrate: o["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:)),
            inputMethod: o["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)),
            presetId: o["presetId"]?.stringValue,
            name: o["name"]?.stringValue ?? "", description: o["description"]?.stringValue ?? "",
            prompt: o["prompt"]?.stringValue ?? "", icon: o["icon"]?.stringValue ?? "", color: o["color"]?.stringValue ?? "",
            visibility: o["visibility"]?.stringValue.flatMap(TrackerVisibility.init(rawValue:)),
            engagement: o["engagement"]?.stringValue ?? "", space: o["space"]?.stringValue,
            config: DraftConfig(json: o["config"]?.objectValue ?? [:]),
            connection: ConnectionDraft(o["connection"].flatMap(ConnectionConfig.init(json:))),
            connectionBackfill: o["connectionBackfill"]?.boolValue ?? false,
            goal: o["goal"].flatMap(Goal.init(json:)))
    }

    /// A draft written out member by member, so two drafts compare as text
    /// (by code unit) and a difference names the member.
    static func json(_ d: TrackerDraft) -> JSONValue {
        var o: JSONObject = [
            "name": .string(d.name), "description": .string(d.description), "prompt": .string(d.prompt), "icon": .string(d.icon),
            "color": .string(d.color), "engagement": .string(d.engagement), "connectionBackfill": .bool(d.connectionBackfill),
            "config": json(d.config),
        ]
        o["substrate"] = d.substrate.map { .string($0.rawValue) }
        o["inputMethod"] = d.inputMethod.map { .string($0.rawValue) }
        o["presetId"] = d.presetId.map(JSONValue.string)
        o["visibility"] = d.visibility.map { .string($0.rawValue) }
        o["space"] = d.space.map(JSONValue.string)
        o["connection"] = d.connection.map(json)
        o["goal"] = d.goal.map { .object($0.raw) }
        return .object(o)
    }

    static func json(_ c: DraftConfig) -> JSONValue {
        var o: JSONObject = [:]
        o["unit"] = c.unit.map(JSONValue.string)
        o["scale"] = c.scale.map(JSONValue.int)
        o["step"] = c.step.map(\.json)
        o["presets"] = c.presets.map { .array($0.map { p in
            var row: JSONObject = ["id": .string(p.id), "label": .string(p.label), "value": .string(p.value), "op": .string(p.op.rawValue)]
            row["note"] = p.note.map(JSONValue.string)
            return .object(row)
        }) }
        o["rating"] = c.rating.map(json)
        o["polarity"] = c.polarity.map { .string($0.rawValue) }
        o["categories"] = c.categories.map { .array($0.map(JSONValue.string)) }
        o["vocabulary"] = c.vocabulary.map { .array($0.map(JSONValue.string)) }
        o["fields"] = c.fields.map { .array($0.map(json)) }
        o["rollups"] = c.rollups.map { .array($0.map { r in
            var row: JSONObject = ["id": .string(r.id), "key": .string(r.key), "label": .string(r.label), "expr": .string(r.expr)]
            row["unit"] = r.unit.map(JSONValue.string)
            row["scale"] = r.scale.map(JSONValue.int)
            return .object(row)
        }) }
        o["format"] = c.format.map { .string($0.rawValue) }
        o["entryMode"] = c.entryMode.map { .string($0.rawValue) }
        o["roundFields"] = c.roundFields.map { .array($0.map(json)) }
        o["scoring"] = c.scoring.map { .object($0.raw) }
        o["resultMode"] = c.resultMode.map { .string($0.rawValue) }
        o["milestones"] = c.milestones.map { .array($0.map { m in
            var row: JSONObject = ["id": .string(m.id), "title": .string(m.title)]
            row["trackerUri"] = m.trackerUri.map(JSONValue.string)
            row["done"] = m.done.map(JSONValue.bool)
            row["doneAt"] = m.doneAt.map(JSONValue.string)
            row["order"] = m.order.map(JSONValue.int)
            return .object(row)
        }) }
        o["targetDate"] = c.targetDate.map(JSONValue.string)
        o["entry"] = c.entry.map { .object($0.raw) }
        return .object(o)
    }

    static func json(_ r: RatingDraft) -> JSONValue {
        var o: JSONObject = [:]
        o["min"] = r.min.map(\.json)
        o["max"] = r.max.map(\.json)
        o["labels"] = r.labels.map { .array($0.map(JSONValue.string)) }
        return .object(o)
    }

    static func json(_ f: FieldDraftRow) -> JSONValue {
        [
            "id": .string(f.id), "key": .string(f.key), "label": .string(f.label), "type": .string(f.type), "unit": .string(f.unit),
            "scale": f.scale, "rating": ["min": f.rating.min, "max": f.rating.max, "labels": .array(f.rating.labels.map(JSONValue.string))],
            "vocabulary": .array(f.vocabulary.map(JSONValue.string)), "required": .bool(f.required),
        ]
    }

    static func json(_ c: ConnectionDraft) -> JSONValue {
        var o: JSONObject = ["filters": .array(c.filters.map { f in
            var row: JSONObject = ["id": .string(f.id), "path": .string(f.path), "op": .string(f.op)]
            row["equals"] = f.equals.map(JSONValue.string)
            return .object(row)
        })]
        o["collection"] = c.collection.map(JSONValue.string)
        o["metric"] = c.metric.map(JSONValue.string)
        o["field"] = c.field.map(JSONValue.string)
        o["dateField"] = c.dateField.map(JSONValue.string)
        o["connectedAt"] = c.connectedAt.map(JSONValue.string)
        o["backfilledAt"] = c.backfilledAt.map(JSONValue.string)
        return .object(o)
    }

    /// `specReadBack`'s pairs as the fixtures write them, `[key, value]`.
    static func pairs(_ rows: [(key: String, value: String)]) -> [[String]] {
        rows.map { [$0.key, $0.value] }
    }
}

/// `js-drafts-build.json`.
struct JSDraftsBuild: Decodable {
    var zone: String
    var now: String
    var rows: [Row]

    struct Pace: Decodable { var pace: Double; var label: String }
    struct Row: Decodable {
        var name: String
        var draft: JSONValue
        var fields: JSONValue
        var blocker: String
        /// `"same"`, or the goal `withDefaultGoal` gave.
        var defaultGoal: JSONValue
        var label: String
        var summary: String
        var reading: String
        var readBack: [[String]]
        var placeholder: String
        /// `[scale, unit, substrate]`.
        var paceArgs: [JSONValue]
        var pace: Pace?
        var period: String?
        var glyph: String
    }
}

/// `js-drafts-spec.json`.
struct JSDraftsSpec: Decodable {
    var zone: String
    var now: String
    var rows: [Row]

    struct Row: Decodable {
        var text: String
        var draft: JSONValue?
        var fields: JSONValue?
        var readBack: [[String]]?
    }
}

/// `js-drafts-presets.json`.
struct JSDraftsPresets: Decodable {
    var zone: String
    var now: String
    var catalogue: [Row]
    var ideas: [Row]
    var drawn: [Row]

    struct Row: Decodable {
        var id: String?
        var idea: String?
        var preset: JSONValue?
        var draft: JSONValue?
        var fields: JSONValue?
    }
}

/// `js-drafts-parts.json`.
struct JSDraftsParts: Decodable {
    var clamps: [Clamp]
    var graphemes: [Graphemes]
    var ratings: [Rating]
    var categories: [Categories]
    var adds: [Add]
    var presetsOut: [PresetsOut]
    var presetsIn: [PresetsIn]
    var milestones: [Milestones]
    var kinds: Kinds
    var applied: [Applied]
    var connected: [Connected]
    var limits: Limits

    struct Clamp: Decodable { var s: String; var g: Int; var b: Int?; var out: String }
    struct Graphemes: Decodable { var s: String; var count: Int }
    struct Rating: Decodable { var rating: JSONValue?; var out: JSONValue? }
    struct Categories: Decodable { var list: [JSONValue]; var out: [String] }
    struct Add: Decodable { var list: [String]; var text: String; var out: [String]? }
    struct PresetsOut: Decodable { var rows: [JSONValue]; var scale: Int; var out: JSONValue? }
    struct PresetsIn: Decodable { var presets: [JSONValue]; var scale: Int; var out: [JSONValue] }
    struct Milestones: Decodable { var rows: [JSONValue]; var out: [JSONValue] }
    struct Kinds: Decodable {
        var groups: [Group]
        var notePreset: JSONObject
        var presetFor: [PresetFor]
        var optionForPreset: [OptionFor]

        struct Group: Decodable { var name: String; var options: [Option] }
        struct Option: Decodable { var id: String; var name: String; var sub: String; var preset: String }
        struct PresetFor: Decodable { var substrate: String?; var inputMethod: String?; var out: String? }
        struct OptionFor: Decodable { var id: String; var out: String? }
    }
    struct Applied: Decodable { var draft: JSONValue; var preset: String; var applied: JSONValue; var picked: JSONValue }
    struct Connected: Decodable { var draft: JSONValue; var out: JSONValue }
    struct Limits: Decodable {
        var MAX_RATING_LABELS: Int
        var RATING_LABEL_MAX_GRAPHEMES: Int
        var RATING_LABEL_MAX_BYTES: Int
        var MAX_CATEGORIES: Int
        var CATEGORY_MAX_CHARS: Int
        var CATEGORY_MAX_BYTES: Int
        var cleanChoicesIsCleanCategories: Bool
        var emptyPreset: JSONObject
        var emptyPresetKeys: [String]
        var emptyDraft: JSONValue
    }
}
