// A tracker's mark, picked from its name (web D-72;
// `src/utils/trackerMark.js`): the emoji its words mean and a label colour
// that goes with it.
//
// The words are our own (`Resources/tracker-words.json`, which
// `ios/Tools/export-trackerkit-data.mjs` writes from
// `src/constants/trackerWords.js` and `emojiColours.js`), never the emoji
// dataset's keywords, which are for searching. In order: the longest phrase
// in the name ("blood pressure"), the first word that says what it is
// ("Guitar practice"), then the first light word ("Morning", "Practice"). A
// name none of them know picks nothing.
//
// Only first run asks it here. The web's New tracker does as a name is typed
// (`wornMark`), which is not carried (00 I-175).

import Foundation

public enum TrackerMark {
    /// An emoji and the id of the label colour worn with it.
    public struct Mark: Sendable, Hashable {
        public let emoji: String
        public let color: String

        public init(emoji: String, color: String) {
            self.emoji = emoji
            self.color = color
        }
    }

    /// `wordMark(name)`: what a name's own words ask for, or nil.
    public static func word(_ name: String) -> Mark? {
        guard let emoji = emoji(in: name) else { return nil }
        return Mark(emoji: emoji, color: color(for: emoji))
    }

    /// `colourForEmoji(emoji)`: the label colour that goes with an emoji;
    /// Slate for one we don't know.
    public static func color(for emoji: String) -> String { table.colors[emoji] ?? "slate" }

    // MARK: Reading a name

    /// The first of `emojisIn(name)`: phrases by length, then words, then
    /// light words, each in the name's order.
    private static func emoji(in name: String) -> String? {
        let said = words(of: name).map { table.base[$0] ?? $0 }
        for length in stride(from: min(table.longest, said.count), to: 0, by: -1) {
            for start in 0 ... (said.count - length) {
                if let hit = table.strong[said[start ..< start + length].joined(separator: " ")] { return hit }
            }
        }
        for word in said {
            if let hit = table.light[word] { return hit }
        }
        return nil
    }

    /// Between the words of a phrase: "Walk the dog" is walk-dog.
    private static let small: Set<String> = ["a", "an", "and", "at", "for", "my", "of", "our", "the", "with", "your"]

    /// `wordsOf(text)`: a name's words, lower case, without accents or
    /// apostrophes.
    private static func words(of text: String) -> [String] {
        var plain = String.UnicodeScalarView()
        plain.append(contentsOf: text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !(0x300 ... 0x36F).contains($0.value) && $0 != "'" && $0 != "\u{2019}"
        })
        return GoalText.jsLowerCase(String(plain)).unicodeScalars.split { !isWordScalar($0) }.map { String($0) }.filter { !small.contains($0) }
    }

    /// `\p{L}`, `\p{M}` or `\p{N}`.
    private static func isWordScalar(_ u: Unicode.Scalar) -> Bool {
        switch u.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark, .decimalNumber, .letterNumber, .otherNumber: true
        default: false
        }
    }

    /// `formsOf(word)`: a word's plurals and its -ing and -ed forms, as
    /// English spells them. The listed words are plain letters and digits.
    static func forms(of word: String) -> [String] {
        let letters = Array(word)
        guard letters.count >= 3 else { return [word + "s"] }
        func vowel(_ c: Character) -> Bool { "aeiou".contains(c) }
        let last = letters[letters.count - 1], before = letters[letters.count - 2]
        let stem = String(word.dropLast())
        // One short vowel before one last consonant says it twice: "run", "swim".
        if !vowel(last), !"wxy".contains(last), vowel(before), !letters.dropLast(2).contains(where: vowel) {
            let twice = word + String(last)
            return [word + "s", twice + "ing", twice + "ed"]
        }
        if last == "y", !vowel(before) { return [stem + "ies", word + "ing", stem + "ied"] }
        if last == "e", !vowel(before), before != "y" { return [word + "s", stem + "ing", word + "d"] }
        let hisses = ["s", "x", "z", "ch", "sh"].contains { word.hasSuffix($0) }
        let plurals = last == "o" ? [word + "s", word + "es"] : [hisses ? word + "es" : word + "s"]
        return plurals + [word + "ing", word + "ed"]
    }

    // MARK: The table

    private struct Table: Sendable {
        /// Every form to the word it is a form of.
        let base: [String: String]
        /// Every word and phrase to its emoji.
        let strong: [String: String]
        let light: [String: String]
        /// How many words the longest phrase has.
        let longest: Int
        let colors: [String: String]
    }

    private static let table: Table = {
        let json = TrackerKitResources.json(named: "tracker-words")
        func rows(_ key: String) -> [(emoji: String, words: [String])] {
            (json[key]?.arrayValue ?? []).compactMap { row in
                let parts = (row.arrayValue ?? []).compactMap(\.stringValue)
                return parts.first.map { ($0, Array(parts.dropFirst())) }
            }
        }
        let strong = rows("words"), light = rows("light")
        let listed = (strong + light).flatMap(\.words)

        // A word listed in its own right is no one's form.
        let single = listed.filter { !$0.contains("-") }
        let alone = Set(single)
        var base: [String: String] = [:]
        for word in single + listed.filter({ $0.contains("-") }).flatMap({ $0.split(separator: "-").map(String.init) }) where base[word] == nil {
            for form in forms(of: word) where !alone.contains(form) && base[form] == nil { base[form] = word }
        }

        func index(_ rows: [(emoji: String, words: [String])]) -> [String: String] {
            var out: [String: String] = [:]
            for (emoji, words) in rows {
                for word in words { out[word.split(separator: "-").map { base[String($0)] ?? String($0) }.joined(separator: " ")] = emoji }
            }
            return out
        }
        let words = index(strong)

        let names = json["labels"]?.objectValue ?? [:], colours = json["colours"]?.objectValue ?? [:]
        var colors: [String: String] = [:]
        for category in EmojiCatalog.categories {
            let letters = colours[category.id]?.stringValue ?? ""
            for (entry, letter) in zip(category.emojis, letters) { colors[entry.emoji] = names[String(letter)]?.stringValue }
        }
        return Table(base: base, strong: words, light: index(light),
                     longest: words.keys.map { $0.split(separator: " ").count }.max() ?? 1, colors: colors)
    }()
}
