// constants/kinds.js (01 §3.14, §4.9): the tables and predicates of the
// substrates, their input methods and the goals each can have.
//
// A tracker is a substrate, an input method and an optional goal. The JS
// file keeps its name from when a tracker had a "kind" (R1); nothing of that
// vocabulary is left in it, or here.
//
// Where the JS has a map of constants, Swift has the enum: `SUBSTRATES` and
// `SUBSTRATE_ORDER` are `Substrate` and `Substrate.order`, `GOAL_TYPES` is
// `GoalChoice`. The tables below hold the JS's values as they are, and
// `KindsTests` reads every one of them against `kinds.js` itself
// (`js-model-kinds.json`).

/// A row of `SUBSTRATE_META`: the words for a substrate.
public struct SubstrateMeta: Sendable, Hashable {
    public let label: String
    public let blurb: String

    public init(label: String, blurb: String) {
        self.label = label
        self.blurb = blurb
    }
}

/// A row of `INPUT_METHOD_META`: the substrate an input method belongs to,
/// and its words.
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

/// A row of `PRESET_CATALOG`: a substrate and an input method to start a
/// new tracker from, with the settings that go with them.
public struct PresetTile: Sendable, Hashable {
    public let id: String
    public let label: String
    public let blurb: String
    public let substrate: Substrate
    /// nil for a project, which has none.
    public let inputMethod: InputMethod?
    /// What the preset puts into a new tracker's draft, as the JS has it.
    /// These are settings of the create form (`polarity`, `step`), and not
    /// all of them are keys of a record.
    public let defaults: JSONObject

    public init(id: String, label: String, blurb: String, substrate: Substrate, inputMethod: InputMethod?, defaults: JSONObject) {
        self.id = id
        self.label = label
        self.blurb = blurb
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.defaults = defaults
    }
}

