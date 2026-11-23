// utils/emojiSearch.js (05 §2.26.2): finding an emoji by its words, and
// suggesting some from a tracker's own.
//
// Matching is by word prefix, and every word typed must match: each one has
// to be the start of one of the emoji's words, and the results are ranked by
// how well they matched. So "zin" finds nothing (not the sneezing face, which
// only holds those letters), "run" finds the runner before the running shirt,
// and "high five" needs both words.
//
// The catalogue's order and words are the web's (`EmojiCatalog`), so the
// answers are the web's too, emoji this system's font cannot draw included
// (00 C-54: the picker hides those).

/// What a search found: the emoji to show, at most the limit asked for, and
/// how many matched in all, so a picker can say "300 of 812".
public struct EmojiSearchResult: Sendable, Hashable {
    public var emojis: [String]
    public var total: Int

    public init(emojis: [String], total: Int) {
        self.emojis = emojis
        self.total = total
    }
}

public enum EmojiSearch {
    /// SEARCH_LIMIT: enough to fill several screens of the grid.
    public static let searchLimit = 300

    // An emoji's words are its name, then its search keywords. The first
    // three are where a name stops for all but a few, and a hit there is
    // worth more: "run" is the name of the runner and a keyword of the shirt.
    static let nameWords = 3
    static let exactName = 6
    static let exactKey = 4
    static let prefixName = 3
    static let prefixKey = 2
    /// What one of the twelve suggested emoji gains, so the droplet comes
    /// before the water polo player for "water". Enough to pass one tier,
    /// never enough to bring in an emoji that did not match.
    static let commonBoost = 3

    /// STOP: words that describe the tracking and not the thing tracked,
    /// left out before suggesting.
    static let stop: Set<String> = [
        "a", "an", "and", "are", "as", "at", "be", "but", "by", "can", "did", "do", "does", "each",
        "every", "for", "from", "get", "gets", "got", "had", "has", "have", "how", "i", "if", "in",
        "into", "is", "it", "its", "just", "keep", "many", "me", "much", "my", "no", "not", "of",
        "on", "once", "or", "our", "out", "per", "so", "some", "that", "the", "their", "them",
        "then", "there", "they", "this", "to", "too", "up", "was", "we", "were", "what", "when",
        "where", "which", "while", "who", "why", "will", "with", "you", "your",
        // the app's own vocabulary
        "count", "counter", "daily", "goal", "habit", "log", "logged", "logging", "logs", "record",
        "streak", "target", "total", "track", "tracked", "tracker", "tracking", "weekly",
    ]

    /// searchEmojis: the emoji whose words match every word of `query`, best
    /// first; emoji that match equally well keep the catalogue's order.
    ///
    /// A query that holds anything but letters, digits, spaces, `'` and `-`
    /// is not words: it is an emoji pasted in, and finds the first emoji
    /// that is it or holds it, alone.
    ///
    /// `limit` cuts the list as `slice(0, limit)` does (a negative one
    /// counts back from the end). `minScore` is the least a single word may
    /// score to count as matched: 0 takes a prefix, `exactKey` (4) only a
    /// whole word.
    public static func search(_ query: String?, limit: Int = searchLimit, minScore: Int = 0) -> EmojiSearchResult {
        let raw = JSText.trim(query ?? "")
        if raw.isEmpty { return EmojiSearchResult(emojis: [], total: 0) }

        // /[^\p{L}\p{N}\s'-]/u
        if raw.unicodeScalars.contains(where: { !isWordScalar($0) && !JSText.isWhitespace($0) && $0 != "'" && $0 != "-" }) {
            guard let hit = index.first(where: { JSText.utf8Equal($0.emoji, raw) || JSText.includes($0.emoji, raw) }) else {
                return EmojiSearchResult(emojis: [], total: 0)
            }
            return EmojiSearchResult(emojis: [hit.emoji], total: 1)
        }

        let tokens = tokenize(raw).map { Array($0.utf8) }
        if tokens.isEmpty { return EmojiSearchResult(emojis: [], total: 0) }

        let least = max(1, minScore)
        var scored: [(emoji: String, score: Int)] = []
        for entry in index {
            var score = 0
            for token in tokens {
                let s = scoreToken(entry.words, token)
                if s < least {
                    score = 0
                    break
                }
                score += s
            }
            if score != 0 { scored.append((entry.emoji, entry.common ? score + commonBoost : score)) }
        }
        let ranked = scored.stableSorted { $0.score > $1.score }
        return EmojiSearchResult(emojis: sliced(ranked.map(\.emoji), limit), total: scored.count)
    }

