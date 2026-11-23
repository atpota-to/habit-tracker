import Foundation

// utils/trackerGlyph.js (05 §2.7): the one glyph a tracker wears, the same
// on Home, the check-in card, the board, its page, the log sheet, groups
// and challenges.
//
// A tracker is never drawn with its emoji. The emoji and the name only pick
// which line glyph it wears, and `TrackerGlyph.name(for:kind:)` reads, in
// this order, stopping at the first that answers:
//
//   1. its emoji (`icon`): the first emoji's own code point, with variation
//      selectors, skin tones, keycaps and tags ignored, and a joined
//      sequence read part by part (a woman running is a run, a farmer a
//      garden);
//   2. a word in its name ("Evening jog" is a run), the glyphs tried in a
//      fixed order, so "Lift weights" is a lift, not a weight;
//   3. how it is logged: the plug for a number tracker that takes its days
//      from another app, else its input method, else the check-in card's
//      kind a caller passes;
//   4. its substrate;
//   5. `amount`.
//
// The colour beside the glyph is `TrackerLabels.colorIdOf` (00 C-23).

/// Every glyph a tracker can wear (TRACKER_GLYPHS, in the JS's order). The
/// app's icon set has one drawing for each (00 C-24).
public enum GlyphName: String, Sendable, CaseIterable {
    case run, water, mood, stretch, strength, garden, book, meditate, weight, sleep
    case trophy, yesNo, count, amount, rating, time, notes, form, project, plug
}

/// What the glyph rule reads of a tracker: its substrate (the JS's
/// `tracker.substrate ?? tracker.kind`) and its record's `icon`, `name`,
/// `inputMethod` and `connection`. A stored tracker is one of these, and so
/// is a draft, or a challenge not joined yet, as the tracker it would make.
public struct GlyphSubject: Sendable, Hashable {
    /// The substrate as written. One this app does not know picks nothing.
    public var substrate: String?
    public var value: TrackerValue

    public init(substrate: String?, value: TrackerValue) {
        self.substrate = substrate
        self.value = value
    }

    /// A stored tracker. A record that is no tracker has no substrate.
    public init(_ tracker: TrackerRef) {
        self.init(substrate: tracker.substrate?.rawValue, value: tracker.tracker)
    }
}

public enum TrackerGlyph {
    // MARK: Tables

    /// FALLBACK_GLYPH: the glyph when nothing else answers.
    public static let fallback: GlyphName = .amount

    /// EMOJI_GROUPS: for each glyph, the emoji that pick it, each one bare
    /// code point (no variation selector, no skin tone).
    private static let emojiGroups: [(glyph: GlyphName, scalars: [UInt32])] = [
        (.run, [0x1F3C3, 0x1F45F, 0x1F97E, 0x1F6B4, 0x1F3CA, 0x1F6B6]),
        (.water, [0x1F4A7, 0x1F6B0, 0x1F964, 0x1FAD7]),
        (.mood, [0x1F642, 0x1F60A, 0x1F600, 0x1F603, 0x1F604, 0x1F610, 0x1F641, 0x1F614, 0x1F60C, 0x1F970, 0x1F60D, 0x1F929,
                 0x1F622, 0x1F61E, 0x1FAE0]),
        (.stretch, [0x1F938, 0x1F9CE, 0x1F646]),
        (.strength, [0x1F3CB, 0x1F4AA, 0x1F93E]),
        (.garden, [0x1F331, 0x1F33F, 0x1FAB4, 0x1F955, 0x1F33B, 0x1F337, 0x1F345, 0x1F33E]),
        (.book, [0x1F4D6, 0x1F4DA, 0x1F4D5, 0x1F4D7, 0x1F4D8, 0x1F4D9, 0x1F516]),
        (.meditate, [0x1F9D8, 0x1F56F, 0x262E]),
        (.weight, [0x2696]),
        (.sleep, [0x1F634, 0x1F6CC, 0x1F4A4, 0x1F319]),
        // Not the dartboard: it is the emoji picker's first suggestion, for
        // any goal, and a game wears the trophy anyway.
        (.trophy, [0x1F3C6, 0x1F947, 0x1F3C5, 0x1F0CF, 0x1F3B2, 0x265F, 0x1F0A1]),
        (.project, [0x1F528, 0x1F6E0, 0x1F3D7, 0x1F9F1, 0x1FAB5, 0x1FA9A, 0x1F527]),
        (.notes, [0x1F4DD, 0x270F, 0x1F4D3, 0x1F4D4]),
        (.time, [0x23F1, 0x23F0, 0x231B]),
    ]

    private static let emojiByScalar: [UInt32: GlyphName] = {
        var table: [UInt32: GlyphName] = [:]
        for group in emojiGroups {
            for scalar in group.scalars { table[scalar] = group.glyph }
        }
        return table
    }()

