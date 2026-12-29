// The emoji set (docs/ios/port/05-utils-trackers.md §2.26.1, §3.3;
// `src/constants/emojis.js`): Unicode's nine categories, each emoji with its
// search words, read from `Resources/emojis.json`, which
// `ios/Tools/export-trackerkit-data.mjs` writes from the web's module, with
// the code points that begin an emoji as its Node has them (web D-37).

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

    // MARK: What begins an emoji

    /// `\p{Extended_Pictographic}`, as the Node that wrote `emojis.json` has
    /// it (Swift's `Unicode.Scalar.Properties` has no such property).
    public static func isPictographic(_ scalar: Unicode.Scalar) -> Bool { contains(data.pictographic, scalar.value) }

    /// `\p{Regional_Indicator}`: a flag's letters.
    public static func isRegionalIndicator(_ scalar: Unicode.Scalar) -> Bool { contains(data.regionalIndicators, scalar.value) }

    /// trackerGlyph.js `STARTS_EMOJI`: the text begins with a pictograph, a
    /// flag's regional indicator, or the digit, `#` or `*` a keycap is built
    /// on (with or without its variation selector).
    public static func startsEmoji(_ text: String) -> Bool {
        var scalars = text.unicodeScalars.makeIterator()
        guard let first = scalars.next() else { return false }
        if isPictographic(first) || isRegionalIndicator(first) { return true }
        guard first == "#" || first == "*" || ("0" ... "9").contains(first), var next = scalars.next() else { return false }
        if next.value == 0xFE0F {
            guard let after = scalars.next() else { return false }
            next = after
        }
        return next.value == 0x20E3
    }

    /// Is `value` in one of the sorted, closed ranges?
    private static func contains(_ ranges: [ClosedRange<UInt32>], _ value: UInt32) -> Bool {
        var low = 0, high = ranges.count - 1
        while low <= high {
            let mid = (low + high) / 2
            if value < ranges[mid].lowerBound {
                high = mid - 1
            } else if value > ranges[mid].upperBound {
                low = mid + 1
            } else {
                return true
            }
        }
        return false
    }

    private struct Loaded {
        let categories: [EmojiCategory]
        let suggested: [String]
        let pictographic: [ClosedRange<UInt32>]
        let regionalIndicators: [ClosedRange<UInt32>]
    }

    private static func ranges(_ value: JSONValue?) -> [ClosedRange<UInt32>] {
        (value?.arrayValue ?? []).compactMap { pair in
            guard let ends = pair.arrayValue, ends.count == 2, let first = ends[0].intValue, let last = ends[1].intValue,
                  first >= 0, first <= last, last <= 0x10FFFF else { return nil }
            return UInt32(first) ... UInt32(last)
        }
    }

    private static let data: Loaded = {
        let json = TrackerKitResources.json(named: "emojis")
        let categories = (json["categories"]?.arrayValue ?? []).compactMap(\.objectValue).map { c in
            EmojiCategory(
                id: c["id"]?.stringValue ?? "", label: c["label"]?.stringValue ?? "", icon: c["icon"]?.stringValue ?? "",
                emojis: (c["emojis"]?.arrayValue ?? []).compactMap { row in
                    guard let pair = row.arrayValue, pair.count == 2, let emoji = pair[0].stringValue else { return nil }
                    return EmojiEntry(emoji: emoji, keywords: pair[1].stringValue ?? "")
                })
        }
        return Loaded(categories: categories, suggested: (json["suggested"]?.arrayValue ?? []).compactMap(\.stringValue),
                      pictographic: ranges(json["pictographic"]), regionalIndicators: ranges(json["regionalIndicators"]))
    }()
}
