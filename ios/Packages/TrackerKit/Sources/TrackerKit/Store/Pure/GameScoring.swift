// trackerStore.js's game scoring helpers (02 §2.9 "Game (helpers)", §3.1):
// what the store writes onto a match as its rounds change and as it ends.
//
// A match is an entry whose `rounds` each hold the player's cells (`fields`)
// and, in a versus game, the opponent's (`oppFields`). The store keeps the
// player's scored total on the match as `value` (a scaled integer, for cheap
// chart and leaderboard reads) and, once the match is over, its `result`.
// Every helper reads the tracker it is handed, not the store's copy, as the
// JS does.
//
// The game.js readers the store's own copies equal are used as they are:
// `scoringScale` is `GameModel.scoreScale` (game.js#scoreScale reads the same
// `scoring.key`, `aggregation` and round column) and `resultMode` is
// `GameModel.resultModeOf`.

/// The store's game scoring, each the trackerStore.js helper of the same
/// name. Pure: a record in, a record out.
public enum GameScoring {
    /// trackerStore.js#scoringScale: the decimals of the round column the
    /// scoring totals, 0 for a count of rounds or with no scoring key.
    public static func scoringScale(_ tracker: TrackerRef) -> Int {
        GameModel.scoreScale(tracker)
    }

    /// trackerStore.js#isCricket: the tracker scores darts Cricket.
    public static func isCricket(_ tracker: TrackerRef) -> Bool {
        GameModel.isCricketGame(tracker)
    }

    /// trackerStore.js#resultModeOf: the tracker's own `resultMode` (its
    /// text, whatever it says), else `derived` for a game against someone
    /// and `none` solo.
    public static func resultMode(_ tracker: TrackerRef) -> String {
        GameModel.resultModeOf(tracker)
    }

    /// trackerStore.js#normalizeRound: a round as the lexicon has it,
    /// `{ fields, oppFields? }`. A cell is kept when it is an object whose
    /// `key` is there and not `null`; anything else in the list (a number,
    /// a string, `null`, a list) is dropped, and a `fields` or `oppFields`
    /// that is not a list reads as empty. `oppFields` is left out when
    /// nothing of it is kept. Every other key of the round is dropped.
    public static func normalizeRound(_ round: JSONObject?) -> JSONObject {
        var out: JSONObject = ["fields": .array(clean(round?["fields"]))]
        let opp = clean(round?["oppFields"])
        if !opp.isEmpty { out["oppFields"] = .array(opp) }
        return out
    }

    /// trackerStore.js#withGameTotal: the record with the player's scored
    /// total as `value`.
    ///
    /// A Cricket game always writes its points (0 before any). Otherwise,
    /// with a scoring key, `value` is the total (`GameAnalytics.sessionTotal`
    /// of the player's side) stored at the scored column's scale, and the
    /// key is taken off when there is nothing to total. With no scoring key
    /// `value` is left as it was.
    public static func withGameTotal(_ tracker: TrackerRef, _ record: JSONObject) -> JSONObject {
        var out = record
        if isCricket(tracker) {
            out["value"] = TrackerStore.number(Cricket.state(EntryValue(raw: record)).mine.points)
            return out
        }
        let scoring = GameModel.scoringRule(tracker)
        guard jsTruthy(scoring?.raw["key"]) else { return out }
        let scale = scoringScale(tracker)
        if let real = GameAnalytics.sessionTotal(EntryValue(raw: record), scoring: scoring, side: .mine, scale: scale) {
            out["value"] = stored(real, scale: scale)
        } else {
            out["value"] = nil
        }
        return out
    }

    /// trackerStore.js#scoredResult: the result the record's scores give
    /// (Cricket by its own rules), or nil when they give none.
    public static func scoredResult(_ tracker: TrackerRef, _ record: JSONObject) -> GameResult? {
        if isCricket(tracker) { return Cricket.deriveResult(EntryValue(raw: record)) }
        return GameAnalytics.deriveResult(EntryValue(raw: record), scoring: GameModel.scoringRule(tracker), scale: scoringScale(tracker))
    }

    /// trackerStore.js#stampResult: the record with its `result` set.
    ///
    /// `explicit` is the result the caller picked. With none (nil) and the
    /// tracker's mode `derived`, the scores decide. `result` is written only
    /// when that is `win`, `loss` or `draw`; anything else (no result, a
    /// word the lexicon does not know) leaves the record's `result` as it
    /// was, as the JS does, without deriving one.
    public static func stampResult(_ tracker: TrackerRef, _ record: JSONObject, explicit: String? = nil) -> JSONObject {
        var out = record
        var result = explicit
        if result == nil, resultMode(tracker) == "derived" { result = scoredResult(tracker, record)?.rawValue }
        if let result, GameResult(rawValue: result) != nil { out["result"] = .string(result) }
        return out
    }

    /// trackerStore.js#withRounds: the match `current` with its rounds
    /// replaced, the total following them.
    ///
    /// On a finished match (it has an `endedAt` or a `result`) whose mode
    /// is `derived`, the result follows the scores too, when it came from
    /// them: when it is the one the old rounds gave, or there is none. A
    /// result that differs from what the old rounds gave was picked by hand
    /// and stays. `endedAt` and the day are left as they were: a correction
    /// is not a new match.
    public static func withRounds(_ tracker: TrackerRef, current: JSONObject, rounds: [JSONValue]) -> JSONObject {
        var held = current
        held["rounds"] = .array(rounds)
        var record = withGameTotal(tracker, held)
        let finished = jsTruthy(current["endedAt"]) || jsTruthy(current["result"])
        guard finished, resultMode(tracker) == "derived" else { return record }
        // `cur.value.result && cur.value.result !== scoredResult(tracker, cur.value)`
        if jsTruthy(current["result"]),
           !jsStrictEquals(current["result"], scoredResult(tracker, current).map { .string($0.rawValue) }) {
            return record
        }
        record["result"] = nil
        return stampResult(tracker, record)
    }

    // MARK: Private

    /// `clean(arr)`: the objects of a list whose `key` is there and not
    /// `null` (`f && f.key != null`).
    private static func clean(_ value: JSONValue?) -> [JSONValue] {
        (value?.arrayValue ?? []).filter { item in
            guard let key = item.objectValue?["key"] else { return false }
            return !key.isNull
        }
    }

    /// `toStored(real, scale)`: the total as the record stores it. A total
    /// past what an `Int` holds (or not a finite number) is kept as the
    /// double the JS's `Math.round` makes of it, which JSON writes as the
    /// JS does (`null` for one that is not finite).
    private static func stored(_ real: Double, scale: Int) -> JSONValue {
        if let whole = toStored(real, scale: scale) { return .int(whole) }
        return .double(jsRound(real * Scale.pow10[Scale.clamp(scale)]))
    }
}
