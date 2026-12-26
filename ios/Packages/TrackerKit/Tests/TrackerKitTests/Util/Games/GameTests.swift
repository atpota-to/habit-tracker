// Games in words: `src/utils/game.js` (docs/ios/port/04-utils-core.md
// §2.19.2, §3.9, vectors §5.18; check-tracker-models' games group and
// check-timeprojgame's review rows). The rows marked Node were computed by
// Node 22 from the web module as it is (K2.4's differential run).

import Foundation
import Testing
@testable import TrackerKit

/// The matches both games suites read.
enum GameFixtures {
    static func tracker(_ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://me/to.atpota.tracker.game/g", rkey: "g", collection: "to.atpota.tracker.game", value: value)
    }
    static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://me/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.entry",
                 value: value)
    }
    static func round(_ index: Int, _ key: String, _ mine: Int, _ opp: Int) -> JSONValue {
        ["index": .int(index), "fields": [["key": .string(key), "value": .int(mine)]],
         "oppFields": [["key": .string(key), "value": .int(opp)]]]
    }

    // check-tracker-models' darts tracker, a day apart around 19 September 2026.
    static let dartsValue: JSONObject = [
        "name": "Darts", "inputMethod": "scorecard", "format": "versus",
        "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
        "scoring": ["key": "score", "aggregation": "sum", "direction": "high"], "resultMode": "manual",
    ]
    static let darts = tracker(dartsValue)
    static func darts(_ change: JSONObject) -> TrackerRef { tracker(dartsValue.merging(change) { $1 }) }
    static let win = entry("d1", [
        "date": "2026-09-17", "createdAt": "2026-09-17T19:00:00.000Z", "startedAt": "2026-09-17T19:00:00.000Z",
        "endedAt": "2026-09-17T20:00:00.000Z", "result": "win", "opponent": "Sam", "value": 301,
        "rounds": [round(0, "score", 140, 100), round(1, "score", 161, 120)],
    ])
    static let loss = entry("d2", [
        "date": "2026-09-18", "createdAt": "2026-09-18T19:00:00.000Z", "startedAt": "2026-09-18T19:00:00.000Z",
        "endedAt": "2026-09-18T20:00:00.000Z", "result": "loss", "opponent": "Sam",
        "rounds": [round(0, "score", 90, 130)],
    ])
    static let live = entry("live1", [
        "date": "2026-09-19", "createdAt": "2026-09-19T12:00:00.000Z", "startedAt": "2026-09-19T12:00:00.000Z",
        "opponent": "Ana", "rounds": [round(0, "score", 121, 98)],
    ])
    static let dartsEntries = [win, loss, live]

    // check-timeprojgame's.
    static let night = tracker([
        "name": "Game night", "format": "versus",
        "roundFields": [["key": "points", "label": "Points", "type": "number", "scale": 0]],
        "scoring": ["key": "points", "aggregation": "sum", "direction": "high"], "resultMode": "derived",
    ])
    static let golf = tracker([
        "name": "Golf", "format": "solo",
        "roundFields": [["key": "hole", "label": "Hole", "type": "number", "scale": 0],
                        ["key": "strokes", "label": "Strokes", "type": "number", "scale": 1],
                        ["key": "note", "label": "Note", "type": "text"],
                        ["key": "water", "label": "In the water", "type": "toggle"]],
        "scoring": ["key": "strokes", "aggregation": "sum", "direction": "low"],
    ])
    static let cricket = tracker(["name": "Darts", "format": "versus", "entryMode": "cricket", "resultMode": "derived"])
    static func match(_ rkey: String, _ rounds: [JSONValue], _ extra: JSONObject = [:]) -> EntryRef {
        entry(rkey, ["rounds": .array(rounds), "startedAt": "2026-10-18T19:40:00.000Z",
                     "createdAt": "2026-10-18T19:40:00.000Z"].merging(extra) { $1 })
    }
}

@Suite struct GameTests {
    typealias F = GameFixtures
    static let g = GameModel(locale: Locale(identifier: "en_US"))

    // MARK: The tracker

