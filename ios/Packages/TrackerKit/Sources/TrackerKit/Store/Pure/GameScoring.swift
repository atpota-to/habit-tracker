// What a match's record says of its rounds (docs/ios/port/02-store.md §2.12;
// `src/state/trackerStore.js#normalizeRound`, `#withGameTotal`,
// `#scoredResult`, `#stampResult`, `#withRounds`): the running total kept in
// `value` for a cheap chart, and the result a finished match is given. How a
// match is scored is `GameAnalytics` and `Cricket`; the scale of a score and
// the result mode are `GameModel.scoreScale` and `GameModel.resultModeOf`.

import Foundation

public enum GameScoring {
    /// A round in the lexicon's shape: my fields, and the opponent's when there
    /// are any. A value without a key is dropped.
    public static func normalizedRound(_ round: JSONObject?) -> JSONObject {
        func clean(_ bag: JSONValue?) -> [JSONValue] {
            (bag?.arrayValue ?? []).filter { field in
                field.objectValue.map { $0["key"] != nil && $0["key"] != .null } == true
            }
        }
        var out: JSONObject = ["fields": .array(clean(round?["fields"]))]
        let theirs = clean(round?["oppFields"])
        if !theirs.isEmpty { out["oppFields"] = .array(theirs) }
        return out
    }

    /// `record` with my total in `value`, at the scored column's scale: my
    /// points in cricket; none when no round has scored yet. A game with no
    /// scoring keeps what is there.
    public static func withTotal(_ tracker: TrackerRef, _ record: JSONObject) -> JSONObject {
        var out = record
        let match = EntryValue(raw: record)
        if GameModel.isCricket(tracker) {
            out["value"] = .int(Cricket.state(match).mine.points)
        } else if let scoring = GameModel.scoring(tracker), GameModel.hasKey(scoring) {
            let scale = GameModel.scoreScale(tracker)
            out["value"] = GameAnalytics.sessionTotal(match, scoring: scoring, side: .mine, scale: scale)
                .flatMap { toStored($0, scale: scale) }
                .map(JSONValue.int)
        }
        return out
    }

    /// The result the record's scores give, cricket's by its own rules; nil
    /// when they give none.
    public static func scoredResult(_ tracker: TrackerRef, _ record: JSONObject) -> GameResult? {
        let match = EntryValue(raw: record)
        if GameModel.isCricket(tracker) { return Cricket.deriveResult(match) }
        return GameAnalytics.deriveResult(match, scoring: GameModel.scoring(tracker),
                                          scale: GameModel.scoreScale(tracker))
    }

    /// A finished record with its result: the one picked, else the scores' when
    /// the game's results are theirs to give.
    public static func stamped(_ tracker: TrackerRef, _ record: JSONObject, picked: GameResult? = nil) -> JSONObject {
        var out = record
        let derived = JSText.utf8Equal(GameModel.resultModeOf(tracker), "derived")
        if let result = picked ?? (derived ? scoredResult(tracker, record) : nil) {
            out["result"] = .string(result.rawValue)
        }
        return out
    }

    /// `match` with other rounds. The total follows, and so does the result of
    /// a finished match that had it from its scores: a correction to last
    /// week's rounds must not leave the old Won in the record. A result picked
    /// against the scores stays as it was.
    public static func withRounds(_ tracker: TrackerRef, _ match: JSONObject, rounds: [JSONValue]) -> JSONObject {
        var record = match
        record["rounds"] = .array(rounds)
        record = withTotal(tracker, record)
        let finished = jsTruthy(match["endedAt"]) || jsTruthy(match["result"])
        guard finished, JSText.utf8Equal(GameModel.resultModeOf(tracker), "derived") else { return record }
        if jsTruthy(match["result"]) {
            guard let scored = scoredResult(tracker, match),
                  Units.isString(match["result"], scored.rawValue) else { return record }
        }
        record["result"] = nil
        return stamped(tracker, record)
    }
}
