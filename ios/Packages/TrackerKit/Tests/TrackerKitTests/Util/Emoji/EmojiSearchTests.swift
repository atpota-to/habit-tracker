import Foundation
import Testing
@testable import TrackerKit

/// `EmojiCatalog` against constants/emojis.js: 05 §2.26.1's figures and
/// §5.12's `isEmojiGlyph` vectors, then `js-leaves-people.json`, which
/// holds what the JS module itself exports. And `EmojiSearch` against
/// utils/emojiSearch.js: §5.12's search and suggestion vectors, then
/// `js-catalogues-emoji.json`.
@Suite struct EmojiSearchTests {
    // MARK: 05 §2.26.1

    @Test func theCatalogueIsTheWebsOwn() {
        #expect(EmojiCatalog.categories.map(\.id) == ["smileys", "people", "nature", "food", "travel", "activity", "objects", "symbols", "flags"])
        #expect(EmojiCatalog.categories.map(\.label) == ["Smileys", "People", "Nature", "Food", "Travel", "Activity", "Objects", "Symbols", "Flags"])
        #expect(EmojiCatalog.categories.map(\.icon) == ["😀", "🧑", "🌿", "🍎", "✈️", "⚽", "💡", "🔣", "🏁"])
        #expect(EmojiCatalog.categories.map(\.emojis.count) == [171, 388, 160, 131, 219, 85, 266, 224, 270])
        #expect(EmojiCatalog.all.count == 1914)
        #expect(EmojiCatalog.suggested == ["🎯", "🏃", "📚", "💧", "😴", "🧘", "💪", "💰", "✍️", "🎸", "🥗", "🔥"])
        // An entry's words: its name first, then its keywords, in lower case.
        let runner = EmojiCatalog.all.first { $0.emoji == "🏃" }
        #expect(runner?.keywords.hasPrefix("person running") == true)
        #expect(EmojiCatalog.all.allSatisfy { !$0.emoji.isEmpty && $0.keywords == $0.keywords.lowercased() })
    }

    @Test func noEmojiIsThereTwice() {
        // ALL_EMOJIS: deduped by emoji, compared as the JS compares strings.
        let emojis = EmojiCatalog.all.map { Array($0.emoji.utf8) }
        #expect(Set(emojis).count == emojis.count)

        // The catalogue holds none twice today, so the rule is shown on a list that does: the first stays,
        // and "é" typed two ways is two emoji, as a JS Set has it.
        let entry = { (emoji: String, words: String) in EmojiEntry(emoji: emoji, keywords: words) }
        let categories = [
            EmojiCategory(id: "a", label: "A", icon: "", emojis: [entry("💧", "first"), entry("🏃", "runner"), entry("💧", "again")]),
            EmojiCategory(id: "b", label: "B", icon: "", emojis: [entry("🏃", "in b"), entry("\u{E9}", "composed"), entry("e\u{301}", "decomposed")]),
        ]
        #expect(EmojiCatalog.entries(of: categories).map(\.keywords) == ["first", "runner", "composed", "decomposed"])
    }

    // MARK: 05 §5.12

    @Test func isEmojiGlyph() {
        // A legacy icon name is no glyph.
        #expect(!EmojiCatalog.isEmojiGlyph("PenLine"))
        #expect(EmojiCatalog.isEmojiGlyph("💧"))
        #expect(!EmojiCatalog.isEmojiGlyph(""))
        #expect(EmojiCatalog.isEmojiGlyph("a b"))
        #expect(!EmojiCatalog.isEmojiGlyph(nil))
    }

    // MARK: 05 §5.12: searchEmojis