    /// suggestEmojis: emoji for a tracker's own words, its name and its
    /// description. Each word gives its best four in turn, so a name with
    /// two ideas shows both; words of the tracking itself ("daily", "log")
    /// and words under three letters give none. With nothing to offer, the
    /// twelve suggested emoji.
    ///
    /// A word is offered only what it names whole, not what merely starts
    /// with it ("work" is not "workout"), and where a face and a thing both
    /// carry a word the thing comes first.
    public static func suggest(_ text: String?, limit: Int = 12) -> [String] {
        var words: [String] = []
        for token in tokenize(text ?? "") {
            if JSText.utf16Count(token) < 3 || stop.contains(token) { continue }
            if !words.contains(where: { JSText.utf8Equal($0, token) }) { words.append(token) }
            if words.count >= 6 { break }
        }

        let perWord = words.map { word -> [String] in
            let hits = search(word, limit: 8, minScore: exactKey).emojis
            let isFace = { (emoji: String) in faces.contains(OrderedJSON.ExactKey(emoji)) }
            return Array((hits.filter { !isFace($0) } + hits.filter(isFace)).prefix(4))
        }

        var out: [String] = []
        var seen: Set<OrderedJSON.ExactKey> = []
        var rank = 0
        while rank < 4, out.count < limit {
            for list in perWord {
                guard rank < list.count, seen.insert(OrderedJSON.ExactKey(list[rank])).inserted else { continue }
                out.append(list[rank])
                if out.count >= limit { break }
            }
            rank += 1
        }

        return out.isEmpty ? sliced(EmojiCatalog.suggested, limit) : out
    }

    // MARK: Inside

    /// tokenize: the text in lower case, cut at everything that is not a
    /// letter or a digit, in any script. An apostrophe cuts too: "don't" is
    /// "don" and "t".
    static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in JSText.lowercased(text).unicodeScalars {
            if isWordScalar(scalar) {
                current.append(scalar)
            } else if !current.isEmpty {
                tokens.append(String(current))
                current = String.UnicodeScalarView()
            }
        }
        if !current.isEmpty { tokens.append(String(current)) }
        return tokens
    }

    /// scoreToken: the best tier one typed word reaches against an emoji's
    /// words, or 0 for no match: a whole word, or the start of a longer
    /// one, worth more among the name's words than among the keywords.
    static func scoreToken(_ words: [[UInt8]], _ token: [UInt8]) -> Int {
        var best = 0
        let first = token.first
        for (i, word) in words.enumerated() {
            // UTF-8 for the JS's UTF-16: a word that starts with the whole
            // of another is as long or longer in both.
            if let first, word.first != first { continue }
            guard word.count >= token.count, word.starts(with: token) else { continue }
            let named = i < nameWords
            // The word itself, or the start of a longer one.
            best = max(best, word.count == token.count ? (named ? exactName : exactKey) : (named ? prefixName : prefixKey))
        }
        return best
    }

    /// `\p{L}` or `\p{N}`: a letter or a number of any script.
    private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber:
            true
        default:
            false
        }
    }

    /// `list.slice(0, limit)`.
    private static func sliced(_ list: [String], _ limit: Int) -> [String] {
        let end = limit < 0 ? max(list.count + limit, 0) : min(limit, list.count)
        return Array(list[..<end])
    }

    /// One emoji as the search reads it: its words (`keywords.split(' ')`,
    /// as UTF-8), and whether it is one of the twelve suggested.
    private struct Entry: Sendable {
        let emoji: String
        let words: [[UInt8]]
        let common: Bool
    }

    /// INDEX, built at first use.
    private static let index: [Entry] = {
        let common = Set(EmojiCatalog.suggested.map { OrderedJSON.ExactKey($0) })
        return EmojiCatalog.all.map { entry in
            Entry(emoji: entry.emoji,
                  words: entry.keywords.utf8.split(separator: UInt8(ascii: " "), omittingEmptySubsequences: false).map { Array($0) },
                  common: common.contains(OrderedJSON.ExactKey(entry.emoji)))
        }
    }()

    /// FACES: the emoji of the `smileys` category.
    private static let faces: Set<OrderedJSON.ExactKey> = Set(
        (EmojiCatalog.categories.first { $0.id == "smileys" }?.emojis ?? []).map { OrderedJSON.ExactKey($0.emoji) })
}
