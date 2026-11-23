import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture

/// The game helpers of utils/analytics.js (04 §2.8.2): the rows of 04
/// §5.10, then every row of `js-analytics-games.json`, which holds what the
/// web's own functions answered.
@Suite struct GameAnalyticsTests {
    private static func cell(_ key: String, _ value: Int) -> JSONValue {
        ["key": .string(key), "value": .int(value)]
    }

    private static func round(_ mine: Int, _ opp: Int? = nil) -> JSONValue {
        var round: JSONObject = ["fields": [cell("s", mine)]]
        if let opp { round["oppFields"] = [cell("s", opp)] }
        return .object(round)
    }

    /// 04 §5.10's match: (140 vs 100), (161 vs 120).
    private static let match = EntryValue(raw: ["rounds": [round(140, 100), round(161, 120)]])
    private static let oneSided = EntryValue(raw: ["rounds": [round(140), round(161)]])

    private static func scoring(_ aggregation: String? = nil, direction: String? = nil) -> ScoringRule {
        var raw: JSONObject = ["key": "s"]
        if let aggregation { raw["aggregation"] = .string(aggregation) }
        if let direction { raw["direction"] = .string(direction) }
        return ScoringRule(raw: raw)
    }

    private static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    // MARK: - 04 §5.10

    @Test func totalsByAggregation() {
        let rows: [(String?, Double, Double)] = [("sum", 301, 220), ("last", 161, 120), ("mean", 150.5, 110), ("count", 2, 2), (nil, 301, 220)]
        for (aggregation, mine, opp) in rows {
            let rule = Self.scoring(aggregation)
            #expect(GameAnalytics.sessionTotal(Self.match, scoring: rule) == mine, "\(aggregation ?? "none") mine")
            #expect(GameAnalytics.sessionTotal(Self.match, scoring: rule, side: .opp) == opp, "\(aggregation ?? "none") opp")
        }
    }

    @Test func resultFromTheTotals() {
        #expect(GameAnalytics.deriveResult(Self.match, scoring: Self.scoring()) == .win)
        #expect(GameAnalytics.deriveResult(Self.match, scoring: Self.scoring(direction: "low")) == .loss)
        // A solo match has no opponent's total.
        #expect(GameAnalytics.deriveResult(Self.oneSided, scoring: Self.scoring()) == nil)
        #expect(GameAnalytics.sessionTotal(Self.oneSided, scoring: Self.scoring(), side: .opp) == nil)
    }

