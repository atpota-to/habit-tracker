// src/constants/kinds.js (docs/ios/port/01-model.md §3.14, §4.9; the tables
// verbatim at HEAD): the substrate × input method × goal model's constants
// and predicates. `kinds.js` keeps its file name by design; so does this.

import Foundation

public struct SubstrateMeta: Sendable, Hashable {
    public let label: String
    public let blurb: String
    public init(label: String, blurb: String) {
        self.label = label
        self.blurb = blurb
    }
}

public struct InputMethodMeta: Sendable, Hashable {
    public let substrate: Substrate
    public let label: String
    public let blurb: String
    public init(substrate: Substrate, label: String, blurb: String) {
        self.substrate = substrate
        self.label = label
        self.blurb = blurb
    }
}

/// One `PRESET_CATALOG` tile.
public struct PresetTile: Sendable, Hashable {
    public let id: String
    public let label: String
    public let blurb: String
    public let substrate: Substrate
    /// nil for the project tile (JS `inputMethod: null`).
    public let inputMethod: InputMethod?
    /// The create draft's config, verbatim from the JS.
    public let defaults: JSONObject
    public init(id: String, label: String, blurb: String, substrate: Substrate, inputMethod: InputMethod?,
                defaults: JSONObject) {
        self.id = id
        self.label = label
        self.blurb = blurb
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.defaults = defaults
    }
}

public enum Kinds {
    /// `SUBSTRATE_META`.
    public static let substrateMeta: [Substrate: SubstrateMeta] = [
        .number: SubstrateMeta(label: "Number", blurb: "A number per day"),
        .time: SubstrateMeta(label: "Time", blurb: "Start / stop the clock"),
        .list: SubstrateMeta(label: "List", blurb: "A running log"),
        .dataset: SubstrateMeta(label: "Dataset", blurb: "A form / table"),
        .game: SubstrateMeta(label: "Games", blurb: "Scores & matches"),
        .project: SubstrateMeta(label: "Project", blurb: "Milestones & goals"),
    ]

    /// `INPUT_METHODS`: the choices per substrate (number leaves out the
    /// retired `.timer`; project has none).
    public static let inputMethods: [Substrate: [InputMethod]] = [
        .number: [.toggle, .counter, .value, .rating],
        .time: [.clock],
        .list: [.note, .composer, .choice],
        .dataset: [.form],
        .game: [.scorecard],
        .project: [],
    ]

    /// `INPUT_METHOD_META` (no entry for `.timer`). "1–5" has U+2013.
    public static let inputMethodMeta: [InputMethod: InputMethodMeta] = [
        .toggle: InputMethodMeta(substrate: .number, label: "Yes / No", blurb: "Did I do it"),
        .counter: InputMethodMeta(substrate: .number, label: "Counter", blurb: "Tap to count"),
        .value: InputMethodMeta(substrate: .number, label: "Value", blurb: "A number + unit"),
        .rating: InputMethodMeta(substrate: .number, label: "Rating", blurb: "1\u{2013}5 / mood"),
        .clock: InputMethodMeta(substrate: .time, label: "Clock", blurb: "Start / stop the clock"),
        .note: InputMethodMeta(substrate: .list, label: "Note", blurb: "Quick lines"),
        .composer: InputMethodMeta(substrate: .list, label: "Text log", blurb: "A journal"),
        .choice: InputMethodMeta(substrate: .list, label: "Choice", blurb: "Pick from a list"),
        .form: InputMethodMeta(substrate: .dataset, label: "Form", blurb: "A form / table"),
        .scorecard: InputMethodMeta(substrate: .game, label: "Scorecard", blurb: "Rounds & results"),
    ]

    /// `GOALS_FOR_INPUT`, keyed exactly as the JS (`"number:toggle"`, …,
    /// `"project"`).
    public static let goalsForInputTable: [String: [GoalChoice]] = [
        "number:toggle": [.none, .streak, .reach, .limit],
        "number:counter": [.none, .streak, .reach, .range, .limit],
        "number:value": [.none, .streak, .reach, .range, .limit],
        "number:rating": [.none, .streak, .reach, .range, .limit],
        "time:clock": [.none, .streak, .reach, .limit],
        "list:note": [.none, .streak, .reach],
        "list:composer": [.none, .streak, .reach],
        "list:choice": [.none, .streak, .reach],
        "dataset:form": [.none, .streak, .reach, .range, .limit],
        "game:scorecard": [.none, .streak, .reach],
        "project": [],
    ]

    /// `REACH_AGG_FOR_INPUT`, keyed exactly as the JS (mixed forms: the
    /// number input methods, then bare substrates).
    public static let reachAggForInput: [String: [ReachAggChoice]] = [
        "number:toggle": [.sum],
        "number:counter": [.latest, .sum, .mean],
        "number:value": [.latest, .sum, .mean],
        "number:rating": [.latest, .mean],
        "time": [.sum, .mean],
        "list": [.count],
        "dataset": [.latest, .sum, .mean],
        "game": [.count],
    ]

