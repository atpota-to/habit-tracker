// GameAnalytics: the games part of `src/utils/analytics.js`
// (docs/ios/port/04-utils-core.md §2.8.2, §3.4, vectors §5.10). The rows
// marked Node were computed by Node 22 with the web module imported as it
// is (K2.2c's differential run); where the Swift port differs on purpose,
// the test says what the JS does.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GameAnalyticsTests {
    static func fv(_ key: JSONValue, _ value: JSONValue) -> JSONValue { ["key": key, "value": value] }
    static func round(_ mine: [JSONValue], _ opp: [JSONValue]? = nil) -> JSONValue {
        var r: JSONObject = ["fields": .array(mine)]
        if let opp { r["oppFields"] = .array(opp) }
        return .object(r)
    }
    static func match(_ rounds: [JSONValue], _ extra: JSONObject = [:]) -> EntryValue {
        var v: JSONObject = ["rounds": .array(rounds)]
        v.merge(extra) { $1 }
        return EntryValue(raw: v)
    }
    static func rec(_ value: JSONObject, _ rkey: String = "r") -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                 collection: "to.atpota.tracker.entry", value: value)
    }
    static func scoring(_ raw: JSONObject) -> ScoringRule { ScoringRule(raw: raw) }

    /// 04 §5.10's match: rounds (140 vs 100), (161 vs 120).
    static let m = match([round([fv("s", 140)], [fv("s", 100)]), round([fv("s", 161)], [fv("s", 120)])])

    // MARK: 04 §5.10

    @Test func totals() {
        let expected: [(String, Double, Double)] = [("sum", 301, 220), ("last", 161, 120), ("mean", 150.5, 110), ("count", 2, 2)]
        for (aggregation, mine, opp) in expected {
            let s = Self.scoring(["key": "s", "aggregation": .string(aggregation)])
            #expect(GameAnalytics.sessionTotal(Self.m, scoring: s) == mine)
            #expect(GameAnalytics.sessionTotal(Self.m, scoring: s, side: .opp) == opp)
        }
    }

    @Test func results() {
        #expect(GameAnalytics.deriveResult(Self.m, scoring: Self.scoring(["key": "s"])) == .win)
        #expect(GameAnalytics.deriveResult(Self.m, scoring: Self.scoring(["key": "s", "direction": "low"])) == .loss)
        let solo = Self.match([Self.round([Self.fv("s", 1)])])
        #expect(GameAnalytics.deriveResult(solo, scoring: Self.scoring(["key": "s"])) == nil)
    }

    @Test func winLoss() {
        let e = ["win", "draw", "win", "x"].map { Self.rec(["result": .string($0)]) }
        #expect(GameAnalytics.winLossRecord(e) == [ResultShare(label: .win, count: 2, pct: 0.6666666666666666),
                                                   ResultShare(label: .draw, count: 1, pct: 0.3333333333333333)])
    }

    @Test func headToHead() {
        let e = [Self.rec(["result": "win", "opponent": " Sam ", "endedAt": "x"]),
                 Self.rec(["result": "loss", "opponent": "Ada", "endedAt": "x"]),
                 Self.rec(["result": "draw", "opponent": "Sam"]),
                 Self.rec(["opponent": "Bo"]),
                 Self.rec(["result": "win", "endedAt": "x"])]
        #expect(GameAnalytics.headToHead(e) == [
            HeadToHeadRow(opponent: "Sam", wins: 1, losses: 0, draws: 1, games: 2),
            HeadToHeadRow(opponent: "", wins: 1, losses: 0, draws: 0, games: 1),
            HeadToHeadRow(opponent: "Ada", wins: 0, losses: 1, draws: 0, games: 1),
        ])
    }

    // MARK: Node-pinned edges

    /// Node: the rule read raw. A direction set to anything but "high" means
    /// the lower total wins, and an aggregation the JS doesn't name is a sum,
    /// where `ScoringRule`'s lens would read both as unknown (nil).
    @Test func rulesReadRaw() {
        #expect(GameAnalytics.deriveResult(Self.m, scoring: Self.scoring(["key": "s", "direction": "up"])) == .loss)
        #expect(GameAnalytics.deriveResult(Self.m, scoring: Self.scoring(["key": "s", "direction": "HIGH"])) == .loss)
        #expect(GameAnalytics.deriveResult(Self.m, scoring: Self.scoring(["key": "s", "direction": ""])) == .win)
        #expect(GameAnalytics.sessionTotal(Self.m, scoring: Self.scoring(["key": "s", "aggregation": "max"])) == 301)
        #expect(GameAnalytics.sessionTotal(Self.m, scoring: Self.scoring(["key": "s", "aggregation": "COUNT"])) == 301)
        #expect(GameAnalytics.sessionTotal(Self.m, scoring: Self.scoring(["aggregation": "sum"])) == nil)
        #expect(GameAnalytics.sessionTotal(Self.m, scoring: nil) == nil)
        #expect(GameAnalytics.deriveResult(Self.m, scoring: Self.scoring(["aggregation": "count"])) == nil)
        #expect(GameAnalytics.deriveResult(Self.m, scoring: Self.scoring(["key": "s", "aggregation": "count"])) == .draw)
    }

    /// Node: `count` is `rounds.length`, whatever `rounds` is.
    @Test func countIsLength() {
        let count = Self.scoring(["aggregation": "count"])
        #expect(GameAnalytics.sessionTotal(EntryValue(raw: ["rounds": "abc"]), scoring: count) == 3)
        #expect(GameAnalytics.sessionTotal(EntryValue(raw: ["rounds": ["length": 3]]), scoring: count) == 3)
        #expect(GameAnalytics.sessionTotal(EntryValue(raw: ["rounds": 7]), scoring: count) == nil) // JS: undefined
        #expect(GameAnalytics.sessionTotal(EntryValue(raw: [:]), scoring: count) == 0)
    }

    /// Node: a field matches its key by `===` (5 isn't "5"); the first match
    /// in a round counts; values are real at `scale`.
    @Test func fieldsInARound() {
        let typed = Self.match([Self.round([Self.fv(5, 3), Self.fv("5", 4)])])
        #expect(GameAnalytics.sessionTotal(typed, scoring: Self.scoring(["key": 5])) == 3)
        #expect(GameAnalytics.sessionTotal(typed, scoring: Self.scoring(["key": "5"])) == 4)
        let first = Self.match([Self.round([Self.fv("s", .null), Self.fv("s", 4)]),
                                Self.round([Self.fv("s", 2), Self.fv("s", 9)])])
        #expect(GameAnalytics.sessionTotal(first, scoring: Self.scoring(["key": "s"])) == 2)
        let scaled = Self.match([Self.round([Self.fv("s", 125)]), Self.round([Self.fv("s", "75")])])
        #expect(GameAnalytics.sessionTotal(scaled, scoring: Self.scoring(["key": "s", "aggregation": "mean"]), scale: 2) == 1)
    }

    /// Node, and the port's choice where the JS throws a TypeError: rounds
    /// that can't be walked give no total; a round whose bag can't be
    /// searched gives no value, and the other rounds still count.
    @Test func roundsOfOtherTypes() {
        let key = Self.scoring(["key": "s"])
        #expect(GameAnalytics.sessionTotal(EntryValue(raw: ["rounds": "abc"]), scoring: key) == nil)
        #expect(GameAnalytics.sessionTotal(EntryValue(raw: ["rounds": 7]), scoring: key) == nil) // JS: throws
        #expect(GameAnalytics.sessionTotal(Self.match([["fields": "x"]]), scoring: key) == nil) // JS: throws
        #expect(GameAnalytics.sessionTotal(Self.match([["fields": "x"], Self.round([Self.fv("s", 2)])]), scoring: key)
            == 2) // JS: throws
        #expect(GameAnalytics.sessionTotal(Self.match([.null, "r", Self.round([Self.fv("s", 2)])]), scoring: key) == 2)
    }

    /// Port choice: `rounds.length` that is text. The JS's `count` is the
    /// string itself ("2"), so two sides draw; a `Double?` can't hold it,
    /// so here the total is nil and so is the result.
    @Test func aLengthThatIsText() {
        let m = EntryValue(raw: ["rounds": ["length": "2"]])
        let count = Self.scoring(["key": "s", "aggregation": "count"])
        #expect(GameAnalytics.sessionTotal(m, scoring: count) == nil) // JS: "2"
        #expect(GameAnalytics.deriveResult(m, scoring: count) == nil) // JS: "draw"
    }

    /// Node: equal totals draw, +0 and -0 included, whichever side wins.
    @Test func draws() {
        let zero = Self.match([Self.round([Self.fv("s", 0)], [Self.fv("s", 0)])])
        #expect(GameAnalytics.deriveResult(zero, scoring: Self.scoring(["key": "s", "direction": "low"])) == .draw)
        let big = Self.match([Self.round([Self.fv("s", 1e308)], [Self.fv("s", 1)]),
                              Self.round([Self.fv("s", 1e308)], [Self.fv("s", 1)])])
        #expect(GameAnalytics.deriveResult(big, scoring: Self.scoring(["key": "s"])) == .win)
    }

    /// Node: a result or an end, each truthy.
    @Test func finished() {
        #expect(!GameAnalytics.isFinishedMatch(EntryValue(raw: ["result": "", "endedAt": ""])))
        #expect(GameAnalytics.isFinishedMatch(EntryValue(raw: ["result": "x"])))
        #expect(GameAnalytics.isFinishedMatch(EntryValue(raw: ["endedAt": "x"])))
        #expect(!GameAnalytics.isFinishedMatch(EntryValue(raw: ["result": 0])))
    }

    /// Node: only the exact strings count.
    @Test func winLossStrict() {
        let e = ["Win", "loss", "loss", "draw", "LOSS"].map { Self.rec(["result": .string($0)]) }
        #expect(GameAnalytics.winLossRecord(e) == [ResultShare(label: .loss, count: 2, pct: 0.6666666666666666),
                                                   ResultShare(label: .draw, count: 1, pct: 0.3333333333333333)])
        #expect(GameAnalytics.winLossRecord([Self.rec(["result": "x"])]).isEmpty)
    }

    /// Node: names trimmed as JS `trim` does (no-break and ideographic
    /// spaces too) and told apart by code units; a falsy opponent is "".
    /// Port choice: an opponent that isn't a string is skipped, where the JS
    /// throws a TypeError on its `trim`.
    @Test func headToHeadNames() {
        let e = [Self.rec(["result": "win", "opponent": "\u{A0}Sam\u{3000}", "endedAt": "x"]),
                 Self.rec(["result": "loss", "opponent": "Sam"]),
                 Self.rec(["result": "draw", "opponent": "Zo\u{EB}"]),
                 Self.rec(["result": "win", "opponent": "Zoe\u{308}"]),
                 Self.rec(["result": "x", "opponent": "Ada"]),
                 Self.rec(["result": "", "opponent": "Bo", "endedAt": ""]),
                 Self.rec(["result": "win", "opponent": 0]),
                 Self.rec(["result": "win", "opponent": 5])]
        let rows = GameAnalytics.headToHead(e)
        #expect(rows.map { Array($0.opponent.utf8) }
            == [Array("Sam".utf8), [], Array("Ada".utf8), Array("Zo\u{EB}".utf8), Array("Zoe\u{308}".utf8)])
        #expect(rows.map(\.games) == [2, 1, 1, 1, 1])
        #expect(rows.map(\.wins) == [1, 1, 0, 0, 1] && rows.map(\.losses) == [1, 0, 0, 0, 0])
        #expect(rows.map(\.draws) == [0, 0, 0, 1, 0])
    }

    /// Node: the stored total when there is one (real at `scale`), else the
    /// rounds'; finished, dated matches only, by date.
    @Test func scoreSeries() {
        let e = [
            Self.rec(["date": "2026-10-13", "result": "win", "value": 1205, "rounds": [Self.round([Self.fv("s", 1)])]]),
            Self.rec(["date": "2026-10-12", "result": "loss",
                      "rounds": [Self.round([Self.fv("s", 300)]), Self.round([Self.fv("s", 25)])]]),
            Self.rec(["date": "2026-10-11", "rounds": [Self.round([Self.fv("s", 300)])]]),
            Self.rec(["date": "2026-10-10", "endedAt": "x", "value": .null, "rounds": []]),
            Self.rec(["date": "2026-10-09", "endedAt": "x", "value": "abc"]),
            Self.rec(["result": "win", "value": 5]),
            Self.rec(["date": false, "result": "win", "value": 5]), // JS: kept, dated `false`
        ]
        #expect(GameAnalytics.sessionScoreSeries(e, scoring: Self.scoring(["key": "s"]), scale: 1)
            == [DayValue(date: "2026-10-09", value: 0), DayValue(date: "2026-10-12", value: 32.5),
                DayValue(date: "2026-10-13", value: 120.5)])
    }
}
