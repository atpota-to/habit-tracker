// The turn in progress in darts Cricket: `src/hooks/useCricketTurn.js`
// (docs/ios/port/12-screens-trackers.md §8.4, §13; check-tracker-models'
// "hooks · useCricketTurn").

import Testing
@testable import TrackerKit

@Suite struct CricketTurnTests {
    private func turn(_ keys: String...) -> CricketTurn {
        var turn = CricketTurn(rkey: "m1")
        for key in keys { turn.bump(key, busy: false) }
        return turn
    }

    @Test func marksPileUpAndARefusedTurnKeepsThem() throws {
        var turn = turn()
        #expect(turn.thrower == .mine && turn.pendingCount == 0)
        #expect(turn.commit(busy: false) == nil)

        turn = self.turn("20", "20", "19")
        #expect(turn.pendingCount == 3)
        #expect(turn.pending == ["20": 2, "19": 1])

        let scoreResult = turn.commit(busy: false)
        let score = try #require(scoreResult)
        #expect(score.thrower == .mine)
        #expect(score.fields.map(\.raw) == [["key": "20", "value": 2], ["key": "19", "value": 1]])
        turn.settled(score, ok: false)
        #expect(turn.pendingCount == 3 && turn.thrower == .mine)
        turn.settled(score, ok: true)
        #expect(turn.pendingCount == 0 && turn.thrower == .opp)
    }

    @Test func nothingChangesWhileAWriteRuns() {
        var turn = turn("20")
        turn.bump("18", busy: true)
        #expect(turn.pending == ["20": 1])
        #expect(turn.commit(busy: true) == nil)
        turn.clear()
        #expect(turn.pendingCount == 0 && turn.commit(busy: false) == nil)
    }

    @Test func anotherMatchStartsOver() throws {
        var turn = turn("18")
        let scoreResult = turn.commit(busy: false)
        let score = try #require(scoreResult)
        turn.settled(score, ok: true)
        turn.bump("17", busy: false)
        turn.show("m1")
        #expect(turn.pendingCount == 1 && turn.thrower == .opp)
        turn.show("m2")
        #expect(turn.pendingCount == 0 && turn.thrower == .mine && turn.rkey == "m2")
        // A write of the match before answers over the new one: nothing of
        // this match's turn moves.
        turn.bump("15", busy: false)
        turn.settled(score, ok: true)
        #expect(turn.pending == ["15": 1] && turn.thrower == .mine)
        turn.show(nil)
        #expect(turn == CricketTurn())
    }

    @Test func theRoundHoldsTheThrowersMarks() throws {
        var turn = turn("20")
        let mine = turn.commit(busy: false)
        #expect(mine?.round.raw == ["fields": [["key": "20", "value": 1]]])
        turn.thrower = .opp
        let theirs = turn.commit(busy: false)
        #expect(theirs?.round.raw
            == ["fields": [], "oppFields": [["key": "20", "value": 1]]])
    }
}
