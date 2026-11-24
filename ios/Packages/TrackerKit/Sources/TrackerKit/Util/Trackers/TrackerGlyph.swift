// utils/trackerGlyph.js (05 §2.7): the one glyph a tracker wears, the same
// on Home, the check-in card, the board, its page, the log sheet, groups
// and challenges.
//
// A tracker is never drawn with its emoji. The emoji and the name only pick
// which line glyph it wears, and `TrackerGlyph.name(for:kind:healthDevice:)`
// reads, in this order, stopping at the first that answers:
//
//   1. its emoji (`icon`): the first emoji's own code point, with variation
//      selectors, skin tones, keycaps and tags ignored, and a joined
//      sequence read part by part (a woman running is a run, a farmer a
//      garden);
//   2. a word in its name ("Evening jog" is a run), the glyphs tried in a
//      fixed order, so "Lift weights" is a lift, not a weight;
//   3. how it is logged: the plug for a number tracker that takes its days
//      from another app or from Apple Health, else its input method, else
//      the check-in card's kind a caller passes;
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
    ///
    /// The plug is for a number tracker that logs itself: a connection, as
    /// the JS's `hasConnection` reads it, or an Apple Health link that
    /// reads (`Connections.logsItself`, 00 C-8). `healthDevice` is this
    /// device's Apple Health state, nil where it has none: a sensitive
    /// type's link is kept only there.
    public static func name(for tracker: TrackerRef?, kind: String? = nil, healthDevice: HealthDeviceState?) -> GlyphName {
        name(for: tracker.map(GlyphSubject.init), kind: kind, device: tracker.flatMap { healthDevice?.trackers[$0.uri] })
    }

    /// The same for a tracker that is not stored: a draft, or a challenge's
    /// own setup (`draftAsTracker`, `challengeAsTracker`). Neither is in
    /// this device's Apple Health state, so only a link in its own value
    /// makes the plug.
    ///
    /// Disfavoured for one call: a bare `nil` fits this and the record
    /// overload equally, and would not compile. It reads as no tracker,
    /// which answers the same.
    @_disfavoredOverload
    public static func name(for subject: GlyphSubject?, kind: String? = nil) -> GlyphName {
        name(for: subject, kind: kind, device: nil)
    }

    private static func name(for subject: GlyphSubject?, kind: String?, device: HealthDeviceEntry?) -> GlyphName {
        let value = subject?.value.raw ?? [:]
        if let glyph = glyph(forEmoji: text(value["icon"])) { return glyph }
        if let glyph = glyph(forName: text(value["name"])) { return glyph }
        let substrate = subject?.substrate
        // Only a number tracker wears it: a stray `connection` on another
        // substrate is not a plug.
        if let substrate, JSText.utf8Equal(substrate, "number"), Connections.logsItself(value: value, device: device) { return .plug }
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
        let subject = NamePattern.subject(name)
        return namePatterns.first { $0.pattern.test(subject) }?.glyph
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
    /// This takes the five things the JS reads of a draft;
    /// `draftAsTracker(_:)` takes a `TrackerDraft` whole.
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

    /// draftAsTracker of a whole draft (05 §2.7.4). nil without a draft or
    /// a substrate.
    public static func draftAsTracker(_ d: TrackerDraft?) -> GlyphSubject? {
        guard let d else { return nil }
        return draftAsTracker(substrate: d.substrate, name: d.name, icon: d.icon, inputMethod: d.inputMethod, connection: d.connection?.config)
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

    /// The patterns of `nameGlyph`, read once. A pattern `NamePattern` does
    /// not read is left out, on every platform alike (`TrackerGlyphTests`
    /// holds the count at ten).
    static let namePatterns: [(pattern: NamePattern, glyph: GlyphName)] = nameGlyph.compactMap { entry in
        NamePattern(entry.pattern).map { ($0, entry.glyph) }
    }
}

/// One JS regular expression of NAME_GLYPH, read from its own source and
/// matched by hand, as V8 matches it without the `u` flag.
///
/// Nothing here is ICU's or Foundation's, so a name picks the same glyph
/// on every platform, and the tests of one vouch for the others. (ICU's
/// `\b`, `\w`, `\s` and `(?i)` each differ from the JS's, and whether a
/// pattern compiles is the ICU version's to say.)
///
/// It reads what the ten patterns are written with and nothing else: a
/// lower-case letter, a digit or a space as itself, `\b`, `\w`, `\s`,
/// groups (capturing or not; nothing reads a capture), `|`, the greedy
/// `*`, `+` and `?` after a single character, `(?<!…)` over text of a
/// bounded length, and `(?!…)`. A word character is `[A-Za-z0-9_]`, a
/// boundary lies between one and something else, and a space is
/// ECMAScript's (`JSText.isWhitespace`). The patterns' flag is `i`, which
/// without `u` folds ASCII letters alone: the caller lowers A to Z in the
/// text (`subject`), and a pattern with a capital in it is refused, since
/// it would then match nothing.
///
/// A name can be any length (a record is whatever its repo holds), so the
/// work is kept in step with it: a repeat is counted in a loop, not by a
/// call a character, a lookbehind looks back no further than its pattern
/// can reach, and a place where no match can begin is passed over by its
/// first character. The depth of calls goes by the pattern alone.
struct NamePattern: Sendable {
    /// A set of ASCII code points.
    struct ASCIISet: Sendable, Hashable {
        private var low: UInt64 = 0
        private var high: UInt64 = 0

        init(_ ranges: ClosedRange<UInt32>...) {
            for range in ranges { for value in range { insert(value) } }
        }

        func contains(_ value: UInt32) -> Bool {
            value < 64 ? low & (1 << UInt64(value)) != 0 : value < 128 && high & (1 << UInt64(value - 64)) != 0
        }

        /// Adds an ASCII code point; any other is not held.
        mutating func insert(_ value: UInt32) {
            if value < 64 { low |= 1 << UInt64(value) } else if value < 128 { high |= 1 << UInt64(value - 64) }
        }

        mutating func formUnion(_ other: ASCIISet) {
            low |= other.low
            high |= other.high
        }

        /// `\w` without the `u` flag: `[A-Za-z0-9_]`.
        static let word = ASCIISet(0x30...0x39, 0x41...0x5A, 0x5F...0x5F, 0x61...0x7A)
    }

    indirect enum Node: Sendable, Hashable {
        /// Literal code points in a row, each itself.
        case text([Unicode.Scalar])
        /// `\w`.
        case word
        /// `\s`.
        case space
        /// `\b`.
        case boundary
        /// One after another.
        case sequence([Node])
        /// `a|b`, tried in order.
        case either([Option])
        /// `x*`, `x+`, `x?` of one literal, `\w` or `\s`: as many as it can
        /// take, giving back one at a time.
        case repeated(Node, atLeast: Int, atMost: Int?)
        /// `(?<!x)`: no match of `x` ends here. `reach` is the most code
        /// points `x` can take.
        case notBehind(Node, reach: Int)
        /// `(?!x)`: no match of `x` starts here.
        case notAhead(Node)
    }

    /// One side of an `a|b`. `starts` holds the code points a match of it
    /// can begin with, so a side that cannot begin here is not tried; nil
    /// when that is not known (it can take nothing, or begin with a space
    /// that is not ASCII).
    struct Option: Sendable, Hashable {
        var starts: ASCIISet?
        var node: Node
    }

    let root: Node
    /// The code points a match can begin with, as in `Option`.
    let starts: ASCIISet?

    /// nil for a source that holds something this does not read.
    init?(_ source: String) {
        var parser = Parser(source: Array(source.unicodeScalars))
        guard let node = parser.alternation(), parser.atEnd else { return nil }
        root = node
        starts = Self.starts(of: node)
    }

    /// A name as `test` takes it, for a pattern whose flag is `i`: its code
    /// points, A to Z lowered and every other as it is. The flag folds
    /// ASCII letters and nothing else here: the long s and the Kelvin sign
    /// are not an "s" and a "k".
    static func subject(_ name: String) -> [Unicode.Scalar] {
        name.unicodeScalars.map { scalar in
            scalar.value >= 0x41 && scalar.value <= 0x5A ? Unicode.Scalar(scalar.value + 0x20) ?? scalar : scalar
        }
    }

    /// `re.test(text)`: does the pattern match anywhere in the text?
    func test(_ text: [Unicode.Scalar]) -> Bool {
        guard let starts else { return (0...text.count).contains { Self.match(root, text, $0) { _ in true } } }
        for at in text.indices where starts.contains(text[at].value) {
            if Self.match(root, text, at, { _ in true }) { return true }
        }
        return false
    }

    /// Does `node` match at `at`, with `then` true of where it ends? `then`
    /// is the rest of the pattern, so a part that could end in several
    /// places is tried at each (backtracking).
    private static func match(_ node: Node, _ text: [Unicode.Scalar], _ at: Int, _ then: (Int) -> Bool) -> Bool {
        switch node {
        case .text(let wanted):
            guard at + wanted.count <= text.count else { return false }
            for offset in wanted.indices where text[at + offset] != wanted[offset] { return false }
            return then(at + wanted.count)
        case .word:
            return at < text.count && ASCIISet.word.contains(text[at].value) && then(at + 1)
        case .space:
            return at < text.count && JSText.isWhitespace(text[at]) && then(at + 1)
        case .boundary:
            let before = at > 0 && ASCIISet.word.contains(text[at - 1].value)
            let after = at < text.count && ASCIISet.word.contains(text[at].value)
            return before != after && then(at)
        case .sequence(let nodes):
            return matchAll(nodes[...], text, at, then)
        case .either(let options):
            let head = at < text.count ? text[at].value : nil
            for option in options {
                if let starts = option.starts {
                    guard let head, starts.contains(head) else { continue }
                }
                if match(option.node, text, at, then) { return true }
            }
            return false
        case .repeated(let inner, let atLeast, let atMost):
            // `inner` takes one code point at a time: count the run, then
            // try the rest after the whole of it, and after one fewer.
            var end = at
            while end < text.count, atMost.map({ end - at < $0 }) ?? true, takes(inner, text[end]) { end += 1 }
            while end - at >= atLeast {
                if then(end) { return true }
                end -= 1
            }
            return false
        case .notBehind(let inner, let reach):
            // V8 reads a lookbehind backwards; with no captures to fill, that
            // finds a match exactly when some start gives one that ends here.
            for start in stride(from: at, through: max(0, at - reach), by: -1) where match(inner, text, start, { $0 == at }) { return false }
            return then(at)
        case .notAhead(let inner):
            return !match(inner, text, at, { _ in true }) && then(at)
        }
    }

    private static func matchAll(_ nodes: ArraySlice<Node>, _ text: [Unicode.Scalar], _ at: Int, _ then: (Int) -> Bool) -> Bool {
        guard let first = nodes.first else { return then(at) }
        return match(first, text, at) { matchAll(nodes.dropFirst(), text, $0, then) }
    }

    /// Does a node that takes one code point take this one?
    private static func takes(_ node: Node, _ scalar: Unicode.Scalar) -> Bool {
        switch node {
        case .text(let wanted): wanted.count == 1 && wanted[0] == scalar
        case .word: ASCIISet.word.contains(scalar.value)
        case .space: JSText.isWhitespace(scalar)
        default: false
        }
    }

    /// The most code points a node can take, or nil when there is no limit.
    private static func reach(_ node: Node) -> Int? {
        switch node {
        case .text(let wanted): return wanted.count
        case .word, .space: return 1
        case .boundary, .notBehind, .notAhead: return 0
        case .sequence(let nodes):
            var total = 0
            for node in nodes {
                guard let part = reach(node) else { return nil }
                total += part
            }
            return total
        case .either(let options):
            var most = 0
            for option in options {
                guard let part = reach(option.node) else { return nil }
                most = max(most, part)
            }
            return most
        case .repeated(_, _, let atMost):
            return atMost
        }
    }

    /// The code points a match of `node` can begin with, or nil when that
    /// is not known: the node can take nothing at all, or can begin with a
    /// space, which need not be ASCII.
    private static func starts(of node: Node) -> ASCIISet? {
        guard let first = firsts(node), !first.empty else { return nil }
        return first.set
    }

    /// What a match of `node` can begin with, and whether it can take
    /// nothing; nil when it can begin with a space.
    private static func firsts(_ node: Node) -> (set: ASCIISet, empty: Bool)? {
        switch node {
        case .text(let wanted):
            guard let first = wanted.first else { return (ASCIISet(), true) }
            return (ASCIISet(first.value...first.value), false)
        case .word:
            return (.word, false)
        case .space:
            return nil
        case .boundary, .notBehind, .notAhead:
            return (ASCIISet(), true)
        case .sequence(let nodes):
            var set = ASCIISet()
            for node in nodes {
                guard let part = firsts(node) else { return nil }
                set.formUnion(part.set)
                if !part.empty { return (set, false) }
            }
            return (set, true)
        case .either(let options):
            var set = ASCIISet()
            var empty = false
            for option in options {
                guard let part = firsts(option.node) else { return nil }
                set.formUnion(part.set)
                empty = empty || part.empty
            }
            return (set, empty)
        case .repeated(let inner, let atLeast, _):
            guard let part = firsts(inner) else { return nil }
            return (part.set, part.empty || atLeast == 0)
        }
    }

    /// Reads a pattern's source: `alternation := sequence ('|' sequence)*`,
    /// `sequence := (atom ('*' | '+' | '?')?)*`.
    private struct Parser {
        let source: [Unicode.Scalar]
        var at = 0

        var atEnd: Bool { at == source.count }
        private var next: Unicode.Scalar? { at < source.count ? source[at] : nil }

        private mutating func take(_ text: String) -> Bool {
            let wanted = Array(text.unicodeScalars)
            guard at + wanted.count <= source.count, Array(source[at..<(at + wanted.count)]) == wanted else { return false }
            at += wanted.count
            return true
        }

        mutating func alternation() -> Node? {
            var options: [Node] = []
            repeat {
                guard let option = sequence() else { return nil }
                options.append(option)
            } while take("|")
            return options.count == 1 ? options[0] : .either(options.map { Option(starts: NamePattern.starts(of: $0), node: $0) })
        }

        private mutating func sequence() -> Node? {
            var nodes: [Node] = []
            while let scalar = next, scalar != "|", scalar != ")" {
                guard let piece = atom() else { return nil }
                let repeats: (atLeast: Int, atMost: Int?)? =
                    take("*") ? (0, nil) : take("+") ? (1, nil) : take("?") ? (0, 1) : nil
                // A second quantifier (`x*?`, lazy) is not read.
                if repeats != nil, let after = next, after == "*" || after == "+" || after == "?" { return nil }
                if let repeats {
                    // Only a single character is repeated: a literal, `\w` or `\s`.
                    switch piece {
                    case .text, .word, .space: nodes.append(.repeated(piece, atLeast: repeats.atLeast, atMost: repeats.atMost))
                    default: return nil
                    }
                } else if case .text(let one) = piece, case .text(let run)? = nodes.last {
                    // Literals in a row are one run.
                    nodes[nodes.count - 1] = .text(run + one)
                } else {
                    nodes.append(piece)
                }
            }
            return nodes.count == 1 ? nodes[0] : .sequence(nodes)
        }

        private mutating func atom() -> Node? {
            if take("(") {
                let inner: Node?
                if take("?:") {
                    inner = alternation()
                } else if take("?<!") {
                    // A lookbehind with no limit to what it takes is not read.
                    inner = alternation().flatMap { behind in NamePattern.reach(behind).map { .notBehind(behind, reach: $0) } }
                } else if take("?!") {
                    inner = alternation().map(Node.notAhead)
                } else if next == "?" {
                    return nil                   // a group of another kind: (?=, (?<=, (?<name>
                } else {
                    inner = alternation()
                }
                guard let inner, take(")") else { return nil }
                // A group that holds one run of literals is still a group: `(ab)c` and `(ab)?` are not `abc` and `ab?`.
                if case .text = inner { return .sequence([inner]) }
                return inner
            }
            if take("\\") {
                guard let escaped = next else { return nil }
                at += 1
                switch escaped {
                case "b": return .boundary
                case "w": return .word
                case "s": return .space
                default: return nil
                }
            }
            guard let scalar = next else { return nil }
            // A lower-case letter, a digit or a space is itself. Anything else
            // is a capital, which the lowered text never holds, or a sign of
            // the syntax this does not read (`.`, `[`, `{`, `^`, `$`, `*`).
            switch scalar.value {
            case 0x61...0x7A, 0x30...0x39, 0x20:
                at += 1
                return .text([scalar])
            default:
                return nil
            }
        }
    }
}
