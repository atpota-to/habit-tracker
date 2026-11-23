// constants/gamePresets.js (04 §1.17, §2.19.4): the ready-made scorecards of
// New tracker's game step, and the reading of stored round columns as the
// schema editor's rows.
//
// Two levels: a game type either applies at once (Custom) or opens a row of
// variants. Each leaf's `config` makes the create draft's game settings,
// with round columns as editor rows. It is a function so that every use
// mints fresh row ids (`makeId`, a TID in the app), as the JS's factories
// do, in the order of the rows.
//
// Most variants are a single score column against someone, tuned by how the
// rounds add up and which total wins. Darts Cricket sets `entryMode`
// `cricket`, seeds the 20 down to 15 and bull columns (`Cricket.targets`),
// and has no `scoring`: `Cricket` works its points and winner out.

/// The create draft's game settings (the JS `config` bag).
public struct GameConfigDraft: Sendable, Hashable {
    public var format: GameFormat
    /// `cricket` for darts Cricket; nil leaves the key out (a plain
    /// scorecard).
    public var entryMode: GameEntryMode?
    /// The round columns, as the schema editor holds them.
    public var roundFields: [FieldDraftRow]
    /// Stored-shape rollups (`{ key, label, expr }`).
    public var rollups: [RollupDef]
    /// nil leaves the key out (Cricket).
    public var scoring: ScoringRule?
    public var resultMode: GameResultMode

    public init(format: GameFormat, entryMode: GameEntryMode? = nil, roundFields: [FieldDraftRow], rollups: [RollupDef] = [],
                scoring: ScoringRule? = nil, resultMode: GameResultMode) {
        self.format = format
        self.entryMode = entryMode
        self.roundFields = roundFields
        self.rollups = rollups
        self.scoring = scoring
        self.resultMode = resultMode
    }
}

/// A variant of a game type (`501`, `Tennis`, `18 holes`).
public struct GameVariant: Sendable, Identifiable {
    public let id: String
    public let label: String
    public let blurb: String
    /// The draft settings, with fresh row ids from `makeId`.
    public let config: @Sendable (_ makeId: () -> String) -> GameConfigDraft

    public init(id: String, label: String, blurb: String, config: @escaping @Sendable (_ makeId: () -> String) -> GameConfigDraft) {
        self.id = id
        self.label = label
        self.blurb = blurb
        self.config = config
    }
}

/// A game type: a leaf with its own `config` (Custom), or a row of
/// `variants`.
public struct GameTemplate: Sendable, Identifiable {
    public let id: String
    public let label: String
    public let blurb: String
    public let variants: [GameVariant]?
    public let config: (@Sendable (_ makeId: () -> String) -> GameConfigDraft)?

    public init(id: String, label: String, blurb: String, variants: [GameVariant]? = nil,
                config: (@Sendable (_ makeId: () -> String) -> GameConfigDraft)? = nil) {
        self.id = id
        self.label = label
        self.blurb = blurb
        self.variants = variants
        self.config = config
    }
}

/// constants/gamePresets.js.
public enum GamePresets {
    /// `GAME_TEMPLATES`, in the JS's order.
    public static let templates: [GameTemplate] = [
        GameTemplate(id: "custom", label: "Custom", blurb: "Build your own scorecard", config: { makeId in
            GameConfigDraft(format: .versus, roundFields: [row("score", "Score", makeId)],
                            scoring: scoring("score", aggregation: "sum", direction: "high"), resultMode: .derived)
        }),
        GameTemplate(id: "darts", label: "Darts", blurb: "501, Cricket & more", variants: [
            GameVariant(id: "darts-501", label: "501", blurb: "Points per visit", config: scoreConfig("score", "Score")),
            GameVariant(id: "darts-301", label: "301", blurb: "Shorter game", config: scoreConfig("score", "Score")),
            GameVariant(id: "darts-cricket", label: "Cricket", blurb: "Close 15\u{2013}20 + bull", config: cricketConfig),
            GameVariant(id: "darts-atc", label: "Around the Clock", blurb: "Hit 1\u{2192}20 in order",
                        config: scoreConfig("number", "Number reached", aggregation: "last")),
        ]),
        GameTemplate(id: "racket", label: "Racket sports", blurb: "Tennis, table tennis\u{2026}", variants: [
            GameVariant(id: "tennis", label: "Tennis", blurb: "Sets won", config: scoreConfig("sets", "Sets")),
            GameVariant(id: "tabletennis", label: "Table tennis", blurb: "Games won", config: scoreConfig("games", "Games")),
            GameVariant(id: "pickleball", label: "Pickleball", blurb: "Games won", config: scoreConfig("games", "Games")),
            GameVariant(id: "badminton", label: "Badminton", blurb: "Games won", config: scoreConfig("games", "Games")),
        ]),
        GameTemplate(id: "cards", label: "Card / board", blurb: "Points-based games", variants: [
            GameVariant(id: "rummy", label: "Rummy", blurb: "Total points", config: scoreConfig("points", "Points")),
            GameVariant(id: "cribbage", label: "Cribbage", blurb: "First to 121", config: scoreConfig("points", "Points")),
            GameVariant(id: "cards-generic", label: "Generic points", blurb: "Any point game", config: scoreConfig("points", "Points")),
        ]),
        GameTemplate(id: "golf", label: "Golf", blurb: "Strokes vs par", variants: [
            GameVariant(id: "golf-18", label: "18 holes", blurb: "Full round", config: golfConfig),
            GameVariant(id: "golf-9", label: "9 holes", blurb: "Short round", config: golfConfig),
        ]),
    ]

