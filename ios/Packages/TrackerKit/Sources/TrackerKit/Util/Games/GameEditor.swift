// A game's scorecard settings (docs/ios/port/12-screens-trackers.md §10.5.4;
// `src/screens/tracker/settings/GameEditor.jsx`): what to start from, whether
// it is played against someone, the score columns, which column adds up to
// the score, who wins, and who decides a match's result.
//
// Once matches exist the format and a cricket scorecard are fixed, and so is
// the column the score adds up: every match keeps its total from it. The rest
// stays open.

import Foundation

public struct GameEditor: Sendable {
    public let config: DraftConfig
    /// `matches` as recorded: 0 in New tracker, and before the first one.
    public let lock: GameLocks
    /// The stored score columns' keys, in settings.
    private let storedKeys: Set<String>

    public init(_ config: DraftConfig, matches: Int = 0, storedKeys: Set<String> = []) {
        self.config = config
        self.storedKeys = storedKeys
        let value: JSONObject = config.entryMode.map { ["entryMode": .string($0)] } ?? [:]
        lock = Scorecard.gameLocks(TrackerRef(uri: "", rkey: "", collection: "to.atpota.tracker.game", value: value), count: matches)
    }

    // MARK: - Start from

    /// `TEMPLATE_OPTIONS`: a game with variants as "Darts: 501".
    public static let templates: [SelectOption] = GamePresets.templates.flatMap { t in
        t.variants.map { $0.map { SelectOption($0.id, "\(t.label): \($0.label)") } } ?? [SelectOption(t.id, t.label)]
    }

    /// What Start from says until one is picked.
    public static let custom = "custom"

    /// The one picked, which stays while its scorecard is edited.
    public var template: String { config.templateId ?? Self.custom }

    /// A template's scorecard in place of the whole one; nil for one that
    /// isn't offered.
    public static func start(from id: String, makeId: () -> String) -> DraftConfig? {
        let template = GamePresets.templates.first { $0.id == id }
        let variant = GamePresets.templates.lazy.compactMap(\.variants).joined().first { $0.id == id }
        guard let card = template?.config?(makeId) ?? variant?.config(makeId) else { return nil }
        var out = DraftConfig()
        out.format = card.format
        out.entryMode = card.entryMode?.rawValue
        out.roundFields = card.roundFields
        out.rollups = card.rollups.isEmpty ? nil : card.rollups.map {
            RollupDraftRow(id: makeId(), key: jsString($0.raw["key"]), label: jsString($0.raw["label"]), expr: jsString($0.raw["expr"]))
        }
        out.scoring = card.scoring
        out.resultMode = card.resultMode
        out.templateId = id
        return out
    }

    // MARK: - Played

    public static let formats = [SelectOption(GameFormat.versus.rawValue, "Against someone"), SelectOption(GameFormat.solo.rawValue, "On my own")]

    public var format: GameFormat { config.format == .solo ? .solo : .versus }
    public var cricket: Bool { config.entryMode == GameEntryMode.cricket.rawValue }

    /// The read row's value once matches exist.
    public var playedWords: String {
        cricket ? "Darts cricket, against someone" : format == .solo ? "On my own" : "Against someone"
    }

    /// A result worked out from the scores needs someone to score against, so
    /// another format can change who decides.
    public func played(_ next: GameFormat) -> DraftConfig {
        var out = config
        out.format = next
        let modes = Scorecard.resultModes(format: next.rawValue).map(\.value)
        if !modes.contains(where: { $0 == config.resultMode?.rawValue }) { out.resultMode = modes.first.flatMap(GameResultMode.init) }
        return out
    }

    // MARK: - The score columns

    /// The scored column keeps its place while it is there, else the first
    /// number one takes it; none, and nothing is scored.
    public func columns(_ rows: [FieldDraftRow]) -> DraftConfig {
        var out = config
        out.roundFields = rows
        let kept = scoringKey.flatMap { key in Self.keys(rows).contains { JSText.utf8Equal($0, key) } ? key : nil }
        out.scoring = (kept ?? Self.firstKey(rows)).map { scoring(key: $0) }
        return out
    }

