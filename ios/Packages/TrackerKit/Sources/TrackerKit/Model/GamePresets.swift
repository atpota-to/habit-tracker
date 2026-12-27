// The ready-made scorecards New tracker offers a game
// (docs/ios/port/04-utils-core.md §2.19.4, §3.9), ported from
// `src/constants/gamePresets.js`.
//
// Two levels: a game type either applies at once (Custom) or opens its
// variants. Each leaf's `config` is a factory, so every application makes
// rows with ids of their own. Nearly every one is a sheet with a single
// score column, told apart by how it adds up and who wins. Darts Cricket has
// a column per target, `entryMode: "cricket"` and no `scoring`: `Cricket`
// scores it.

import Foundation

/// A scorecard as New tracker's draft takes it.
public struct GameConfigDraft: Sendable, Hashable {
    public var format: GameFormat
    /// `.cricket`, or nil for a plain scorecard.
    public var entryMode: GameEntryMode?
    public var roundFields: [FieldDraftRow]
    public var rollups: [RollupDef]
    public var scoring: ScoringRule?
    public var resultMode: GameResultMode

    public init(format: GameFormat, entryMode: GameEntryMode? = nil, roundFields: [FieldDraftRow],
                rollups: [RollupDef] = [], scoring: ScoringRule? = nil, resultMode: GameResultMode) {
        self.format = format
        self.entryMode = entryMode
        self.roundFields = roundFields
        self.rollups = rollups
        self.scoring = scoring
        self.resultMode = resultMode
    }
}

/// One game of a type: `501`, `Tennis`.
public struct GameVariant: Sendable, Identifiable {
    public let id: String
    public let label: String
    public let blurb: String
    public let config: @Sendable (_ makeId: () -> String) -> GameConfigDraft

    public init(id: String, label: String, blurb: String,
                config: @escaping @Sendable (_ makeId: () -> String) -> GameConfigDraft) {
        self.id = id
        self.label = label
        self.blurb = blurb
        self.config = config
    }
}

/// A game type: `variants` to pick from, or a `config` of its own.
public struct GameTemplate: Sendable, Identifiable {
    public let id: String
    public let label: String
    public let blurb: String
    public let variants: [GameVariant]?
    public let config: (@Sendable (_ makeId: () -> String) -> GameConfigDraft)?

    public init(id: String, label: String, blurb: String, variants: [GameVariant]) {
        self.id = id
        self.label = label
        self.blurb = blurb
        self.variants = variants
        config = nil
    }

    public init(id: String, label: String, blurb: String,
                config: @escaping @Sendable (_ makeId: () -> String) -> GameConfigDraft) {
        self.id = id
        self.label = label
        self.blurb = blurb
        variants = nil
        self.config = config
    }
}

public enum GamePresets {
    /// `GAME_TEMPLATES`, in the order they are offered.
    public static let templates: [GameTemplate] = [
        GameTemplate(id: "custom", label: "Custom", blurb: "Build your own scorecard", config: score("score", "Score")),
        GameTemplate(id: "darts", label: "Darts", blurb: "501, Cricket & more", variants: [
            GameVariant(id: "darts-501", label: "501", blurb: "Points per visit", config: score("score", "Score")),
            GameVariant(id: "darts-301", label: "301", blurb: "Shorter game", config: score("score", "Score")),
            GameVariant(id: "darts-cricket", label: "Cricket", blurb: "Close 15–20 + bull", config: cricket),
            GameVariant(id: "darts-atc", label: "Around the Clock", blurb: "Hit 1→20 in order",
                        config: score("number", "Number reached", .last)),
        ]),
        GameTemplate(id: "racket", label: "Racket sports", blurb: "Tennis, table tennis…", variants: [
            GameVariant(id: "tennis", label: "Tennis", blurb: "Sets won", config: score("sets", "Sets")),
            GameVariant(id: "tabletennis", label: "Table tennis", blurb: "Games won", config: score("games", "Games")),
            GameVariant(id: "pickleball", label: "Pickleball", blurb: "Games won", config: score("games", "Games")),
            GameVariant(id: "badminton", label: "Badminton", blurb: "Games won", config: score("games", "Games")),
        ]),
        GameTemplate(id: "cards", label: "Card / board", blurb: "Points-based games", variants: [
            GameVariant(id: "rummy", label: "Rummy", blurb: "Total points", config: score("points", "Points")),
            GameVariant(id: "cribbage", label: "Cribbage", blurb: "First to 121", config: score("points", "Points")),
            GameVariant(id: "cards-generic", label: "Generic points", blurb: "Any point game",
                        config: score("points", "Points")),
        ]),
        GameTemplate(id: "golf", label: "Golf", blurb: "Strokes vs par", variants: [
            GameVariant(id: "golf-18", label: "18 holes", blurb: "Full round", config: golf),
            GameVariant(id: "golf-9", label: "9 holes", blurb: "Short round", config: golf),
        ]),
    ]

