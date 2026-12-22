// Emoji search: `src/utils/emojiSearch.js` and `src/constants/emojis.js`
// (docs/ios/port/05-utils-trackers.md §5.12, generated with Node 22).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct EmojiSearchTests {
    // MARK: The catalogue

    @Test func theCategories() {
        #expect(EmojiCatalog.categories.map(\.id)
            == ["smileys", "people", "nature", "food", "travel", "activity", "objects", "symbols", "flags"])
        #expect(EmojiCatalog.categories.map(\.label)
            == ["Smileys", "People", "Nature", "Food", "Travel", "Activity", "Objects", "Symbols", "Flags"])
        #expect(EmojiCatalog.categories.map(\.icon) == ["😀", "🧑", "🌿", "🍎", "✈️", "⚽", "💡", "🔣", "🏁"])
        #expect(EmojiCatalog.categories.map(\.emojis.count) == [171, 388, 160, 131, 219, 85, 266, 224, 270])
        #expect(EmojiCatalog.all.count == 1914)
        #expect(Set(EmojiCatalog.all.map(\.emoji)).count == 1914)
        #expect(EmojiCatalog.all.first == EmojiCatalog.categories[0].emojis[0])
    }

    @Test func theTwelveSuggested() {
        #expect(EmojiCatalog.suggested == ["🎯", "🏃", "📚", "💧", "😴", "🧘", "💪", "💰", "✍️", "🎸", "🥗", "🔥"])
        let known = Set(EmojiCatalog.all.map(\.emoji))
        #expect(EmojiCatalog.suggested.allSatisfy(known.contains))
    }

    @Test(arguments: [("PenLine", false), ("💧", true), ("", false), ("a b", true), ("  ", false), ("pen-line", false),
                      (" x9 ", false), ("é", true), ("_", true), ("☕", true)])
    func whatIsAGlyph(_ s: String, _ isGlyph: Bool) {
        #expect(EmojiCatalog.isEmojiGlyph(s) == isGlyph)
    }

    @Test func nothingIsNoGlyph() {
        #expect(!EmojiCatalog.isEmojiGlyph(nil))
    }

    // MARK: Search

    @Test(arguments: [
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
        ("", 0, []),
        ("don't", 5, ["⌛", "⏳", "✅", "☑️", "✔️"]),
        ("café", 0, []),
    ] as [(String, Int, [String])])
    func searching(_ query: String, _ total: Int, _ first: [String]) {
        let found = EmojiSearch.search(query)
        #expect(found.total == total)
        #expect(found.emojis.count == total)
        #expect(Array(found.emojis.prefix(8)) == first)
    }

    @Test func aSearchIsCappedAndCountsTheRest() {
        let two = EmojiSearch.search("run", limit: 2)
        #expect(two == EmojiSearchResult(emojis: ["🏃", "🏃‍♂️"], total: 10))
        // "a" begins some word of most of the set.
        let broad = EmojiSearch.search("f")
        #expect(broad.total > EmojiSearch.searchLimit)
        #expect(broad.emojis.count == EmojiSearch.searchLimit)
    }

    /// Case and the order of the words don't matter; every word must match.
    @Test func wordsInAnyCaseAndOrder() {
        #expect(EmojiSearch.search("FIVE high") == EmojiSearch.search("high five"))
        #expect(EmojiSearch.search("high zin").total == 0)
    }

    // MARK: Suggestions

    @Test(arguments: [
        ("Zine Time · how much time I spend on zine work", ["⌚", "👷", "⏱️", "👷‍♂️", "🕰️", "👷‍♀️", "⌛", "💦"]),
        ("Water", ["💧", "🤽", "🤽‍♂️", "🤽‍♀️"]),
        ("Daily habit tracker log", ["🎯", "🏃", "📚", "💧", "😴", "🧘", "💪", "💰", "✍️", "🎸", "🥗", "🔥"]),
        ("", ["🎯", "🏃", "📚", "💧", "😴", "🧘", "💪", "💰", "✍️", "🎸", "🥗", "🔥"]),
        ("Morning run and swim", ["🌅", "🏃", "🏊", "☕", "🏃‍♂️", "🏊‍♂️", "🌄", "🏃‍♀️", "🏊‍♀️", "💖", "🏃‍➡️", "🛟"]),
        ("Guitar practice", ["🎸"]),
    ] as [(String, [String])])
    func suggesting(_ text: String, _ emojis: [String]) {
        #expect(EmojiSearch.suggest(text) == emojis)
    }

    @Test func aShortRow() {
        #expect(EmojiSearch.suggest("Morning run and swim", limit: 7) == ["🌅", "🏃", "🏊", "☕", "🏃‍♂️", "🏊‍♂️", "🌄"])
        #expect(EmojiSearch.suggest("", limit: 3) == ["🎯", "🏃", "📚"])
        #expect(EmojiSearch.suggest("Water", limit: 0) == [])
    }
}