    @Test func searchVectors() {
        #expect(EmojiSearch.searchLimit == 300)
        // The query, how many match, and the first eight.
        let rows: [(String, Int, [String])] = [
            ("run", 10, ["🏃", "🏃‍♂️", "🏃‍♀️", "🏃‍➡️", "🏃‍♀️‍➡️", "🏃‍♂️‍➡️", "🎽", "👟"]),
            ("water", 16, ["💧", "🤽", "🤽‍♂️", "🤽‍♀️", "🐃", "🌊", "🔫", "🚿"]),
            ("money", 17, ["💰", "🤑", "💸", "🫰", "🧧", "💎", "🪙", "🪎"]),
            ("zin", 0, []),
            ("high five", 4, ["✋", "🫷", "🫸", "🙏"]),
            ("sad", 20, ["💧", "😥", "😔", "😪", "😕", "😟", "🙁", "☹️"]),
            ("💧", 1, ["💧"]),
            ("🏃‍♀️", 1, ["🏃‍♀️"]),
            ("x", 20, ["🩻", "✖️", "❌", "❎", "🇽🇰", "😍", "😘", "😗"]),
            ("  ", 0, []),
            ("don't", 5, ["⌛", "⏳", "✅", "☑️", "✔️"]),
            ("café", 0, []),
        ]
        for (query, total, first) in rows {
            let found = EmojiSearch.search(query)
            #expect(found.total == total, "\(query)")
            #expect(JSCataloguesFixture.units(Array(found.emojis.prefix(8))) == JSCataloguesFixture.units(first), "\(query)")
            #expect(found.emojis.count == min(total, 300), "\(query)")
        }
        #expect(EmojiSearch.search(nil) == EmojiSearchResult(emojis: [], total: 0))
        #expect(EmojiSearch.search("") == EmojiSearchResult(emojis: [], total: 0))
    }

    /// 05 §2.26.2's gotchas, each by a case.
    @Test func howASearchReads() {
        // Words are matched whole or by their start, never by their middle: "zin" is not in "sneezing".
        #expect(EmojiSearch.search("zin").total == 0)
        #expect(EmojiSearch.search("sneez").emojis.contains("🤧"))
        // Every word must match: more words narrow.
        #expect(EmojiSearch.search("high five").total < EmojiSearch.search("high").total)
        // The query is lowered and trimmed; the order of its words does not matter.
        #expect(EmojiSearch.search("  RUN ") == EmojiSearch.search("run"))
        #expect(EmojiSearch.search("five high").total == EmojiSearch.search("high five").total)
        // An apostrophe cuts a word in two: "don't" is "don" and "t".
        #expect(EmojiSearch.tokenize("Don't") == ["don", "t"])
        #expect(EmojiSearch.tokenize("  Zine Time \u{B7} 5k/day ") == ["zine", "time", "5k", "day"])
        #expect(EmojiSearch.tokenize("caf\u{E9} \u{65E5}\u{672C}") == ["caf\u{E9}", "\u{65E5}\u{672C}"])
        #expect(EmojiSearch.tokenize("") == [])
        // toLowerCase: a capital sigma at a word's end is the final form, and a dotted capital I leaves its dot
        // behind as a mark, which cuts the word.
        #expect(EmojiSearch.tokenize("\u{39F}\u{394}\u{39F}\u{3A3}") == ["\u{3BF}\u{3B4}\u{3BF}\u{3C2}"])
        #expect(EmojiSearch.tokenize("\u{130}stanbul") == ["i", "stanbul"])
        // A pasted emoji finds itself, alone; a piece of one finds the first emoji that holds it.
        #expect(EmojiSearch.search("💧") == EmojiSearchResult(emojis: ["💧"], total: 1))
        #expect(EmojiSearch.search("\u{2640}") == EmojiSearchResult(emojis: ["🧔\u{200D}\u{2640}\u{FE0F}"], total: 1))
        #expect(EmojiSearch.search("!") == EmojiSearchResult(emojis: [], total: 0))
        // The limit cuts the list and not the count; a whole word is asked for with minScore.
        let eight = EmojiSearch.search("s", limit: 8)
        #expect(eight.emojis.count == 8 && eight.total > 300)
        #expect(EmojiSearch.search("s").emojis.count == 300)
        #expect(EmojiSearch.search("run", limit: 0) == EmojiSearchResult(emojis: [], total: 10))
        #expect(EmojiSearch.search("run", limit: -2).emojis.count == 8)
        #expect(EmojiSearch.search("runn").total == 9)
        #expect(EmojiSearch.search("runn", limit: 300, minScore: EmojiSearch.exactKey).total == 0)
        #expect(EmojiSearch.search("run", limit: 300, minScore: EmojiSearch.exactKey).total == 6)
    }

