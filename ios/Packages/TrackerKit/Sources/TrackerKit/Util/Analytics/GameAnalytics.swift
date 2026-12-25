// The games part of `src/utils/analytics.js` (docs/ios/port/04-utils-core.md
// §1.10, §2.8.2, §3.4; vectors §5.10): a match's total from its rounds by
// the tracker's `scoring`, who won, which matches are finished, and the
// win, loss and draw tally, head to head and the score series over them.
// The scorecard's own words and figures are `Game` (`utils/game.js`).
//
// A match is read as the JS reads its record: from the raw JSON, so a
// scoring rule or a field of another type reads as JS reads it, unlike the
// typed lenses. A `scoring.aggregation` or `direction` the lexicon doesn't
// know is a sum and a low score winning, where `ScoringRule`'s
// `effectiveAggregation` and `effectiveDirection` would read nil as the
// default. Where the JS throws a TypeError on a record no writer makes
// (`fields` or `rounds` that can't be searched or walked, an opponent that
// isn't a string), the match or the round gives nothing.

import Foundation

/// Whose total `GameAnalytics.sessionTotal` reads: each round's `fields`
/// (mine) or `oppFields` (the opponent's).
public enum MatchSide: String, Sendable {
    case mine, opp
}

/// One opponent's record in `headToHead`; `""` for matches with none.
public struct HeadToHeadRow: Sendable, Hashable {
    public var opponent: String
    public var wins: Int
    public var losses: Int
    public var draws: Int
    public var games: Int

    public init(opponent: String, wins: Int, losses: Int, draws: Int, games: Int) {
        self.opponent = opponent
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.games = games
    }
}

/// A result's share of `winLossRecord`: `pct` is 0…1 of the matches with a
/// result.
public struct ResultShare: Sendable, Hashable {
    public var label: GameResult
    public var count: Int
    public var pct: Double

    public init(label: GameResult, count: Int, pct: Double) {
        self.label = label
        self.count = count
        self.pct = pct
    }
}

/// The games helpers of `analytics.js`. Pure; real numbers.
public enum GameAnalytics {
    /// `gameSessionTotal(session, scoring, { side, scale })`: one side's
    /// total over a match's rounds, by `scoring`. A `count` is how many
    /// rounds there are; otherwise each round's value for `scoring.key`
    /// (real at `scale`; a round without one is skipped) is summed, averaged
    /// (`mean`) or the last taken (`last`). nil with no key, or no round
    /// holding a value.
    public static func sessionTotal(_ s: EntryValue, scoring: ScoringRule?, side: MatchSide = .mine,
                                    scale: Int = 0) -> Double? {
        // `session.value.rounds || []`: the callers pass the record.
        let rounds = jsTruthy(s.raw["rounds"]) ? s.raw["rounds"] : nil
        let aggregation = scoring?.raw["aggregation"]
        if Units.isString(aggregation, "count") { return length(of: rounds) }
        guard let key = scoring?.raw["key"], jsTruthy(key) else { return nil }
        let list: [JSONValue]
        switch rounds {
        case .array(let items)?: list = items
        case nil, .string?: list = [] // a string iterates characters, none a round
        default: return nil
        }
        var values: [Double] = []
        for round in list {
            let bag = round.objectValue?[side == .opp ? "oppFields" : "fields"]
            if let v = roundFieldReal(bag, key: key, scale: scale) { values.append(v) }
        }
        guard let last = values.last else { return nil }
        if Units.isString(aggregation, "last") { return last }
        let sum = values.reduce(0, +)
        return Units.isString(aggregation, "mean") ? sum / Double(values.count) : sum
    }

    /// `deriveGameResult(session, scoring, { scale })`: my total against the
    /// opponent's. Equal totals draw; otherwise the higher wins, unless
    /// `scoring.direction` is set and isn't `"high"`. nil with no key or a
    /// side with no total (a solo match).
    public static func deriveResult(_ s: EntryValue, scoring: ScoringRule?, scale: Int = 0) -> GameResult? {
        guard let scoring, jsTruthy(scoring.raw["key"]),
              let mine = sessionTotal(s, scoring: scoring, side: .mine, scale: scale),
              let opp = sessionTotal(s, scoring: scoring, side: .opp, scale: scale) else { return nil }
        if mine == opp { return .draw }
        let direction = scoring.raw["direction"]
        let higherWins = !jsTruthy(direction) || Units.isString(direction, "high")
        return (mine > opp) == higherWins ? .win : .loss
    }

