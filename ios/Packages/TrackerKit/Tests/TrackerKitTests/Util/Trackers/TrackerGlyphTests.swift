import Foundation
import Testing
@testable import TrackerKit

/// `TrackerGlyph` against utils/trackerGlyph.js: 05 §5.7's vectors, which
/// are scripts/check-glyphs.mjs's cases (the tables, the fixture trackers,
/// the order, the emoji edge cases, drafts and challenges), then
/// `js-catalogues-glyphs.json`. The colour beside the glyph, `colorIdOf`,
/// is `TrackerLabels`' and its vectors are in `LabelsTests`.
@Suite struct TrackerGlyphTests {
    // check-glyphs' builders. `N(name, inputMethod = 'toggle', substrate = 'number', icon)`.
    private static func named(_ name: String, _ inputMethod: String? = "toggle", _ substrate: String = "number", icon: String? = nil) -> GlyphSubject {
        var value: JSONObject = ["name": .string(name)]
        if let inputMethod { value["inputMethod"] = .string(inputMethod) }
        if let icon { value["icon"] = .string(icon) }
        return GlyphSubject(substrate: substrate, value: TrackerValue(raw: value))
    }

    /// `T(value, substrate = 'number')`.
    private static func tracker(_ value: JSONObject = [:], _ substrate: String? = "number") -> GlyphSubject {
        GlyphSubject(substrate: substrate, value: TrackerValue(raw: value))
    }

    private static func glyph(_ subject: GlyphSubject?, kind: String? = nil) -> GlyphName {
        TrackerGlyph.name(for: subject, kind: kind)
    }

    private static let connected: JSONValue = ["collection": "app.bsky.feed.post", "metric": "count"]

    // MARK: The tables (05 §2.7.1)

