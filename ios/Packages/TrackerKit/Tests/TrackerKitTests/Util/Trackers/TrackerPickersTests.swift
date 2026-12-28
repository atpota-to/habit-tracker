// A tracker's two pickers (web D-37): `src/utils/pickers.js`, and the state
// `src/screens/shared/EmojiSheet.jsx` and `ColourSheet.jsx` keep
// (docs/ios/port/12-screens-trackers.md §10.4.1 "Pick an emoji", §10.4.2 "Pick a colour";
// check-glyphs).
//
// The words and the small rules are the web's own answers, written by
// `ios/Tools/export-trackerkit-data.mjs` into `tracker-marks.json`'s
// `pickers`. What the sheets hold while they are up is read from the two
// components, which are not pure, so those rows say which line of the JS
// each follows.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPickersTests {
    static let pickers: JSONObject = TrackerMarksTests.fixture["pickers"]?.objectValue ?? [:]

    private static func pairs(_ key: String) -> [(String, JSONValue)] {
        (pickers[key]?.arrayValue ?? []).compactMap { pair in
            guard let both = pair.arrayValue, both.count == 2, let first = both[0].stringValue else { return nil }
            return (first, both[1])
        }
    }

    private static func same(_ a: String, _ b: String?) -> Bool { a.utf8.elementsEqual((b ?? "\u{0}").utf8) }

    // MARK: Pick an emoji

    @Test func theNoteUnderTheSearch() throws {
        let rows = try #require(Self.pickers["notes"]?.arrayValue).compactMap(\.objectValue)
        #expect(rows.count == 15)
        for row in rows {
            let query = try #require(row["query"]?.stringValue)
            let found = row["limit"]?.intValue.map { EmojiSearch.search(query, limit: $0) } ?? EmojiSearch.search(query)
            #expect(found.total == row["total"]?.intValue, "\(query)")
            #expect(found.emojis.count == row["shown"]?.intValue, "\(query)")
            let first = (row["first"]?.arrayValue ?? []).compactMap(\.stringValue)
            #expect(found.emojis.prefix(3).map { Array($0.utf8) } == first.map { Array($0.utf8) }, "\(query)")
            #expect(Self.same(EmojiPickerWords.searchNote(query, found), row["note"]?.stringValue), "\(query)")
        }
        #expect(EmojiPickerWords.searchNote("a", EmojiSearchResult(emojis: Array(repeating: "x", count: 300), total: 412))
            == "The first 300 of 412. Add a word to narrow it.")
    }

    @Test func theGroupAnEmojiIsIn() {
        let cases = Self.pairs("groups")
        #expect(cases.count == 15)
        for (emoji, group) in cases {
            #expect(EmojiPickerWords.group(of: emoji) == group.stringValue, "\(emoji)")
        }
        #expect(EmojiPickerWords.group(of: nil) == EmojiCatalog.categories.first?.id)
        // Every group's own emojis open on a group that holds them.
        for category in EmojiCatalog.categories {
            for entry in category.emojis.prefix(4) {
                let group = EmojiPickerWords.group(of: entry.emoji)
                #expect(EmojiCatalog.categories.first { $0.id == group }?.emojis.contains(entry) == true, "\(entry.emoji)")
            }
        }
    }

    @Test func theHeadingTheSuggestionsAndTheButton() {
        #expect(EmojiPickerWords.suggestions == Self.pickers["suggestions"]?.intValue)
        let headings = Self.pairs("headings")
        #expect(headings.count == 8)
        for (name, heading) in headings {
            #expect(Self.same(EmojiPickerWords.suggestedHeading(name), heading.stringValue), "\(name)")
        }
        #expect(EmojiPickerWords.suggestedHeading(nil) == "Suggested")

        let suggested = Self.pairs("suggested")
        #expect(suggested.count == 8)
        for (name, emojis) in suggested {
            let want = (emojis.arrayValue ?? []).compactMap(\.stringValue)
            #expect(EmojiPick().suggested(for: name).map { Array($0.utf8) } == want.map { Array($0.utf8) }, "\(name)")
        }

        for (emoji, words) in Self.pairs("use") {
            #expect(Self.same(EmojiPickerWords.use(emoji), words.stringValue), "\(emoji)")
        }
        #expect(EmojiPickerWords.use(nil) == "Pick an emoji")
        #expect(EmojiPickerWords.title == "Pick an emoji" && EmojiPickerWords.search == "Search every emoji")
    }

    /// `EmojiSheet.jsx`: each opening starts from what the tracker holds
    /// (`setQuery('')`, `setPicked(value)`, `setGroup(groupOf(value))`).
    @Test func whatTheEmojiSheetHolds() {
        var pick = EmojiPick(value: "🎸")
        #expect(pick.picked == "🎸" && pick.group == "objects" && pick.query.isEmpty)
        #expect(!pick.isSearching && pick.found.emojis.isEmpty && pick.note.isEmpty)
        #expect(pick.canUse && pick.useWords == "Use 🎸")
        #expect(pick.groupLabel == EmojiCatalog.categories.first { $0.id == "objects" }?.label)
        #expect(pick.inGroup == EmojiCatalog.categories.first { $0.id == "objects" }?.emojis.map(\.emoji))
        #expect(pick.inGroup.contains("🎸"))
        #expect(pick.suggested(for: "Guitar") == ["🎸"])

        // None held: the first group, and the button is off.
        let none = EmojiPick()
        #expect(none.picked.isEmpty && none.group == EmojiCatalog.categories.first?.id)
        #expect(!none.canUse && none.useWords == "Pick an emoji")

        // A group that isn't one draws the first (`|| EMOJI_CATEGORIES[0]`).
        var lost = EmojiPick()
        lost.group = "nowhere"
        #expect(lost.inGroup == EmojiCatalog.categories.first?.emojis.map(\.emoji))
        #expect(lost.groupLabel == EmojiCatalog.categories.first?.label)

        // Typing searches every emoji, and there are no suggestions then.
        pick.query = "run"
        #expect(pick.isSearching && pick.found == EmojiSearch.search("run"))
        #expect(pick.found.emojis.first == "🏃" && pick.suggested(for: "Guitar").isEmpty)
        // Spaces alone are no search.
        pick.query = "   "
        #expect(!pick.isSearching && pick.suggested(for: "Guitar") == ["🎸"])
        pick.query = " qqzz "
        #expect(pick.note == "No emoji for “qqzz”. Try another word.")
    }

    /// `EmojiSheet.jsx`, the search's Enter: nothing while nothing is typed;
    /// `if (found.emojis.includes(picked)) use() else if (found.emojis.length)
    /// setPicked(found.emojis[0])`.
    @Test func returnInTheSearch() {
        var pick = EmojiPick(value: "🎸")
        #expect(!pick.submitSearch() && pick.picked == "🎸")
        pick.query = "run"
        // The first answer is chosen first; the next Return uses it.
        #expect(!pick.submitSearch() && pick.picked == "🏃")
        #expect(pick.submitSearch() && pick.picked == "🏃")
        // One already among the answers is used at once.
        pick.picked = "🏃‍♀️"
        #expect(pick.submitSearch() && pick.picked == "🏃‍♀️")
        // A search with no answers changes nothing.
        pick.query = "qqzz"
        #expect(!pick.submitSearch() && pick.picked == "🏃‍♀️")
    }

    // MARK: Pick a colour

    @Test func theSevenAndTheWords() {
        let presets = (Self.pickers["presets"]?.arrayValue ?? []).compactMap(\.stringValue)
        #expect(ColourPickerWords.presetColours.map(\.rawValue) == presets)
        #expect(ColourPickerWords.presetColours.last == .grey && ColourPickerWords.presetColours.count == 7)
        // DetailsFields.jsx: `SIX = PRESET_COLOURS.filter((id) => id !== 'grey')`.
        #expect(ColourPickerWords.six.map(\.rawValue) == presets.filter { $0 != "grey" })
        #expect(ColourPickerWords.hexError == Self.pickers["hexError"]?.stringValue)

        let adjusted = Self.pairs("adjusted")
        #expect(adjusted.count == 14)
        for (color, note) in adjusted {
            #expect(Self.same(ColourPickerWords.adjustedNote(color), note.stringValue), "\(color)")
        }
        #expect(ColourPickerWords.adjustedNote(nil).isEmpty)
        // Both lines are said by some colour.
        #expect(Set(adjusted.compactMap { $0.1.stringValue }).count == 3)

        // DetailsFields.jsx#ColourField: the hex beside the label, and the
        // last circle's name.
        #expect(ColourPickerWords.fieldNote(.brick) == nil && ColourPickerWords.fieldNote(.grey) == nil)
        #expect(ColourPickerWords.fieldNote(TrackerLabels.colorIdOf("#c2267a")) == "#C2267A")
        for six in ColourPickerWords.six { #expect(ColourPickerWords.more(six) == "Any colour") }
        #expect(ColourPickerWords.more(.grey) == "Any colour, Grey chosen")
        #expect(ColourPickerWords.more(TrackerLabels.colorIdOf("#c2267a")) == "Any colour, #C2267A chosen")
    }

    /// `ColourSheet.jsx`'s opening: `held = colorIdOf(value)`; one of the
    /// seven starts from its solid (tokens.css, the same in both themes),
    /// anything else is a colour of its own.
    @Test func whatTheColourSheetOpensOn() {
        let solids = ["brick": "#C8432B", "slate": "#2563C9", "mustard": "#F2B53A", "moss": "#1F7A50", "plum": "#5B47D6",
                      "kraft": "#8A6F4A", "grey": "#6B6A75"]
        for theme in ThemedColor.Theme.allCases {
            for label in TrackerLabel.allCases {
                let pick = ColourPick(value: label.rawValue, theme: theme)
                #expect(pick.preset == label && !pick.isCustom, "\(label.rawValue)")
                #expect(pick.hex == solids[label.rawValue] && pick.text == pick.hex, "\(label.rawValue)")
                #expect(pick.label == label && pick.result == label.rawValue)
                #expect(pick.note.isEmpty && pick.error == nil)
            }
        }
        // No colour, an unknown id and half a hex are grey.
        for none in [nil, "", "teal", "#3E6CA", " Grey "] {
            #expect(ColourPick(value: none, theme: .light).preset == .grey, "\(none ?? "nil")")
        }
        #expect(ColourPick(value: " Slate ", theme: .dark).preset == .slate)

        let own = ColourPick(value: " #c2267a ", theme: .light)
        #expect(own.preset == nil && own.isCustom && own.hex == "#C2267A" && own.text == "#C2267A")
        #expect(own.label.rawValue == "#C2267A" && own.result == "#C2267A")
        #expect(own.note.isEmpty)
        // One drawn a shade off says so from the start.
        #expect(ColourPick(value: "#FF0000", theme: .light).note == "Drawn a little darker, so the words on it stay readable.")
    }

    /// `move`: `setPreset(''); setHsv(next); setText(hsvToHex(next));
    /// setTouched(false)`.
    @Test func thePickerMoves() {
        var pick = ColourPick(value: "brick", theme: .light)
        // The picker saying the preset's own colour back keeps the preset.
        pick.move(to: "#C8432B")
        #expect(pick.preset == .brick && pick.result == "brick")
        pick.move(to: "#c8432b")
        #expect(pick.preset == .brick)
        // Nothing that isn't a colour moves it.
        pick.move(to: nil)
        pick.move(to: "zz")
        #expect(pick.preset == .brick && pick.hex == "#C8432B")

        pick.move(to: "#d98a00")
        #expect(pick.preset == nil && pick.hex == "#D98A00" && pick.text == "#D98A00" && pick.result == "#D98A00")
        #expect(pick.note == "Drawn a little lighter, so the words on it stay readable.")

        // A move puts the field right again.
        pick.type("#D98")
        pick.type("#D98A0")
        pick.leaveHex()
        #expect(pick.error == ColourPickerWords.hexError)
        pick.move(to: "#3E6CA0")
        #expect(pick.error == nil && pick.text == "#3E6CA0" && !pick.touched)
    }

    /// `type`: `setText(raw); next = hexToHsv(raw); if (!next) return;
    /// setPreset(''); setHsv(next)`. The error: `touched && custom &&
    /// text.trim() && !typed`.
    @Test func theHexFieldIsTyped() {
        var pick = ColourPick(value: "moss", theme: .light)
        // Half a hex changes nothing but the field, and a preset has no error.
        pick.type("#C22")
        #expect(pick.preset == nil && pick.hex == "#CC2222", "three digits are a colour")
        pick = ColourPick(value: "moss", theme: .light)
        pick.type("#C2")
        #expect(pick.preset == .moss && pick.hex == "#1F7A50" && pick.text == "#C2")
        pick.leaveHex()
        #expect(pick.error == nil, "one of the seven is chosen, so the field is not what counts")
        #expect(pick.result == "moss")

        pick.type("c2267a")
        #expect(pick.preset == nil && pick.hex == "#C2267A" && pick.text == "c2267a" && pick.result == "#C2267A")
        #expect(pick.error == nil)
        // Left wrong, it says so; emptied, it says nothing.
        pick.type("c2267")
        #expect(pick.hex == "#C2267A" && pick.error == ColourPickerWords.hexError, "it was left already")
        pick.type("  ")
        #expect(pick.error == nil && pick.result == "#C2267A")
        pick.type("#GGGGGG")
        #expect(pick.error == ColourPickerWords.hexError && pick.hex == "#C2267A")

        // Not before it has been left.
        var fresh = ColourPick(value: "#C2267A", theme: .dark)
        fresh.type("#C2267")
        #expect(fresh.error == nil)
        fresh.leaveHex()
        #expect(fresh.error == ColourPickerWords.hexError)

        // The field holds seven characters (`maxLength={7}`).
        fresh.type("#3E6CA0FF")
        #expect(fresh.text == "#3E6CA0" && fresh.hex == "#3E6CA0" && fresh.error == nil)
    }

    /// `choose`: `setPreset(id); setTouched(false); startFrom(solidOf(id))`.
    @Test func oneOfTheSevenIsPressed() {
        var pick = ColourPick(value: "#C2267A", theme: .light)
        pick.type("#C22")
        pick.type("#C2")
        pick.leaveHex()
        #expect(pick.error == ColourPickerWords.hexError)
        pick.choose(.kraft, theme: .light)
        #expect(pick.preset == .kraft && pick.hex == "#8A6F4A" && pick.text == "#8A6F4A")
        #expect(pick.error == nil && pick.note.isEmpty && pick.result == "kraft" && !pick.touched)
        // A colour of someone's own is not one of the seven.
        pick.choose(TrackerLabels.colorIdOf("#C2267A"), theme: .light)
        #expect(pick.preset == .kraft)
        #expect(ColourPick.sampleName("  Guitar ") == "Guitar" && ColourPick.sampleName("  ") == "Your tracker")
        #expect(ColourPick.sampleName(nil) == "Your tracker")
    }

    // MARK: A tracker's Details

    /// `DetailsFields.jsx#draftEmoji`: `emojiOf(draft?.icon) || (mode ===
    /// 'create' ? '' : emojiFor(draftAsTracker(draft)))`, and the colour
    /// sheet's `emoji={draftEmoji(draft, mode) || emojiFor(draftAsTracker(draft))}`.
    @Test func theEmojiADraftShows() {
        var draft = TrackerDraft.empty
        draft.name = "Guitar"
        let standIn = TrackerGlyph.emoji(for: TrackerGlyph.draftAsTracker(draft))
        #expect(!standIn.isEmpty)
        #expect(DetailsMark.emoji(draft, isSettings: false).isEmpty, "New tracker has none until one is picked")
        #expect(DetailsMark.emoji(draft, isSettings: true) == standIn, "settings show the stand-in")
        #expect(DetailsMark.sampleEmoji(draft, isSettings: false) == standIn)
        #expect(DetailsMark.sampleEmoji(draft, isSettings: true) == standIn)

        draft.icon = "🎸"
        for isSettings in [false, true] {
            #expect(DetailsMark.emoji(draft, isSettings: isSettings) == "🎸")
            #expect(DetailsMark.sampleEmoji(draft, isSettings: isSettings) == "🎸")
        }
        // A word an old client stored is no emoji.
        draft.icon = "PenLine"
        #expect(DetailsMark.emoji(draft, isSettings: false).isEmpty)
        #expect(DetailsMark.emoji(draft, isSettings: true) == standIn)

        #expect(DetailsMark.buttonName("🎸") == "Emoji 🎸, change it")
        #expect(DetailsMark.buttonName("") == "Pick an emoji")
        #expect(DetailsMark.label == "Emoji")
    }
}
