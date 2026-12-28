// A tracker's two pickers (web D-36; docs/ios/port/12-screens-trackers.md
// §10.4.1 "Pick an emoji" and §10.4.2 "Pick a colour"): what they say and what they hold
// while they are up. A port of `src/utils/pickers.js` (the words and the
// small rules), of the state `src/screens/shared/EmojiSheet.jsx` and
// `ColourSheet.jsx` keep, and of the Details fields' own words
// (`src/screens/tracker/settings/DetailsFields.jsx`: `draftEmoji`, the emoji
// button's name, the Colour field's note and its last circle's name).
//
// The sheets are SwiftUI's; these decide. The colour itself is picked in the
// system's colour picker (C-285), so the web's hue, saturation and brightness
// are not kept: the colour is a hex from the first.

import Foundation

// MARK: - Pick an emoji

public enum EmojiPickerWords {
    /// `EMOJI_SUGGESTIONS`: how many are offered before a word is typed.
    public static let suggestions = 8

    public static let title = "Pick an emoji"
    /// The search field's name and its prompt.
    public static let search = "Search every emoji"
    /// The groups' name, for VoiceOver.
    public static let groups = "Group"
    /// The grid's name, for VoiceOver.
    public static let grid = "Emoji"

    /// `searchNote(query, found)`: the words under the search, none found or
    /// more than the grid holds; "" when there is nothing to say.
    public static func searchNote(_ query: String, _ found: EmojiSearchResult) -> String {
        let q = JSText.trim(query)
        if q.isEmpty { return "" }
        if found.total == 0 { return "No emoji for “\(q)”. Try another word." }
        if found.total > found.emojis.count {
            return "The first \(found.emojis.count) of \(found.total). Add a word to narrow it."
        }
        return ""
    }

    /// `emojiGroupOf(emoji)`: the id of the group an emoji is in, or the
    /// first group's.
    public static func group(of emoji: String?) -> String {
        let first = EmojiCatalog.categories.first?.id ?? ""
        guard let emoji, !emoji.isEmpty else { return first }
        return EmojiCatalog.categories.first { $0.emojis.contains { JSText.utf8Equal($0.emoji, emoji) } }?.id ?? first
    }

    /// `suggestedHeading(name)`: "Suggested for Guitar", or "Suggested" with
    /// no name.
    public static func suggestedHeading(_ name: String?) -> String {
        let said = JSText.trim(name ?? "")
        return said.isEmpty ? "Suggested" : "Suggested for \(said)"
    }

    /// `useEmojiWords(picked)`: the sheet's primary button.
    public static func use(_ picked: String?) -> String {
        guard let picked, !picked.isEmpty else { return title }
        return "Use \(picked)"
    }
}

/// What Pick an emoji holds while it is up (`EmojiSheet.jsx`).
public struct EmojiPick: Sendable, Equatable {
    /// What is typed in the search.
    public var query: String {
        didSet { if !JSText.utf8Equal(query, oldValue) { found = EmojiSearch.search(query) } }
    }
    /// The open group's id.
    public var group: String
    /// The emoji chosen, "" for none yet.
    public var picked: String
    /// What the search finds; nothing while nothing is typed.
    public private(set) var found: EmojiSearchResult

    /// Each opening starts from what the tracker holds now.
    public init(value: String = "") {
        query = ""
        picked = value
        group = EmojiPickerWords.group(of: value)
        found = EmojiSearch.search("")
    }

    public var isSearching: Bool { !JSText.trim(query).isEmpty }

    /// The suggestions for a tracker's name; none while a search is on.
    public func suggested(for name: String?) -> [String] {
        isSearching ? [] : EmojiSearch.suggest(name ?? "", limit: EmojiPickerWords.suggestions)
    }

    private var category: EmojiCategory? {
        EmojiCatalog.categories.first { $0.id == group } ?? EmojiCatalog.categories.first
    }

    /// The open group's emojis, in Unicode's order.
    public var inGroup: [String] { category?.emojis.map(\.emoji) ?? [] }
    public var groupLabel: String { category?.label ?? "" }

    /// The words under the search.
    public var note: String { EmojiPickerWords.searchNote(query, found) }

    /// The primary button's words; it is off while nothing is chosen.
    public var useWords: String { EmojiPickerWords.use(picked) }
    public var canUse: Bool { !picked.isEmpty }

    /// Return in the search: it chooses the first answer, and once the
    /// chosen one is among the answers, uses it. True when the sheet should
    /// take `picked` and close.
    public mutating func submitSearch() -> Bool {
        guard isSearching else { return false }
        if found.emojis.contains(where: { JSText.utf8Equal($0, picked) }) { return true }
        if let first = found.emojis.first { picked = first }
        return false
    }
}

// MARK: - Pick a colour

public enum ColourPickerWords {
    public static let title = "Pick a colour"
    public static let use = "Use this colour"
    /// The system colour picker's row, and its name for VoiceOver.
    public static let spectrum = DesignStrings.anyColour
    public static let hex = "Hex"
    public static let presets = "Or one of these"
    /// The sample's name for a tracker with none yet.
    public static let unnamed = "Your tracker"
    /// The sample's row ends in the one-tap button's word.
    public static let log = "Log"

    /// `PRESET_COLOURS`: the seven the app always had, grey last.
    public static let presetColours: [TrackerLabel] = TrackerLabel.allCases.filter { $0 != .grey } + [.grey]