    @Test func theTwentyGlyphs() {
        #expect(GlyphName.allCases.map(\.rawValue) == [
            "run", "water", "mood", "stretch", "strength", "garden", "book", "meditate", "weight", "sleep",
            "trophy", "yesNo", "count", "amount", "rating", "time", "notes", "form", "project", "plug",
        ])
        #expect(TrackerGlyph.fallback == .amount)
        #expect(TrackerGlyph.inputGlyph == [
            "toggle": .yesNo, "counter": .count, "value": .amount, "timer": .amount, "rating": .rating, "clock": .time,
            "note": .notes, "composer": .notes, "choice": .notes, "form": .form, "scorecard": .trophy,
            "yesno": .yesNo, "count": .count, "amount": .amount, "time": .time, "workout": .form, "game": .trophy, "project": .project,
        ])
        #expect(TrackerGlyph.substrateGlyph == ["number": .amount, "time": .time, "list": .notes, "dataset": .form, "game": .trophy, "project": .project])
        // Every input method and every substrate has a glyph.
        for input in InputMethod.allCases { #expect(TrackerGlyph.inputGlyph[input.rawValue] != nil, "\(input)") }
        for substrate in Substrate.allCases { #expect(TrackerGlyph.substrateGlyph[substrate.rawValue] != nil, "\(substrate)") }
        // The ten name patterns, in the order they are tried, and each one read.
        #expect(TrackerGlyph.nameGlyph.map(\.glyph) == [.run, .water, .mood, .stretch, .strength, .garden, .book, .meditate, .weight, .sleep])
        #expect(TrackerGlyph.namePatterns.count == 10)
        #expect(TrackerGlyph.namePatterns.map(\.glyph) == TrackerGlyph.nameGlyph.map(\.glyph))
        // Each can begin only with a few letters, so most of a name is passed over.
        #expect(TrackerGlyph.namePatterns.allSatisfy { $0.pattern.starts != nil })
    }

    /// 05 §5.7's code points, grouped by glyph in the table's order. Each
    /// key is one bare code point: `emojiParts(key)` is `[key]`
    /// (check-glyphs: "the emoji table is keyed by bare code points").
    @Test func theEmojiTable() {
        let table: [(GlyphName, [UInt32])] = [
            (.run, [0x1F3C3, 0x1F45F, 0x1F97E, 0x1F6B4, 0x1F3CA, 0x1F6B6]),
            (.water, [0x1F4A7, 0x1F6B0, 0x1F964, 0x1FAD7]),
            (.mood, [0x1F642, 0x1F60A, 0x1F600, 0x1F603, 0x1F604, 0x1F610, 0x1F641, 0x1F614, 0x1F60C, 0x1F970, 0x1F60D, 0x1F929, 0x1F622, 0x1F61E, 0x1FAE0]),
            (.stretch, [0x1F938, 0x1F9CE, 0x1F646]),
            (.strength, [0x1F3CB, 0x1F4AA, 0x1F93E]),
            (.garden, [0x1F331, 0x1F33F, 0x1FAB4, 0x1F955, 0x1F33B, 0x1F337, 0x1F345, 0x1F33E]),
            (.book, [0x1F4D6, 0x1F4DA, 0x1F4D5, 0x1F4D7, 0x1F4D8, 0x1F4D9, 0x1F516]),
            (.meditate, [0x1F9D8, 0x1F56F, 0x262E]),
            (.weight, [0x2696]),
            (.sleep, [0x1F634, 0x1F6CC, 0x1F4A4, 0x1F319]),
            (.trophy, [0x1F3C6, 0x1F947, 0x1F3C5, 0x1F0CF, 0x1F3B2, 0x265F, 0x1F0A1]),
            (.project, [0x1F528, 0x1F6E0, 0x1F3D7, 0x1F9F1, 0x1FAB5, 0x1FA9A, 0x1F527]),
            (.notes, [0x1F4DD, 0x270F, 0x1F4D3, 0x1F4D4]),
            (.time, [0x23F1, 0x23F0, 0x231B]),
        ]
        let want = table.flatMap { glyph, scalars in scalars.map { (value: $0, glyph: glyph) } }
        #expect(TrackerGlyph.emojiGlyph.count == 75)
        #expect(TrackerGlyph.emojiGlyph.map(\.glyph) == want.map(\.glyph))
        #expect(TrackerGlyph.emojiGlyph.map { $0.emoji.unicodeScalars.map(\.value) } == want.map { [$0.value] })
        for entry in TrackerGlyph.emojiGlyph {
            #expect(TrackerGlyph.emojiParts(entry.emoji) == [entry.emoji], "\(entry.emoji)")
            #expect(TrackerGlyph.glyph(forEmoji: entry.emoji) == entry.glyph, "\(entry.emoji)")
        }
        // Not the dartboard: it is any goal's emoji, and a game is a trophy anyway.
        #expect(TrackerGlyph.glyph(forEmoji: "🎯") == nil)
    }

    // MARK: 05 §5.7: the names the presets meant

    @Test func theNamesThePresetsMeant() {
        let glyph = Self.glyph
        let N = Self.named
        // Beds: a garden's in the plural or with a kind of bed; sleep's alone; not one you make.
        #expect(glyph(N("Build raised beds", nil, "project", "🪵"), nil) == .project)      // the wood is a build
        #expect(glyph(N("Build raised beds", nil, "project", nil), nil) == .garden)
        #expect(glyph(N("Beds to weed", "toggle", "number", nil), nil) == .garden)
        #expect(glyph(N("Weed the flower bed", "toggle", "number", nil), nil) == .garden)
        #expect(glyph(N("In bed by 11", "toggle", "number", nil), nil) == .sleep)
        #expect(glyph(N("Bed by 10:30", "toggle", "number", nil), nil) == .sleep)
        #expect(glyph(N("Bedtime", "toggle", "number", nil), nil) == .sleep)
        #expect(glyph(N("Naps", "counter", "number", nil), nil) == .sleep)
        #expect(glyph(N("Make the bed", "toggle", "number", nil), nil) == .yesNo)
        #expect(glyph(N("Made my bed", "toggle", "number", nil), nil) == .yesNo)
        #expect(glyph(N("Making the bed", "counter", "number", nil), nil) == .count)
        #expect(glyph(N("Bedroom tidy", "toggle", "number", nil), nil) == .yesNo)
        #expect(glyph(N("Read before bed", "toggle", "number", nil), nil) == .book)         // the book is tried first
        // A workout is a lift.
        #expect(glyph(N("Workouts", nil, "dataset", nil), nil) == .strength)
        #expect(glyph(N("Workout", nil, "dataset", nil), nil) == .strength)
        // The dartboard is any goal, not a game.
        #expect(glyph(N("Focus hours", "value", "number", "🎯"), nil) == .amount)
        #expect(glyph(N("Darts", "scorecard", "game", "🎯"), nil) == .trophy)               // a game is a trophy anyway
    }

    // MARK: 05 §5.7: the order

    @Test func theEmojiBeatsTheName() {
        #expect(Self.glyph(Self.tracker(["name": "Run", "icon": "📖"])) == .book)
        #expect(Self.glyph(Self.tracker(["name": "Reading", "icon": "🏃"], "time")) == .run)
        #expect(Self.glyph(Self.tracker(["name": "Lift", "icon": "🏋\u{FE0F}"])) == .strength)
    }

    @Test func aWordInTheNameBeatsHowItIsLogged() {
        let glyph = { (value: JSONObject, substrate: String) in Self.glyph(Self.tracker(value, substrate)) }
        #expect(glyph(["name": "Evening jog", "inputMethod": "toggle"], "number") == .run)
        #expect(glyph(["name": "Garden log", "inputMethod": "note"], "list") == .garden)
        #expect(glyph(["name": "Sleep", "inputMethod": "clock"], "time") == .sleep)
        #expect(glyph(["name": "Read every day"], "number") == .book)
        // Glyphs are tried in a fixed order: "Lift weights" is a lift, not a weight.
        #expect(glyph(["name": "Lift weights"], "number") == .strength)
        #expect(glyph(["name": "Read before bed"], "number") == .book)
        // Whole words only.
        #expect(glyph(["name": "Brunch", "inputMethod": "counter"], "number") == .count)
        #expect(glyph(["name": "Already", "inputMethod": "toggle"], "number") == .yesNo)
        // An emoji the table doesn't know falls through to the name.
        #expect(glyph(["name": "Morning run", "icon": "🦄"], "number") == .run)
        // Getting about on your own steam wears the run glyph.
        for name in ["Cycling", "Cycle to work", "Cyclists", "Bike rides", "Biking", "Swimming", "Swims", "Night walks", "Walk the dog", "Walking",
                     "Hiking", "Hikes", "Hike miles"] {
            #expect(glyph(["name": .string(name), "inputMethod": "value"], "number") == .run, "\(name)")
        }
        // A walk by its name or by its emoji.
        #expect(glyph(["name": "Night walks", "inputMethod": "value"], "number") == glyph(["name": "Run", "icon": "🚶"], "number"))
        // But not a cycle that is a sleep's, a period's or a phase, nor a walkthrough.
        #expect(glyph(["name": "Sleep cycles", "inputMethod": "value"], "number") == .sleep)
        #expect(glyph(["name": "Cycle tracking", "inputMethod": "toggle"], "number") == .yesNo)
        #expect(glyph(["name": "Menstrual cycle", "inputMethod": "toggle"], "number") == .yesNo)
        #expect(glyph(["name": "Cycle day", "inputMethod": "counter"], "number") == .count)
        #expect(glyph(["name": "Walkthroughs", "inputMethod": "counter"], "number") == .count)
        #expect(glyph(["name": "Swimwear", "inputMethod": "value"], "number") == .amount)
    }

    /// The plug is for a number tracker that logs itself (00 C-8): an
    /// Apple Health link that reads does too, in the record or kept only on
    /// this device; a link that only saves does not.
    @Test func aTrackerAppleHealthFillsInWearsThePlug() {
        func record(_ value: JSONObject, _ substrate: Substrate = .number) -> TrackerRef {
            let collection = substrate.collection.nsid
            return TrackerRef(uri: buildAtUri(did: "did:plc:x", collection: collection, rkey: "1"), rkey: "1", collection: collection, value: value)
        }
        let pulse = record(["name": "Resting pulse", "inputMethod": "value", "unit": "bpm"])
        let entry = HealthDeviceEntry(syncHere: true, localLink: ["metric": "restingHeartRate", "direction": "read", "aggregation": "latest"])
        let local = HealthDeviceState(trackers: [pulse.uri: entry])
        #expect(TrackerGlyph.name(for: pulse, healthDevice: local) == .plug)
        #expect(TrackerGlyph.name(for: pulse, healthDevice: nil) == .amount)
        // Another tracker's entry is not this one's.
        #expect(TrackerGlyph.name(for: record(["name": "Resting pulse", "inputMethod": "value"]), healthDevice: HealthDeviceState(
            trackers: ["at://did:plc:x/to.atpota.tracker.number/2": entry])) == .amount)
        // In the record.
        let steps = record(["name": "Daily total", "inputMethod": "counter", "health": ["metric": "steps", "direction": "read"]])
        #expect(TrackerGlyph.name(for: steps, healthDevice: nil) == .plug)
        // Saving alone: logged by hand.
        let saved = record(["name": "Intake", "inputMethod": "value", "health": ["metric": "water", "direction": "write"]])
        #expect(TrackerGlyph.name(for: saved, healthDevice: nil) == .amount)
        // Only a number tracker wears it.
        let sessions = record(["name": "Sit", "inputMethod": "clock", "health": ["metric": "mindfulSession", "direction": "read"]], .time)
        #expect(TrackerGlyph.name(for: sessions, healthDevice: nil) == .time)
        // A draft or a challenge's setup reads its own value.
        #expect(Self.glyph(Self.tracker(["name": "Daily total", "inputMethod": "counter", "health": ["metric": "steps", "direction": "both"]]))
            == .plug)
    }

    @Test func howItIsLogged() {
        let glyph = { (value: JSONObject, substrate: String?, kind: String?) in Self.glyph(Self.tracker(value, substrate), kind: kind) }
        // One that logs itself wears the plug ...
        #expect(glyph(["name": "Posts", "icon": "💬", "inputMethod": "value", "connection": Self.connected], "number", nil) == .plug)
        // ... unless its emoji or name already says what it is.
        #expect(glyph(["name": "Runs", "inputMethod": "value", "connection": Self.connected], "number", nil) == .run)
        #expect(glyph(["name": "Songs played", "icon": "💧", "inputMethod": "counter", "connection": Self.connected], "number", nil) == .water)
        // Only a number tracker can be connected; a stray `connection` elsewhere is ignored.
        #expect(glyph(["name": "Thing", "connection": Self.connected], "list", nil) == .notes)
        // Each input method.
        #expect(glyph(["name": "Did it", "inputMethod": "toggle"], "number", nil) == .yesNo)
        #expect(glyph(["name": "Pages", "inputMethod": "counter"], "number", nil) == .count)
        #expect(glyph(["name": "Km", "inputMethod": "value"], "number", nil) == .amount)
        #expect(glyph(["name": "Old", "inputMethod": "timer"], "number", nil) == .amount)
        #expect(glyph(["name": "Energy", "inputMethod": "rating"], "number", nil) == .rating)
        #expect(glyph(["name": "Practice", "inputMethod": "clock"], "time", nil) == .time)
        #expect(glyph(["name": "Diary", "inputMethod": "composer"], "list", nil) == .notes)
        #expect(glyph(["name": "Weather", "inputMethod": "choice"], "list", nil) == .notes)
        #expect(glyph(["name": "Meals", "inputMethod": "form"], "dataset", nil) == .form)
        #expect(glyph(["name": "Chess", "inputMethod": "scorecard"], "game", nil) == .trophy)
        // The tracker's input method beats a caller's kind ...
        #expect(glyph(["name": "Pages", "inputMethod": "counter"], "number", "rating") == .count)
        // ... and the kind answers only when the tracker doesn't say.
        #expect(glyph(["name": "Thing"], nil, "rating") == .rating)
        #expect(TrackerGlyph.name(for: nil, kind: "yesno") == .yesNo)
        #expect(TrackerGlyph.name(for: nil, kind: "workout") == .form)
        #expect(TrackerGlyph.name(for: nil, kind: "choice") == .notes)
        #expect(TrackerGlyph.name(for: nil, kind: "game") == .trophy)
        #expect(TrackerGlyph.name(for: nil as GlyphSubject?, kind: "game") == .trophy)
        #expect(TrackerGlyph.name(for: nil as TrackerRef?, kind: "game", healthDevice: nil) == .trophy)
    }

    @Test func theSubstrateThenTheAmount() {
        let thing: JSONObject = ["name": "Thing"]
        let want: [(String, GlyphName)] = [("number", .amount), ("time", .time), ("list", .notes), ("dataset", .form), ("game", .trophy), ("project", .project)]
        for (substrate, glyph) in want { #expect(Self.glyph(Self.tracker(thing, substrate)) == glyph, "\(substrate)") }
        // The legacy in-memory field (`kind`) is the substrate too: `substrate ?? kind` is what a subject holds.
        #expect(Self.glyph(JSGlyphsFixture.subject(["kind": "project", "value": ["name": "Thing"]])) == .project)
        #expect(Self.glyph(Self.tracker(thing, "mystery")) == .amount)
        #expect(TrackerGlyph.name(for: nil) == .amount)
        #expect(Self.glyph(nil) == .amount)
        #expect(Self.glyph(Self.tracker([:], nil)) == .amount)                              // `{}`
        #expect(Self.glyph(Self.tracker(["name": "Thing", "inputMethod": "unknown"])) == .amount)
        #expect(TrackerGlyph.name(for: nil, kind: "nonsense") == .amount)
        // Inherited keys are not answers.
        #expect(Self.glyph(Self.tracker(["name": "Thing", "inputMethod": "toString"])) == .amount)
        #expect(Self.glyph(Self.tracker(["name": "Thing", "icon": "constructor"])) == .amount)
        #expect(TrackerGlyph.name(for: nil, kind: "toString") == .amount)
    }

    // MARK: 05 §5.7: emoji edge cases

    /// check-glyphs' `E(icon, name = 'Thing')`, an amount tracker: variation
    /// selectors, joined sequences, skin tones, spaces, several emoji,
    /// keycaps, flags and plain text.
    @Test func emojiEdgeCases() {
        let cases: [(JSONValue, String, GlyphName)] = [
            ("\u{1F3CB}\u{FE0F}", "Thing", .strength),  // U+1F3CB U+FE0F
            ("\u{1F3CB}", "Thing", .strength),  // U+1F3CB
            ("\u{1F3CB}\u{FE0E}", "Thing", .strength),  // U+1F3CB U+FE0E
            ("\u{2696}\u{FE0F}", "Thing", .weight),
            ("\u{2696}", "Thing", .weight),
            ("\u{1F56F}\u{FE0F}", "Thing", .meditate),
            ("\u{270F}\u{FE0F}", "Thing", .notes),
            ("\u{23F1}\u{FE0F}", "Thing", .time),
            ("\u{265F}\u{FE0F}", "Thing", .trophy),
            ("\u{262E}\u{FE0F}", "Thing", .meditate),
            ("\u{1F3C3}\u{200D}\u{2640}\u{FE0F}", "Thing", .run),  // woman running
            ("\u{1F3C3}\u{200D}\u{2642}\u{FE0F}", "Thing", .run),  // man running
            ("\u{1F3C3}\u{200D}\u{2640}\u{FE0F}\u{200D}\u{27A1}\u{FE0F}", "Thing", .run),  // woman running facing right
            ("\u{1F3CB}\u{FE0F}\u{200D}\u{2640}\u{FE0F}", "Thing", .strength),  // woman lifting
            ("\u{1F9D8}\u{200D}\u{2642}\u{FE0F}", "Thing", .meditate),
            ("\u{1F9D1}\u{200D}\u{1F33E}", "Thing", .garden),  // farmer: the sheaf names it
            ("\u{1F469}\u{200D}\u{1F33E}", "Thing", .garden),
            ("\u{1F469}\u{200D}\u{1F373}", "Thing", .amount),  // cook: nothing in the table, so the input method
            ("\u{1F469}\u{200D}\u{1F373}", "Bread baking", .amount),
            ("\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", "Family dinner", .amount),  // a family: no part answers, the name has no word either
            ("\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", "Family run", .run),  // then the name
            ("\u{1F3C3}\u{1F3FD}", "Thing", .run),
            ("\u{1F4AA}\u{1F3FF}", "Thing", .strength),
            ("\u{1F9D8}\u{1F3FB}\u{200D}\u{2640}\u{FE0F}", "Thing", .meditate),
            ("\u{1F938}\u{1F3FE}\u{200D}\u{2642}\u{FE0F}", "Thing", .stretch),
            ("\u{1F6B4}\u{1F3FC}", "Thing", .run),
            (" \u{1F3C3}", "Thing", .run),  // a leading space
            ("\u{1F642}\u{1F3C3}", "Thing", .mood),  // the first emoji answers
            ("\u{1F3C3}\u{1F642}", "Thing", .run),
            ("\u{1F642} \u{1F3C3}", "Thing", .mood),
            ("1\u{FE0F}\u{20E3}", "Thing", .amount),  // a keycap
            ("\u{1F1EC}\u{1F1E7}", "Thing", .amount),  // a flag
            ("\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}", "Thing", .amount),  // a tag sequence
            ("R", "Run", .run),  // a letter is no emoji: the name answers
            ("", "Thing", .amount),
            (.null, "Thing", .amount),
            (5, "Thing", .amount),
        ]
        #expect(cases.count == 37)
        for (icon, name, glyph) in cases {
            #expect(Self.glyph(Self.tracker(["name": .string(name), "icon": icon, "inputMethod": "value"])) == glyph, "\(icon) \(name)")
        }
    }

    @Test func emojiParts() {
        // A farmer is a person and a sheaf; a woman running with a skin tone is the runner and the female sign.
        #expect(TrackerGlyph.emojiParts("\u{1F9D1}\u{200D}\u{1F33E}") == ["\u{1F9D1}", "\u{1F33E}"])
        #expect(TrackerGlyph.emojiParts("\u{1F3C3}\u{1F3FD}\u{200D}\u{2640}\u{FE0F}") == ["\u{1F3C3}", "\u{2640}"])
        #expect(TrackerGlyph.emojiParts("") == [])
        #expect(TrackerGlyph.emojiParts(nil) == [])
        // A second emoji, not joined, ends the first.
        #expect(TrackerGlyph.emojiParts("\u{1F642}\u{1F3C3}") == ["\u{1F642}"])
        // 05 §2.7.2: a keycap is its digit, a flag its first letter, a tag sequence the black flag.
        #expect(TrackerGlyph.emojiParts("1\u{FE0F}\u{20E3}") == ["1"])
        #expect(TrackerGlyph.emojiParts("\u{1F1EC}\u{1F1E7}") == ["\u{1F1EC}"])
        #expect(TrackerGlyph.emojiParts("\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}") == ["\u{1F3F4}"])
        #expect(TrackerGlyph.emojiParts("\u{1F3CB}\u{FE0F}") == ["\u{1F3CB}"])
        // Parts are code points: each is one scalar, whatever a Character would join.
        #expect(TrackerGlyph.emojiParts(" \u{A0}\u{1F3C3}\u{200D}\u{2640}\u{FE0F}\u{200D}\u{27A1}\u{FE0F} ").map { $0.unicodeScalars.map(\.value) }
            == [[0x1F3C3], [0x2640], [0x27A1]])
        #expect(TrackerGlyph.glyph(forEmoji: nil) == nil)
        #expect(TrackerGlyph.glyph(forEmoji: "R") == nil)
    }

    /// 05 §0 fact 8: what is dropped is U+FE0E, U+FE0F, U+1F3FB to U+1F3FF,
    /// U+20E3 and U+E0020 to U+E007F, each range to its ends and no further;
    /// U+200D joins.
    @Test func onlyAModifierIsSkipped() {
        let runner = "\u{1F3C3}"
        for modifier in [0xFE0E, 0xFE0F, 0x1F3FB, 0x1F3FD, 0x1F3FF, 0x20E3, 0xE0020, 0xE0041, 0xE007F] as [UInt32] {
            let icon = String(Character(Unicode.Scalar(modifier)!)) + runner
            #expect(TrackerGlyph.emojiParts(icon) == [runner], "U+\(String(modifier, radix: 16))")
            #expect(TrackerGlyph.glyph(forEmoji: icon) == .run, "U+\(String(modifier, radix: 16))")
        }
        // The neighbours of each range are parts of their own, and a second part that is not joined ends the emoji.
        for other in [0xFE0D, 0xFE10, 0x1F3FA, 0x1F400, 0x20E2, 0x20E4, 0xE001F, 0xE0080, 0x200C, 0x200E] as [UInt32] {
            let first = String(Character(Unicode.Scalar(other)!))
            #expect(TrackerGlyph.emojiParts(first + runner).map { $0.unicodeScalars.map(\.value) } == [[other]], "U+\(String(other, radix: 16))")
            #expect(TrackerGlyph.glyph(forEmoji: first + runner) == nil, "U+\(String(other, radix: 16))")
        }
        // A joiner with nothing before it joins nothing; modifiers between a joiner and the next part do not unjoin it.
        #expect(TrackerGlyph.emojiParts("\u{200D}" + runner) == [runner])
        #expect(TrackerGlyph.emojiParts(runner + "\u{200D}\u{FE0F}\u{1F33E}") == [runner, "\u{1F33E}"])
        #expect(TrackerGlyph.emojiParts(runner + "\u{200C}\u{1F33E}") == [runner])
    }

    /// The whitespace of the name patterns is ECMAScript's, code point for
    /// code point (ICU's own `\s` has U+0085 and no U+FEFF, which is one
    /// reason the patterns are not handed to it).
    @Test func theWhitespaceOfANameIsTheJSSet() throws {
        let spaced = try #require(NamePattern(#"a\sb"#))
        var differ: [String] = []
        for value in UInt32(0)...0xFFFF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            if spaced.test(["a", scalar, "b"]) != JSText.isWhitespace(scalar) { differ.append(String(value, radix: 16)) }
        }
        #expect(differ.isEmpty, "\(differ)")
        #expect(TrackerGlyph.glyph(forName: "sleep\u{FEFF}cycle") == .sleep)
        #expect(TrackerGlyph.glyph(forName: "sleep\u{85}cycle") == .run)
        #expect(TrackerGlyph.glyph(forName: "sleep\u{200B}cycle") == .run)
        #expect(TrackerGlyph.glyph(forName: "sleep\u{B}cycle") == .sleep)
    }

    /// 05 §0 fact 7 and §2.0.3: the name patterns are JS's without the `u`
    /// flag. A word is ASCII, its case folds in ASCII alone, and a space in
    /// a lookbehind is one space.
    @Test func namesAreMatchedAsTheJSMatchesThem() {
        let glyph = TrackerGlyph.glyph(forName:)
        #expect(glyph(nil) == nil)
        #expect(glyph("") == nil)
        #expect(glyph("   ") == nil)
        #expect(glyph("RUN") == .run)
        #expect(glyph("10K") == .run)
        #expect(glyph("Brunch") == nil)
        #expect(glyph("run_club") == nil)                 // `_` is a word character
        #expect(glyph("run-club") == .run)
        // An accented letter is no word character: it ends a word.
        #expect(glyph("Caf\u{E9}walk") == .run)
        #expect(glyph("r\u{FC}n") == nil)
        // The long s and the Kelvin sign are not an "s" and a "k" (ICU's own case folding says they are).
        #expect(glyph("\u{17F}leep") == nil)
        #expect(glyph("wal\u{212A}") == nil)
        // One whitespace character between "sleep" and "cycle" shuts the cycle out; two do not.
        #expect(glyph("sleep cycle") == .sleep)
        #expect(glyph("sleep\u{A0}cycle") == .sleep)
        #expect(glyph("sleep  cycle") == .run)
        #expect(glyph("sleep-cycle") == .run)
        #expect(glyph("asleep cycle") == .run)
        // Any run of whitespace before "tracking" does.
        #expect(glyph("cycle  \t tracking") == nil)
        #expect(glyph("cycle-tracking") == .run)
        // A bed you make is no sleep; the spaces there are plain spaces, one each.
        #expect(glyph("make the bed") == nil)
        #expect(glyph("MAKE THE BED") == nil)
        #expect(glyph("make the  bed") == .sleep)
        #expect(glyph("make\u{A0}the bed") == .sleep)
        #expect(glyph("remake the bed") == .sleep)
        #expect(glyph("veggie bed") == .garden)
        #expect(glyph("flower  bed") == .sleep)
    }

    // MARK: 05 §2.7.4: drafts and challenges

    /// check-glyphs: "New tracker's preview wears the glyph the saved
    /// tracker will". The drafts are New tracker's kinds as `pickKind` makes
    /// them (the fixture holds the JS's own; these are the five things
    /// `draftAsTracker` reads of each).
    @Test func aDraftWearsTheGlyphItWillSaveWith() {
        func drafted(_ substrate: Substrate?, _ inputMethod: InputMethod?, _ name: String, icon: String = "", connection: ConnectionConfig? = nil,
                     kind: String? = nil) -> GlyphName {
            TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(substrate: substrate, name: name, icon: icon, inputMethod: inputMethod,
                                                              connection: connection), kind: kind)
        }
        #expect(drafted(.number, .value, "Run") == .run)                                     // DD4: "Run", An amount
        #expect(drafted(.number, .value, "Run", kind: "amount") == .run)                     // the card passes its kind: nothing changes
        #expect(drafted(.number, .value, "") == .amount)                                     // no name yet: its kind's
        #expect(drafted(.number, .value, "Thing", icon: "🏃") == .run)                       // the emoji
        #expect(drafted(.number, .toggle, "Meditate") == .meditate)
        #expect(drafted(.number, .toggle, "Vitamins") == .yesNo)
        #expect(drafted(.time, .clock, "Reading") == .book)                                  // the name before the clock
        #expect(drafted(.list, .note, "Garden log") == .garden)
        #expect(drafted(.dataset, .form, "Meals") == .form)
        #expect(drafted(.project, nil, "Kitchen reno") == .project)
        #expect(drafted(.game, .scorecard, "Darts") == .trophy)
        // From another app: the plug before its source is picked (it can't be saved without one) ...
        let unpicked = ConnectionConfig(raw: ["metric": "count", "dateField": "createdAt"])
        #expect(drafted(.number, .value, "", connection: unpicked) == .plug)
        #expect(drafted(.number, .value, "Posts", connection: ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"])) == .plug)
        // ... unless its name says what it is, as for a saved one.
        #expect(drafted(.number, .value, "Runs", connection: unpicked) == .run)
        // No kind picked: no tracker, and the fallback.
        #expect(TrackerGlyph.draftAsTracker(substrate: nil, name: "", icon: "", inputMethod: nil, connection: nil) == nil)
        #expect(drafted(nil, nil, "") == .amount)
        // The tracker itself: the name always, the rest only when it is there, and a source to pick.
        #expect(TrackerGlyph.draftAsTracker(substrate: .number, name: "", icon: nil, inputMethod: .value, connection: unpicked)
            == GlyphSubject(substrate: "number", value: TrackerValue(raw: [
                "name": "", "inputMethod": "value", "connection": ["metric": "count", "dateField": "createdAt", "collection": "source.to.pick"],
            ])))
        #expect(TrackerGlyph.draftAsTracker(substrate: .project, name: "Kitchen", icon: "🔨", inputMethod: nil, connection: nil)
            == GlyphSubject(substrate: "project", value: TrackerValue(raw: ["name": "Kitchen", "icon": "🔨"])))
        #expect(TrackerGlyph.sourceToPick == "source.to.pick")
    }

    /// check-glyphs: "a streak you don't count yet wears what its own setup
    /// makes, the glyph its clone will". The trophy for a race, and for a
    /// streak with no tracker, is `Groups.challengeGlyph`'s (06).
    @Test func aChallengeAsTheTrackerItsCloneWouldBe() {
        let made = { (v: JSONObject) in TrackerGlyph.challengeAsTracker(ChallengeValue(raw: v)) }
        let glyph = { (v: JSONObject) in made(v).map { Self.glyph($0) } }
        #expect(glyph(["name": "Meditate daily", "substrate": "number", "template": ["inputMethod": "toggle"]]) == .meditate)
        #expect(glyph(["name": "Every day", "substrate": "number", "template": ["inputMethod": "toggle"]]) == .yesNo)       // the template's input method
        #expect(glyph(["name": "Every day", "substrate": "number", "icon": "💧", "template": ["inputMethod": "counter"]]) == .water)   // the challenge's icon
        #expect(glyph(["name": "Every day", "substrate": "number", "template": ["icon": "🏃", "inputMethod": "value"]]) == .run)       // the template's icon
        #expect(glyph(["name": "Every day", "substrate": "number", "template": [:]]) == .amount)                            // a number clone logs a value
        #expect(glyph(["name": "Every day", "substrate": "time"]) == .time)
        #expect(glyph(["name": "Every day", "substrate": "dataset"]) == .form)
        #expect(glyph(["name": "Every day", "substrate": "list", "template": ["inputMethod": "note"]]) == .notes)
        #expect(glyph(["substrate": "number"]) == .amount)                                                                  // no name: "Challenge"
        #expect(made(["substrate": "number"])?.value.raw["name"] == "Challenge")
        // No substrate: no setup.
        #expect(made(["name": "Read every day"]) == nil)
        #expect(made(["name": "X"]) == nil)
        #expect(TrackerGlyph.challengeAsTracker(nil) == nil)
        // The shape joinChallengeByClone writes (05 §2.7.4's bench).
        #expect(made(["name": "Pages", "substrate": "number", "icon": "📖", "template": ["icon": "🏃", "inputMethod": "counter", "unit": "pages"]])
            == GlyphSubject(substrate: "number", value: TrackerValue(raw: ["name": "Pages", "icon": "📖", "inputMethod": "counter"])))
        // A project has no input method.
        #expect(made(["name": "Kitchen", "substrate": "project", "template": ["inputMethod": "value"]])
            == GlyphSubject(substrate: "project", value: TrackerValue(raw: ["name": "Kitchen"])))
        // A group's streak before you count it: its setup's glyph. Counted with a tracker of yours, that tracker's.
        let streak: JSONObject = ["name": "Crew streak", "substrate": "number", "goal": ["type": "streak"], "template": ["inputMethod": "toggle"]]
        #expect(glyph(streak) == .yesNo)
        #expect(Self.glyph(Self.named("Morning stretch", "toggle", "number", icon: "🤸")) == .stretch)
        // A substrate this app does not know still makes a tracker, which logs a value.
        #expect(made(["substrate": "mystery"]) == GlyphSubject(substrate: "mystery", value: TrackerValue(raw: ["name": "Challenge", "inputMethod": "value"])))
        #expect(glyph(["substrate": "mystery"]) == .amount)
    }

    // MARK: 05 §5.7: the preview's trackers

    /// check-glyphs' EXPECT: the glyph each tracker of the preview account,
    /// its space and the people around it wears, by name.
    static let expected: [String: GlyphName] = [
        "Water": .water,
        "Stretch": .stretch,
        "Mood": .mood,
        "Run": .run,
        "Strength": .strength,
        "Garden log": .garden,
        "Meditate": .meditate,
        "Weight": .weight,
        "Reading": .book,
        "Kitchen reno": .project,
        "Cribbage": .trophy,
        "Game night": .trophy,
        "Darts": .trophy,
        "Posts": .plug,
        "Links shared": .count,
        "Sky": .notes,
        "Resting pulse": .amount,
        "Crew km": .amount,
        "Sleep": .sleep,
        "Guitar practice": .time,
        "Push-ups": .count,
        "Steps": .count,
        "Climbing": .form,
        "100 km in November": .amount,
        "Cycling": .run,
        "Yoga": .stretch,
        "8 glasses, 30 days": .count,
        "Cold plunges": .yesNo,
        "Night walks": .run,
    ]

    /// The preview's trackers (every variant, the space, the social
    /// fixture), as check-glyphs gathers them: each wears the glyph its
    /// artboards draw, the same one whichever screen asks, as a record and
    /// as a subject, and paints with `colorIdOf`.
    @Test func everyFixtureTrackerWearsTheGlyphItsArtboardsDraw() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        #expect(fixture.fixtures.count >= 30)
        let kinds = ["rating", "amount", "count", "yesno", "note", "choice", "workout", "time", "game", "project"]
        var rows = Mismatches()
        var seen: Set<String> = []
        for row in fixture.fixtures {
            let name = try #require(row.value["name"]?.stringValue)
            seen.insert(name)
            let want = try #require(Self.expected[name], "a new fixture tracker, \"\(name)\": add what it should wear to `expected`")
            let subject = GlyphSubject(substrate: row.substrate, value: TrackerValue(raw: row.value))
            rows.check(TrackerGlyph.name(for: subject), want, "\(name) (\(row.from))")
            rows.check(TrackerGlyph.name(for: subject).rawValue, row.r, "\(name) (\(row.from)), as the JS answers")
            // The check-in card and its summary pass the card's kind; any kind: the tracker's own answer wins.
            for kind in [row.cardKind] + kinds {
                rows.check(TrackerGlyph.name(for: subject, kind: kind), want, "\(name) with kind \(kind)")
            }
            // The stored record, which is what every screen hands over.
            let substrate = try #require(Substrate(rawValue: row.substrate), "\(row.substrate)")
            let collection = substrate.collection.nsid
            let record = TrackerRef(uri: buildAtUri(did: "did:plc:x", collection: collection, rkey: "1"), rkey: "1", collection: collection, value: row.value)
            rows.check(TrackerGlyph.name(for: record, healthDevice: nil), want, "\(name), as a record")
            rows.check(TrackerGlyph.name(for: record, kind: row.cardKind, healthDevice: nil), want, "\(name), as a record with its card kind")
            rows.check(TrackerLabels.colorIdOf(record).rawValue, row.color, "colorIdOf(\(name))")
        }
        for name in ["Run", "Reading", "Kitchen reno", "Darts", "Posts", "Sky", "Resting pulse", "Sleep"] { #expect(seen.contains(name), "\(name)") }
        // And every name of `expected` is still some fixture's tracker.
        #expect(Set(Self.expected.keys).subtracting(seen).isEmpty, "\(Set(Self.expected.keys).subtracting(seen))")
        rows.report("the preview's trackers")
    }

    /// 05 §5.7's fixture checks, over F-preview-utc.
    @Test func thePreviewAccountInUTC() throws {
        let url = try #require(Bundle.module.url(forResource: "preview-utc-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
        let root = try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue)
        let held = try #require(root["variants"]?.objectValue?["artboard"]?.objectValue)
        let did = try #require(held["did"]?.stringValue)
        let trackers = try (held["snapshot"]?.objectValue?["trackers"]?.arrayValue ?? []).map {
            try RepoRecord(persisted: try #require($0.objectValue), defaultCollection: TrackerCollection.number.nsid, did: did)
        }
        let named = { (name: String) in try #require(trackers.first { $0.tracker.name == name }, "\(name)") }
        #expect(TrackerGlyph.name(for: try named("Run"), healthDevice: nil) == .run)                // its emoji
        #expect(TrackerGlyph.name(for: try named("Reading"), healthDevice: nil) == .book)
        #expect(Self.glyph(Self.tracker(["name": "Coffee", "inputMethod": "counter"])) == .count)
        #expect(Self.glyph(Self.tracker(["name": "Evening jog"])) == .run)
        // Weight has no colour; Run is brick (check-glyphs).
        #expect(TrackerLabels.colorIdOf(try named("Weight")) == .grey)
        #expect(TrackerLabels.colorIdOf(try named("Run")) == .brick)
        for tracker in trackers { #expect(Self.expected[tracker.tracker.name] == TrackerGlyph.name(for: tracker, healthDevice: nil), "\(tracker.tracker.name)") }
    }

    // MARK: 05 §5.7: every preset and first-run idea

    /// check-glyphs' PRESET_GLYPHS: the glyph each onboarding preset and
    /// first-run idea (`idea:<key>`) wears, once made.
    static let presetGlyphs: [(GlyphName, String)] = [
        (.water, "gen-water gardener-water idea:water"),
        (.sleep, "gen-sleep idea:sleep"),
        (.mood, "gen-mood idea:mood"),
        (.meditate, "gen-meditate idea:meditation"),
        (.run, "gen-steps athlete-run idea:running"),
        (.yesNo, "farmer-chores writer-daily engineer-ship parent-dinner musician-practice cook-home"),
        (.amount, "farmer-harvest farmer-rain writer-wpd artist-hours engineer-problems engineer-focus parent-outings athlete-rhr musician-minutes musician-songs cook-recipes cook-grocery reader-pages film-count idea:steps"),
        (.garden, "farmer-planting gardener-log gardener-seedlings gardener-harvest idea:gardening"),
        (.project, "gardener-beds artist-series engineer-log engineer-side parent-party student-paper musician-ep cook-preserve"),
        (.notes, "writer-log writer-words artist-sketch artist-sketchbook idea:journal"),
        (.book, "writer-draft parent-read student-study student-books reader-daily reader-books reader-shelf reader-progress reader-timer idea:reading"),
        (.strength, "athlete-workout athlete-strength idea:workouts"),
        (.trophy, "athlete-race games-score"),
        (.time, "student-hours games-playtime athlete-timer musician-timer engineer-focus-timer idea:guitar"),
        (.form, "film-log tv-log music-albums wine-journal coffee-log games-backlog"),
        (.plug, "music-scrobbles music-artists idea:bluesky"),
        (.count, "coffee-cups idea:coffee"),
        (.weight, "idea:weight"),
        (.stretch, "idea:stretching"),
    ]

    @Test func everyPresetAndIdeaWearsTheGlyphListedForIt() throws {
        var listed: [String: GlyphName] = [:]
        for (glyph, ids) in Self.presetGlyphs {
            for id in ids.split(separator: " ") { listed[String(id)] = glyph }
        }
        #expect(listed.count == 85)

        // The tracker a preset makes (05 §2.33.4): its fields through presetFields.
        let fields = try JSPresetFieldsFixture.load()
        #expect(fields.presets.count == 70)
        for row in fields.presets {
            let made = TrackerGlyph.name(for: GlyphSubject(substrate: row.substrate, value: TrackerValue(raw: row.fields)))
            #expect(made == listed[row.id], "\(row.id)")
            #expect(made.rawValue == row.glyph, "\(row.id)")
        }
        // 05 §2.33.4's bracketed second word.
        #expect(SpecPresetTable.rows.map(\.glyph) == fields.presets.map(\.glyph))

        // The tracker a first-run idea makes (05 §5.13.1's glyph column).
        let ideas: JSIdeasFixture = try JSCataloguesFixture.load("js-catalogues-ideas")
        #expect(ideas.made.count == 15)
        for row in ideas.made {
            let idea = try #require(FirstRunIdeas.ideas.first { $0.id == row.id }, "\(row.id)")
            let made = TrackerGlyph.name(for: GlyphSubject(substrate: idea.preset.substrate.rawValue, value: TrackerValue(raw: row.fields)))
            #expect(made == listed[row.id], "\(row.id)")
            #expect(made.rawValue == row.glyph, "\(row.id)")
            // Seeded, it carries the idea's own name and question, and wears the same.
            #expect(TrackerGlyph.name(for: GlyphSubject(substrate: idea.preset.substrate.rawValue, value: TrackerValue(raw: row.seeded))).rawValue == row.seededGlyph, "\(row.id)")
            #expect(row.seededGlyph == row.glyph, "\(row.id)")
        }
        #expect(Set(listed.keys) == Set(fields.presets.map(\.id) + ideas.made.map(\.id)))

        // The idea's row in New tracker's search is the draft it makes, and wears the glyph of the tracker it makes.
        let glyphs: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        var rows = 0
        for row in glyphs.drafts {
            guard let of = row.of, of.hasPrefix("preset: ") || of.hasPrefix("idea: ") else { continue }
            let id = String(of.split(separator: " ", maxSplits: 1)[1])
            #expect(row.r == listed[id]?.rawValue, "\(of)")
            rows += 1
        }
        #expect(rows == 85)
    }

    // MARK: The fixture: trackerGlyph.js

    @Test func theTablesAsTheModuleExportsThem() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        #expect(GlyphName.allCases.map(\.rawValue) == fixture.glyphs)
        #expect(TrackerGlyph.fallback.rawValue == fixture.fallback)
        #expect(TrackerGlyph.emojiGlyph.map { [Array($0.emoji.utf8), Array($0.glyph.rawValue.utf8)] } == fixture.emoji.map { $0.map { Array($0.utf8) } })
        // The patterns are the JS's own sources, flag `i`.
        #expect(TrackerGlyph.nameGlyph.map { [$0.pattern, "i", $0.glyph.rawValue] } == fixture.names)
        #expect(TrackerGlyph.inputGlyph.mapValues(\.rawValue) == fixture.input)
        #expect(TrackerGlyph.substrateGlyph.mapValues(\.rawValue) == fixture.substrate)
        // check-glyphs: every answer is one of TRACKER_GLYPHS.
        #expect(Set(fixture.input.values).union(fixture.substrate.values).union(fixture.emoji.map { $0[1] }).isSubset(of: Set(fixture.glyphs)))
    }

    @Test func emojiAsTheJSReadsThem() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        var rows = Mismatches()
        for row in fixture.parts {
            let icon = row.none == true ? nil : row.icon
            let what = icon.map { "\"\($0)\" (\($0.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " ")))" } ?? "null"
            rows.check(JSCataloguesFixture.units(TrackerGlyph.emojiParts(icon)), JSCataloguesFixture.units(row.parts), "emojiParts(\(what))")
            rows.check(TrackerGlyph.glyph(forEmoji: icon)?.rawValue, row.glyph, "glyphForEmoji(\(what))")
        }
        // Every emoji of the picker: the ones that pick a glyph, and that the rest pick none.
        var answered: [[[UInt8]]] = []
        var none = 0
        for entry in EmojiCatalog.all {
            if let glyph = TrackerGlyph.glyph(forEmoji: entry.emoji) {
                answered.append([Array(entry.emoji.utf8), Array(glyph.rawValue.utf8)])
            } else {
                none += 1
            }
        }
        rows.check(answered, fixture.picker.answered.map { $0.map { Array($0.utf8) } }, "glyphForEmoji over ALL_EMOJIS")
        rows.check(none, fixture.picker.none, "how many emoji of the picker pick no glyph")
        rows.report("trackerGlyph.js#emojiParts, glyphForEmoji")
    }

    /// `NamePattern` against V8 on the syntax NAME_GLYPH is written with, in
    /// patterns smaller than the ten: every source against every text.
    @Test func theMatcherReadsAPatternAsV8Does() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        let (sources, texts, matches) = (fixture.patterns.sources, fixture.patterns.texts, fixture.patterns.matches)
        try #require(sources.count == matches.count && sources.count > 60 && texts.count > 100)
        var rows = Mismatches()
        for (source, wanted) in zip(sources, matches) {
            let pattern = try #require(NamePattern(source), "NamePattern does not read /\(source)/")
            let wanted = Array(wanted.utf8)
            try #require(wanted.count == texts.count)
            for (text, bit) in zip(texts, wanted) {
                rows.check(pattern.test(NamePattern.subject(text)), bit == UInt8(ascii: "1"),
                           "/\(source)/i.test(\"\(text)\") (\(text.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " ")))")
            }
        }
        rows.report("NamePattern against new RegExp(source, 'i')")
    }

    /// What the matcher does not read is refused, so that a pattern is
    /// either matched as V8 matches it or missing from `namePatterns`,
    /// whose count is held at ten: never matched some other way.
    @Test func theMatcherRefusesWhatItDoesNotRead() {
        let refused = [
            "[a-z]", "a.b", "A", "bEd", "a{2}", "a{1,2}", "(?=a)", "(?<=a)", "(?<n>a)", "a*?", "a+?", "a??", "a**", #"\d"#, #"\S"#, #"\W"#, #"\B"#, #"\."#, #"\n"#, "^a", "a$",
            "(a", "a)", "(", ")", #"\"#, #"a\"#, #"\b*"#, #"\b?"#, "(ab)?", "(a)*", "(?:a|b)+", "(?!a)*", "*a", "+", "?", "\u{E9}", "a-b", "a_b", "a,b",
            // A lookbehind with no limit to how far back it reads.
            #"(?<!a*)b"#, #"(?<!\w+)b"#, #"(?<!a\s*)b"#, #"(?<!(?:a|b\w*))c"#,
        ]
        for source in refused { #expect(NamePattern(source) == nil, "/\(source)/") }
        // The same, bounded or without the repeat, is read.
        for source in ["a", "ab?", "(ab)", "(?:a|b)", #"(?<!a?)b"#, #"(?<!\w)b"#, #"(?<!(?:a|b\w?))c"#, #"\b"#, ""] { #expect(NamePattern(source) != nil, "/\(source)/") }
    }

    /// A name is whatever a record holds, so it can be long. The matcher's
    /// work goes by the name's length and its depth of calls by the pattern
    /// alone: these run on the stack of an iPhone's background thread, which
    /// a call for each repeated character would run out of.
    @Test func aLongNameIsMatchedOnASmallStack() throws {
        let long: [(String, GlyphName?)] = [
            (String(repeating: "a", count: 200_000), nil),
            ("jog" + String(repeating: "g", count: 200_000), .run),
            ("cycle" + String(repeating: " ", count: 200_000) + "x", .run),
            ("cycle" + String(repeating: " ", count: 200_000) + "day", nil),
            (String(repeating: " ", count: 200_000) + "nap", .sleep),
            (String(repeating: "moon cycle tracker ", count: 5_000), nil),
            (String(repeating: "made the ", count: 10_000) + "bed", nil),
            (String(repeating: "made the ", count: 10_000) + " bed", .sleep),
        ]
        for (name, wanted) in long {
            let got = try onThread(stackKilobytes: iPhoneThreadStackKilobytes) { TrackerGlyph.glyph(forName: name) }
            #expect(got == wanted, "\(name.prefix(24))… (\(name.unicodeScalars.count) code points)")
        }
    }

    @Test func namesAsTheJSReadsThem() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        var rows = Mismatches()
        for row in fixture.forName {
            let name = row.none == true ? nil : row.name
            rows.check(TrackerGlyph.glyph(forName: name)?.rawValue, row.r,
                       "glyphForName(\(name.map { "\"\($0)\" (\($0.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " ")))" } ?? "null"))")
        }
        #expect(fixture.forName.count > 1000)
        rows.report("trackerGlyph.js#glyphForName")
    }

    @Test func glyphsAsTheJSAnswers() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        var rows = Mismatches()
        for row in fixture.trackers {
            let subject = JSGlyphsFixture.subject(row.t)
            rows.check(TrackerGlyph.name(for: subject, kind: row.kind).rawValue, row.r,
                       "glyphNameFor(\(row.t.map { "\($0)" } ?? "null"), { kind: \(row.kind ?? "-") })")
        }
        #expect(fixture.trackers.count > 400)
        rows.report("trackerGlyph.js#glyphNameFor")
    }

    @Test func draftsAsTheJSMakesThem() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        var rows = Mismatches()
        for row in fixture.drafts {
            let what = row.of ?? "\(String(describing: row.draft))"
            let draft = row.draft
            // A substrate or an input method that is no value of the enum is one a typed draft cannot hold: an empty string here.
            let made = TrackerGlyph.draftAsTracker(
                substrate: draft?.substrate.flatMap(Substrate.init(rawValue:)), name: draft?.name ?? "", icon: draft?.icon,
                inputMethod: draft?.inputMethod.flatMap(InputMethod.init(rawValue:)), connection: draft?.connection.map(ConnectionConfig.init(raw:)))
            rows.check(made?.substrate, row.subject?.substrate, "draftAsTracker(\(what)).substrate")
            rows.check(made?.value.raw, row.subject?.value, "draftAsTracker(\(what)).value")
            rows.check(TrackerGlyph.name(for: made, kind: row.kind).rawValue, row.r, "the glyph of draftAsTracker(\(what)), { kind: \(row.kind ?? "-") }")
            if let substrate = draft?.substrate, !substrate.isEmpty { #expect(Substrate(rawValue: substrate) != nil, "a draft's substrate is one of the six") }
            if let input = draft?.inputMethod, !input.isEmpty { #expect(InputMethod(rawValue: input) != nil, "a draft's input method is one this app knows") }
        }
        #expect(fixture.drafts.contains { $0.subject == nil })
        // check-glyphs: a tracker's settings draft, as it would save, wears the glyph its page does.
        let settings = fixture.drafts.filter { $0.of?.hasPrefix("settings: ") == true }
        #expect(settings.count >= 10)
        for row in settings {
            let name = String(try #require(row.of).dropFirst("settings: ".count))
            rows.check(row.r, Self.expected[name]?.rawValue, "the settings draft of \(name)")
        }
        rows.report("trackerGlyph.js#draftAsTracker")
    }

    @Test func challengesAsTheJSMakesThem() throws {
        let fixture: JSGlyphsFixture = try JSCataloguesFixture.load("js-catalogues-glyphs")
        var rows = Mismatches()
        for row in fixture.challenges {
            let what = row.v.map { "\($0)" } ?? "null"
            let made = TrackerGlyph.challengeAsTracker(row.v?.objectValue.map(ChallengeValue.init(raw:)))
            rows.check(made?.substrate, row.subject?.substrate, "challengeAsTracker(\(what)).substrate")
            rows.check(made?.value.raw, row.subject?.value, "challengeAsTracker(\(what)).value")
            rows.check(made.map { TrackerGlyph.name(for: $0).rawValue }, row.r, "the glyph of challengeAsTracker(\(what))")
        }
        #expect(fixture.challenges.contains { $0.subject == nil })
        rows.report("trackerGlyph.js#challengeAsTracker")
    }
}
