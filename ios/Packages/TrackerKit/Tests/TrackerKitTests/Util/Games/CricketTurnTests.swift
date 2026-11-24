import Foundation
import Testing
import TrackerKit

/// 12 §8.4, §13: the turn in progress on a Cricket scorecard
/// (`hooks/useCricketTurn.js`) and the board's words around it
/// (`Scorecard.jsx#CricketBoard`): scripts/check-tracker-models.mjs's
/// `hooks · useCricketTurn` group, the spec's words, and the web's own board
/// and hook replayed step by step (`js-page-state-cricket.json`).
@Suite struct CricketTurnTests {
    private typealias X = JSPageStateFixture
    private typealias F = JSAnalyticsFixture

    private static func match(_ rkey: String, opponent: String? = nil, rounds: [JSONValue] = []) -> EntryRef {
        var value: JSONObject = ["trackerKind": "game", "rounds": .array(rounds)]
        if let opponent { value["opponent"] = .string(opponent) }
        return JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    // MARK: - check-tracker-models: hooks · useCricketTurn

    @Test func theWebsOwnCheck() {
        var turn = CricketTurn(session: Self.match("m1"))
        // a fresh turn
        #expect(turn.thrower == .mine && turn.pendingCount == 0)
        #expect(CricketTurn.state(Self.match("m1")).keys == Cricket.keys)

        // marks pile up this turn
        turn.bump("20")
        turn.bump("20")
        turn.bump("19")
        #expect(turn.pendingCount == 3 && turn.pending == ["20": 2, "19": 1])

        // a refused turn keeps its marks and its thrower
        let refused = turn.write()
        #expect(refused?.thrower == .mine)
        let byKey = (refused?.fieldValues ?? []).sorted { $0.key < $1.key }.map { [$0.key: $0.value ?? -1] }
        #expect(byKey == [["19": 1], ["20": 2]])
        #expect(turn.pendingCount == 3 && turn.thrower == .mine)

        // a scored turn clears and the darts change hands
        #expect(turn.write() != nil)
        turn.scored()
        #expect(turn.pendingCount == 0 && turn.thrower == .opp)

        // no marks while a write runs
        turn.bump("18", busy: true)
        #expect(turn.pendingCount == 0)

        // a new match resets the turn
        turn.bump("18")
        turn.follow(Self.match("m2"))
        #expect(turn.pendingCount == 0 && turn.thrower == .mine)

        // nothing pending, nothing to commit
        #expect(turn.write() == nil)
    }

    // MARK: - The turn

    @Test func theSameMatchKeepsTheTurn() {
        var turn = CricketTurn(session: Self.match("m1"))
        turn.setThrower(.opp)
        turn.bump("n20")
        turn.follow(Self.match("m1", rounds: [["index": 0, "fields": []]]))
        #expect(turn.thrower == .opp && turn.pending == ["n20": 1])
        // No match and an empty record key are the same: none.
        var none = CricketTurn()
        none.bump("bull")
        none.follow(Self.match(""))
        #expect(none.pendingCount == 1 && none.rkey == nil)
        none.follow(Self.match("m3"))
        #expect(none.pendingCount == 0 && none.rkey == "m3")
    }

    @Test func aWriteWhileBusyIsNone() {
        var turn = CricketTurn()
        turn.bump("n20")
        #expect(turn.write(busy: true) == nil)
        #expect(turn.write(busy: false) != nil)
    }

    @Test func theRoundIsTheThrowersSide() {
        var turn = CricketTurn()
        turn.bump("n20")
        turn.bump("n20")
        turn.bump("bull")
        #expect(turn.write()?.round.json == ["fields": [["key": "n20", "value": 2], ["key": "bull", "value": 1]]])
        turn.scored()
        #expect(turn.thrower == .opp)
        turn.bump("n19")
        #expect(turn.write()?.round.json == ["fields": [], "oppFields": [["key": "n19", "value": 1]]])
        // Clear drops the marks, not the thrower.
        turn.clear()
        #expect(turn.pendingCount == 0 && turn.thrower == .opp && turn.write() == nil)
    }

    @Test func marksKeepTheOrderOfTheJSObject() {
        var turn = CricketTurn()
        for key in ["bull", "20", "n20", "3", "10", "x", "2", "4294967295", "4294967294", "007", "0"] { turn.bump(key) }
        #expect(turn.marks.map(\.key) == ["0", "2", "3", "10", "20", "4294967294", "bull", "n20", "x", "4294967295", "007"])
        // No sign, point or leading zero, and nothing past 2^32 - 2: those are words.
        var words = CricketTurn()
        for key in ["99999999999", "-1", "1.5", "01", "", "5"] { words.bump(key) }
        #expect(words.marks.map(\.key) == ["5", "99999999999", "-1", "1.5", "01", ""])
        words.bump("01")
        #expect(words.marks.map(\.marks) == [1, 1, 1, 1, 2, 1])
    }

    @Test func keysAreToldApartByCodeUnit() {
        var turn = CricketTurn()
        turn.bump("\u{E9}")
        turn.bump("e\u{301}")
        #expect(turn.marks.count == 2 && turn.pendingCount == 2)
    }

    // MARK: - The board's words (12 §8.4)

    @Test func theBoardsWords() {
        let sam = Self.match("m1", opponent: " Sam ")
        var turn = CricketTurn(session: sam)
        #expect(CricketTurn.throwerOptions(sam).map(\.label) == ["You throw", "Sam throws"])
        #expect(CricketTurn.throwerOptions(Self.match("m1")).map(\.label) == ["You throw", "Them throws"])
        #expect(turn.statusLine(sam) == "Press the numbers you hit, then score the turn.")
        turn.bump("n20")
        turn.bump("n20")
        turn.bump("bull")
        let rows = turn.grid(sam).rows
        #expect(turn.targetLabel(rows[0], sam) == "20: a mark for you, 2 this turn")
        #expect(turn.targetLabel(rows[1], sam) == "19: a mark for you")
        #expect(turn.targetLabel(rows[6], sam) == "Bull: a mark for you, 1 this turn")
        #expect(turn.statusLine(sam) == "This turn: 20 \u{D7}2 and Bull \u{D7}1")
        turn.scored()
        #expect(turn.statusLine(sam) == "Press the numbers Sam hit, then score the turn.")
        #expect(turn.targetLabel(turn.grid(sam).rows[0], sam) == "20: a mark for Sam")
    }

    @Test func aDecidedMatchSaysSo() {
        let all = JSONValue.array(Cricket.keys.map { ["key": .string($0), "value": 3] })
        let both = Self.match("m1", opponent: "Ada", rounds: [["index": 0, "fields": all, "oppFields": all]])
        var turn = CricketTurn(session: both)
        #expect(turn.statusLine(both) == "Everything is closed with the lead. End the match when you are ready.")
        #expect(turn.targetLabel(turn.grid(both).rows[0], both) == "20: a mark for you, closed by both")
        turn.bump("n20")
        #expect(turn.statusLine(both) == "This turn: 20 \u{D7}1")
    }

    // MARK: - The web's own

    @Test func boardsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-cricket")
        var rows = Mismatches()
        for (n, board) in try F.rows(fixture["boards"]).enumerated() {
            let opponent = try F.string(board["opponent"])
            var session = Self.match("m1", opponent: opponent, rounds: try F.list(board["rounds"]))
            var busy = false
            var turn = CricketTurn(session: session)
            let after = try F.rows(board["after"])
            for (i, step) in try F.rows(board["steps"]).enumerated() {
                let want = after[i]
                var wrote: JSONValue = .null
                switch try F.string(step["do"]) {
                case "bump": turn.bump(try F.string(step["key"]), busy: busy)
                case "throw": turn.setThrower(try #require(MatchSide(rawValue: try F.string(step["side"]))))
                case "score":
                    if let write = turn.write(busy: busy) {
                        wrote = write.round.json
                        if !X.refused(step["answer"]) {
                            turn.scored()
                            // The store adds the round, as addGameRound does.
                            var rounds = session.value["rounds"]?.arrayValue ?? []
                            var round = write.round.raw
                            round["index"] = .int(rounds.count)
                            rounds.append(.object(round))
                            session.value["rounds"] = .array(rounds)
                            turn.follow(session)
                        }
                    }
                case "clear": if turn.pendingCount > 0 { turn.clear() }
                case "busy": busy = try F.bool(step["on"])
                case "match":
                    session = Self.match(try F.string(step["rkey"]), opponent: opponent, rounds: try F.list(step["rounds"]))
                    turn.follow(session)
                default: Issue.record("a step \(step)")
                }
                let at = "board \(n) step \(i) \(step)"
                rows.check(wrote, want["wrote"] ?? .null, at)
                rows.check(turn.thrower.rawValue, try F.string(want["thrower"]), at)
                rows.check(CricketTurn.throwerOptions(session).map(\.label), try F.list(want["options"]).map { try F.string($0) }, at)
                rows.check(turn.grid(session).rows.map { turn.targetLabel($0, session) }, try F.list(want["targets"]).map { try F.string($0) }, at)
                rows.check(turn.statusLine(session), try F.string(want["status"]), at)
                rows.check(turn.pendingCount == 0 || busy, try F.bool(want["scoreInert"]), at)
                rows.check(turn.pendingCount > 0, try F.bool(want["clear"]), at)
            }
        }
        rows.report("CricketBoard")
        X.note("CricketBoard", rows)
    }

    @Test func turnsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-cricket")
        var rows = Mismatches()
        for (n, seq) in try F.rows(fixture["turns"]).enumerated() {
            var turn = CricketTurn(session: Self.match("m1"))
            let after = try F.rows(seq["after"])
            for (i, step) in try F.rows(seq["steps"]).enumerated() {
                let want = after[i]
                var wrote: JSONValue = .null
                switch try F.string(step["do"]) {
                case "bump": turn.bump(try F.string(step["key"]))
                case "clear": turn.clear()
                case "commit":
                    if let write = turn.write() {
                        wrote = ["thrower": .string(write.thrower.rawValue), "fields": .array(write.fieldValues.map { .object($0.raw) })]
                        if !X.refused(step["answer"]) { turn.scored() }
                    }
                default: Issue.record("a step \(step)")
                }
                let at = "turn \(n) step \(i) \(step)"
                rows.check(wrote, want["wrote"] ?? .null, at)
                rows.check(JSONValue.array(turn.marks.map { [.string($0.key), .int($0.marks)] }), want["pending"] ?? .null, at)
                rows.check(turn.pendingCount, try F.int(want["count"]), at)
                rows.check(turn.thrower.rawValue, try F.string(want["thrower"]), at)
            }
        }
        rows.report("useCricketTurn")
        X.note("useCricketTurn", rows)
    }
}
