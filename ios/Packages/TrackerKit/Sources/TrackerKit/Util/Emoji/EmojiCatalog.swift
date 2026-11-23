import Foundation

// constants/emojis.js (05 §2.26.1): the emoji a tracker's icon is picked
// from, with the words each is found by. The data is `Resources/emojis.json`,
// written from the JS module by ios/Tools/export-trackerkit-data.mjs and
// never typed by hand: the order and the keywords are part of the search
// ranking (`EmojiSearch`), so the list stays the web's own, emoji this
// system's font cannot draw included (00 C-54: the picker hides those).

/// One emoji and its words: its name first, then its search keywords, in
/// lower case, separated by spaces.
public struct EmojiEntry: Sendable, Hashable {
    public let emoji: String
    public let keywords: String

    public init(emoji: String, keywords: String) {
        self.emoji = emoji
        self.keywords = keywords
    }
}

/// A category of the picker: its id (`smileys`), its label, the emoji that
/// stands for it, and its emoji in order.
public struct EmojiCategory: Sendable, Hashable, Identifiable {
    public let id: String
    public let label: String
    public let icon: String
    public let emojis: [EmojiEntry]

    public init(id: String, label: String, icon: String, emojis: [EmojiEntry]) {
        self.id = id
        self.label = label
        self.icon = icon
        self.emojis = emojis
    }
}

public enum EmojiCatalog {
    /// EMOJI_CATEGORIES: the nine categories, in the picker's order.
    public static let categories: [EmojiCategory] = loaded.categories

    /// SUGGESTED_EMOJIS: the twelve offered before anything is typed.
    public static let suggested: [String] = loaded.suggested

    /// ALL_EMOJIS: every entry across the categories, in order, an emoji
    /// that is in two categories kept where it comes first.
    public static let all: [EmojiEntry] = entries(of: categories)

    /// The entries of a list of categories with no emoji twice: the first
    /// one stays. Two emoji are the same when their code units are.
    static func entries(of categories: [EmojiCategory]) -> [EmojiEntry] {
        var seen: Set<OrderedJSON.ExactKey> = []
        return categories.flatMap(\.emojis).filter { seen.insert(OrderedJSON.ExactKey($0.emoji)).inserted }
    }

    /// isEmojiGlyph: does a stored `icon` look like an emoji, and not like a
    /// legacy icon name? False for nil, for blank, and for a word of ASCII
    /// letters, digits and dashes (`PenLine`); true for anything else.
    public static func isEmojiGlyph(_ s: String?) -> Bool {
        let text = JSText.trim(s ?? "")
        if text.isEmpty { return false }
        return !text.utf8.allSatisfy { byte in
            (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z")) || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
                || (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")) || byte == UInt8(ascii: "-")
        }
    }

    // MARK: Loading

    /// The resource, read once. A bundle without it, or with a file that is
    /// not the generator's, gives an empty catalogue: in a release build
    /// the picker shows nothing and nothing traps. A debug build stops
    /// there, so a target that was built without the file (the app, the
    /// widgets) says so the first time it is run, and not by an empty
    /// picker. `EmojiSearchTests` holds the counts for the package itself.
    private static let loaded: (categories: [EmojiCategory], suggested: [String]) = {
        guard let url = TrackerKitResource.emojis.url, let data = try? Data(contentsOf: url),
              let root = (try? TrackerJSON.decode(data))?.objectValue
        else {
            assertionFailure("TrackerKit's bundle has no emojis.json it can read: run node ios/Tools/export-trackerkit-data.mjs and build again")
            return ([], [])
        }
        let categories = (root["categories"]?.arrayValue ?? []).compactMap { value -> EmojiCategory? in
            guard let category = value.objectValue, let id = category["id"]?.stringValue else { return nil }
            // Each entry is `[emoji, "space separated keywords"]`.
            let emojis = (category["emojis"]?.arrayValue ?? []).compactMap { pair -> EmojiEntry? in
                guard let pair = pair.arrayValue, pair.count >= 2, let emoji = pair[0].stringValue, let keywords = pair[1].stringValue
                else { return nil }
                return EmojiEntry(emoji: emoji, keywords: keywords)
            }
            return EmojiCategory(id: id, label: category["label"]?.stringValue ?? "", icon: category["icon"]?.stringValue ?? "",
                                 emojis: emojis)
        }
        return (categories, (root["suggested"]?.arrayValue ?? []).compactMap(\.stringValue))
    }()
}