/// The namespace of `kinds.js`'s tables.
///
/// `allowedKeys`, the keys each tracker lexicon declares, is beside
/// `TrackerValue` (`Model/Records/TrackerValue.swift`).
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

    /// `INPUT_METHODS`: the input methods each substrate offers, in the
    /// order a form lists them. A project has none. Number's leave out
    /// `.timer`, which is retired: a record may still hold it, and nothing
    /// offers it.
    public static let inputMethods: [Substrate: [InputMethod]] = [
        .number: [.toggle, .counter, .value, .rating],
        .time: [.clock],
        .list: [.note, .composer, .choice],
        .dataset: [.form],
        .game: [.scorecard],
        .project: [],
    ]

    /// `INPUT_METHOD_META`. There is no row for `.timer`.
    public static let inputMethodMeta: [InputMethod: InputMethodMeta] = [
        .toggle: InputMethodMeta(substrate: .number, label: "Yes / No", blurb: "Did I do it"),
        .counter: InputMethodMeta(substrate: .number, label: "Counter", blurb: "Tap to count"),
        .value: InputMethodMeta(substrate: .number, label: "Value", blurb: "A number + unit"),
        // An en dash between the digits.
        .rating: InputMethodMeta(substrate: .number, label: "Rating", blurb: "1\u{2013}5 / mood"),
        .clock: InputMethodMeta(substrate: .time, label: "Clock", blurb: "Start / stop the clock"),
        .note: InputMethodMeta(substrate: .list, label: "Note", blurb: "Quick lines"),
        .composer: InputMethodMeta(substrate: .list, label: "Text log", blurb: "A journal"),
        .choice: InputMethodMeta(substrate: .list, label: "Choice", blurb: "Pick from a list"),
        .form: InputMethodMeta(substrate: .dataset, label: "Form", blurb: "A form / table"),
        .scorecard: InputMethodMeta(substrate: .game, label: "Scorecard", blurb: "Rounds & results"),
    ]

    /// `GOALS_FOR_INPUT`: the goals a form offers, by `substrate:inputMethod`.
    /// A project's key is the bare `project`, and it has no goal of its own.
    ///
    /// Read it through `goalsForInput`, which makes the key.
    public static let goalsForInputTable: [String: [GoalChoice]] = [
        // No range for a toggle, and its reach adds up.
        "number:toggle": [.none, .streak, .reach, .limit],
        "number:counter": [.none, .streak, .reach, .range, .limit],
        "number:value": [.none, .streak, .reach, .range, .limit],
        "number:rating": [.none, .streak, .reach, .range, .limit],
        // No range: the value is a day's summed seconds.
        "time:clock": [.none, .streak, .reach, .limit],
        // A list reaches a count of its entries.
        "list:note": [.none, .streak, .reach],
        "list:composer": [.none, .streak, .reach],
        "list:choice": [.none, .streak, .reach],
        // Reach, range and limit are on a field, a rollup or the row count.
        "dataset:form": [.none, .streak, .reach, .range, .limit],
        // A game reaches a count of its matches.
        "game:scorecard": [.none, .streak, .reach],
        "project": [],
    ]

    /// `REACH_AGG_FOR_INPUT`: the ways a reach goal can add up. The keys are
    /// the JS's, and of two forms: `number:<inputMethod>` for a number
    /// tracker, the bare substrate for the rest (`goalForm.js#reachAggFor`
    /// reads it).
    ///
    /// `.count` is not a `goal.aggregation`: a list or a game counts its
    /// entries (`basis: count`) and offers no choice.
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

    /// `PRESET_CATALOG`: the ten presets New tracker's kinds apply, in the
    /// JS's order. `trackerDraft.js#presetFor` finds one by substrate and
    /// input method; `textlog` is in the list and is not offered.
    public static let presetCatalog: [PresetTile] = [
        PresetTile(
            id: "yesno", label: "Yes / No", blurb: "Did I do it", substrate: .number, inputMethod: .toggle,
            defaults: ["polarity": "good"]),
        PresetTile(
            id: "counter", label: "Counter", blurb: "Tap to count", substrate: .number, inputMethod: .counter,
            defaults: ["step": 1, "scale": 0]),
        PresetTile(
            id: "measurement", label: "Measurement", blurb: "A number + unit", substrate: .number, inputMethod: .value,
            defaults: ["scale": 0]),
        PresetTile(
            id: "rating", label: "Rating", blurb: "1\u{2013}5 / mood", substrate: .number, inputMethod: .rating,
            defaults: ["rating": ["min": 1, "max": 5]]),
        PresetTile(
            id: "stopwatch", label: "Timer", blurb: "Start / stop the clock", substrate: .time, inputMethod: .clock,
            defaults: ["categories": []]),
        PresetTile(
            id: "choice", label: "Choice", blurb: "Pick from a list", substrate: .list, inputMethod: .choice,
            defaults: ["vocabulary": []]),
        PresetTile(
            id: "textlog", label: "Text log", blurb: "A journal", substrate: .list, inputMethod: .composer,
            defaults: [:]),
        PresetTile(
            id: "multifield", label: "Multi-field", blurb: "A form / table", substrate: .dataset, inputMethod: .form,
            defaults: ["fields": [], "rollups": []]),
        // A blank scorecard. The blurb ends in an ellipsis, one character.
        PresetTile(
            id: "game", label: "Game / score", blurb: "Darts, tennis, golf\u{2026}", substrate: .game, inputMethod: .scorecard,
            defaults: [
                "format": "versus",
                "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
                "scoring": ["key": "score", "aggregation": "sum", "direction": "high"],
                "resultMode": "derived",
                "rollups": [],
            ]),
        PresetTile(
            id: "project", label: "Project", blurb: "Tasks & goals", substrate: .project, inputMethod: nil,
            defaults: ["milestones": []]),
    ]

    /// kinds.js#goalsForInput, over the strings a record holds:
    /// `GOALS_FOR_INPUT[substrate === 'project' ? 'project' : substrate + ':' + inputMethod] ?? ['none']`.
    ///
    /// A project offers nothing, whatever the input method. Any pair the
    /// table does not have offers "no goal" alone: a substrate or an input
    /// method this app does not know (`hologram`), one that does not go
    /// with the other (`list` and `value`), the retired `timer`, or nil.
    public static func goalsForInput(substrate: String?, inputMethod: String?) -> [GoalChoice] {
        // No key holds a character with a second spelling, so `==` and the
        // dictionary's lookup are the JS's `===` on these strings.
        guard let substrate else { return [.none] }
        if substrate == Substrate.project.rawValue { return goalsForInputTable[substrate] ?? [.none] }
        guard let inputMethod else { return [.none] }
        return goalsForInputTable["\(substrate):\(inputMethod)"] ?? [.none]
    }

    /// kinds.js#goalsForInput for a tracker's substrate and input method.
    /// nil is a value this app does not know, or none at all.
    public static func goalsForInput(_ substrate: Substrate?, _ inputMethod: InputMethod?) -> [GoalChoice] {
        goalsForInput(substrate: substrate?.rawValue, inputMethod: inputMethod?.rawValue)
    }
}

