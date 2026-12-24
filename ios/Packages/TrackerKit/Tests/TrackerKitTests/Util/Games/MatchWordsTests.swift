// The words round a match: `GameParts.jsx`, `GameFoot.jsx` and
// `Scorecard.jsx` (docs/ios/port/12-screens-trackers.md §8.4).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct MatchWordsTests {
    typealias F = GameFixtures
    static let sc = Scorecard(locale: Locale(identifier: "en_US"))
    static func value(_ e: EntryRef) -> EntryValue { EntryValue(raw: e.value) }

    @Test func aMatchInPlay() {
        let match = Self.value(F.match("m", [F.round(0, "points", 44, 38), F.round(1, "points", 29, 35)], ["opponent": "Sam"]))
        #expect(Scorecard.meta(F.night, match, since: "19:40") == "vs Sam · since 19:40")
        #expect(Scorecard.meta(F.night, match, since: "") == "vs Sam")
        #expect(Self.sc.line(F.night, match, since: "19:40") == "vs Sam · 73 to 73 · since 19:40")
        #expect(Self.sc.endWords(F.night, match) == "73 to 73 against Sam")
        #expect(Scorecard.playingWords(match) == "A match against Sam is in play.")
        let nobody = Self.value(F.match("m", []))
        #expect(Scorecard.meta(F.night, nobody, since: "19:40") == "Against someone · since 19:40")
        #expect(Self.sc.endWords(F.night, nobody) == "" && Scorecard.playingWords(nobody) == "A match is in play.")
    }

    @Test func aRoundAsVoiceOverReadsIt() {
        let row = RoundRow(index: 2, n: 3, mine: "12", opp: "9", round: GameRound())
        #expect(Scorecard.spoken(row, opponent: "Sam", isCricket: false) == "Round 3. You 12. Sam 9.")
        #expect(Scorecard.spoken(row, opponent: nil, isCricket: false) == "Round 3. You 12.")
        let turn = RoundRow(index: 0, n: 1, mine: "", opp: "20 ×2", round: GameRound())
        #expect(Scorecard.spoken(turn, opponent: "Jonas", isCricket: true) == "Turn 1. You nothing. Jonas 20 ×2.")
    }

    @Test func aTargetOnTheGrid() throws {
        let closed: JSONValue = ["index": 0, "fields": [["key": "n20", "value": 3]], "oppFields": [["key": "n20", "value": 3], ["key": "n19", "value": 2]]]
        let grid = Scorecard.cricketGrid(Self.value(F.match("m", [closed])), pending: ["n19": 2], thrower: .opp)
        let twenty = try #require(grid.rows.first { $0.key == "n20" }), nineteen = try #require(grid.rows.first { $0.key == "n19" })
        #expect(twenty.isDead && !nineteen.isDead)
        #expect(Scorecard.targetWords(twenty, thrower: .mine, opponent: "Jonas") == "20: a mark for you, closed by both")
        #expect(Scorecard.targetWords(nineteen, thrower: .opp, opponent: "Jonas") == "19: a mark for Jonas, 2 this turn")
        #expect(Scorecard.standingWords(nineteen, opponent: "Jonas") == "You: no marks. Jonas: 2 marks.")
        #expect(Scorecard.standingWords(twenty, opponent: "Jonas") == "You: closed. Jonas: closed.")
    }

    @Test func theTurnSoFar() {
        let open = Self.value(F.match("m", []))
        #expect(Scorecard.turnWords(open, pending: ["n20": 2, "bull": 1], thrower: .mine, opponent: "Jonas") == "This turn: 20 ×2 and Bull ×1")
        #expect(Scorecard.turnWords(open, pending: [:], thrower: .mine, opponent: "Jonas") == "Press the numbers you hit, then score the turn.")
        #expect(Scorecard.turnWords(open, pending: [:], thrower: .opp, opponent: "Jonas") == "Press the numbers Jonas hit, then score the turn.")
        let all: [JSONValue] = Cricket.keys.map { ["key": .string($0), "value": 3] }
        let won = Self.value(F.match("m", [["index": 0, "fields": .array(all + [["key": "n20", "value": 1]])]]))
        #expect(Scorecard.turnWords(won, pending: [:], thrower: .mine, opponent: "Jonas")
            == "Everything is closed with the lead. End the match when you are ready.")
    }
}
