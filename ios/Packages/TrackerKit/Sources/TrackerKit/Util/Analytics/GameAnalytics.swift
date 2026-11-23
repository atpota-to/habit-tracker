// The game helpers of utils/analytics.js (04 §1.10, §2.8.2): a match's
// total, its result, and the tallies over a tracker's matches.
//
// A match is an entry whose `rounds` each hold the player's cells (`fields`)
// and, in a versus game, the opponent's (`oppFields`). The tracker's
// `scoring` names the round column that makes a match's total, how the
// rounds combine, and whether the higher total wins. Totals are real
// numbers.
//
// The JS takes a session as an entry or as its bare value; here it is the
// entry's value (`entry.entry`). The scoring is read from its raw object,
// as the JS reads it: an `aggregation` that is no known word adds the
// rounds up, and a `direction` that is any word but `high` means the lower
// total wins. `rounds`, `fields` and `oppFields` that are not lists read as
// empty (the JS throws on most of those).

/// Whose total: the player's, or the opponent's.
public enum MatchSide: String, Sendable, CaseIterable {
    case mine, opp
}

/// One opponent's record against the player.
public struct HeadToHeadRow: Sendable, Hashable {
    /// The opponent's name, trimmed; `""` gathers the matches with none.
    public var opponent: String
    public var wins: Int
    public var losses: Int
    public var draws: Int
    /// Every finished match, with or without a result.
    public var games: Int

    public init(opponent: String, wins: Int, losses: Int, draws: Int, games: Int) {
        self.opponent = opponent
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.games = games
    }
}

/// One result's share of the matches that have a result.
public struct ResultShare: Sendable, Hashable {
    public var label: GameResult
    public var count: Int
    /// 0...1.
    public var pct: Double

    public init(label: GameResult, count: Int, pct: Double) {
        self.label = label
        self.count = count
        self.pct = pct
    }
}

public enum GameAnalytics {
    /// `gameSessionTotal`: one side's total for a match, or nil when there
    /// is nothing to score: no scoring key, or no round with that column.
    ///
    /// `count` is the number of rounds, whatever they hold and with or
    /// without a key. `last` is the last round that has the column, `mean`
    /// their mean, and anything else their sum. `scale` is the scored
    /// column's.
    public static func sessionTotal(_ s: EntryValue, scoring: ScoringRule?, side: MatchSide = .mine, scale: Int = 0) -> Double? {
        let rounds = s.raw["rounds"]?.arrayValue ?? []
        let key = scoring?.raw["key"]
        let written = scoring?.raw["aggregation"]
        let aggregation = jsTruthy(written) ? written?.stringValue : "sum"
        if aggregation == "count" { return Double(rounds.count) }
        guard jsTruthy(key) else { return nil }

        var values: [Double] = []
        for round in rounds {
            let cells = round.objectValue?[side == .opp ? "oppFields" : "fields"]?.arrayValue ?? []
            // roundFieldReal: the first cell of that key, when it holds a value.
            let cell = cells.first { MetricMath.strictEquals($0.objectValue?["key"], key) }
            guard let value = cell?.objectValue?["value"], !value.isNull else { continue }
            values.append(fromStored(MetricMath.numberOrZero(value), scale: scale))
        }
        guard let last = values.last else { return nil }
        switch aggregation {
        case "last": return last
        case "mean": return values.reduce(0, +) / Double(values.count)
        default: return values.reduce(0, +)
        }
    }

    /// `deriveGameResult`: the match's result from the two totals, or nil
    /// when it cannot be told: no scoring key, or a side with no total (a
    /// solo game has no opponent's).
    public static func deriveResult(_ s: EntryValue, scoring: ScoringRule?, scale: Int = 0) -> GameResult? {
        guard let scoring, jsTruthy(scoring.raw["key"]),
              let mine = sessionTotal(s, scoring: scoring, side: .mine, scale: scale),
              let opp = sessionTotal(s, scoring: scoring, side: .opp, scale: scale)
        else { return nil }
        if mine == opp { return .draw }
        // (scoring.direction || 'high') === 'high'
        let direction = scoring.raw["direction"]
        let higherWins = !jsTruthy(direction) || direction?.stringValue == "high"
        return (mine > opp) == higherWins ? .win : .loss
    }

    /// `isFinishedMatch`: the match has a `result` or an `endedAt`.
    public static func isFinishedMatch(_ s: EntryValue) -> Bool {
        jsTruthy(s.raw["result"]) || jsTruthy(s.raw["endedAt"])
    }

    /// `winLossRecord`: how many wins, losses and draws, in that order, a
    /// result with none left out. `pct` is the share of the matches that
    /// have one of the three.
    public static func winLossRecord(_ e: [EntryRef]) -> [ResultShare] {
        var counts: [GameResult: Int] = [:]
        var total = 0
        for entry in e {
            guard let result = entry.value["result"]?.stringValue.flatMap(GameResult.init(rawValue:)) else { continue }
            counts[result, default: 0] += 1
            total += 1
        }
        return [GameResult.win, .loss, .draw].compactMap { result in
            guard let count = counts[result], count > 0 else { return nil }
            return ResultShare(label: result, count: count, pct: Double(count) / Double(total))
        }
    }

    /// `headToHead`: the finished matches by opponent, the most played
    /// first, then by name. Matches with no opponent gather under `""`.
    public static func headToHead(_ e: [EntryRef]) -> [HeadToHeadRow] {
        var by = JSStringMap<HeadToHeadRow>()
        for entry in e where isFinishedMatch(entry.entry) {
            let opponent = JSText.trim(entry.value["opponent"]?.stringValue ?? "")
            let result = entry.value["result"]?.stringValue
            by.update(opponent, default: HeadToHeadRow(opponent: opponent, wins: 0, losses: 0, draws: 0, games: 0)) { row in
                row.games += 1
                switch result {
                case "win": row.wins += 1
                case "loss": row.losses += 1
                case "draw": row.draws += 1
                default: break
                }
            }
        }
        return by.values.stableSorted { a, b in
            a.games != b.games ? a.games > b.games : jsLocaleCompare(a.opponent, b.opponent) < 0
        }
    }

    /// `sessionScoreSeries`: the player's total for each finished match with
    /// a date, sorted by date. The entry's own `value` when it has one (the
    /// total kept on the record), else the total worked out from its rounds;
    /// a match with neither is left out.
    public static func sessionScoreSeries(_ e: [EntryRef], scoring: ScoringRule?, scale: Int = 0) -> [DayValue] {
        var out: [DayValue] = []
        for entry in e where isFinishedMatch(entry.entry) {
            guard let date = entry.value["date"]?.stringValue else { continue }
            let total: Double?
            if let stored = entry.value["value"], !stored.isNull {
                total = fromStored(MetricMath.numberOrZero(stored), scale: scale)
            } else {
                total = sessionTotal(entry.entry, scoring: scoring, side: .mine, scale: scale)
            }
            if let total { out.append(DayValue(date: date, value: total)) }
        }
        return out.stableSorted { jsLocaleCompare($0.date ?? "", $1.date ?? "") < 0 }
    }
}