    @Test func winLossRecord() {
        let entries = ["win", "draw", "win", "x"].enumerated().map { Self.entry("m\($0.offset)", ["result": .string($0.element)]) }
        #expect(GameAnalytics.winLossRecord(entries) == [
            ResultShare(label: .win, count: 2, pct: 0.6666666666666666),
            ResultShare(label: .draw, count: 1, pct: 0.3333333333333333),
        ])
        #expect(GameAnalytics.winLossRecord([]).isEmpty)
    }

    @Test func headToHead() {
        let ended: JSONValue = "2026-10-18T19:52:00.000Z"
        let entries = [
            Self.entry("a", ["opponent": " Sam ", "result": "win", "endedAt": ended]),
            Self.entry("b", ["opponent": "Ada", "result": "loss", "endedAt": ended]),
            Self.entry("c", ["opponent": "Sam", "result": "draw"]),
            Self.entry("d", ["opponent": "Bo"]),                                   // still in play
            Self.entry("e", ["result": "win"]),
        ]
        #expect(GameAnalytics.headToHead(entries) == [
            HeadToHeadRow(opponent: "Sam", wins: 1, losses: 0, draws: 1, games: 2),
            HeadToHeadRow(opponent: "", wins: 1, losses: 0, draws: 0, games: 1),
            HeadToHeadRow(opponent: "Ada", wins: 0, losses: 1, draws: 0, games: 1),
        ])
    }

    // MARK: - 04 §2.8.2

    @Test func noKeyNoTotal() {
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: nil) == nil)
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: ScoringRule(raw: [:])) == nil)
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: ScoringRule(raw: ["key": ""])) == nil)
        // `count` counts rounds with or without a key.
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: ScoringRule(raw: ["aggregation": "count"])) == 2)
        #expect(GameAnalytics.sessionTotal(EntryValue(raw: [:]), scoring: ScoringRule(raw: ["aggregation": "count"])) == 0)
        // A column no round has.
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: ScoringRule(raw: ["key": "t"])) == nil)
        #expect(GameAnalytics.deriveResult(Self.match, scoring: nil) == nil)
        #expect(GameAnalytics.deriveResult(Self.match, scoring: ScoringRule(raw: ["aggregation": "count"])) == nil)
    }

    @Test func theScoringIsReadAsTheJSReadsIt() {
        // An aggregation that is no known word adds the rounds up.
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: Self.scoring("max")) == 301)
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: Self.scoring("")) == 301)
        // Any direction but `high` means the lower total wins; none means high.
        #expect(GameAnalytics.deriveResult(Self.match, scoring: Self.scoring(direction: "banana")) == .loss)
        #expect(GameAnalytics.deriveResult(Self.match, scoring: Self.scoring(direction: "")) == .win)
        // Equal totals are a draw either way, and a count is always equal.
        #expect(GameAnalytics.deriveResult(Self.match, scoring: Self.scoring("count")) == .draw)
        // The real value, at the column's scale.
        #expect(GameAnalytics.sessionTotal(Self.match, scoring: Self.scoring("mean"), scale: 1) == 15.05)
    }

    @Test func aKeyThatIsANumberMatchesByValue() {
        // JS `===`: 5 and 5.0 are one number, and neither is the string "5".
        let match = EntryValue(raw: ["rounds": [["fields": [["key": 5, "value": 12], ["key": "5", "value": 30]]]]])
        #expect(GameAnalytics.sessionTotal(match, scoring: ScoringRule(raw: ["key": 5])) == 12)
        #expect(GameAnalytics.sessionTotal(match, scoring: ScoringRule(raw: ["key": .double(5.0)])) == 12)
        #expect(GameAnalytics.sessionTotal(match, scoring: ScoringRule(raw: ["key": "5"])) == 30)
        #expect(GameAnalytics.sessionTotal(match, scoring: ScoringRule(raw: ["key": true])) == nil)
    }

    @Test func aTotalThatIsNoNumberGoesByTheDirection() {
        // Infinity and -Infinity added up are NaN, which equals nothing and is above nothing.
        let match = EntryValue(raw: ["rounds": [
            ["fields": [["key": "s", "value": "Infinity"]], "oppFields": [["key": "s", "value": 5]]],
            ["fields": [["key": "s", "value": "-Infinity"]], "oppFields": [["key": "s", "value": 6]]],
        ]])
        #expect(GameAnalytics.sessionTotal(match, scoring: Self.scoring())?.isNaN == true)
        #expect(GameAnalytics.deriveResult(match, scoring: Self.scoring()) == .loss)
        #expect(GameAnalytics.deriveResult(match, scoring: Self.scoring(direction: "low")) == .win)
    }

    @Test func aMatchIsFinishedByAResultOrAnEnd() {
        #expect(!GameAnalytics.isFinishedMatch(EntryValue(raw: [:])))
        #expect(!GameAnalytics.isFinishedMatch(EntryValue(raw: ["result": "", "endedAt": .null])))
        #expect(GameAnalytics.isFinishedMatch(EntryValue(raw: ["result": "win"])))
        #expect(GameAnalytics.isFinishedMatch(EntryValue(raw: ["endedAt": "2026-10-18T19:52:00.000Z"])))
    }

    @Test func scoreSeriesPrefersTheStoredTotal() {
        let ended: JSONValue = "2026-10-18T19:52:00.000Z"
        let entries = [
            Self.entry("b", ["date": "2026-10-18", "endedAt": ended, "rounds": [Self.round(140, 100), Self.round(161, 120)]]),
            Self.entry("a", ["date": "2026-10-16", "endedAt": ended, "value": 1505, "rounds": [Self.round(1, 2)]]),
            Self.entry("c", ["date": "2026-10-17", "rounds": [Self.round(9, 9)]]),                // not finished
            Self.entry("d", ["date": "2026-10-17", "result": "win"]),                             // no total at all
            Self.entry("e", ["endedAt": ended, "value": 7]),                                      // no date
        ]
        let series = GameAnalytics.sessionScoreSeries(entries, scoring: Self.scoring(), scale: 1)
        #expect(series == [DayValue(date: "2026-10-16", value: 150.5), DayValue(date: "2026-10-18", value: 30.1)])
    }

    // MARK: - The web's own answers

    @Test func everyFixtureRow() throws {
        let fixture = try JSAnalyticsFixture.load("js-analytics-games")
        var m = Mismatches()

        let sessions = try JSAnalyticsFixture.entries(fixture["sessions"])
        for row in try JSAnalyticsFixture.rows(fixture["totals"]) {
            let at = try F.int(row["at"])
            let scale = try F.int(row["scale"])
            let scoring = row["scoring"]?.objectValue.map(ScoringRule.init(raw:))
            let session = sessions[at].entry
            let name = "session \(at), scoring \(String(describing: row["scoring"])), scale \(scale)"
            m.checkNumber(GameAnalytics.sessionTotal(session, scoring: scoring, side: .mine, scale: scale),
                          try JSAnalyticsFixture.num(row["mine"]), "\(name) mine")
            m.checkNumber(GameAnalytics.sessionTotal(session, scoring: scoring, side: .opp, scale: scale),
                          try JSAnalyticsFixture.num(row["opp"]), "\(name) opp")
            m.check(GameAnalytics.deriveResult(session, scoring: scoring, scale: scale)?.rawValue, row["result"]?.stringValue,
                    "\(name) result")
        }

        for (index, row) in try JSAnalyticsFixture.rows(fixture["tallies"]).enumerated() {
            let entries = try JSAnalyticsFixture.entries(row["entries"])
            let scale = try F.int(row["scale"])
            let scoring = row["scoring"]?.objectValue.map(ScoringRule.init(raw:))
            m.check(entries.map { GameAnalytics.isFinishedMatch($0.entry) }, try F.list(row["finished"]).compactMap(\.boolValue),
                    "tally \(index) isFinishedMatch")

            let record = GameAnalytics.winLossRecord(entries).map { "\($0.label.rawValue)|\($0.count)|\(JSAnalyticsFixture.text($0.pct))" }
            let wantRecord = try JSAnalyticsFixture.lists(row["record"]).map {
                "\(try F.string($0[0]))|\(try F.int($0[1]))|\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[2])))"
            }
            m.checkLines(record, wantRecord, "tally \(index) winLossRecord")

            let rows = GameAnalytics.headToHead(entries).map { "\($0.opponent)|\($0.wins)|\($0.losses)|\($0.draws)|\($0.games)" }
            let wantRows = try JSAnalyticsFixture.lists(row["headToHead"]).map { cells in
                "\(try F.string(cells[0]))|" + cells.dropFirst().compactMap(\.intValue).map(String.init).joined(separator: "|")
            }
            m.checkLines(rows, wantRows, "tally \(index) headToHead")

            m.checkLines(JSAnalyticsFixture.pairs(GameAnalytics.sessionScoreSeries(entries, scoring: scoring, scale: scale)),
                         try JSAnalyticsFixture.pairs(row["scores"]), "tally \(index) sessionScoreSeries")
        }
        m.report("the game helpers")
        JSAnalyticsFixture.note("the game helpers", m)
        #expect(m.checked > 1200, "the games fixture has lost rows (\(m.checked) checked)")
    }
}