    /// scoreToken's tiers: a whole word is worth more than the start of one, and either more among the
    /// name's first three words than among the keywords.
    @Test func scoreTokenTiers() {
        let words = ["person", "running", "fast", "run", "runner", "marathon"].map { Array($0.utf8) }
        let score = { (token: String) in EmojiSearch.scoreToken(words, Array(token.utf8)) }
        #expect(score("running") == 6)
        #expect(score("run") == 4)          // the keyword whole (4) beats the name's prefix (3)
        #expect(score("runn") == 3)         // "running", among the name
        #expect(score("mara") == 2)
        #expect(score("marathon") == 4)
        #expect(score("unn") == 0)          // never the middle of a word
        #expect(score("runnings") == 0)
        #expect(EmojiSearch.scoreToken([], Array("run".utf8)) == 0)
    }

    // MARK: 05 §5.12: suggestEmojis

    @Test func suggestVectors() {
        let twelve = ["🎯", "🏃", "📚", "💧", "😴", "🧘", "💪", "💰", "✍️", "🎸", "🥗", "🔥"]
        let units = JSCataloguesFixture.units
        // The first eight of the row: each word gives its best in turn.
        #expect(units(Array(EmojiSearch.suggest("Zine Time \u{B7} how much time I spend on zine work").prefix(8))) == units(["⌚", "👷", "⏱️", "👷‍♂️", "🕰️", "👷‍♀️", "⌛", "💦"]))
        #expect(units(EmojiSearch.suggest("Water")) == units(["💧", "🤽", "🤽‍♂️", "🤽‍♀️"]))
        // No word matches: every one is the tracking's own. The twelve suggested.
        #expect(units(EmojiSearch.suggest("Daily habit tracker log")) == units(twelve))
        #expect(units(EmojiSearch.suggest("")) == units(twelve))
        #expect(units(EmojiSearch.suggest(nil)) == units(twelve))
        #expect(units(EmojiSearch.suggest("Morning run and swim")) == units(["🌅", "🏃", "🏊", "☕", "🏃‍♂️", "🏊‍♂️", "🌄", "🏃‍♀️", "🏊‍♀️", "💖", "🏃‍➡️", "🛟"]))
        #expect(units(EmojiSearch.suggest("Guitar practice")) == units(["🎸"]))
        // 12's picker asks for seven.
        #expect(units(EmojiSearch.suggest("Morning run and swim", limit: 7)) == units(Array(["🌅", "🏃", "🏊", "☕", "🏃‍♂️", "🏊‍♂️", "🌄", "🏃‍♀️", "🏊‍♀️", "💖", "🏃‍➡️", "🛟"].prefix(7))))
        #expect(units(EmojiSearch.suggest("", limit: 7)) == units(Array(twelve.prefix(7))))
        #expect(EmojiSearch.suggest("Water", limit: 0) == [])
        // A word typed again is one word: six different words are read, however many times each is said.
        #expect(units(EmojiSearch.suggest("run run run run run run swim")) == units(EmojiSearch.suggest("run swim")))
        #expect(EmojiSearch.suggest("run swim").contains("\u{1F3CA}"))
    }

    @Test func theStopWords() {
        // 05 §2.26.2's list: the small words, then the app's own vocabulary.
        let listed = """
        a an and are as at be but by can did do does each every for from get gets got had has have how i if in into is it its just keep \
        many me much my no not of on once or our out per so some that the their them then there they this to too up was we were what when \
        where which while who why will with you your \
        count counter daily goal habit log logged logging logs record streak target total track tracked tracker tracking weekly
        """
        #expect(EmojiSearch.stop == Set(listed.split(separator: " ").map(String.init)))
        #expect(EmojiSearch.stop.count == 91)
    }

    // MARK: The fixture: emojiSearch.js