// MARK: - The predicates

public extension Substrate {
    /// kinds.js#usesDayRkey: a number tracker has one entry a day, at the
    /// day's own record key, so logging a day again writes over it.
    var usesDayRkey: Bool { self == .number }

    /// kinds.js#usesTidRkey: time, list, dataset and game entries are
    /// appended, each at a fresh TID, many to a day. A project is neither
    /// kind: it has no entries.
    var usesTidRkey: Bool {
        switch self {
        case .time, .list, .dataset, .game: true
        case .number, .project: false
        }
    }

    /// kinds.js#isConnectable: only a number tracker can take its days from
    /// another collection (R7).
    var isConnectable: Bool { self == .number }

    /// kinds.js#isChallengeEligible: all six. A new challenge still cannot
    /// be about a game, because the challenge lexicons cannot name one
    /// (`CHALLENGE_SUBSTRATES`, 01 §2.11).
    var isChallengeEligible: Bool { true }

    /// kinds.js#canAttachImages: list and dataset entries only.
    var canAttachImages: Bool { self == .list || self == .dataset }
}

/// The same predicates for a substrate that may be missing: a record that
/// is no tracker, or a tracker of a substrate this app does not know. Each
/// is false there, as the JS's are for a string none of them names. So
/// `record.substrate.usesDayRkey` reads as `usesDayRkey(tracker)` does.
public extension Optional where Wrapped == Substrate {
    var usesDayRkey: Bool { self?.usesDayRkey ?? false }
    var usesTidRkey: Bool { self?.usesTidRkey ?? false }
    var isConnectable: Bool { self?.isConnectable ?? false }
    var isChallengeEligible: Bool { self?.isChallengeEligible ?? false }
    var canAttachImages: Bool { self?.canAttachImages ?? false }
}

/// kinds.js's readers of a tracker. `substrateOf` is `RepoRecord.substrate`:
/// a tracker here carries its collection, and a cached one that says
/// `substrate`, or the older `kind`, is read by `RepoRecord`'s decoding.
public extension RepoRecord {
    /// kinds.js#inputMethodOf: the tracker's `inputMethod`. nil when it has
    /// none, or holds one this app does not know.
    var inputMethod: InputMethod? { tracker.inputMethod }

    /// kinds.js#goalOf: the tracker's `goal` object. It may be an open
    /// tracker's leftover with no `type`: ask `hasActiveGoal`.
    var goal: Goal? { tracker.goal }

    /// kinds.js#hasActiveGoal: `goalOf(t)?.type != null`. False for no
    /// goal, `{}` and `{ type: null }`; true for a type this app does not
    /// know.
    var hasActiveGoal: Bool { tracker.goal?.isActive ?? false }
}
