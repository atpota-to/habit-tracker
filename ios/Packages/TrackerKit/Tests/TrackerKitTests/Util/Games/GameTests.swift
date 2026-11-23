import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias X = JSLevelingDatasetFixture
private typealias G = JSGamesFixture

/// utils/game.js (04 §2.19.2): the rows of 04 §5.18 that are its own (from
/// check-tracker-models' darts and check-timeprojgame's review group), what
/// it reads of a record, then every row of `js-games-matches.json` that is
/// game.js's (and of `js-games-matches-de.json`, the same in de-DE), which
/// hold what the web's own game.js answered for matches played round by
/// round.
@Suite struct GameTests {
    private static let game = GameModel(locale: G.enUS)

    /// check-tracker-models' darts tracker and its three matches (won and
    /// lost against Sam, and `live1` in play against Ana), from
    /// `models-fixture.json`.
    private struct Darts {
        var tracker: TrackerRef
        var entries: [EntryRef]

        init() throws {
            let models = try X.other("models-fixture")
            let (trackers, entries) = try X.account(models["trackers"], models["entriesByTracker"])
            tracker = try #require(trackers.first { $0.rkey == "darts" })
            self.entries = entries[tracker.uri] ?? []
        }

        /// The same tracker with its value changed.
        func with(_ change: (inout JSONObject) -> Void) -> TrackerRef {
            var t = tracker
            change(&t.value)
            return t
        }
    }

    private static func tracker(_ value: JSONObject) -> TrackerRef {
        JSGoalsFixture.tracker("game", value, rkey: "t")
    }

    private static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    /// check-timeprojgame's NIGHT and DARTS (cricket).
    static let night = tracker(["name": "Game night", "format": "versus", "roundFields": [["key": "points", "label": "Points", "type": "number", "scale": 0]],
                                "scoring": ["key": "points", "aggregation": "sum", "direction": "high"], "resultMode": "derived"])
    static let cricket = tracker(["name": "Darts", "format": "versus", "entryMode": "cricket", "resultMode": "derived"])

    // MARK: - 04 §5.18

    @Test func theMatchInPlay() throws {
        let darts = try Darts()
        #expect(GameModel.liveMatchRkey(darts.entries) == "live1")
        #expect(GameModel.liveMatchRkey([]) == nil)
    }

    @Test func scoreScaleModeAndWord() throws {
        let darts = try Darts()
        #expect(GameModel.scoreScale(darts.tracker) == 0)
        #expect(GameModel.scoreScale(Self.tracker(["scoring": ["key": "s", "aggregation": "count"], "roundFields": [["key": "s", "scale": 2]]])) == 0)
        #expect(GameModel.scoreScale(Self.tracker(["scoring": ["key": "s"], "roundFields": [["key": "s", "scale": 2]]])) == 2)
        #expect(GameModel.resultModeOf(darts.tracker) == "manual")
        #expect(GameModel.resultModeOf(Self.tracker(["format": "versus"])) == "derived")
        #expect(GameModel.resultModeOf(Self.tracker(["format": "solo"])) == "none")
        #expect(GameModel.scoreWord(darts.tracker) == "score")
        #expect(GameModel.scoreWord(Self.tracker(["scoring": ["aggregation": "count"]])) == "rounds")
    }

    @Test func theRecord() throws {
        let darts = try Darts()
        let record = Self.game.matchRecord(darts.tracker, darts.entries)
        #expect(record.played == 3)
        #expect(record.unfinished == 1)
        #expect(record.wins == 1)
        #expect(record.losses == 1)
        #expect(record.draws == 0)
        #expect(record.decisive == 2)
        #expect(record.winPct == 50)
        // 140 + 161 from the rounds: the stored `value: 301` is not what is read.
        #expect(record.best == 301)
        #expect(record.bestText == "301 score")
        #expect(record.headToHead.map(\.opponent) == ["Sam"])
        let golf = darts.with { $0["scoring"] = ["key": "score", "aggregation": "sum", "direction": "low"] }
        #expect(Self.game.matchRecord(golf, darts.entries).best == 90)
    }