    /// `isFinishedMatch(session)`: it has a result or an end.
    public static func isFinishedMatch(_ s: EntryValue) -> Bool {
        jsTruthy(s.raw["result"]) || jsTruthy(s.raw["endedAt"])
    }

    /// `winLossRecord(entries)`: how many entries say `win`, `loss` and
    /// `draw`, in that order, leaving out a result none has. It reads every
    /// entry with a result, finished or not.
    public static func winLossRecord(_ e: [EntryRef]) -> [ResultShare] {
        var counts: [GameResult: Int] = [:]
        var total = 0
        for entry in e {
            guard case .string(let raw)? = entry.value["result"],
                  let result = [GameResult.win, .loss, .draw].first(where: { $0.rawValue.utf8.elementsEqual(raw.utf8) })
            else { continue }
            counts[result, default: 0] += 1
            total += 1
        }
        return [GameResult.win, .loss, .draw].compactMap { result in
            guard let count = counts[result], count > 0 else { return nil }
            return ResultShare(label: result, count: count, pct: Double(count) / Double(total))
        }
    }

    /// `headToHead(entries)`: the finished matches by opponent (trimmed;
    /// `""` for none), most played first, then by name.
    public static func headToHead(_ e: [EntryRef]) -> [HeadToHeadRow] {
        var rows: [HeadToHeadRow] = []
        var index: [CodeUnits: Int] = [:]
        for entry in e where isFinishedMatch(EntryValue(raw: entry.value)) {
            let raw = entry.value["opponent"]
            let opponent: String
            switch raw {
            case .string(let name)?: opponent = JSText.trim(name)
            case let other: guard !jsTruthy(other) else { continue }; opponent = ""
            }
            let key = CodeUnits(opponent)
            let i: Int
            if let found = index[key] {
                i = found
            } else {
                i = rows.count
                index[key] = i
                rows.append(HeadToHeadRow(opponent: opponent, wins: 0, losses: 0, draws: 0, games: 0))
            }
            rows[i].games += 1
            let result = entry.value["result"]
            if Units.isString(result, "win") {
                rows[i].wins += 1
            } else if Units.isString(result, "loss") {
                rows[i].losses += 1
            } else if Units.isString(result, "draw") {
                rows[i].draws += 1
            }
        }
        return rows.stableSorted { a, b in
            a.games != b.games ? a.games > b.games : jsLocaleCompare(a.opponent, b.opponent) < 0
        }
    }

    /// `sessionScoreSeries(entries, scoring, { scale })`: my total for each
    /// dated finished match, by date: its stored `value` (real at `scale`)
    /// when it has one, else worked out from its rounds; a match with
    /// neither is left out.
    public static func sessionScoreSeries(_ e: [EntryRef], scoring: ScoringRule?, scale: Int = 0) -> [DayValue] {
        var out: [DayValue] = []
        for entry in e {
            let match = EntryValue(raw: entry.value)
            guard isFinishedMatch(match), case .string(let date)? = entry.value["date"] else { continue }
            let stored = entry.value["value"]
            let total = Units.isNullish(stored)
                ? sessionTotal(match, scoring: scoring, side: .mine, scale: scale)
                : fromStored(Analytics.numberOr0(stored), scale: scale)
            guard let total else { continue }
            out.append(DayValue(date: date, value: total))
        }
        return out.stableSorted { Analytics.keyOrder($0.date!, $1.date!) < 0 }
    }

    // MARK: Pieces

    /// `roundFieldReal(fieldValues, key, scale)`: the first field whose key
    /// is `key` (`===`), real at `scale`; nil when it has no value.
    static func roundFieldReal(_ bag: JSONValue?, key: JSONValue, scale: Int) -> Double? {
        guard let fields = Analytics.rowFields(bag),
              let field = fields.first(where: { Units.jsSame($0.objectValue?["key"], key) })?.objectValue,
              !Units.isNullish(field["value"]) else { return nil }
        return fromStored(Analytics.numberOr0(field["value"]), scale: scale)
    }

    /// `rounds.length` on the rounds value: an array's count, a string's code
    /// units, an object's own numeric `length`; nil (`undefined`) for the rest.
    static func length(of rounds: JSONValue?) -> Double? {
        switch rounds {
        case nil: 0
        case .array(let items)?: Double(items.count)
        case .string(let s)?: Double(JSText.utf16Count(s))
        case .object(let o)?:
            switch o["length"] {
            case .int(let n)?: Double(n)
            case .double(let d)?: d
            default: nil
            }
        default: nil
        }
    }
}