    @Test func theMatchInPlay() {
        #expect(GameModel.liveMatchRkey(F.dartsEntries) == "live1")
        #expect(GameModel.liveMatchRkey([]) == nil)
        // Node: the last of a tie; an end or a result is over; no rkey, none.
        #expect(GameModel.liveMatchRkey([F.entry("a", ["date": "d", "createdAt": "1"]),
                                         F.entry("b", ["date": "d", "createdAt": "1"]),
                                         F.entry("c", ["date": "c"])]) == "b")
        #expect(GameModel.liveMatchRkey([F.entry("a", ["endedAt": "x"]), F.entry("b", ["result": "win"])]) == nil)
        #expect(GameModel.liveMatchRkey([F.entry("", [:])]) == nil)
    }

    @Test func scalesModesAndWords() {
        #expect(GameModel.scoreScale(F.darts) == 0)
        let two: JSONValue = [["key": "s", "scale": 2]]
        #expect(GameModel.scoreScale(F.tracker(["scoring": ["key": "s", "aggregation": "count"], "roundFields": two])) == 0)
        #expect(GameModel.scoreScale(F.tracker(["scoring": ["key": "s"], "roundFields": two])) == 2)
        #expect(GameModel.scoreScale(F.tracker(["scoring": ["key": "x"], "roundFields": two])) == 0)
        #expect(GameModel.resultModeOf(F.darts) == "manual")
        #expect(GameModel.resultModeOf(F.tracker(["format": "versus"])) == "derived")
        #expect(GameModel.resultModeOf(F.tracker(["format": "solo"])) == "none")
        #expect(GameModel.resultModeOf(F.tracker([:])) == "derived")
        #expect(GameModel.scoreWord(F.darts) == "score")
        #expect(GameModel.scoreWord(F.tracker(["scoring": ["aggregation": "count"]])) == "rounds")
        #expect(GameModel.scoreWord(F.tracker(["scoring": ["key": "s"], "roundFields": [["key": "s", "unit": "pts",
                                                                                         "label": "Strokes"]]])) == "pts")
        #expect(GameModel.scoreWord(F.tracker([:])) == "")
    }

    // MARK: The record

    @Test func theRecord() {
        #expect(Self.g.matchRecord(F.darts, F.dartsEntries)
            == MatchRecord(played: 3, unfinished: 1, wins: 1, losses: 1, draws: 0, decisive: 2, winPct: 50, best: 301,
                           bestText: "301 score",
                           headToHead: [HeadToHeadRow(opponent: "Sam", wins: 1, losses: 1, draws: 0, games: 2)]))
        let low = F.darts(["scoring": ["key": "score", "aggregation": "sum", "direction": "low"]])
        #expect(Self.g.matchRecord(low, F.dartsEntries).best == 90)
        #expect(GameModel.recordLine(3, 1) == "3–1" && GameModel.recordLine(3, 1, 2) == "3–1–2")
        let none = Self.g.matchRecord(F.darts, [])
        #expect(none.played == 0 && none.winPct == nil && none.best == nil && none.bestText == "" && none.headToHead == [])
    }

    /// Node: a drawn match decides nothing; the column's scale and unit; a
    /// count needs no column; an unnamed opponent isn't head to
    /// head.
    @Test func otherRecords() {
        let mean = F.tracker(["scoring": ["key": "s", "aggregation": "mean"],
                              "roundFields": [["key": "s", "scale": 1, "unit": "pts"]]])
        let r = Self.g.matchRecord(mean, [F.entry("a", ["result": "draw", "rounds": [["fields": [["key": "s", "value": 15]]],
                                                                                     ["fields": [["key": "s", "value": 22]]]]])])
        #expect(r.best == 1.85 && r.bestText == "1.85 pts" && r.winPct == nil && r.draws == 1 && r.headToHead == [])
        let count = Self.g.matchRecord(F.tracker(["scoring": ["aggregation": "count"]]),
                                       [F.entry("a", ["result": "win", "rounds": [[:], [:]]])])
        #expect(count.best == 2 && count.bestText == "2 rounds" && count.winPct == 100)
        // 2 of 3 is 67%.
        let three = ["win", "win", "loss"].map { F.entry("a", ["result": .string($0)]) }
        #expect(Self.g.matchRecord(F.darts, three).winPct == 67)
    }

    /// Its rounds counted, which needs no column: read as the scorecard
    /// totals it. With no column to add up it has no score.
    @Test func aMatchScoredByItsRounds() {
        let scored = { (scoring: JSONValue, format: JSONValue) in F.tracker(["scoring": scoring, "format": format, "roundFields": []]) }
        let solo = scored(["aggregation": "count"], "solo"), versus = scored(["aggregation": "count"], "versus")
        let three: JSONObject = ["rounds": [["index": 0], ["index": 1], ["index": 2]]]
        let match = F.entry("c", three)
        #expect(Self.g.matchReading(solo, match) == "3" && Self.g.matchReading(versus, match) == "3–3")
        #expect(Self.g.matchReading(solo, match, liveRkey: "c") == "In play · 3")
        let record = Self.g.matchRecord(solo, [F.entry("d", three.merging(["endedAt": "2026-10-18T10:00:00Z"]) { $1 })])
        #expect(record.best == 3 && record.bestText == "3 rounds")
        #expect(Self.g.matchReading(scored(["aggregation": "sum"], "solo"), match) == "Unfinished")
        #expect(Self.g.matchRecord(scored([:], "solo"), [match]).best == nil)
        // It still ends with no result of its own.
        #expect(GameModel.derivedResult(versus, EntryValue(raw: three)) == nil)
    }

    // MARK: One match

    @Test func howAMatchReads() {
        #expect(Self.g.matchReading(F.darts, F.win) == "Won")
        #expect(Self.g.matchReading(F.darts, F.loss) == "Lost")
        #expect(Self.g.matchReading(F.darts, F.live) == "121–98")
        #expect(Self.g.matchReading(F.darts, F.live, liveRkey: "live1") == "In play · 121–98")
        #expect(Self.g.matchReading(F.tracker(["format": "versus"]), F.entry("x", [:]), liveRkey: "x") == "In play")
        #expect(Self.g.matchReading(F.tracker([:]), F.entry("y", [:])) == "Unfinished")
        #expect(Self.g.matchReading(F.night, F.match("live", [F.round(0, "points", 44, 38)]), liveRkey: "live")
            == "In play · 44–38")
        // Node: a draw, a result of its own, solo, cricket, and grouping.
        #expect(Self.g.matchReading(F.darts, F.entry("a", ["result": "draw"])) == "Drew")
        #expect(Self.g.matchReading(F.darts, F.entry("a", ["result": "abandoned"])) == "abandoned")
        #expect(Self.g.matchReading(F.darts(["format": "solo"]), F.live) == "121")
        let turns: JSONObject = ["rounds": [["fields": [["key": "n20", "value": 4]]]]]
        #expect(Self.g.matchReading(F.cricket, F.entry("a", turns)) == "20–0")
        #expect(Self.g.matchReading(F.tracker(["entryMode": "cricket", "format": "solo"]), F.entry("a", [:]), liveRkey: "a")
            == "In play · 0")
        #expect(Self.g.matchReading(F.night, F.match("m", [F.round(0, "points", 1200, 98)])) == "1,200–98")
    }

    @Test func whoAndHowLong() {
        #expect(GameModel.matchWho(F.darts, F.win) == "vs Sam · 2 rounds")
        #expect(GameModel.matchWho(F.tracker(["format": "solo"]), F.entry("a", [:])) == "Solo")
        #expect(GameModel.matchWho(F.cricket, F.entry("a", ["opponent": "Jonas", "rounds": [[:], [:], [:]]]))
            == "vs Jonas · 3 turns")
        #expect(GameModel.matchWho(F.night, F.entry("a", ["opponent": "Sam", "rounds": [[:]]])) == "vs Sam · 1 round")
        #expect(GameModel.matchWho(F.tracker([:]), F.entry("a", [:])) == "")
        #expect(GameModel.matchWho(F.tracker(["format": "solo"]), F.entry("a", ["rounds": [[:]]])) == "Solo · 1 round")
    }

    @Test func howAMatchWouldEnd() {
        let derived = F.darts(["resultMode": "derived"])
        #expect(GameModel.derivedResult(derived, EntryValue(raw: F.live.value)) == .win)
        #expect(GameModel.derivedResult(derived, nil) == nil)
        #expect(GameModel.derivedResult(F.tracker(["format": "solo"]), EntryValue(raw: F.live.value)) == nil)
        #expect(GameModel.derivedResult(F.cricket, CricketTests.bench) == .win)
        let low = F.darts(["scoring": ["key": "score", "direction": "low"]])
        #expect(GameModel.derivedResult(low, EntryValue(raw: F.live.value)) == .loss)
    }

    @Test func theEndButton() {
        func end(_ mode: String, _ picked: GameResult? = nil, _ derived: GameResult? = nil) -> EndButton {
            GameModel.endButton(resultMode: mode, picked: picked, derived: derived)
        }
        #expect(end("manual") == EndButton(label: "Pick a result", disabled: true, result: .needsPick))
        #expect(end("manual", .draw, .win) == EndButton(label: "End as a draw", disabled: false, result: .picked(.draw)))
        #expect(end("manual", .win).label == "End as a win")
        #expect(end("derived", nil, .win) == EndButton(label: "End as a win", disabled: false, result: .byGame))
        #expect(end("derived", nil, .draw).label == "End as a draw")
        #expect(end("derived", nil, .loss).label == "End as a loss")
        #expect(end("derived") == EndButton(label: "End the match", disabled: false, result: .byGame))
        #expect(end("none") == EndButton(label: "End the match", disabled: false, result: .byGame))
        #expect(end("none", .win, .win).label == "End the match")
    }
}
