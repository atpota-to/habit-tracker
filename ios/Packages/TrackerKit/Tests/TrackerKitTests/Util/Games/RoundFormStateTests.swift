// The form that scores a round: `Scorecard.jsx#RoundForm` (docs/ios/port/
// 12-screens-trackers.md §8.4).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RoundFormStateTests {
    typealias F = GameFixtures
    typealias Input = RoundFormState.Input
    static let en = Locale(identifier: "en_US")
    static let mine = Input(side: .mine, key: "points"), opp = Input(side: .opp, key: "points")

    @Test func aRoundIsTypedAndMade() {
        var form = RoundFormState(F.night)
        #expect(form.text(Self.mine) == "" && form.text(Self.opp) == "" && !form.tried)
        form.set(Self.mine, .text("44"))
        form.set(Self.opp, .text("38"))
        #expect(form.text(Self.mine) == "44" && form.text(Self.opp) == "38")
        #expect(form.submit(F.night, locale: Self.en) == GameRound(raw: ["fields": [["key": "points", "value": 44]], "oppFields": [["key": "points", "value": 38]]]))
        #expect(form.error(Self.mine, of: F.night, locale: Self.en) == nil && !form.isBlank)
    }

    /// Errors wait for a try, and are the bad inputs' own.
    @Test func whatIsWrong() {
        var form = RoundFormState(F.night)
        form.set(Self.mine, .text("abc"))
        #expect(form.error(Self.mine, of: F.night, locale: Self.en) == nil)
        #expect(form.submit(F.night, locale: Self.en) == nil)
        #expect(form.error(Self.mine, of: F.night, locale: Self.en) == "A number, like 12 or 7.5" && form.error(Self.opp, of: F.night, locale: Self.en) == nil && !form.isBlank)
        form.set(Self.mine, .text("7,5"))
        #expect(form.error(Self.mine, of: F.night, locale: Self.en) == nil && form.submit(F.night, locale: Self.en) != nil)
    }

    @Test func nothingTyped() {
        var form = RoundFormState(F.night)
        #expect(form.submit(F.night, locale: Self.en) == nil && form.isBlank)
        form.set(Self.opp, .text("3"))
        #expect(!form.isBlank, "typing takes the line away")
    }

    @Test func aRoundToCorrect() {
        let water = Input(side: .mine, key: "water"), strokes = Input(side: .mine, key: "strokes")
        let round = GameRound(raw: ["fields": [["key": "strokes", "value": 45], ["key": "water", "value": 1]]])
        var form = RoundFormState(F.golf, correcting: round)
        #expect(form.text(strokes) == "4.5" && form.isOn(water) && form.text(water) == "")
        form.set(water, .flag(false))
        #expect(!form.isOn(water))
        #expect(form.submit(F.golf, locale: Self.en) == GameRound(raw: ["fields": [["key": "strokes", "value": 45]]]), "solo keeps no side for them")
    }
}
