// Emoji search and suggestions (docs/ios/port/05-utils-trackers.md §2.26,
// §3.3; `src/utils/emojiSearch.js`; vectors §5.12).
//
// Matching is by the START of a word and every typed word must match, never
// a substring of the keywords: "zin" is no emoji's word, though "sneezing"
// holds the letters. A hit in an emoji's name (its first three words) ranks
// over one further on, a whole word over a beginning, and the twelve common
// tracker emojis get a push up one tier, so "water" answers with the droplet
// before the water polo players.

import Foundation

/// `searchEmojis`' answer: `total` is how many matched, `emojis` the first
/// of them.
public struct EmojiSearchResult: Sendable, Hashable {
    public var emojis: [String]
    public var total: Int

    public init(emojis: [String], total: Int) {
        self.emojis = emojis
        self.total = total
    }
}

public enum EmojiSearch {
    /// `SEARCH_LIMIT`: the most emojis one search returns.
    public static let searchLimit = 300

    /// `searchEmojis(query, limit, minScore)`: the emojis every typed word
    /// names, best first (ties in Unicode's order). A query holding anything
    /// but letters, numbers, spaces, `'` and `-` is read as a pasted emoji
    /// and finds the first one equal to it or containing it. A word scoring
    /// under `minScore` doesn't count.
    public static func search(_ query: String, limit: Int = searchLimit, minScore: Int = 0) -> EmojiSearchResult {
        let raw = JSText.trim(query)
        guard !raw.isEmpty else { return EmojiSearchResult(emojis: [], total: 0) }

        if raw.unicodeScalars.contains(where: { !isWordScalar($0) && !JSText.isWhitespace($0) && $0 != "'" && $0 != "-" }) {
            guard let hit = EmojiCatalog.all.first(where: { JSText.includes($0.emoji, raw) }) else {
                return EmojiSearchResult(emojis: [], total: 0)
            }
            return EmojiSearchResult(emojis: [hit.emoji], total: 1)
        }

        let tokens = tokenize(raw).map { Array($0.utf8) }
        guard !tokens.isEmpty else { return EmojiSearchResult(emojis: [], total: 0) }

        var scored: [(emoji: String, score: Int)] = []
        for entry in index {
            var score = 0
            for token in tokens {
                let s = scoreToken(entry.words, token)
                if s < max(1, minScore) {
                    score = 0
                    break
                }
                score += s
            }
            if score > 0 { scored.append((entry.emoji, entry.isCommon ? score + commonBoost : score)) }
        }
        let ranked = scored.stableSorted { $0.score > $1.score }
        return EmojiSearchResult(emojis: ranked.prefix(max(0, limit)).map(\.emoji), total: ranked.count)
    }

    /// `suggestEmojis(text, limit)`: what a tracker's own words name. Each of
    /// its first six telling words brings its four best whole-word matches,
    /// things before faces, and the words take turns, so a name with two
    /// ideas shows both. With no match, the twelve common ones.
    public static func suggest(_ text: String, limit: Int = 12) -> [String] {
        let out = wordEmojis(text, limit: limit)
        return out.isEmpty ? Array(EmojiCatalog.suggested.prefix(max(0, limit))) : out
    }

    /// `emojiForWords(text)`: the one emoji a name's own words name, or ""
    /// when they name none (web D-37). First run gives a typed idea its
    /// emoji with it: "Guitar practice" is 🎸. Never the fallback row
    /// `suggest` ends on, so a name that says nothing gets its kind's
    /// stand-in instead (`TrackerGlyph.emoji(for:)`).
    public static func emojiForWords(_ text: String) -> String {
        wordEmojis(text, limit: 1).first ?? ""
    }

    /// `wordEmojis(text, limit)`: what the words name, round-robin across
    /// them, best first; empty when they name nothing.
    static func wordEmojis(_ text: String, limit: Int) -> [String] {
        var words: [String] = []
        for token in tokenize(text) {
            if JSText.utf16Count(token) < 3 || stopWords.contains(token) { continue }
            if !words.contains(where: { JSText.utf8Equal($0, token) }) { words.append(token) }
            if words.count >= 6 { break }
        }

        let perWord = words.map { word -> [String] in
            let hits = search(word, limit: 8, minScore: exactKey).emojis
            return Array((hits.filter { !faces.contains($0) } + hits.filter { faces.contains($0) }).prefix(4))
        }

        var out: [String] = []
        var seen: Set<String> = []
        rounds: for rank in 0 ..< 4 {
            for list in perWord where rank < list.count {
                if out.count >= limit { break rounds }
                if seen.insert(list[rank]).inserted { out.append(list[rank]) }
            }
        }
        return out
    }

    // MARK: Ranking

    /// How many leading words are an emoji's name.
    private static let nameWords = 3
    private static let exactName = 6
    private static let exactKey = 4
    private static let prefixName = 3
    private static let prefixKey = 2
    private static let commonBoost = 3

    /// The best tier a typed word reaches against an emoji's words; 0 for
    /// none.
    private static func scoreToken(_ words: [[UInt8]], _ token: [UInt8]) -> Int {
        var best = 0
        for (i, word) in words.enumerated() where word.starts(with: token) {
            let named = i < nameWords
            let s = word.count == token.count ? (named ? exactName : exactKey) : (named ? prefixName : prefixKey)
            if s > best { best = s }
        }
        return best
    }

    private struct Indexed: Sendable {
        let emoji: String
        let words: [[UInt8]]
        let isCommon: Bool
    }

    /// Every emoji with its words split once, in UTF-8.
    private static let index: [Indexed] = {
        let common = Set(EmojiCatalog.suggested)
        return EmojiCatalog.all.map { e in
            Indexed(emoji: e.emoji,
                    words: e.keywords.utf8.split(separator: UInt8(ascii: " "), omittingEmptySubsequences: false).map(Array.init),
                    isCommon: common.contains(e.emoji))
        }
    }()

    private static let faces = Set(EmojiCatalog.categories.first { $0.id == "smileys" }?.emojis.map(\.emoji) ?? [])

    // MARK: Words

    /// `tokenize(text)`: lower-cased runs of letters and numbers, in any
    /// script.
    static func tokenize(_ text: String) -> [String] {
        GoalText.jsLowerCase(text).unicodeScalars.split { !isWordScalar($0) }.map { String($0) }
    }

    /// `\p{L}` or `\p{N}`.
    private static func isWordScalar(_ u: Unicode.Scalar) -> Bool {
        switch u.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber: true
        default: false
        }
    }

    /// `STOP`: words that say nothing about the thing tracked, the app's own
    /// among them ("log", "daily", "streak").
    private static let stopWords: Set<String> = [
        "a", "an", "and", "are", "as", "at", "be", "but", "by", "can", "did", "do", "does", "each",
        "every", "for", "from", "get", "gets", "got", "had", "has", "have", "how", "i", "if", "in",
        "into", "is", "it", "its", "just", "keep", "many", "me", "much", "my", "no", "not", "of",
        "on", "once", "or", "our", "out", "per", "so", "some", "that", "the", "their", "them",
        "then", "there", "they", "this", "to", "too", "up", "was", "we", "were", "what", "when",
        "where", "which", "while", "who", "why", "will", "with", "you", "your",
        "count", "counter", "daily", "goal", "habit", "log", "logged", "logging", "logs", "record",
        "streak", "target", "total", "track", "tracked", "tracker", "tracking", "weekly",
    ]
}