    /// The six beside Any colour in a tracker's Details; grey and every
    /// other colour are in the sheet.
    public static let six: [TrackerLabel] = presetColours.filter { $0 != .grey }

    /// `HEX_ERROR`: what a hex field holding something that isn't one says.
    public static let hexError = "Use six letters or digits: 0 to 9 and A to F."

    /// `adjustedNote(color)`: what a colour drawn lighter or darker than
    /// picked says; "" when it is drawn as picked, or is no hex.
    public static func adjustedNote(_ color: String?) -> String {
        guard let roles = CustomColor.roles(color), roles.nudged else { return "" }
        return "Drawn a little \(roles.onDark ? "darker" : "lighter"), so the words on it stay readable."
    }

    /// The Colour field's note: a colour of the owner's own is said by its
    /// hex, beside the label.
    public static func fieldNote(_ color: TrackerLabel) -> String? { color.hex }

    /// The last circle's name: "Any colour", or "Any colour, #C2267A chosen"
    /// ("Any colour, Grey chosen") while the colour is none of the six.
    public static func more(_ color: TrackerLabel) -> String {
        six.contains(color) ? spectrum : "\(spectrum), \(color.displayName) chosen"
    }
}

/// What Pick a colour holds while it is up (`ColourSheet.jsx`).
public struct ColourPick: Sendable, Equatable {
    /// One of the seven while it is the one chosen; nil while the colour is
    /// `hex`.
    public private(set) var preset: TrackerLabel?
    /// The colour the picker and the Hex field stand at, `#RRGGBB`.
    public private(set) var hex: String
    /// What the Hex field holds.
    public private(set) var text: String
    /// Whether the Hex field has been left since it was last right.
    public private(set) var touched = false

    /// Each opening starts from the colour the tracker holds now: one of the
    /// seven, with the picker at its solid in the theme on screen, or a
    /// colour of the owner's own.
    public init(value: String?, theme: ThemedColor.Theme) {
        let held = TrackerLabels.colorIdOf(value)
        if let own = held.hex {
            preset = nil
            hex = own
        } else {
            preset = held
            hex = Self.solid(of: held, theme)
        }
        text = hex
    }

    /// A named colour's solid, as the web reads `--l-solid` from its tokens.
    public static func solid(of label: TrackerLabel, _ theme: ThemedColor.Theme) -> String {
        var solid = LabelTokens.color(.solid, label)[theme]
        solid.a = 1
        return solid.hexString
    }

    public var isCustom: Bool { preset == nil }

    /// The colour as the sample wears it.
    public var label: TrackerLabel { preset ?? TrackerLabel.custom(hex) ?? .grey }

    /// What the tracker's `color` field takes: a label id or a hex.
    public var result: String { label.rawValue }

    /// The picker moved. A colour it is already at changes nothing, so the
    /// picker saying its own colour back never drops a preset.
    public mutating func move(to color: String?) {
        guard let next = CustomColor.normalizeHex(color), next != hex || preset == nil else { return }
        preset = nil
        hex = next
        text = next
        touched = false
    }

    /// The Hex field changed: at most seven characters, and the colour
    /// follows as soon as they are one.
    public mutating func type(_ raw: String) {
        text = String(decoding: Array(raw.utf16.prefix(7)), as: UTF16.self)
        guard let next = CustomColor.normalizeHex(text) else { return }
        preset = nil
        hex = next
    }

    /// The Hex field was left.
    public mutating func leaveHex() { touched = true }

    /// One of the seven was pressed.
    public mutating func choose(_ id: TrackerLabel, theme: ThemedColor.Theme) {
        guard !id.isCustom else { return }
        preset = id
        touched = false
        hex = Self.solid(of: id, theme)
        text = hex
    }

    /// What the Hex field says is wrong, once it has been left.
    public var error: String? {
        guard touched, isCustom, !JSText.trim(text).isEmpty, CustomColor.normalizeHex(text) == nil else { return nil }
        return ColourPickerWords.hexError
    }

    /// The line under the Hex field: a colour drawn a shade off says so.
    public var note: String { isCustom ? ColourPickerWords.adjustedNote(hex) : "" }

    /// The sample's name.
    public static func sampleName(_ name: String?) -> String {
        let said = JSText.trim(name ?? "")
        return said.isEmpty ? ColourPickerWords.unnamed : said
    }
}

// MARK: - A tracker's Details

public enum DetailsMark {
    /// `draftEmoji(draft, mode)`: the emoji the draft holds; in a tracker's
    /// settings one without wears its stand-in, in New tracker it has none
    /// until one is picked.
    public static func emoji(_ draft: some GlyphDraft, isSettings: Bool) -> String {
        let own = TrackerGlyph.emoji(of: draft.icon)
        if !own.isEmpty || !isSettings { return own }
        return TrackerGlyph.emoji(for: TrackerGlyph.draftAsTracker(draft))
    }

    /// The colour sheet's sample: the emoji picked, or the stand-in the
    /// tracker would wear.
    public static func sampleEmoji(_ draft: some GlyphDraft, isSettings: Bool) -> String {
        let shown = emoji(draft, isSettings: isSettings)
        return shown.isEmpty ? TrackerGlyph.emoji(for: TrackerGlyph.draftAsTracker(draft)) : shown
    }

    public static let label = "Emoji"

    /// The emoji button's name: "Emoji 🎸, change it", or "Pick an emoji".
    public static func buttonName(_ shown: String) -> String {
        shown.isEmpty ? EmojiPickerWords.title : "Emoji \(shown), change it"
    }
}
