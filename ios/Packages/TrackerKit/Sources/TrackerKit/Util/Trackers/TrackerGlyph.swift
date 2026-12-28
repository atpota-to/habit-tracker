// A tracker's mark (docs/ios/port/05-utils-trackers.md §2.7, §3.3;
// `src/utils/trackerGlyph.js`; vectors §5.7, check-glyphs.mjs): the one
// answer every screen draws. Since web D-36 that is its emoji:
// `emoji(for:)`, the `icon` field's own emoji (`emoji(of:)`), else the one
// its line glyph stands in as (`emoji(_:)`, a workout's by its sport). The
// line glyph (`name(for:)`) is still worked out, since the stand-in is read
// off it, and the glyphs themselves are drawn for what is not a tracker.
// The first of these that answers names the glyph:
//
//   1. its emoji, read part by part with skin tones, variation selectors,
//      keycaps and tags dropped, so 🏋️ and 🏋🏽 are a lift and 🧑‍🌾 a garden;
//   2. a word in its name, the rules tried in a fixed order;
//   2b. a workout's sport (the run glyph for every one);
//   2c. Books or Films, by their connection, never the plug;
//   3. the plug when another app fills it in, else how it is logged;
//   4. what it is, for anything but a number, whose input the caller's
//      check-in card kind may say when the record doesn't;
//   5. the amount.
//
// The rules' regular expressions are read here by hand, over UTF-16 code
// units: every one is whole ASCII words, some with a tail, folded as `i`
// without `u` folds them (A to Z only).
//
// `colorIdOf` is 04's `TrackerLabels.colorIdOf`.

import Foundation

/// `TRACKER_GLYPHS`, in the JS order: the glyphs a tracker can wear, each
/// raw value the web's name for it. The drawings are 10's.
public enum GlyphName: String, Sendable, Codable, CaseIterable {
    case run, water, mood, stretch, strength, garden, book, meditate, weight, sleep,
         trophy, yesNo, count, amount, rating, time, notes, form, project, film, plug
}

/// What `glyphNameFor` reads of a tracker, a draft or a challenge's clone:
/// what it is (raw, so another client's word is kept) and its value's
/// `icon`, `name`, `inputMethod`, `connection`, `entryMode` and `sport`.
public struct GlyphSubject: Sendable, Hashable {
    public var substrate: String?
    public var value: TrackerValue

    public init(substrate: String?, value: TrackerValue) {
        self.substrate = substrate
        self.value = value
    }

    public init(_ tracker: TrackerRef) {
        self.init(substrate: tracker.substrate?.rawValue, value: tracker.tracker)
    }
}

/// What `draftAsTracker` reads of a tracker draft (05 §3.3's `TrackerDraft`,
/// with `entryModeName` and `sportName` its config's `entryMode` and `sport`).
public protocol GlyphDraft {
    var substrate: Substrate? { get }
    var inputMethod: InputMethod? { get }
    var name: String { get }
    var icon: String { get }
    var connection: ConnectionConfig? { get }
    var entryModeName: String? { get }
    var sportName: String? { get }
}

public enum TrackerGlyph {
    /// `FALLBACK_GLYPH`, when nothing else answers.
    public static let fallback: GlyphName = .amount

    /// `glyphNameFor(tracker, { kind })`: the glyph a tracker wears. `kind`
    /// is a check-in card's ("yesno", "workout", …) and only answers when the
    /// tracker itself doesn't say how it is logged.
    public static func name(for t: GlyphSubject?, kind: String? = nil) -> GlyphName {
        guard let t else { return kind.flatMap { inputGlyphs[$0] } ?? fallback }
        if let g = glyph(forEmoji: t.value.icon) ?? glyph(forName: t.value.name) ?? sportGlyph(t) { return g }
        if let library = Library.libraryOf(substrate: t.substrate, connection: t.value.raw["connection"]) {
            return Library.info(library).glyph
        }
        if t.substrate == Substrate.number.rawValue, Connections.hasConnection(value: t.value.raw) { return .plug }
        if let input = t.value.raw["inputMethod"]?.stringValue.flatMap({ inputGlyphs[$0] }) { return input }
        // A time, list, form, game or project is what it is: a caller's kind
        // only speaks for a number whose input the record doesn't say (D-36).
        let own = t.substrate.flatMap { substrateGlyphs[$0] }
        if t.substrate != Substrate.number.rawValue, let own { return own }
        return kind.flatMap { inputGlyphs[$0] } ?? own ?? fallback
    }

