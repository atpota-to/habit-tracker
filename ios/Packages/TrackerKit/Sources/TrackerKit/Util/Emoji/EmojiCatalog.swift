// The emoji set (docs/ios/port/05-utils-trackers.md §2.26.1, §3.3;
// `src/constants/emojis.js`): Unicode's nine categories, each emoji with its
// search words, read from `Resources/emojis.json`, which
// `ios/Tools/export-trackerkit-data.mjs` writes from the web's module.

import Foundation

/// One emoji and its words: its name first, then its search keywords, in one
/// space-separated string.
public struct EmojiEntry: Sendable, Hashable {
    public let emoji: String
    public let keywords: String

    public init(emoji: String, keywords: String) {
        self.emoji = emoji
        self.keywords = keywords
    }
}

/// One category of the picker.
public struct EmojiCategory: Sendable, Hashable, Identifiable {
    /// `smileys`, `people`, …
    public let id: String
    public let label: String
    /// The emoji its tab wears.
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
    /// `EMOJI_CATEGORIES`, in Unicode's order.
    public static let categories: [EmojiCategory] = data.categories

    /// `ALL_EMOJIS`: every emoji once, in the categories' order.
    public static let all: [EmojiEntry] = {
        var seen: Set<String> = []
        return categories.flatMap(\.emojis).filter { seen.insert($0.emoji).inserted }
    }()

    /// `SUGGESTED_EMOJIS`: the twelve offered before a word is typed.
    public static let suggested: [String] = data.suggested

    /// `isEmojiGlyph(str)`: false for nothing, a blank, or a plain ASCII word
    /// (`PenLine`, a glyph name an old client stored); anything else reads as
    /// an emoji.
    public static func isEmojiGlyph(_ s: String?) -> Bool {
        let t = JSText.trim(s ?? "")
        guard !t.isEmpty else { return false }
        return !t.utf8.allSatisfy { b in
            (0x30 ... 0x39).contains(b) || (0x41 ... 0x5A).contains(b) || (0x61 ... 0x7A).contains(b) || b == 0x2D
        }
    }

    private static let data: (categories: [EmojiCategory], suggested: [String]) = {
        let json = TrackerKitResources.json(named: "emojis")
        let categories = (json["categories"]?.arrayValue ?? []).compactMap(\.objectValue).map { c in
            EmojiCategory(
                id: c["id"]?.stringValue ?? "", label: c["label"]?.stringValue ?? "", icon: c["icon"]?.stringValue ?? "",
                emojis: (c["emojis"]?.arrayValue ?? []).compactMap { row in
                    guard let pair = row.arrayValue, pair.count == 2, let emoji = pair[0].stringValue else { return nil }
                    return EmojiEntry(emoji: emoji, keywords: pair[1].stringValue ?? "")
                })
        }
        return (categories, (json["suggested"]?.arrayValue ?? []).compactMap(\.stringValue))
    }()
}
