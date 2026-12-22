// LevelWords: `src/utils/levelText.js` (docs/ios/port/04-utils-core.md
// §2.14.6, §3.7, vectors §5.13, from check-social-models.mjs). en_US unless a
// row says otherwise; the rows marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LevelTextTests {
    static func words(_ level: Int, _ title: String?, _ into: Int?, _ span: Int?, _ locale: String = "en_US") -> LevelWords {
        LevelWords.make(level: level, title: title, into: into, span: span, locale: Locale(identifier: locale))
    }

    @Test func theCard() {
        #expect(Self.words(9, "Committed", 560, 900) == LevelWords(
            head: "9 · Committed", xp: "560 of 900 XP to level 10", toNext: "340 XP to 10", pct: 62, into: 560,
            span: 900, left: 340))
        #expect(Self.words(7, "Sapling", 240, 700).xp == "240 of 700 XP to level 8")
        #expect(Self.words(1, "", 0, 100).head == "1")
        #expect(Self.words(1, nil, 0, 100).head == "1")
    }

    @Test func noNextLevel() {
        let top = Self.words(30, "Legendary", 0, 0)
        #expect(top.xp == "" && top.toNext == "" && top.pct == 0)
        let none = Self.words(2, "Sprout", nil, nil)
        #expect(none == LevelWords(head: "2 · Sprout", xp: "", toNext: "", pct: 0, into: 0, span: 0, left: 0))
    }

    @Test func outsideTheLevel() {
        let over = Self.words(12, "Grove", 12500, 1200)
        #expect(over.pct == 100 && over.left == 0)
        #expect(over.xp == "12,500 of 1,200 XP to level 13" && over.toNext == "0 XP to 13")
        // Node.
        let under = Self.words(3, "x", -5, 1000)
        #expect(under.xp == "-5 of 1,000 XP to level 4" && under.toNext == "1,005 XP to 4")
        #expect(under.pct == 0 && under.left == 1005)
    }

    @Test func theReadersNumbers() {
        #expect(Self.words(16, "Relentless", 345, 1600, "de_DE").toNext == "1.255 XP to 17")
    }

    @Test func extremesDoNotTrap() {
        let far = Self.words(.max, nil, .min, .max)
        #expect(far.pct == 0 && far.left == .max && far.head == String(Int.max))
    }
}