    public static func name(for t: TrackerRef?, kind: String? = nil) -> GlyphName {
        name(for: t.map { GlyphSubject($0) }, kind: kind)
    }

    // MARK: The emoji a tracker wears (D-36)

    /// `GLYPH_EMOJI`: the emoji each glyph stands in as, for a tracker with
    /// none of its own.
    public static func emoji(_ glyph: GlyphName) -> String {
        switch glyph {
        case .run: "\u{1F3C3}"                // 🏃
        case .water: "\u{1F4A7}"              // 💧
        case .mood: "\u{1F642}"               // 🙂
        case .stretch: "\u{1F938}"            // 🤸
        case .strength: "\u{1F3CB}\u{FE0F}"   // 🏋️
        case .garden: "\u{1F331}"             // 🌱
        case .book: "\u{1F4DA}"               // 📚
        case .meditate: "\u{1F9D8}"           // 🧘
        case .weight: "\u{2696}\u{FE0F}"      // ⚖️
        case .sleep: "\u{1F634}"              // 😴
        case .trophy: "\u{1F3C6}"             // 🏆
        case .yesNo: "\u{2705}"               // ✅
        case .count: "\u{1F522}"              // 🔢
        case .amount: "\u{1F4CF}"             // 📏
        case .rating: "\u{2B50}"              // ⭐
        case .time: "\u{23F1}\u{FE0F}"        // ⏱️
        case .notes: "\u{1F4DD}"              // 📝
        case .form: "\u{1F4CB}"               // 📋
        case .project: "\u{1F6E0}\u{FE0F}"    // 🛠️
        case .film: "\u{1F3AC}"               // 🎬
        case .plug: "\u{1F50C}"               // 🔌
        }
    }

    /// `SPORT_EMOJI`: a workout's stand-in by sport (the `workout-<sport>`
    /// templates' own emoji), in `Workout.sportIds`' order.
    public static let sportEmoji: KeyValuePairs<String, String> = [
        "run": "\u{1F3C3}", "ride": "\u{1F6B4}", "swim": "\u{1F3CA}", "walk": "\u{1F6B6}", "hike": "\u{1F97E}", "row": "\u{1F6A3}",
    ]

    /// `SPORT_EMOJI[sport]`, nil for a sport this app doesn't know.
    public static func sportEmoji(_ sport: String?) -> String? {
        sportEmoji.first { $0.key == sport }?.value
    }

    /// `TROPHY_EMOJI`: a race's emoji (a challenge that isn't a streak).
    public static let trophyEmoji = emoji(.trophy)

    /// `emojiOf(icon)`: the emoji an `icon` field holds: its first emoji,
    /// whole (skin tone, variation selector and ZWJ sequence kept, so it is
    /// drawn as it was picked), or "" when the field is empty or holds
    /// something else (a legacy icon name such as "PenLine"). The first
    /// grapheme cluster, when it is at most 32 UTF-16 units.
    public static func emoji(of icon: String?) -> String {
        let text = JSText.trim(icon ?? "")
        guard EmojiCatalog.startsEmoji(text), let first = text.first else { return "" }
        let whole = String(first)
        return JSText.utf16Count(whole) <= 32 ? whole : ""
    }

