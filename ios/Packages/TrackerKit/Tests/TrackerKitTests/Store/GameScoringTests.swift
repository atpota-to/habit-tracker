// What a match's record says of its rounds (docs/ios/port/02-store.md §2.12).
// Computed with Node from `trackerStore.js`'s own `normalizeRound`,
// `withGameTotal`, `scoredResult`, `stampResult` and `withRounds`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GameScoringTests {
    typealias V = StoreVectors

    private func game(_ json: String) -> TrackerRef {
        V.row("game", "g", V.object(json))
    }

    private static let versus = #"{"format":"versus","scoring":{"key":"pts","aggregation":"sum"},"roundFields":[{"key":"pts","scale":1}]}"#
    private static let solo = #"{"format":"solo","scoring":{"key":"pts","aggregation":"sum"},"roundFields":[{"key":"pts"}]}"#
    private static let cricket = #"{"format":"versus","entryMode":"cricket"}"#

    private func round(_ mine: Int, _ theirs: Int) -> JSONValue {
        ["fields": [["key": "pts", "value": .int(mine)]], "oppFields": [["key": "pts", "value": .int(theirs)]]]
    }

    /// Mine 165, theirs 175.
    private var rounds: JSONValue { [round(105, 95), round(60, 80)] }

    @Test func aRound() {
        #expect(GameScoring.normalizedRound(V.object(
            #"{"fields":[{"key":"a","value":1},null,{"value":2},{"key":null}],"oppFields":[{"value":1}],"extra":1}"#))
            == ["fields": [["key": "a", "value": 1]]])
        #expect(GameScoring.normalizedRound(nil) == ["fields": []])
        #expect(GameScoring.normalizedRound(["oppFields": [["key": "a"]]]) == ["fields": [], "oppFields": [["key": "a"]]])
    }

    @Test func total() {
        func value(_ tracker: String, _ rounds: JSONValue) -> JSONValue? {
            GameScoring.withTotal(game(tracker), ["value": 7, "rounds": rounds])["value"]
        }
        #expect(value(Self.versus, rounds) == 165 && value(Self.solo, rounds) == 165)
        #expect(value(Self.versus, []) == nil, "nothing scored yet")
        let count = #"{"scoring":{"key":"pts","aggregation":"count"},"roundFields":[{"key":"pts","scale":2}]}"#
        #expect(value(count, rounds) == 2 && value(count, []) == 0)
        #expect(value(#"{"format":"versus"}"#, rounds) == 7, "no scoring: what is there stays")
    }

    @Test func result() {
        let match: JSONObject = ["rounds": rounds]
        #expect(GameScoring.scoredResult(game(Self.versus), match) == .loss)
        #expect(GameScoring.scoredResult(game(#"{"format":"versus"}"#), match) == nil)
        func stamp(_ tracker: String, _ picked: GameResult? = nil) -> JSONValue? {
            GameScoring.stamped(game(tracker), match, picked: picked)["result"]
        }
        #expect(stamp(Self.versus) == "loss" && stamp(Self.versus, .draw) == "draw")
        #expect(stamp(Self.solo) == nil, "a solo game's results are not its scores' to give")
        #expect(stamp(#"{"resultMode":"manual","scoring":{"key":"pts"},"roundFields":[{"key":"pts"}]}"#) == nil)
        #expect(stamp(Self.solo, .win) == "win")
    }

    /// Correcting a finished match's rounds.
    @Test func otherRounds() {
        func with(_ tracker: String, _ match: JSONObject, _ rounds: JSONValue) -> [JSONValue?] {
            let out = GameScoring.withRounds(game(tracker), match, rounds: rounds.arrayValue ?? [])
            #expect(out["rounds"] == rounds)
            return [out["value"], out["result"]]
        }
        #expect(with(Self.versus, ["rounds": rounds, "startedAt": "S"], [round(105, 95)]) == [105, nil], "in play")
        #expect(with(Self.versus, ["rounds": rounds, "endedAt": "T", "result": "loss"], [round(105, 95)]) == [105, "win"])
        #expect(with(Self.versus, ["rounds": rounds, "endedAt": "T", "result": "win"], [round(50, 95)]) == [50, "win"],
                "picked against the scores: it stays")
        #expect(with(Self.versus, ["rounds": [], "endedAt": "T"], [round(50, 95)]) == [50, "loss"])
        #expect(with(Self.versus, ["rounds": rounds, "endedAt": "T", "result": "loss"], []) == [nil, nil])
        #expect(with(Self.versus, ["rounds": rounds, "result": "loss"], [round(105, 95)]) == [105, "win"])
        #expect(with(Self.solo, ["rounds": rounds, "endedAt": "T", "result": "loss"], [round(105, 95)]) == [105, "loss"])
    }

    @Test func aCricketMatch() {
        let live = V.json(#"[{"fields":[{"key":"n20","value":5}]},{"fields":[],"oppFields":[{"key":"n19","value":4}]}]"#)
        let tracker = game(Self.cricket)
        #expect(GameScoring.withTotal(tracker, ["rounds": live])["value"] == 40)
        #expect(GameScoring.scoredResult(tracker, ["rounds": live]) == .win, "ahead on points")
        let closing = V.json(#"{"fields":[{"key":"n20","value":3},{"key":"n19","value":3},{"key":"n18","value":3},{"key":"n17","value":3},{"key":"n16","value":3},{"key":"n15","value":3},{"key":"bull","value":3}]}"#)
        let out = GameScoring.withRounds(tracker, ["rounds": live, "endedAt": "T"], rounds: (live.arrayValue ?? []) + [closing])
        #expect(out["value"] == 100 && out["result"] == "win")
    }
}