    public var scoreOptions: [SelectOption] {
        Scorecard.scoreFieldOptions(config.roundFields ?? []).map { SelectOption($0.value, $0.label) }
    }

    /// The column whose figures make the score, when it can.
    private var scored: SelectOption? {
        scoringKey.flatMap { key in scoreOptions.first { JSText.utf8Equal($0.value, key) } }
    }

    /// The key of the column that can't be removed: matches are scored by it.
    public var keptKey: String? {
        guard lock.format, let key = scored?.value, storedKeys.contains(key) else { return nil }
        return key
    }

    public enum ScoreRow: Sendable, Hashable {
        /// "The score adds up" · its name, and why it is fixed.
        case fixed(name: String, note: String)
        case choose(value: String, options: [SelectOption])
    }

    /// The score adds up; nil with one column, where there is nothing to
    /// choose or remove.
    public var scoreRow: ScoreRow? {
        if keptKey != nil {
            guard (config.roundFields ?? []).count > 1 else { return nil }
            return .fixed(name: scored?.label ?? "", note: "Fixed once you play: \(lock.count) \(lock.count == 1 ? "match is" : "matches are") scored with it.")
        }
        let options = scoreOptions
        guard options.count > 1 else { return nil }
        return .choose(value: scoringKey ?? options[0].value, options: options)
    }

    public func scores(with key: String) -> DraftConfig {
        var out = config
        out.scoring = scoring(key: key)
        return out
    }

    // MARK: - Who wins, and who decides

    /// Who wins is asked once a column can be scored.
    public var asksWhoWins: Bool { !cricket && !scoreOptions.isEmpty }
    public static let winners = [SelectOption(ScoringDirection.high.rawValue, "Highest score"), SelectOption(ScoringDirection.low.rawValue, "Lowest score")]
    public var winner: ScoringDirection { config.scoring?.direction == .low ? .low : .high }

    public func wins(_ direction: ScoringDirection) -> DraftConfig {
        guard let key = scoringKey ?? Self.firstKey(config.roundFields ?? []) else { return config }
        var out = config
        out.scoring = scoring(key: key)
        out.scoring?.raw["direction"] = .string(direction.rawValue)
        return out
    }

    public var deciders: [SelectOption] { Scorecard.resultModes(format: format.rawValue).map { SelectOption($0.value, $0.label) } }
    public var decider: String { Scorecard.draftResultMode(format: config.format?.rawValue, resultMode: config.resultMode?.rawValue) }

    // MARK: - Words

    public static let scoreTitle = "The score adds up"
    public static let winnerTitle = "Who wins"
    public static let deciderTitle = "Who decides the result"
    /// Under who decides, once matches exist.
    public static let pastResults = "Past results stay as they were recorded."
    public static let cricketNote = "Cricket keeps its own scorecard: 20 down to 15, and the bull. Three marks close a number."

    // MARK: - The rule

    private var scoringKey: String? { Analytics.truthyString(config.scoring?.raw["key"]) }

    /// `{ aggregation: 'sum', direction: 'high', ...scoring, key }`.
    private func scoring(key: String) -> ScoringRule {
        var raw: JSONObject = ["aggregation": "sum", "direction": "high"]
        raw.merge(config.scoring?.raw ?? [:]) { $1 }
        raw["key"] = .string(key)
        return ScoringRule(raw: raw)
    }

    private static func keys(_ rows: [FieldDraftRow]) -> [String] {
        DatasetSchema.serializeFields(rows, system: .metric).map { jsString($0.raw["key"]) }
    }

    /// The first column with a figure to add up (a yes or no has none).
    private static func firstKey(_ rows: [FieldDraftRow]) -> String? {
        DatasetSchema.serializeFields(rows, system: .metric).first { ["number", "rating", "duration"].contains($0.raw["type"]?.stringValue) }
            .map { jsString($0.raw["key"]) }
    }
}