    /// `emojiOf` of a record's field: `String(icon ?? '')` first, as the JS
    /// reads any value.
    public static func emoji(of icon: JSONValue?) -> String {
        guard let icon, icon != .null else { return "" }
        return emoji(of: jsString(icon))
    }

    /// `emojiFor(tracker, { kind })`: the emoji a tracker wears: its own
    /// (`icon`), else the one its line glyph stands in as: a word in its
    /// name ("Evening jog" is 🏃), a workout's sport, Books or Films, how
    /// it is logged, what it is (`name(for:)`'s order). Never empty.
    public static func emoji(for t: GlyphSubject?, kind: String? = nil) -> String {
        guard let t else { return emoji(name(for: t, kind: kind)) }
        let mine = emoji(of: t.value.raw["icon"])
        if !mine.isEmpty { return mine }
        if let named = glyph(forName: t.value.name) { return emoji(named) }
        if sportGlyph(t) != nil { return sportEmoji(t.value.raw["sport"]?.stringValue) ?? emoji(.run) }
        return emoji(name(for: t, kind: kind))
    }

    public static func emoji(for t: TrackerRef?, kind: String? = nil) -> String {
        emoji(for: t.map { GlyphSubject($0) }, kind: kind)
    }

    // MARK: 1. The emoji

    /// `emojiParts(icon)`: the parts of the first emoji, one code point each,
    /// every modifier dropped: "🏃🏽‍♀️" is 🏃 and ♀. A second emoji, not
    /// joined to it, ends it.
    public static func emojiParts(_ icon: String?) -> [String] {
        var parts: [String] = []
        var joined = false
        for scalar in JSText.trim(icon ?? "").unicodeScalars where !isModifier(scalar.value) {
            if scalar.value == 0x200D {
                joined = true
                continue
            }
            if !parts.isEmpty, !joined { break }
            parts.append(String(scalar))
            joined = false
        }
        return parts
    }

    /// `glyphForEmoji(icon)`: the first part that is one of ours.
    public static func glyph(forEmoji icon: String?) -> GlyphName? {
        guard let icon, !icon.isEmpty else { return nil }
        return emojiParts(icon).lazy.compactMap { $0.unicodeScalars.first.flatMap { emojiGlyphs[$0] } }.first
    }

    /// Presentation selectors, skin tones, the keycap and the tags.
    private static func isModifier(_ cp: UInt32) -> Bool {
        cp == 0xFE0E || cp == 0xFE0F || cp == 0x20E3 || (0x1F3FB ... 0x1F3FF).contains(cp) || (0xE0020 ... 0xE007F).contains(cp)
    }

    /// `EMOJI_GROUPS`: each emoji its own code point, no selector or tone.
    /// Not 🎯: it is the first emoji offered for any goal ("Focus hours").
    static let emojiGroups: KeyValuePairs<GlyphName, String> = [
        .run: "\u{1F3C3}\u{1F45F}\u{1F97E}\u{1F6B4}\u{1F3CA}\u{1F6B6}",
        .water: "\u{1F4A7}\u{1F6B0}\u{1F964}\u{1FAD7}",
        .mood: "\u{1F642}\u{1F60A}\u{1F600}\u{1F603}\u{1F604}\u{1F610}\u{1F641}\u{1F614}\u{1F60C}\u{1F970}\u{1F60D}\u{1F929}\u{1F622}\u{1F61E}\u{1FAE0}",
        .stretch: "\u{1F938}\u{1F9CE}\u{1F646}",
        .strength: "\u{1F3CB}\u{1F4AA}\u{1F93E}",
        .garden: "\u{1F331}\u{1F33F}\u{1FAB4}\u{1F955}\u{1F33B}\u{1F337}\u{1F345}\u{1F33E}",
        .book: "\u{1F4D6}\u{1F4DA}\u{1F4D5}\u{1F4D7}\u{1F4D8}\u{1F4D9}\u{1F516}",
        .meditate: "\u{1F9D8}\u{1F56F}\u{262E}",
        .weight: "\u{2696}",
        .sleep: "\u{1F634}\u{1F6CC}\u{1F4A4}\u{1F319}",
        .trophy: "\u{1F3C6}\u{1F947}\u{1F3C5}\u{1F0CF}\u{1F3B2}\u{265F}\u{1F0A1}",
        .project: "\u{1F528}\u{1F6E0}\u{1F3D7}\u{1F9F1}\u{1FAB5}\u{1FA9A}\u{1F527}",
        .notes: "\u{1F4DD}\u{270F}\u{1F4D3}\u{1F4D4}",
        .time: "\u{23F1}\u{23F0}\u{231B}",
        .film: "\u{1F3AC}\u{1F39E}\u{1F37F}\u{1F4FD}\u{1F3A5}",
    ]