    @Test func recordLines() {
        #expect(GameModel.recordLine(3, 1) == "3\u{2013}1")
        #expect(GameModel.recordLine(3, 1, 2) == "3\u{2013}1\u{2013}2")
    }

    @Test func aMatchReads() throws {
        let darts = try Darts()
        let (won, lost, live) = (darts.entries[0], darts.entries[1], darts.entries[2])
        #expect(Self.game.matchReading(darts.tracker, won) == "Won")
        #expect(Self.game.matchReading(darts.tracker, lost) == "Lost")
        let score = Self.game.matchReading(darts.tracker, live)
        #expect(score == "121\u{2013}98")
        #expect(!score.contains("\u{2014}"), "no em dash")
        #expect(Self.game.matchReading(darts.tracker, live, liveRkey: "live1") == "In play \u{B7} 121\u{2013}98")
        #expect(Self.game.matchReading(Self.tracker(["format": "versus"]), Self.entry("x", [:]), liveRkey: "x") == "In play")
        #expect(Self.game.matchReading(Self.tracker([:]), Self.entry("y", [:])) == "Unfinished")
        // check-timeprojgame: the match in play is tagged.
        let tagged = Self.entry("live", ["rounds": [["index": 0, "fields": [["key": "points", "value": 44]], "oppFields": [["key": "points", "value": 38]]]]])
        #expect(Self.game.matchReading(Self.night, tagged, liveRkey: "live") == "In play \u{B7} 44\u{2013}38")
    }

    @Test func whoAndHowLong() throws {
        let darts = try Darts()
        #expect(GameModel.matchWho(darts.tracker, darts.entries[0]) == "vs Sam \u{B7} 2 rounds")
        #expect(GameModel.matchWho(Self.tracker(["format": "solo"]), Self.entry("s", [:])) == "Solo")
        #expect(GameModel.matchWho(Self.cricket, Self.entry("c", ["opponent": "Jonas", "rounds": [[:], [:], [:]]])) == "vs Jonas \u{B7} 3 turns")
        #expect(GameModel.matchWho(Self.night, Self.entry("n", ["opponent": "Sam", "rounds": [[:]]])) == "vs Sam \u{B7} 1 round")
        // Against someone unnamed, before a round: nothing to say.
        #expect(GameModel.matchWho(Self.night, Self.entry("e", [:])) == "")
    }

    @Test func derivedResults() throws {
        let darts = try Darts()
        let derived = darts.with { $0["resultMode"] = "derived" }
        #expect(GameModel.derivedResult(derived, darts.entries[2].entry) == .win)
        #expect(GameModel.derivedResult(derived, nil) == nil)
        #expect(GameModel.derivedResult(Self.tracker(["format": "solo"]), darts.entries[2].entry) == nil)
    }

    @Test func theEndButton() {
        let pick = GameModel.endButton(resultMode: "manual", picked: nil, derived: nil)
        #expect(pick == EndButton(label: "Pick a result", disabled: true, result: .needsPick))
        #expect(GameModel.endButton(resultMode: "manual", picked: .draw, derived: .win) == EndButton(label: "End as a draw", disabled: false, result: .picked(.draw)))
        #expect(GameModel.endButton(resultMode: "derived", picked: nil, derived: .win).label == "End as a win")
        #expect(GameModel.endButton(resultMode: "derived", picked: nil, derived: nil).label == "End the match")
        #expect(GameModel.endButton(resultMode: "none", picked: nil, derived: nil).label == "End the match")
        #expect(GameModel.endButton(resultMode: "derived", picked: nil, derived: .draw).label == "End as a draw")
        #expect(GameModel.endButton(resultMode: "manual", picked: .win, derived: nil).label == "End as a win")
        #expect(GameModel.endButton(resultMode: "derived", picked: nil, derived: .loss).result == .byGame)
    }

    @Test func resultWords() {
        #expect(GameModel.resultWord == [.win: "Won", .loss: "Lost", .draw: "Drew"])
    }

