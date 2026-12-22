// A scorecard's writes and the discarded match's Undo:
// `src/hooks/useGameMatch.js` (docs/ios/port/12-screens-trackers.md §8.4,
// §13). The words were printed by Node 22 from the hook itself.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GameMatchStateTests {
    typealias F = GameFixtures

    @Test func oneWriteAtATime() {
        var state = GameMatchState()
        let first = state.begin(), second = state.begin()
        #expect(first && !second && state.busy)
        state.finish()
        let third = state.begin()
        #expect(third)
    }

    @Test func howAMatchEnded() {
        func words(_ t: TrackerRef, _ value: JSONObject?) -> String {
            GameMatchState.endedWords(t, value.map(EntryValue.init(raw:)), locale: Locale(identifier: "en_US"))
        }
        let ana = [F.round(0, "score", 121, 98)]
        #expect(words(F.darts, F.win.value) == "Won 301 to 220 against Sam")
        #expect(words(F.darts, F.loss.value.merging(["opponent": " Sam "]) { $1 }) == "Lost 90 to 130 against Sam")
        #expect(words(F.darts, ["result": "draw", "rounds": [F.round(0, "score", 90, 90)]]) == "Drew 90 to 90")
        // No result yet: neither Won nor against whom.
        #expect(words(F.darts, F.live.value) == "Match over, 121 to 98")
        // A result this app has no word for.
        #expect(words(F.darts, ["result": "walkover", "opponent": "Ana", "rounds": .array(ana)]) == "121 to 98 against Ana")
        #expect(words(F.darts, ["opponent": "Ana", "rounds": []]) == "Match over")
        #expect(words(F.golf, ["rounds": [["index": 0, "fields": [["key": "strokes", "value": 45]]],
                                          ["index": 1, "fields": [["key": "strokes", "value": 1015]]]]]) == "Match over, 106")
        #expect(words(F.golf, nil) == "Match over")
    }

    @Test func theRoundTakenIsTheOneInPlayOrder() {
        let match = EntryValue(raw: ["rounds": [F.round(1, "score", 2, 0), F.round(0, "score", 1, 0)]])
        #expect(GameMatchState.round(match, at: 0)?.raw["index"] == 0)
        #expect(GameMatchState.round(match, at: 1)?.raw["index"] == 1)
        #expect(GameMatchState.round(match, at: 2) == nil)
        #expect(GameMatchState.round(match, at: -1) == nil)
        #expect(GameMatchState.round(nil, at: 0) == nil)
        #expect(GameMatchState.roundDeletedWords(index: 1) == "Round 2 deleted")
        #expect(GameMatchState.discardedWords == "Match discarded")
        #expect(GameMatchState.endedTTL == .milliseconds(3500))
    }

    @Test func oneUndoPerTracker() {
        var held = HeldDiscards()
        let none = held.forget("at://a")
        #expect(none == nil)
        let first = held.hold(1, for: "at://a"), other = held.hold(2, for: "at://b")
        #expect(first == nil && other == nil)
        // A second discard takes the first one's toast down.
        let replaced = held.hold(3, for: "at://a")
        #expect(replaced == 1)
        #expect(held.toast(for: "at://a") == 3 && held.toast(for: "at://b") == 2 && held.toast(for: nil) == nil)
        // The first toast's 6 seconds end: the later one stays.
        held.release(1, for: "at://a")
        #expect(held.toast(for: "at://a") == 3)
        held.release(3, for: "at://a")
        #expect(held.toast(for: "at://a") == nil)
        // A match starts: its Undo goes, once.
        let forgotten = held.forget("at://b"), again = held.forget("at://b"), nobody = held.forget(nil)
        #expect(forgotten == 2 && again == nil && nobody == nil)
        #expect(held == HeldDiscards())
    }
}