    /// `EMOJI_GLYPH`.
    private static let emojiGlyphs: [Unicode.Scalar: GlyphName] = Dictionary(
        uniqueKeysWithValues: emojiGroups.flatMap { glyph, list in list.unicodeScalars.map { ($0, glyph) } })

    // MARK: 2. The name

    /// `glyphForName(name)`: the first rule with a word in the name.
    public static func glyph(forName name: String?) -> GlyphName? {
        guard let name else { return nil }
        let text = NameWords(name)
        return text.isEmpty ? nil : nameRules.first { $0.matches(text) }?.glyph
    }

    /// `NAME_GLYPH`, tried in this order: "Lift weights" is a lift, not a
    /// weight, and "Book films" a book. Beds in the plural, and a flower or
    /// raised bed, are a garden's; a bed is sleep's, but not one you make. A
    /// cycle is a ride's unless it is a sleep's, a period's or a moon's.
    static let nameRules: [NameRule] = [
        NameRule(.run, "run runs running runner runners jog* marathon* 5k 10k walk walks walking walked walker walkers hike hikes hiked"
            + " hiker hikers hiking swim swims swimming swimmer swimmers biking") { text in
                text.has("bike", then: "ride*") || text.hasCycle
            },
        NameRule(.water, "water hydrat* drink*"),
        NameRule(.mood, "mood* feel* happiness"),
        NameRule(.stretch, "stretch* yoga mobility"),
        NameRule(.strength, "strength lift* gym workout workouts weights training squat*"),
        NameRule(.garden, "garden* plant* allotment* beds") { $0.has("flower raised seed veg*", then: "bed") },
        NameRule(.book, "read* book*"),
        NameRule(.film, "film films movie movies cinema"),
        NameRule(.meditate, "meditat* mindful* breath*"),
        NameRule(.weight, "weight weigh*"),
        NameRule(.sleep, "sleep* bedtime nap naps") { $0.hasBedNotMade },
    ]

    /// One glyph's words: "jog*" is any word that begins so.
    struct NameRule: Sendable {
        let glyph: GlyphName
        let words: [NameWord]
        let more: @Sendable (NameWords) -> Bool

        init(_ glyph: GlyphName, _ words: String, _ more: @escaping @Sendable (NameWords) -> Bool = { _ in false }) {
            self.glyph = glyph
            self.words = NameWord.list(words)
            self.more = more
        }

        func matches(_ text: NameWords) -> Bool {
            text.words.contains { word in words.contains { $0.matches(word.text) } } || more(text)
        }
    }

    struct NameWord: Sendable {
        let text: [UInt16]
        let anyTail: Bool

        static func list(_ s: String) -> [NameWord] {
            s.split(separator: " ").map { NameWord(text: Array(($0.last == "*" ? $0.dropLast() : $0).utf16), anyTail: $0.last == "*") }
        }

        func matches(_ word: ArraySlice<UInt16>) -> Bool {
            anyTail ? word.starts(with: text) : word.elementsEqual(text)
        }
    }