    // MARK: - What it reads of a record

    @Test func aResultIsReadByItsText() {
        // RESULT_WORD[r] || r: a list holding "win" is "win" to the table.
        #expect(Self.game.matchReading(Self.night, Self.entry("a", ["result": ["win"]])) == "Won")
        #expect(Self.game.matchReading(Self.night, Self.entry("b", ["result": "Win"])) == "Win")
        #expect(Self.game.matchReading(Self.night, Self.entry("c", ["result": true])) == "true")
        // An empty result is none.
        #expect(Self.game.matchReading(Self.night, Self.entry("d", ["result": ""])) == "Unfinished")
    }

    @Test func noScoringFindsAColumnWithNoKey() {
        // `x.key === scoring?.key`: with no scoring, a column with no key is the scored one.
        let t = Self.tracker(["roundFields": [["label": "Total Points"]]])
        #expect(GameModel.scoreWord(t) == "total points")
        #expect(GameModel.scoreScale(t) == 0)
        // A scoring that is no object has no key.
        #expect(GameModel.scoreWord(Self.tracker(["scoring": "sum", "roundFields": [["label": "Pts", "unit": "pt"]]])) == "pt")
    }

    @Test func theScaleIsClamped() {
        let t = { (scale: JSONValue) in Self.tracker(["scoring": ["key": "s"], "roundFields": [["key": "s", "scale": scale]]]) }
        #expect(GameModel.scoreScale(t(9)) == 6)
        #expect(GameModel.scoreScale(t("2")) == 0)
        #expect(GameModel.scoreScale(t(2.5)) == 2)
        #expect(GameModel.scoreScale(t(-1)) == 0)
    }

    @Test func theLatestMatchInPlay() {
        let entries = [
            Self.entry("a", ["date": "2026-10-18", "createdAt": "2026-10-18T10:00:00.000Z"]),
            Self.entry("b", ["date": "2026-10-18", "createdAt": "2026-10-18T10:00:00.000Z"]),
            Self.entry("c", ["date": "2026-10-19", "createdAt": "2026-10-19T09:00:00.000Z", "endedAt": "2026-10-19T10:00:00.000Z"]),
            Self.entry("d", ["date": "2026-10-17"]),
        ]
        // Of two that tie, the later in the list; a finished one is not in play.
        #expect(GameModel.liveMatchRkey(entries) == "b")
        // An empty record key is none.
        #expect(GameModel.liveMatchRkey([Self.entry("", [:])]) == nil)
    }

    // MARK: - The web's own answers