    @Test func searchAsTheJSAnswers() throws {
        let fixture: JSEmojiSearchFixture = try JSCataloguesFixture.load("js-catalogues-emoji")
        var rows = Mismatches()
        rows.check(EmojiSearch.searchLimit, fixture.limit, "SEARCH_LIMIT")
        for row in fixture.search {
            let found: EmojiSearchResult
            switch (row.limit, row.minScore) {
            case let (limit?, minScore?): found = EmojiSearch.search(row.q, limit: limit, minScore: minScore)
            case let (limit?, nil): found = EmojiSearch.search(row.q, limit: limit)
            case let (nil, minScore?): found = EmojiSearch.search(row.q, minScore: minScore)
            case (nil, nil): found = EmojiSearch.search(row.q)
            }
            let what = "searchEmojis(\(row.q.map { "\"\($0)\"" } ?? "nil"), \(row.limit.map(String.init) ?? "-"), \(row.minScore.map(String.init) ?? "-"))"
            rows.check(found.total, row.total, "\(what).total")
            rows.check(JSCataloguesFixture.units(found.emojis), JSCataloguesFixture.units(row.emojis), "\(what).emojis")
        }
        #expect(fixture.search.contains { $0.total > 300 && $0.emojis.count == 300 })
        rows.report("emojiSearch.js#searchEmojis")
    }

    @Test func suggestionsAsTheJSAnswers() throws {
        let fixture: JSEmojiSearchFixture = try JSCataloguesFixture.load("js-catalogues-emoji")
        var rows = Mismatches()
        for row in fixture.suggest {
            let got = row.limit.map { EmojiSearch.suggest(row.text, limit: $0) } ?? EmojiSearch.suggest(row.text)
            rows.check(JSCataloguesFixture.units(got), JSCataloguesFixture.units(row.r),
                       "suggestEmojis(\(row.text.map { "\"\($0)\"" } ?? "nil"), \(row.limit.map(String.init) ?? "-"))")
        }
        rows.report("emojiSearch.js#suggestEmojis")
    }

    // MARK: The fixture: emojis.js

    @Test func theCatalogueAsTheModuleExportsIt() throws {
        let fixture: JSPeopleFixture = try JSLeavesFixture.load("js-leaves-people")
        let want = fixture.catalogue
        var mismatches = Mismatches()
        mismatches.check(EmojiCatalog.categories.count, want.categories.count, "EMOJI_CATEGORIES.length")
        for (category, row) in zip(EmojiCatalog.categories, want.categories) {
            mismatches.checkText(category.id, row.id, "category id")
            mismatches.checkText(category.label, row.label, "\(row.id): label")
            mismatches.checkText(category.icon, row.icon, "\(row.id): icon")
            mismatches.check(category.emojis.count, row.count, "\(row.id): emojis.length")
            mismatches.check(category.emojis.first.map { [$0.emoji, $0.keywords] }, row.first, "\(row.id): first entry")
            mismatches.check(category.emojis.last.map { [$0.emoji, $0.keywords] }, row.last, "\(row.id): last entry")
        }
        mismatches.check(EmojiCatalog.all.count, want.all, "ALL_EMOJIS.length")
        mismatches.check(EmojiCatalog.all.first.map { [$0.emoji, $0.keywords] }, want.first, "ALL_EMOJIS[0]")
        mismatches.check(EmojiCatalog.all.last.map { [$0.emoji, $0.keywords] }, want.last, "ALL_EMOJIS.at(-1)")
        let sampled = EmojiCatalog.all.enumerated().filter { $0.offset % 97 == 0 }.map(\.element.emoji)
        mismatches.check(sampled.map { Array($0.utf8) }, want.every97th.map { Array($0.utf8) }, "every 97th of ALL_EMOJIS")
        mismatches.check(EmojiCatalog.suggested.map { Array($0.utf8) }, want.suggested.map { Array($0.utf8) }, "SUGGESTED_EMOJIS")
        for row in fixture.glyphs {
            mismatches.check(EmojiCatalog.isEmojiGlyph(row.s), row.r, "isEmojiGlyph(\(row.s.map { "\"\($0)\"" } ?? "nil"))")
        }
        mismatches.report("the emoji catalogue, isEmojiGlyph")
    }
}