    /// A name as `\b` and `\w` see it: its runs of ASCII letters, digits and
    /// `_`, in lower case, and what is between two of them.
    struct NameWords: Sendable {
        let units: [UInt16]
        let words: [(start: Int, end: Int, text: ArraySlice<UInt16>)]
        let isEmpty: Bool

        init(_ name: String) {
            let units = name.utf16.map { (0x41 ... 0x5A).contains($0) ? $0 + 0x20 : $0 }
            var words: [(start: Int, end: Int, text: ArraySlice<UInt16>)] = []
            var start: Int?
            for i in 0 ... units.count {
                let isWord = i < units.count
                    && ((0x61 ... 0x7A).contains(units[i]) || (0x30 ... 0x39).contains(units[i]) || units[i] == 0x5F)
                if isWord { start = start ?? i } else if let s = start {
                    words.append((s, i, units[s ..< i]))
                    start = nil
                }
            }
            self.units = units
            self.words = words
            // Every rule needs a word, so a blank name and "🎨" both have none.
            isEmpty = words.isEmpty
        }

        /// What is between a word and the one before it, or nil for the first.
        private func gap(before i: Int) -> ArraySlice<UInt16>? {
            i > 0 && i < words.count ? units[words[i - 1].end ..< words[i].start] : nil
        }

        private func isOneSpace(before i: Int) -> Bool { gap(before: i).map { $0.elementsEqual([0x20]) } ?? false }

        /// Two words with one space between them.
        func has(_ first: String, then second: String) -> Bool {
            let first = NameWord.list(first), second = NameWord.list(second)
            return words.indices.dropFirst().contains { i in
                isOneSpace(before: i) && second.contains { $0.matches(words[i].text) } && first.contains { $0.matches(words[i - 1].text) }
            }
        }

        private static let cycles = NameWord.list("cycle cycles cycled cycling cyclist cyclists")
        private static let otherCycles = NameWord.list("sleep menstrual period moon life spin wash")
        private static let cycleOf = NameWord.list("track* length* day* phase* sync*")

        /// `(?<!\b(?:sleep|…)\s)\bcycl(?:e|…)\b(?!\s+(?:track\w*|…))`: a word
        /// right before it counts across one space of any kind, one after it
        /// across any number.
        var hasCycle: Bool {
            words.indices.contains { i in
                guard Self.cycles.contains(where: { $0.matches(words[i].text) }) else { return false }
                if let gap = gap(before: i), gap.count == 1, Self.isSpace(gap),
                   Self.otherCycles.contains(where: { $0.matches(words[i - 1].text) }) { return false }
                if let gap = gap(before: i + 1), Self.isSpace(gap),
                   Self.cycleOf.contains(where: { $0.matches(words[i + 1].text) }) { return false }
                return true
            }
        }

        private static let bed = NameWord.list("bed")
        private static let making = NameWord.list("make makes making made")
        private static let whose = NameWord.list("the my your our")

        /// `(?<!\b(?:make|…) (?:the|my|your|our) )\bbed\b`.
        var hasBedNotMade: Bool {
            words.indices.contains { i in
                guard Self.bed[0].matches(words[i].text) else { return false }
                return !(i > 1 && isOneSpace(before: i) && isOneSpace(before: i - 1)
                    && Self.whose.contains { $0.matches(words[i - 1].text) } && Self.making.contains { $0.matches(words[i - 2].text) })
            }
        }

        private static func isSpace(_ gap: ArraySlice<UInt16>) -> Bool {
            gap.allSatisfy { Unicode.Scalar($0).map(JSText.isWhitespace) ?? false }
        }
    }

    // MARK: 2b to 4. The sport, the input, the substrate

    /// `SPORT_GLYPH`, in `Workout.sportIds`' order.
    public static let sportGlyphs: KeyValuePairs<String, GlyphName> = [
        "run": .run, "ride": .run, "swim": .run, "walk": .run, "hike": .run, "row": .run,
    ]