    @Test func everyFixtureRow() throws {
        let fixture = try G.load("js-games-matches")
        var m = Mismatches()

        let words = try F.object(fixture["results"])
        for result in GameResult.allCases {
            m.checkText(GameModel.resultWord[result], words[result.rawValue]?.stringValue, "RESULT_WORD.\(result.rawValue)")
        }
        for row in try F.lists(fixture["recordLines"]) {
            let (w, l, d) = (try F.int(row[0]), try F.int(row[1]), try F.int(row[2]))
            m.checkText(GameModel.recordLine(w, l, d), try F.string(row[3]), "recordLine(\(w), \(l), \(d))")
        }
        for row in try F.lists(fixture["ends"]) {
            let mode = try F.string(row[0])
            let picked = row[1].stringValue.flatMap(GameResult.init(rawValue:))
            let derived = row[2].stringValue.flatMap(GameResult.init(rawValue:))
            let button = GameModel.endButton(resultMode: mode, picked: picked, derived: derived)
            let name = "endButton(\(mode), \(picked?.rawValue ?? "null"), \(derived?.rawValue ?? "null"))"
            m.checkText(button.label, try F.string(row[3]), "\(name) label")
            m.check(button.disabled, try F.bool(row[4]), "\(name) disabled")
            let result: String = switch button.result {
            case .picked(let r): r.rawValue
            case .needsPick: "needsPick"
            case .byGame: "byGame"
            }
            m.check(result, try F.string(row[5]), "\(name) result")
        }

        for (at, row) in try F.rows(fixture["cases"]).enumerated() {
            let t = try G.tracker(row["tracker"])
            let entries = try G.entries(row["entries"])
            let name = "case \(at) (\(t.rkey))"
            m.check(GameModel.scoreScale(t), try F.int(row["scoreScale"]), "\(name) scoreScale")
            m.checkText(GameModel.resultModeOf(t), try F.string(row["resultMode"]), "\(name) resultModeOf")
            m.checkText(GameModel.scoreWord(t), try F.string(row["scoreWord"]), "\(name) scoreWord")
            m.checkText(GameModel.liveMatchRkey(entries), row["live"]?.stringValue, "\(name) liveMatchRkey")
            let noSession = try F.list(row["noSession"])
            m.check(GameModel.derivedResult(t, nil)?.rawValue, noSession[0].stringValue, "\(name) derivedResult of none")

            let record = Self.game.matchRecord(t, entries)
            let want = try F.list(row["record"])
            m.check([record.played, record.unfinished, record.wins, record.losses, record.draws, record.decisive],
                    try want[0...5].map { try F.int($0) }, "\(name) matchRecord counts")
            m.check(record.winPct, want[6].intValue, "\(name) matchRecord winPct")
            m.checkJSON(G.num(record.best), want[7], "\(name) matchRecord best")
            m.checkJSON(.array(record.headToHead.map { [.string($0.opponent), .int($0.wins), .int($0.losses), .int($0.draws), .int($0.games)] }),
                        want[8], "\(name) matchRecord headToHead")
            m.checkText(record.bestText, try F.string(row["bestText"]), "\(name) matchRecord bestText")

            for (index, match) in try F.rows(row["matches"]).enumerated() {
                let e = entries[index]
                let mname = "\(name) match \(index)"
                m.checkText(Self.game.matchReading(t, e), try F.string(match["reading"]), "\(mname) readingOf")
                for (k, step) in try F.lists(match["steps"]).enumerated() {
                    let s = G.prefix(e, k)
                    let sname = "\(mname) after \(k) rounds"
                    m.checkText(Self.game.matchReading(t, s), try F.string(step[1]), "\(sname) matchReading")
                    m.checkText(Self.game.matchReading(t, s, liveRkey: e.rkey), try F.string(step[2]), "\(sname) matchReading in play")
                    m.checkText(GameModel.matchWho(t, s), try F.string(step[3]), "\(sname) matchWho")
                    m.check(GameModel.derivedResult(t, s.entry)?.rawValue, step[4].stringValue, "\(sname) derivedResult")
                }
            }
        }
        m.report("game.js")
        G.note("game.js", m)
        #expect(m.checked > 3000, "the matches fixture has lost rows (\(m.checked) checked)")
    }

    @Test func theWordsInGerman() throws {
        let fixture = try G.load("js-games-matches")
        let german = try G.load("js-games-matches-de")
        let game = GameModel(locale: G.deDE)
        var m = Mismatches()
        let cases = try F.rows(fixture["cases"])
        let words = try F.rows(german["cases"])
        #expect(cases.count == words.count, "the two files are of the same cases")
        for (at, (row, want)) in zip(cases, words).enumerated() {
            let t = try G.tracker(row["tracker"])
            let entries = try G.entries(row["entries"])
            m.checkText(game.matchRecord(t, entries).bestText, try F.string(want["bestText"]), "case \(at) bestText")
            for (index, match) in try F.rows(want["matches"]).enumerated() {
                for (k, step) in try F.lists(match["steps"]).enumerated() {
                    let s = G.prefix(entries[index], k)
                    m.checkText(game.matchReading(t, s), try F.string(step[1]), "case \(at) match \(index) after \(k) matchReading")
                    m.checkText(game.matchReading(t, s, liveRkey: s.rkey), try F.string(step[2]), "case \(at) match \(index) after \(k) in play")
                }
            }
        }
        m.report("game.js in de-DE")
        G.note("game.js in de-DE", m)
    }
}
