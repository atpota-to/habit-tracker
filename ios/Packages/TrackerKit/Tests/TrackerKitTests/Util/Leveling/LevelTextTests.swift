import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias X = JSLevelingDatasetFixture

/// utils/levelText.js (04 §2.14.6): the rows of 04 §5.13 (from
/// check-social-models), then every row of `js-leveling-curve.json`'s
/// `words` and of `js-leveling-words-de.json`.
@Suite struct LevelTextTests {
    private static let enUS = JSCoreFixture.enUS

    private static func words(_ level: Int, _ title: String?, _ into: Int?, _ span: Int?) -> LevelWords {
        LevelWords.make(level: level, title: title, into: into, span: span, locale: enUS)
    }

    // MARK: - 04 §5.13

    @Test func theLevelCardsWords() {
        let w = Self.words(9, "Committed", 560, 900)
        #expect(w.head == "9 \u{B7} Committed")
        #expect(w.toNext == "340 XP to 10")
        #expect(w.left == 340)
        #expect(w.pct == 62)
        #expect(w == LevelWords(head: "9 \u{B7} Committed", xp: "560 of 900 XP to level 10", toNext: "340 XP to 10", pct: 62, into: 560,
                                span: 900, left: 340))
    }

    @Test func theLongForm() {
        // "Sapling" is no title of the curve: the bench hands it in.
        #expect(Self.words(7, "Sapling", 240, 700).xp == "240 of 700 XP to level 8")
    }

    @Test func noTitle() {
        #expect(Self.words(1, "", 0, 100).head == "1")
        #expect(Self.words(1, nil, 0, 100).head == "1")
    }

    @Test func noNextLevel() {
        let w = Self.words(30, "Legendary", 0, 0)
        #expect(w.xp == "")
        #expect(w.toNext == "")
        #expect(w.pct == 0)
        #expect(w.left == 0)
    }

    @Test func overFullClamps() {
        let w = Self.words(12, "Grove", 12500, 1200)
        #expect(w.pct == 100)
        #expect(w.left == 0)
    }

    @Test func noProgressReadsZero() {
        // The bench's last assertion, `levelWords().head === 'undefined'`, has
        // no Swift form: a level is an Int (04 §6 question 7).
        let w = Self.words(2, "Sprout", nil, nil)
        #expect(w.span == 0)
        #expect(w.into == 0)
        #expect(w.xp == "")
    }

    // MARK: - From a summary, and in a locale

    @Test func aSummarysWords() {
        // check-you: the preview account's 4160 XP is level 9, 340 to go.
        let w = LevelWords.make(Leveling.fromXp(4160), locale: Self.enUS)
        #expect(w == Self.words(9, "Committed", 560, 900))
        #expect(LevelWords.make(Leveling.fromXp(0), locale: Self.enUS).toNext == "100 XP to 2")
    }

    @Test func theFiguresAreGroupedAsTheLocaleGroupsThem() {
        let de = LevelWords.make(level: 14, title: "Dedicated", into: 12_500, span: 1_234_567, locale: Locale(identifier: "de_DE"))
        #expect(de.xp == "12.500 of 1.234.567 XP to level 15")
        #expect(de.toNext == "1.222.067 XP to 15")
        #expect(Self.words(14, "Dedicated", 12_500, 1_234_567).xp == "12,500 of 1,234,567 XP to level 15")
    }

    @Test func nothingTrapsAtTheEdgesOfAnInt() {
        let top = LevelWords.make(level: .max, title: nil, into: .min, span: .max, locale: Self.enUS)
        #expect(top.left == .max)
        #expect(top.pct == 0)
        #expect(top.head == String(Int.max))
        let over = LevelWords.make(level: 1, title: nil, into: .max, span: 1, locale: Self.enUS)
        #expect(over.pct == 100)
        #expect(over.left == 0)
        #expect(LevelWords.make(level: .min, title: "T", into: 0, span: .min, locale: Self.enUS).xp == "")
    }

    // MARK: - The web's own answers

    private static func check(_ m: inout Mismatches, _ fixture: JSONObject, locale: Locale) throws {
        for (index, row) in try F.lists(fixture["words"]).enumerated() {
            let w = LevelWords.make(level: try F.int(row[0]), title: row[1].stringValue, into: row[2].intValue, span: row[3].intValue,
                                    locale: locale)
            let what = "levelWords \(index) (\(X.text(.array(Array(row[0...3])))))"
            m.checkText(w.head, try F.string(row[4]), "\(what) head")
            m.checkText(w.xp, try F.string(row[5]), "\(what) xp")
            m.checkText(w.toNext, try F.string(row[6]), "\(what) toNext")
            m.check([w.pct, w.into, w.span, w.left], try row[7...10].map { try F.int($0) }, "\(what) figures")
        }
    }

    @Test func everyRowOfTheWordsFixture() throws {
        var m = Mismatches()
        try Self.check(&m, try X.load("js-leveling-curve"), locale: Self.enUS)
        m.report("levelWords in en-US")
        X.note("levelWords in en-US", m)
        #expect(m.checked > 200, "the words have lost rows (\(m.checked) checked)")
    }

    @Test func everyRowInGerman() throws {
        let fixture = try X.load("js-leveling-words-de")
        var m = Mismatches()
        try Self.check(&m, fixture, locale: Locale(identifier: try F.string(fixture["locale"])))
        m.report("levelWords in de-DE")
        #expect(m.checked > 200, "the German words have lost rows (\(m.checked) checked)")
        // The file is worth having only while it groups a figure the German way.
        #expect(try F.lists(fixture["words"]).contains { ($0[5].stringValue ?? "").contains("1.234.567") })
    }
}