    /// A workout's glyph, the run's for a sport this app doesn't know too;
    /// nil for anything that isn't a workout form.
    static func sportGlyph(_ t: GlyphSubject) -> GlyphName? {
        let isForm = t.substrate?.isEmpty != false || t.substrate == Substrate.dataset.rawValue
        guard isForm, t.value.entryModeRaw == FormEntryMode.workout.rawValue else { return nil }
        let sport = t.value.raw["sport"]?.stringValue
        return sportGlyphs.first { $0.key == sport }?.value ?? .run
    }

    /// `INPUT_GLYPH`: input methods (`timer` is the retired one), then
    /// check-in card kinds.
    static let inputGlyphs: [String: GlyphName] = [
        "toggle": .yesNo, "counter": .count, "value": .amount, "timer": .amount, "rating": .rating, "clock": .time,
        "note": .notes, "composer": .notes, "choice": .notes, "form": .form, "scorecard": .trophy,
        "yesno": .yesNo, "count": .count, "amount": .amount, "time": .time, "workout": .form, "game": .trophy, "project": .project,
    ]

    /// `SUBSTRATE_GLYPH`.
    static let substrateGlyphs: [String: GlyphName] = [
        "number": .amount, "time": .time, "list": .notes, "dataset": .form, "game": .trophy, "project": .project,
    ]

    // MARK: What isn't a tracker yet

    /// `draftAsTracker(draft)`: the tracker a draft would save as, as far as
    /// a glyph reads it, so "How it will look" wears the saved one's. One
    /// that will log itself counts as connected before its source is picked.
    /// nil before a kind is picked.
    public static func draftAsTracker(_ d: (any GlyphDraft)?) -> GlyphSubject? {
        guard let d, let substrate = d.substrate else { return nil }
        var value: JSONObject = ["name": .string(d.name)]
        if !d.icon.isEmpty { value["icon"] = .string(d.icon) }
        if let input = d.inputMethod { value["inputMethod"] = .string(input.rawValue) }
        if var connection = d.connection?.raw {
            if !jsTruthy(connection["collection"]) { connection["collection"] = "source.to.pick" }
            value["connection"] = .object(connection)
        }
        if substrate == .dataset, d.entryModeName == FormEntryMode.workout.rawValue {
            value["entryMode"] = "workout"
            if let sport = d.sportName, !sport.isEmpty { value["sport"] = .string(sport) }
        }
        return GlyphSubject(substrate: substrate.rawValue, value: TrackerValue(raw: value))
    }

    /// `challengeAsTracker(v)`: the tracker joining a challenge by clone
    /// makes, so its glyph doesn't change when you join.
    public static func challengeAsTracker(_ c: ChallengeValue?) -> GlyphSubject? {
        guard let c, let substrate = c.raw["substrate"]?.stringValue, !substrate.isEmpty else { return nil }
        let template = c.raw["template"]?.objectValue ?? [:]
        var value: JSONObject = ["name": jsTruthy(c.raw["name"]) ? c.raw["name"]! : "Challenge"]
        if let icon = [c.raw["icon"], template["icon"]].first(where: jsTruthy) ?? nil { value["icon"] = icon }
        if substrate != Substrate.project.rawValue {
            let first: InputMethod = switch substrate {
            case Substrate.dataset.rawValue: .form
            case Substrate.time.rawValue: .clock
            default: .value
            }
            value["inputMethod"] = jsTruthy(template["inputMethod"]) ? template["inputMethod"] : .string(first.rawValue)
        }
        if substrate == Substrate.dataset.rawValue, template["entryMode"] == "workout" {
            value["entryMode"] = "workout"
            if let sport = template["sport"]?.stringValue, Workout.isSport(sport) { value["sport"] = .string(sport) }
        }
        return GlyphSubject(substrate: substrate, value: TrackerValue(raw: value))
    }
}