    /// EMOJI_GLYPH: each emoji that picks a glyph, in the table's order.
    public static let emojiGlyph: [(emoji: String, glyph: GlyphName)] = emojiGroups.flatMap { group in
        group.scalars.compactMap { value in Unicode.Scalar(value).map { (String($0), group.glyph) } }
    }

    /// NAME_GLYPH: the words in a name that pick a glyph, tried in this
    /// order. Each pattern is the JS regular expression's own source; its
    /// flag is `i`.
    ///
    /// Beds in the plural, and a flower or raised bed, are a garden's (tried
    /// before sleep); a bed is sleep's, but not one you make. The run glyph
    /// is any way of getting about on your own steam, but not a cycle that
    /// is a sleep's, a period's or a moon's, nor a walkthrough.
    public static let nameGlyph: [(pattern: String, glyph: GlyphName)] = [
        (#"\b(run|runs|running|runner|runners|jog\w*|marathon\w*|5k|10k|walk|walks|walking|walked|walker|walkers|hike|hikes|hiked|hiker|hikers|hiking|swim|swims|swimming|swimmer|swimmers|bike ride\w*|biking)\b|(?<!\b(?:sleep|menstrual|period|moon|life|spin|wash)\s)\bcycl(?:e|es|ed|ing|ist|ists)\b(?!\s+(?:track\w*|length\w*|day\w*|phase\w*|sync\w*))"#, .run),
        (#"\b(water|hydrat\w*|drink\w*)\b"#, .water),
        (#"\b(mood\w*|feel\w*|happiness)\b"#, .mood),
        (#"\b(stretch\w*|yoga|mobility)\b"#, .stretch),
        (#"\b(strength|lift\w*|gym|workouts?|weights|training|squat\w*)\b"#, .strength),
        (#"\b(garden\w*|plant\w*|allotment\w*|beds|(?:flower|raised|seed|veg\w*) bed)\b"#, .garden),
        (#"\b(read\w*|book\w*)\b"#, .book),
        (#"\b(meditat\w*|mindful\w*|breath\w*)\b"#, .meditate),
        (#"\b(weight|weigh\w*)\b"#, .weight),
        (#"\b(sleep\w*|bedtime|naps?)\b|(?<!\b(?:make|makes|making|made) (?:the|my|your|our) )\bbed\b"#, .sleep),
    ]

    /// INPUT_GLYPH: how it is logged. A tracker's input method (`timer` is
    /// the retired number one), then the kinds of a check-in's card.
    public static let inputGlyph: [String: GlyphName] = [
        "toggle": .yesNo, "counter": .count, "value": .amount, "timer": .amount, "rating": .rating, "clock": .time,
        "note": .notes, "composer": .notes, "choice": .notes, "form": .form, "scorecard": .trophy,
        "yesno": .yesNo, "count": .count, "amount": .amount, "time": .time, "workout": .form, "game": .trophy,
        "project": .project,
    ]

    /// SUBSTRATE_GLYPH: what it is.
    public static let substrateGlyph: [String: GlyphName] = [
        "number": .amount, "time": .time, "list": .notes, "dataset": .form, "game": .trophy, "project": .project,
    ]

    // MARK: The glyph

    /// glyphNameFor: the glyph a tracker wears: its emoji, else a word in
    /// its name, else how it is logged (the plug when it takes its days
    /// from another app, its input method, the card `kind` given), else its
    /// substrate, else `amount`. nil is no tracker, which `kind` can still
    /// answer for.
    ///
    /// `kind` is a check-in card's kind (`yesno`, `amount`, `count`,
    /// `rating`, `note`, `choice`, `workout`, `time`, `game`, `project`).
    /// It answers only when the tracker itself does not say.
    ///
    /// The record is read as the JS reads it: an `icon`, a `name` or an
    /// `inputMethod` that is not text is read as the text `String(x)` makes
    /// of it, so a record another writer left odd answers here as it does
    /// on the web.
    public static func name(for tracker: TrackerRef?, kind: String? = nil) -> GlyphName {
        name(for: tracker.map(GlyphSubject.init), kind: kind)
    }

    /// The same for a tracker that is not stored: a draft, or a challenge's
    /// own setup (`draftAsTracker`, `challengeAsTracker`).
    ///
    /// Disfavoured for one call: a bare `nil` fits this and the record
    /// overload equally, and would not compile. It reads as no tracker,
    /// which answers the same.
    @_disfavoredOverload
    public static func name(for subject: GlyphSubject?, kind: String? = nil) -> GlyphName {
        let value = subject?.value.raw ?? [:]
        if let glyph = glyph(forEmoji: text(value["icon"])) { return glyph }
        if let glyph = glyph(forName: text(value["name"])) { return glyph }
        let substrate = subject?.substrate
        // Only a number tracker can be connected: a stray `connection` on
        // another substrate is not a plug.
        if let substrate, JSText.utf8Equal(substrate, "number"), Connections.hasConnection(value: value) { return .plug }
        return own(inputGlyph, text(value["inputMethod"])) ?? own(inputGlyph, kind) ?? own(substrateGlyph, substrate) ?? fallback
    }

    /// emojiParts: the parts of the first emoji in `icon`, each a single
    /// code point, with every modifier dropped: a weight lifter with its
    /// variation selector is the lifter alone, a woman running with a skin
    /// tone is the runner and the female sign, a farmer is a person and a
    /// sheaf. A second emoji, not joined to the first, ends it. Space at
    /// either end is skipped.
    public static func emojiParts(_ icon: String?) -> [String] {
        var parts: [String] = []
        var joined = false
        // `Array.from`: by code point, not by character.
        for scalar in JSText.trim(icon ?? "").unicodeScalars {
            if isModifier(scalar.value) { continue }
            if scalar.value == zeroWidthJoiner {
                joined = true
                continue
            }
            if !parts.isEmpty, !joined { break }
            parts.append(String(scalar))
            joined = false
        }
        return parts
    }

    /// glyphForEmoji: the glyph a tracker's emoji picks, or nil: that of the
    /// first of its parts the table knows.
    public static func glyph(forEmoji icon: String?) -> GlyphName? {
        for part in emojiParts(icon) {
            if let scalar = part.unicodeScalars.first, let glyph = emojiByScalar[scalar.value] { return glyph }
        }
        return nil
    }

    /// glyphForName: the glyph a word in a tracker's name picks, or nil.
    ///
    /// A word is whole and ASCII, whatever its case: "Brunch" holds no run,
    /// and a letter with an accent is no part of a word, as in the JS
    /// (`Caféwalk` holds a walk).
    public static func glyph(forName name: String?) -> GlyphName? {
        guard let name, !JSText.trim(name).isEmpty else { return nil }
        // The JS flag `i` folds ASCII letters and nothing else here: the
        // long s and the Kelvin sign are not an "s" and a "k". So the name
        // is lowered in ASCII alone and matched as it is.
        let subject = asciiLowercased(name)
        let range = NSRange(location: 0, length: subject.utf16.count)
        for entry in namePatterns where entry.regex.firstMatch(in: subject, options: [], range: range) != nil {
            return entry.glyph
        }
        return nil
    }

    // MARK: Trackers that are not stored yet

    /// SOURCE_TO_PICK: a collection no saved tracker has. It only marks a
    /// draft that will log itself before its source is chosen.
    static let sourceToPick = "source.to.pick"

    /// draftAsTracker: the tracker a draft would save as, as far as the
    /// glyph rule reads it, so New tracker's preview and its idea rows wear
    /// the glyph the saved tracker will, following the name and the emoji
    /// as they are typed. nil without a substrate (no kind picked yet).
    ///
    /// A draft that will log itself counts as connected before its source
    /// is picked: it cannot be saved without one.
    ///
    /// This takes the five things the JS reads of a draft. The form that
    /// takes a `TrackerDraft` whole comes with that type (05 §4.2 step 4).
    public static func draftAsTracker(substrate: Substrate?, name: String, icon: String?, inputMethod: InputMethod?,
                                      connection: ConnectionConfig?) -> GlyphSubject? {
        guard let substrate else { return nil }
        var value: JSONObject = ["name": .string(name)]
        if let icon, !icon.isEmpty { value["icon"] = .string(icon) }
        if let inputMethod { value["inputMethod"] = .string(inputMethod.rawValue) }
        if let connection {
            var config = connection.raw
            if !jsTruthy(config["collection"]) { config["collection"] = .string(sourceToPick) }
            value["connection"] = .object(config)
        }
        return GlyphSubject(substrate: substrate.rawValue, value: TrackerValue(raw: value))
    }

    /// challengeAsTracker: the tracker a challenge's own setup makes, which
    /// is what joining it by clone writes: the challenge's name, its icon
    /// or its template's, the template's input method or else the
    /// substrate's first. A streak not counted yet wears this tracker's
    /// glyph, so the glyph does not change on joining. nil without a
    /// substrate.
    ///
    /// The record is read raw, as the JS reads it: a substrate this app
    /// does not know still makes a tracker (it wears its input method's
    /// glyph), where the typed `ChallengeValue.substrate` would be nil.
    public static func challengeAsTracker(_ challenge: ChallengeValue?) -> GlyphSubject? {
        guard let v = challenge?.raw, let substrate = truthy(v["substrate"]) else { return nil }
        // `typeof template === 'object'`: a list is one too, and holds neither key.
        let template = v["template"]?.objectValue ?? [:]
        var value: JSONObject = ["name": truthy(v["name"]) ?? "Challenge"]
        if let icon = truthy(v["icon"]) ?? truthy(template["icon"]) { value["icon"] = icon }
        if substrate != .string("project") {
            let usual: JSONValue = substrate == .string("dataset") ? "form" : substrate == .string("time") ? "clock" : "value"
            value["inputMethod"] = truthy(template["inputMethod"]) ?? usual
        }
        return GlyphSubject(substrate: jsString(substrate), value: TrackerValue(raw: value))
    }

    // MARK: Inside

    private static let zeroWidthJoiner: UInt32 = 0x200D

    /// Code points that modify an emoji and name none: the text and emoji
    /// presentation selectors, the skin tones, the keycap, and the tags of
    /// a subdivision flag.
    private static func isModifier(_ value: UInt32) -> Bool {
        value == 0xFE0E || value == 0xFE0F || (0x1F3FB...0x1F3FF).contains(value) || value == 0x20E3
            || (0xE0020...0xE007F).contains(value)
    }

    /// JS `x || undefined`: the value when it is truthy.
    private static func truthy(_ value: JSONValue?) -> JSONValue? {
        jsTruthy(value) ? value : nil
    }

    /// JS `String(x ?? '')` of a value of the record, with nil for the
    /// empty answer: a key that is missing or `null` names nothing.
    private static func text(_ value: JSONValue?) -> String? {
        guard let value, !value.isNull else { return nil }
        return jsString(value)
    }

    /// The JS's `own(table, key)`: the table's own entry for a key. What an
    /// object inherits (`toString`) is no answer, and a dictionary has none
    /// to give. The keys are lower-case ASCII, which no other spelling is
    /// canonically equal to, so the dictionary's lookup is the JS's.
    private static func own(_ table: [String: GlyphName], _ key: String?) -> GlyphName? {
        key.flatMap { table[$0] }
    }

    /// A to Z as a to z, and every other character as it is.
    private static func asciiLowercased(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in s.unicodeScalars {
            if scalar.value >= 0x41, scalar.value <= 0x5A, let lower = Unicode.Scalar(scalar.value + 0x20) {
                out.append(lower)
            } else {
                out.append(scalar)
            }
        }
        return String(out)
    }

    /// The patterns of `nameGlyph`, compiled once. A pattern that did not
    /// compile is left out (`TrackerGlyphTests` holds the count at ten).
    static let namePatterns: [(regex: NSRegularExpression, glyph: GlyphName)] = nameGlyph.compactMap { entry in
        (try? NSRegularExpression(pattern: icuPattern(entry.pattern), options: [])).map { ($0, entry.glyph) }
    }

    /// A JS pattern of `nameGlyph` as ICU reads the same thing.
    ///
    /// The JS patterns have no `u` flag, so `\b`, `\w` and `\s` are the
    /// ASCII word characters and the JS whitespace set, where ICU's are
    /// Unicode's ("é" is a word character to ICU and not to JS, and ICU's
    /// `\s` has U+0085 and no U+FEFF). Each is written out. The pattern is
    /// matched against a name lowered in ASCII (`glyph(forName:)`), so its
    /// classes hold lower case alone.
    static func icuPattern(_ js: String) -> String {
        let word = "[a-z0-9_]"
        // A word boundary: a word character on one side and not on the other.
        let edge = "(?:(?<!\(word))(?=\(word))|(?<=\(word))(?!\(word)))"
        return js.replacingOccurrences(of: #"\b"#, with: edge)
            .replacingOccurrences(of: #"\w"#, with: word)
            .replacingOccurrences(of: #"\s"#, with: whitespaceClass)
    }

    /// ECMAScript's whitespace (`JSText.isWhitespace`) as an ICU character
    /// class, each code point by its number: tab to carriage return, the
    /// space, the no-break space, U+1680, U+2000 to U+200A, the two line
    /// separators, U+202F, U+205F, U+3000 and U+FEFF.
    static let whitespaceClass: String = {
        let ranges: [ClosedRange<UInt32>] = [
            0x09...0x0D, 0x20...0x20, 0xA0...0xA0, 0x1680...0x1680, 0x2000...0x200A, 0x2028...0x2029, 0x202F...0x202F,
            0x205F...0x205F, 0x3000...0x3000, 0xFEFF...0xFEFF,
        ]
        let point = { (value: UInt32) in "\\x{" + String(value, radix: 16) + "}" }
        return "[" + ranges.map { $0.count == 1 ? point($0.lowerBound) : point($0.lowerBound) + "-" + point($0.upperBound) }.joined() + "]"
    }()
}
