import Foundation
import Testing
import TrackerKit

/// Reads the `js-games-*.json` fixtures: inputs and what the web's own
/// `cricket.js`, `game.js`, `gameScorecard.js` and `constants/gamePresets.js`
/// answered for them, written by `ios/Tools/trackerkit-data/games.mjs`
/// (Fixtures/README.md). Not a suite; `CricketTests`, `GameTests` and
/// `GameScorecardTests` run every row.
enum JSGamesFixture {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSLevelingDatasetFixture

    static let enUS = Locale(identifier: "en_US")
    static let deDE = Locale(identifier: "de_DE")

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in `TRACKERKIT_GAMES_FIXTURES`
    /// and that folder holds the file, it is read from there: a larger run
    /// of the same exporter, kept outside the repository (the README says
    /// how one is made).
    static func load(_ name: String) throws -> JSONObject {
        var url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        if let folder = larger {
            let other = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: other.path) { url = other }
        }
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    private static var larger: String? {
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_GAMES_FIXTURES"], !folder.isEmpty else { return nil }
        return folder
    }

    /// Says how many rows a suite compared, when the fixtures are a larger
    /// run: the count is what such a run is for.
    static func note(_ what: String, _ rows: Mismatches) {
        guard larger != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    // MARK: - Records

    /// A game tracker of the test account from the fixtures' `{ k, v }`.
    static func tracker(_ row: JSONValue?) throws -> TrackerRef {
        let row = try F.object(row)
        return JSGoalsFixture.tracker("game", try F.object(row["v"]), rkey: try F.string(row["k"]))
    }

    /// Entries from `{ rkey, value }`.
    static func entries(_ list: JSONValue?) throws -> [EntryRef] {
        try X.entries(list)
    }

    /// The entry `e` with only its first `k` rounds, as the exporter plays a
    /// match round by round.
    static func prefix(_ e: EntryRef, _ k: Int) -> EntryRef {
        var out = e
        out.value["rounds"] = .array(Array((e.value["rounds"]?.arrayValue ?? []).prefix(k)))
        return out
    }

    /// Round columns as a record holds them: the items that are objects.
    static func columns(_ value: JSONValue?) -> [FieldDef] {
        (value?.arrayValue ?? []).compactMap(\.objectValue).map(FieldDef.init(raw:))
    }

    /// Cells as a record holds them: the items that are objects.
    static func cells(_ value: JSONValue?) -> [FieldValue]? {
        value?.arrayValue.map { $0.compactMap(\.objectValue).map(FieldValue.init(raw:)) }
    }

    /// A round from its JSON; nil for `null`.
    static func round(_ value: JSONValue?) -> GameRound? {
        value?.objectValue.map(GameRound.init(raw:))
    }

    // MARK: - The form

    /// A side of a draft: text as text, a flag as a flag.
    static func side(_ value: JSONValue?) throws -> [String: RowDraftValue] {
        var out: [String: RowDraftValue] = [:]
        for (key, raw) in (value?.objectValue ?? [:]) {
            switch raw {
            case .string(let text): out[key] = .text(text)
            case .bool(let flag): out[key] = .flag(flag)
            default: throw F.Problem(description: "a draft holds \(raw) under \(key)")
            }
        }
        return out
    }

    static func draft(_ value: JSONValue?) throws -> RoundDraft {
        let object = try F.object(value)
        return RoundDraft(mine: try side(object["mine"]), opp: try side(object["opp"]))
    }

    /// A draft as JSON, to compare with the JS's.
    static func json(_ d: RoundDraft) -> JSONValue {
        func side(_ s: [String: RowDraftValue]) -> JSONValue {
            .object(s.mapValues {
                switch $0 {
                case .text(let text): .string(text)
                case .flag(let flag): .bool(flag)
                }
            })
        }
        return ["mine": side(d.mine), "opp": side(d.opp)]
    }

    /// An editor row as the JS writes one.
    static func json(_ row: FieldDraftRow) -> JSONValue {
        [
            "id": .string(row.id), "key": .string(row.key), "label": .string(row.label), "type": .string(row.type), "unit": .string(row.unit),
            "scale": row.scale,
            "rating": ["min": row.rating.min, "max": row.rating.max, "labels": .array(row.rating.labels.map(JSONValue.string))],
            "vocabulary": .array(row.vocabulary.map(JSONValue.string)), "required": .bool(row.required),
        ]
    }

    /// A template's draft settings as the JS's `config()` makes them, the
    /// keys it leaves out left out.
    static func json(_ c: GameConfigDraft) -> JSONValue {
        var out: JSONObject = ["format": .string(c.format.rawValue), "roundFields": .array(c.roundFields.map(json)),
                               "rollups": .array(c.rollups.map(\.json)), "resultMode": .string(c.resultMode.rawValue)]
        if let mode = c.entryMode { out["entryMode"] = .string(mode.rawValue) }
        if let scoring = c.scoring { out["scoring"] = scoring.json }
        return .object(out)
    }

    /// A row maker for `makeId`: `#1`, `#2`, … in the order asked, as the
    /// exporter writes the ids the JS made.
    final class Minter: @unchecked Sendable {
        private(set) var count = 0
        func next() -> String {
            count += 1
            return "#\(count)"
        }
    }

    // MARK: - Numbers

    /// A number as the exporter's `num` spells one (`null` for none).
    static func num(_ value: Double?) -> JSONValue {
        X.num(value)
    }
}