    /// `PRESET_CATALOG`: the ten tiles in the JS order, defaults verbatim.
    public static let presetCatalog: [PresetTile] = [
        PresetTile(id: "yesno", label: "Yes / No", blurb: "Did I do it", substrate: .number, inputMethod: .toggle,
                   defaults: ["polarity": "good"]),
        PresetTile(id: "counter", label: "Counter", blurb: "Tap to count", substrate: .number, inputMethod: .counter,
                   defaults: ["step": 1, "scale": 0]),
        PresetTile(id: "measurement", label: "Measurement", blurb: "A number + unit", substrate: .number,
                   inputMethod: .value, defaults: ["scale": 0]),
        PresetTile(id: "rating", label: "Rating", blurb: "1\u{2013}5 / mood", substrate: .number, inputMethod: .rating,
                   defaults: ["rating": ["min": 1, "max": 5]]),
        PresetTile(id: "stopwatch", label: "Timer", blurb: "Start / stop the clock", substrate: .time,
                   inputMethod: .clock, defaults: ["categories": []]),
        PresetTile(id: "choice", label: "Choice", blurb: "Pick from a list", substrate: .list, inputMethod: .choice,
                   defaults: ["vocabulary": []]),
        PresetTile(id: "textlog", label: "Text log", blurb: "A journal", substrate: .list, inputMethod: .composer,
                   defaults: [:]),
        PresetTile(id: "multifield", label: "Multi-field", blurb: "A form / table", substrate: .dataset,
                   inputMethod: .form, defaults: ["fields": [], "rollups": []]),
        PresetTile(id: "game", label: "Game / score", blurb: "Darts, tennis, golf\u{2026}", substrate: .game,
                   inputMethod: .scorecard, defaults: [
                       "format": "versus",
                       "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
                       "scoring": ["key": "score", "aggregation": "sum", "direction": "high"],
                       "resultMode": "derived",
                       "rollups": [],
                   ]),
        PresetTile(id: "project", label: "Project", blurb: "Tasks & goals", substrate: .project, inputMethod: nil,
                   defaults: ["milestones": []]),
    ]

    /// JS `goalsForInput(substrate, inputMethod)` over raw strings, so an
    /// unknown input method keys exactly as the JS does: `"project"` for a
    /// project, else `` `${substrate}:${inputMethod}` `` (nil reads as
    /// `undefined`); a miss is `[none]`. Keys compare by code units.
    public static func goalsForInput(substrate: String?, inputMethod: String?) -> [GoalChoice] {
        let key = substrate.map { JSText.utf8Equal($0, "project") } == true
            ? "project"
            : "\(substrate ?? "undefined"):\(inputMethod ?? "undefined")"
        return goalsForInputTable.first(where: { JSText.utf8Equal($0.key, key) })?.value ?? [.none]
    }

    /// `goalsForInput` over the typed values: an unknown (nil) substrate is
    /// `[none]`, a project `[]`.
    public static func goalsForInput(_ s: Substrate?, _ i: InputMethod?) -> [GoalChoice] {
        goalsForInput(substrate: s?.rawValue, inputMethod: i?.rawValue)
    }
}

public extension Kinds {
    /// The keys each tracker lexicon declares (plus `$type`), equal to
    /// `lexicons/` at HEAD. Informational and for tests: writers may consult
    /// it, readers never filter by it, and nothing strips by it (the web
    /// writes keys a substrate's lexicon doesn't declare, such as `share` on
    /// a number tracker).
    static let allowedKeys: [Substrate: Set<String>] = [
        .number: sharedKeys.union(["inputMethod", "unit", "scale", "dimension", "unitOverride", "precision", "rating",
                                   "presets", "entry", "reminders", "goal", "metrics", "connection"]),
        .time: sharedKeys.union(["inputMethod", "categories", "goal", "metrics", "reminders", "share"]),
        .list: sharedKeys.union(["inputMethod", "vocabulary", "goal"]),
        .dataset: sharedKeys.union(["inputMethod", "entryMode", "sport", "routes", "fields", "rollups", "goal",
                                    "metrics"]),
        .game: sharedKeys.union(["inputMethod", "format", "entryMode", "roundFields", "scoring", "resultMode",
                                 "rollups", "goal", "reminders", "share"]),
        .project: sharedKeys.union(["milestones", "startDate", "targetDate", "share"]),
    ]

    private static let sharedKeys: Set<String> = ["$type", "name", "description", "prompt", "color", "icon",
                                                  "tile", "position", "reached", "source", "engagement", "visibility", "archivedAt",
                                                  "createdAt", "updatedAt"]
}

// MARK: - Predicates (kinds.js `usesDayRkey` … `canAttachImages`)

// For an unknown substrate (a nil `Substrate?`) every predicate is false, as
// the JS's are for a bogus one: write `record.substrate?.usesDayRkey == true`.
public extension Substrate {
    /// One entry per day under the deterministic day rkey.
    var usesDayRkey: Bool { self == .number }
    /// Many entries per day under fresh TIDs.
    var usesTidRkey: Bool { [.time, .list, .dataset, .game].contains(self) }
    var isConnectable: Bool { self == .number }
    /// All six (new challenges still leave out `.game`: `CHALLENGE_SUBSTRATES`).
    var isChallengeEligible: Bool { true }
    var canAttachImages: Bool { [.list, .dataset].contains(self) }
}

public extension RepoRecord {
    /// JS `inputMethodOf(tracker)`, typed: an unknown string reads nil.
    var inputMethod: InputMethod? { tracker.inputMethod }
    /// JS `goalOf(tracker)`: nil when absent or not an object.
    var goal: Goal? { tracker.goal }
    /// JS `hasActiveGoal`: `goal?.type != null` (an unknown type counts).
    var hasActiveGoal: Bool { goal?.isActive ?? false }
}