    /// `toDraftRoundFields(fields)`: stored round columns (a preset's, which
    /// have no id) as rows to edit.
    public static func toDraftRoundFields(_ fields: [FieldDef], makeId: () -> String) -> [FieldDraftRow] {
        fields.map { field in
            let raw = field.raw
            // `f.rating || { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] }`
            let range = raw["rating"]?.objectValue ?? raw
            func end(_ key: String, _ fallback: JSONValue) -> JSONValue {
                range[key].flatMap { $0.isNull ? nil : $0 } ?? fallback
            }
            func words(_ v: JSONValue?) -> [String] { (v?.arrayValue ?? []).compactMap(\.stringValue) }
            func text(_ key: String) -> String? { Analytics.truthyString(raw[key]) }
            return FieldDraftRow(
                id: text("id") ?? makeId(), key: text("key") ?? "", label: text("label") ?? "",
                type: text("type") ?? "number", unit: text("unit") ?? "",
                scale: raw["scale"].flatMap { jsTruthy($0) ? $0 : nil } ?? 0,
                rating: FieldRating(min: end("min", 1), max: end("max", 5), labels: words(range["labels"])),
                vocabulary: words(raw["vocabulary"]), required: jsTruthy(raw["required"]))
        }
    }

    // MARK: The factories

    private static func column(_ key: String, _ label: String, _ makeId: () -> String) -> FieldDraftRow {
        FieldDraftRow(id: makeId(), key: key, label: label)
    }

    private static func rule(_ key: String, _ aggregation: ScoringAggregation, _ direction: String) -> ScoringRule {
        ScoringRule(raw: ["key": .string(key), "aggregation": .string(aggregation.rawValue),
                          "direction": .string(direction)])
    }

    /// One score column against someone, the higher total winning: `sum`
    /// adds the rounds up, `last` reads the latest ("sets won so far").
    private static func score(_ key: String, _ label: String, _ aggregation: ScoringAggregation = .sum)
        -> @Sendable (_ makeId: () -> String) -> GameConfigDraft {
        { makeId in
            GameConfigDraft(format: .versus, roundFields: [column(key, label, makeId)],
                            scoring: rule(key, aggregation, "high"), resultMode: .derived)
        }
    }

    /// Hole, strokes and par, the lower total winning.
    @Sendable private static func golf(_ makeId: () -> String) -> GameConfigDraft {
        GameConfigDraft(
            format: .solo,
            roundFields: [column("hole", "Hole", makeId), column("strokes", "Strokes", makeId),
                          column("par", "Par", makeId)],
            rollups: [RollupDef(raw: ["key": "vspar", "label": "vs Par", "expr": "strokes - par"])],
            scoring: rule("strokes", .sum, "low"), resultMode: .none)
    }

    /// A column of marks per target; `Cricket` closes, scores and decides.
    @Sendable private static func cricket(_ makeId: () -> String) -> GameConfigDraft {
        GameConfigDraft(format: .versus, entryMode: .cricket,
                        roundFields: Cricket.targets.map { column("n\($0)", String($0), makeId) }
                            + [column("bull", "Bull", makeId)],
                        resultMode: .derived)
    }
}
