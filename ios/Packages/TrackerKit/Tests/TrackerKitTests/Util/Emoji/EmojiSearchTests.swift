import Foundation
import Testing
@testable import TrackerKit

/// `EmojiCatalog` against constants/emojis.js: 05 §2.26.1's figures and
/// §5.12's `isEmojiGlyph` vectors, then `js-leaves-people.json`, which
/// holds what the JS module itself exports. `EmojiSearch`
/// (utils/emojiSearch.js) and §5.12's search vectors join this suite at 05
/// §4.2 step 2.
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

    // MARK: The fixture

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