    /// `toDraftRoundFields`: stored round columns (or rows the editor
    /// already made) as editor rows. A column keeps its `id` when it has one
    /// and gets one from `makeId` when not, and keeps its `rating` object
    /// when it has one; else the rating is made from `min`, `max` and
    /// `labels`, as `DatasetSchema.fieldsToRows` makes it.
    ///
    /// Read as `fieldsToRows` reads a column: `key`, `label` and `unit` are
    /// the strings they are (`""` for anything else), `type` the string or
    /// `number`, `scale` whatever truthy value it holds or 0, `required` by
    /// truthiness, and a word of `labels` or `vocabulary` that is no string
    /// is `""`. An `id` is a non-empty string; a `rating` is an object, and
    /// a bound missing from it is the default (1 and 5), which every reader
    /// of a row takes it for, as the JS takes `undefined`.
    public static func toDraftRoundFields(_ fields: [FieldDef], makeId: () -> String) -> [FieldDraftRow] {
        fields.map { field in
            let raw = field.raw
            // f.id || generateRkey(): an id is made only for a column with none.
            let id = raw["id"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? makeId()
            let rating: FieldDraftRating
            if jsTruthy(raw["rating"]) {
                // f.rating, as it is.
                let held = raw["rating"]?.objectValue ?? [:]
                rating = FieldDraftRating(min: held["min"] ?? 1, max: held["max"] ?? 5, labels: words(held["labels"]))
            } else {
                // { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] }
                rating = FieldDraftRating(min: raw["min"].flatMap { $0.isNull ? nil : $0 } ?? 1,
                                          max: raw["max"].flatMap { $0.isNull ? nil : $0 } ?? 5, labels: words(raw["labels"]))
            }
            return FieldDraftRow(
                id: id, key: raw["key"]?.stringValue ?? "", label: raw["label"]?.stringValue ?? "",
                type: raw["type"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? "number",
                unit: raw["unit"]?.stringValue ?? "",
                // f.scale || 0
                scale: raw["scale"].flatMap { jsTruthy($0) ? $0 : nil } ?? 0,
                rating: rating, vocabulary: words(raw["vocabulary"]), required: jsTruthy(raw["required"]))
        }
    }

    // MARK: - The factories

    /// `rf`: a draft row for a number column, as `DatasetSchema.newField`
    /// makes one, with its key and name.
    private static func row(_ key: String, _ label: String, _ makeId: () -> String) -> FieldDraftRow {
        FieldDraftRow(id: makeId(), key: key, label: label, type: "number", unit: "", scale: 0,
                      rating: FieldDraftRating(min: 1, max: 5, labels: []), vocabulary: [], required: false)
    }

    private static func scoring(_ key: String, aggregation: String, direction: String) -> ScoringRule {
        ScoringRule(raw: ["key": .string(key), "aggregation": .string(aggregation), "direction": .string(direction)])
    }

    /// `scoreConfig`: one score column against someone, the scores
    /// deciding the result; `sum` adds the rounds up, `last` keeps the
    /// latest (sets won so far).
    private static func scoreConfig(_ key: String, _ label: String, aggregation: String = "sum",
                                    direction: String = "high") -> @Sendable (_ makeId: () -> String) -> GameConfigDraft {
        { makeId in
            GameConfigDraft(format: .versus, roundFields: [row(key, label, makeId)],
                            scoring: scoring(key, aggregation: aggregation, direction: direction), resultMode: .derived)
        }
    }

    /// `golfConfig`: hole, strokes and par, solo, the lower total of
    /// strokes best, with strokes against par worked out per hole.
    private static let golfConfig: @Sendable (_ makeId: () -> String) -> GameConfigDraft = { makeId in
        GameConfigDraft(
            format: .solo,
            roundFields: [row("hole", "Hole", makeId), row("strokes", "Strokes", makeId), row("par", "Par", makeId)],
            rollups: [RollupDef(raw: ["key": "vspar", "label": "vs Par", "expr": "strokes - par"])],
            scoring: scoring("strokes", aggregation: "sum", direction: "low"), resultMode: GameResultMode.none)
    }

    /// `cricketConfig`: darts Cricket, a mark column per target and the
    /// bull, no `scoring`.
    private static let cricketConfig: @Sendable (_ makeId: () -> String) -> GameConfigDraft = { makeId in
        GameConfigDraft(
            format: .versus, entryMode: .cricket,
            roundFields: Cricket.targets.map { row("n\($0)", String($0), makeId) } + [row("bull", "Bull", makeId)],
            resultMode: .derived)
    }

    /// A list of words as the editor holds one: each item that is a string,
    /// `""` for one that is not; none when it is not a list.
    private static func words(_ value: JSONValue?) -> [String] {
        (value?.arrayValue ?? []).map { $0.stringValue ?? "" }
    }
}
