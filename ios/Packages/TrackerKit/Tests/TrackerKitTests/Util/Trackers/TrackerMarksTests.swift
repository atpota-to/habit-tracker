// A tracker's emoji (web D-37): `src/utils/trackerGlyph.js` (GLYPH_EMOJI,
// SPORT_EMOJI, emojiOf, emojiFor, glyphNameFor's order), `emojiSearch.js`
// (emojiForWords), `trackerForm.js` (EMOJI_BLOCKER, createBlocker,
// settingsBlocker, the emoji a template brings), `firstRun.js#seedItemsFor`
// and `groups.js#challengeEmoji`
// (docs/ios/port/05-utils-trackers.md §5.7; check-glyphs, check-tracker-form,
// check-welcome, check-groups).
//
// Every expected value here is the web's own answer, written by
// `ios/Tools/export-trackerkit-data.mjs` into `tracker-marks.json`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerMarksTests {
    static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("tracker-marks.json")).objectValue) ?? [:]
    static let cal = StoreVectors.london
    static let metric = UnitsViewer(system: .metric, did: "did:plc:me")

    private static func rows(_ key: String) -> [JSONObject] { (fixture[key]?.arrayValue ?? []).compactMap(\.objectValue) }
    private static func text(_ row: JSONObject, _ key: String) -> String? { row[key]?.stringValue }

    // MARK: The stand-ins

    @Test func everyGlyphStandsInAsTheWebsEmoji() throws {
        let table = try #require(Self.fixture["glyphEmoji"]?.objectValue)
        #expect(table.count == GlyphName.allCases.count)
        for glyph in GlyphName.allCases {
            #expect(TrackerGlyph.emoji(glyph).utf8.elementsEqual((table[glyph.rawValue]?.stringValue ?? "").utf8), "\(glyph.rawValue)")
            // Each is one whole emoji, so it draws as a tracker's own would.
            #expect(TrackerGlyph.emoji(of: TrackerGlyph.emoji(glyph)).utf8.elementsEqual(TrackerGlyph.emoji(glyph).utf8), "\(glyph.rawValue)")
        }
        #expect(Set(GlyphName.allCases.map { Array(TrackerGlyph.emoji($0).utf8) }).count == GlyphName.allCases.count)
        #expect(TrackerGlyph.trophyEmoji == Self.fixture["trophyEmoji"]?.stringValue)
    }

    @Test func aWorkoutsStandInIsItsSports() throws {
        let table = try #require(Self.fixture["sportEmoji"]?.objectValue)
        #expect(TrackerGlyph.sportEmoji.map(\.key) == Workout.sportIds)
        #expect(table.count == TrackerGlyph.sportEmoji.count)
        for (sport, emoji) in TrackerGlyph.sportEmoji {
            #expect(emoji.utf8.elementsEqual((table[sport]?.stringValue ?? "").utf8), "\(sport)")
            // check-glyphs: it is its template's own emoji.
            #expect(OnboardingPresets.preset("workout-\(sport)")?.icon == emoji, "\(sport)")
        }
        #expect(TrackerGlyph.sportEmoji("run") == TrackerGlyph.emoji(.run))
        #expect(TrackerGlyph.sportEmoji("curling") == nil && TrackerGlyph.sportEmoji(nil) == nil)
    }

    // MARK: emojiOf

    @Test func theEmojiAFieldHolds() throws {
        let cases = try #require(Self.fixture["emojiOf"]?.arrayValue)
        #expect(cases.count == 54)
        for pair in cases {
            let icon = try #require(pair.arrayValue?[0].stringValue), emoji = try #require(pair.arrayValue?[1].stringValue)
            let mine = TrackerGlyph.emoji(of: icon)
            #expect(mine.utf8.elementsEqual(emoji.utf8), "\(Array(icon.unicodeScalars).map { String($0.value, radix: 16) })")
            #expect(TrackerGlyph.emoji(of: JSONValue.string(icon)).utf8.elementsEqual(emoji.utf8))
        }
    }

    /// `String(icon ?? '')`: a value that is no string is read as the JS reads it.
    @Test func aFieldThatIsNoString() {
        #expect(TrackerGlyph.emoji(of: String?.none) == "" && TrackerGlyph.emoji(of: JSONValue?.none) == "")
        #expect(TrackerGlyph.emoji(of: JSONValue.null) == "" && TrackerGlyph.emoji(of: JSONValue.int(5)) == "")
        #expect(TrackerGlyph.emoji(of: JSONValue.bool(true)) == "" && TrackerGlyph.emoji(of: JSONValue.object([:])) == "")
        // String(['🎸']) is '🎸'.
        #expect(TrackerGlyph.emoji(of: JSONValue.array(["🎸"])) == "🎸")
    }

    /// Every emoji the picker offers is one whole emoji: what is picked is
    /// what is kept (the web's 1,914, each `emojiOf(e) === e`).
    @Test func everyCatalogueEmojiIsWhole() {
        let broken = EmojiCatalog.all.map(\.emoji).filter { !TrackerGlyph.emoji(of: $0).utf8.elementsEqual($0.utf8) }
        #expect(broken == [])
        #expect(EmojiCatalog.suggested.allSatisfy { TrackerGlyph.emoji(of: $0) == $0 })
    }

    @Test func whatBeginsAnEmoji() throws {
        let json = TrackerKitResources.json(named: "emojis")
        // The Node that wrote them: Unicode 17.0, 156 ranges of 2,848 code points.
        #expect(json["unicode"]?.stringValue == "17.0")
        let ranges = try #require(json["pictographic"]?.arrayValue)
        #expect(ranges.count == 156)
        #expect(ranges.reduce(0) { $0 + (($1.arrayValue?[1].intValue ?? 0) - ($1.arrayValue?[0].intValue ?? 0) + 1) } == 2848)
        #expect(json["regionalIndicators"] == [[127_462, 127_487]])
        for scalar in ["🎸", "©", "™", "♀", "❤", "🫠"].compactMap(\.unicodeScalars.first) { #expect(EmojiCatalog.isPictographic(scalar)) }
        for scalar in ["a", "1", "#", "é", "\u{FE0F}", "\u{200D}", "🇯"].compactMap(\.unicodeScalars.first) {
            #expect(!EmojiCatalog.isPictographic(scalar))
        }
        #expect(EmojiCatalog.isRegionalIndicator("\u{1F1EF}") && !EmojiCatalog.isRegionalIndicator("J"))
        #expect(EmojiCatalog.startsEmoji("🎸 guitar") && !EmojiCatalog.startsEmoji("guitar 🎸") && !EmojiCatalog.startsEmoji(""))
        #expect(EmojiCatalog.startsEmoji("1\u{FE0F}\u{20E3}") && EmojiCatalog.startsEmoji("#\u{20E3}") && !EmojiCatalog.startsEmoji("1\u{FE0F}"))
        #expect(!EmojiCatalog.startsEmoji("12") && !EmojiCatalog.startsEmoji("*"))
    }

    // MARK: What a tracker wears

    /// Every substrate by every input method by every check-in card kind,
    /// under a name no rule reads: the order after the name.
    @Test func theOrderAfterTheName() throws {
        let grid = try #require(Self.fixture["grid"]?.objectValue)
        func names(_ key: String) -> [String?] { (grid[key]?.arrayValue ?? []).map(\.stringValue) }
        let substrates = names("substrates"), inputs = names("inputs"), kinds = names("kinds")
        let name = try #require(grid["name"]?.stringValue)
        var glyphs: [String] = [], emojis: [String] = []
        for substrate in substrates {
            for input in inputs {
                for kind in kinds {
                    var value: JSONObject = ["name": .string(name)]
                    if let input { value["inputMethod"] = .string(input) }
                    let subject = GlyphSubject(substrate: substrate, value: TrackerValue(raw: value))
                    glyphs.append(TrackerGlyph.name(for: subject, kind: kind).rawValue)
                    emojis.append(TrackerGlyph.emoji(for: subject, kind: kind))
                }
            }
        }
        #expect(glyphs.count == 1092)
        #expect(glyphs == names("glyphs").map { $0 ?? "" })
        #expect(emojis.map { Array($0.utf8) } == names("emojis").map { Array(($0 ?? "").utf8) })
        // A time, list, form, game or project is what it is, whatever kind a
        // caller passes; only a number with no input method takes the kind.
        let subject = GlyphSubject(substrate: "time", value: TrackerValue(raw: ["name": "Thing"]))
        #expect(TrackerGlyph.name(for: subject, kind: "rating") == .time)
        #expect(TrackerGlyph.name(for: GlyphSubject(substrate: "number", value: TrackerValue(raw: ["name": "Thing"])), kind: "rating") == .rating)
    }

    @Test func everySubjectWearsWhatTheWebDraws() throws {
        let subjects = Self.rows("subjects")
        #expect(subjects.count == 626)
        var wrong: [String] = []
        for (i, row) in subjects.enumerated() {
            let value = try #require(row["value"]?.objectValue)
            let subject = GlyphSubject(substrate: Self.text(row, "substrate"), value: TrackerValue(raw: value))
            let kind = Self.text(row, "kind")
            let glyph = TrackerGlyph.name(for: subject, kind: kind).rawValue, emoji = TrackerGlyph.emoji(for: subject, kind: kind)
            if glyph != Self.text(row, "glyph") || !emoji.utf8.elementsEqual((Self.text(row, "emoji") ?? "").utf8) {
                wrong.append("\(i) \(Self.text(row, "from") ?? ""): \(glyph) \(emoji), the web \(Self.text(row, "glyph") ?? "") \(Self.text(row, "emoji") ?? "")")
            }
            // Never empty, and one whole emoji.
            #expect(!emoji.isEmpty && TrackerGlyph.emoji(of: emoji).utf8.elementsEqual(emoji.utf8), "\(i)")
        }
        #expect(wrong == [])
    }

    @Test func noTrackerWearsTheAmounts() {
        let none: GlyphSubject? = nil, noRef: TrackerRef? = nil
        #expect(TrackerGlyph.emoji(for: none) == TrackerGlyph.emoji(.amount) && TrackerGlyph.emoji(for: noRef) == TrackerGlyph.emoji(.amount))
        // glyphNameFor(null, { kind: 'yesno' }) is the yes or no's.
        #expect(TrackerGlyph.emoji(for: none, kind: "yesno") == TrackerGlyph.emoji(.yesNo))
    }

    // MARK: The words in a name

    @Test func whatANamesWordsName() {
        let rows = Self.rows("words")
        #expect(rows.count == 22)
        for row in rows {
            let text = Self.text(row, "text") ?? ""
            #expect(EmojiSearch.emojiForWords(text).utf8.elementsEqual((Self.text(row, "emoji") ?? "").utf8), "\(text)")
            let suggested = (row["suggested"]?.arrayValue ?? []).compactMap(\.stringValue)
            #expect(EmojiSearch.suggest(text, limit: 12).map { Array($0.utf8) } == suggested.map { Array($0.utf8) }, "\(text)")
        }
    }

    /// Web D-71: the emoji and colour a name's own words ask for.
    @Test func whatANameAsksFor() throws {
        let rows = try #require(Self.fixture["marks"]?.arrayValue).compactMap(\.arrayValue)
        #expect(rows.count > 200)
        for row in rows {
            let name = try #require(row[0].stringValue), mark = TrackerMark.word(name)
            #expect((mark?.emoji ?? "").utf8.elementsEqual((row[1].stringValue ?? "").utf8) && mark?.color == row[2].stringValue,
                    "\(name): \(mark?.emoji ?? "nothing") \(mark?.color ?? ""), the web \(row[1].stringValue ?? "nothing")")
        }
    }

    @Test func theColourThatGoesWithAnEmoji() throws {
        let rows = try #require(Self.fixture["markColours"]?.arrayValue).compactMap(\.arrayValue)
        #expect(rows.count > 200)
        for row in rows {
            let emoji = try #require(row[0].stringValue)
            #expect(TrackerMark.color(for: emoji) == row[1].stringValue, "\(emoji)")
        }
        // Every emoji the picker has is one of the six.
        let six: Set = ["brick", "slate", "mustard", "moss", "plum", "kraft"]
        #expect(EmojiCatalog.all.allSatisfy { six.contains(TrackerMark.color(for: $0.emoji)) })
    }

    // MARK: New tracker

    private static func blank() -> TrackerDraft { TrackerForm.pickKind(.empty, .yesno, viewer: metric) }

    @Test func aNewTrackerNeedsAnEmojiAndSettingsNeverAsk() {
        #expect(TrackerForm.emojiBlocker == Self.fixture["emojiBlocker"]?.stringValue)
        let rows = Self.rows("blocker")
        #expect(rows.count == 6)
        for row in rows {
            var d = Self.blank()
            d.name = Self.text(row, "draftName") ?? ""
            d.icon = Self.text(row, "icon") ?? ""
            let name = Self.text(row, "name") ?? ""
            #expect(TrackerForm.createBlocker(d, cal: Self.cal) == Self.text(row, "create"), "\(name)")
            #expect(TrackerForm.createBlocker(d, emoji: false, cal: Self.cal) == Self.text(row, "createWithoutEmoji"), "\(name)")
            #expect(TrackerForm.settingsBlocker(d, cal: Self.cal) == Self.text(row, "settings"), "\(name)")
        }
        // The Details step asks, as Create does (stepBlocker is createBlocker
        // without the goal); the first step never does.
        var d = Self.blank()
        d.name = "Guitar"
        #expect(TrackerForm.stepBlocker(.details, d, cal: Self.cal) == TrackerForm.emojiBlocker)
        #expect(TrackerForm.stepBlocker(.kind, d, cal: Self.cal) == "" && TrackerForm.reachableStep(.goal, d, cal: Self.cal) == .details)
        d.icon = "🎸"
        #expect(TrackerForm.stepBlocker(.details, d, cal: Self.cal) == "" && TrackerForm.reachableStep(.goal, d, cal: Self.cal) == .goal)
    }

    /// The picks, in order, each from the draft the last one left.
    @Test func theEmojiATemplateBrings() throws {
        let walks = try #require(Self.fixture["seeds"]?.arrayValue)
        #expect(walks.count == 8)
        for (w, walk) in walks.enumerated() {
            var d = Self.blank()
            for (i, step) in (walk.arrayValue ?? []).compactMap(\.objectValue).enumerated() {
                let pick = try #require(step["step"]?.arrayValue), what = try #require(pick[0].stringValue), arg = try #require(pick[1].stringValue)
                switch what {
                case "kind": d = TrackerForm.pickKind(d, try #require(KindID(rawValue: arg)), viewer: Self.metric)
                case "sport": d = TrackerForm.pickSport(d, arg, system: .metric)
                case "icon": d.icon = arg
                case "name": d.name = arg
                default: Issue.record("unknown step \(what)")
                }
                let at = "walk \(w) step \(i): \(what) \(arg)"
                #expect(d.icon.utf8.elementsEqual((Self.text(step, "icon") ?? "").utf8), "\(at)")
                #expect(d.name == Self.text(step, "name"), "\(at)")
                #expect(TrackerForm.kindOf(d)?.rawValue == Self.text(step, "kind"), "\(at)")
            }
        }
    }

    /// From Apple Health (iOS only, C-286): a workout's type brings its
    /// sport's emoji, as the workout template does; every other type asks.
    @Test func whatAHealthTypeBrings() {
        func pick(_ d: TrackerDraft, _ id: String) -> TrackerDraft { TrackerForm.pickHealth(d, id, viewer: Self.metric) }
        let start = TrackerForm.pickKind(.empty, .health, viewer: Self.metric)
        let run = pick(start, "workout-run")
        #expect(run.icon == TrackerGlyph.sportEmoji("run") && run.name == "Running")
        // Another sport's takes its place; a type that is no workout brings none.
        #expect(pick(run, "workout-ride").icon == TrackerGlyph.sportEmoji("ride"))
        let steps = pick(run, "steps")
        #expect(steps.icon == "" && TrackerForm.createBlocker(steps, cal: Self.cal) == TrackerForm.emojiBlocker)
        // One the person picked stays, through every type and out of Health.
        var mine = steps
        mine.icon = "👣"
        #expect(pick(mine, "workout-swim").icon == "👣" && pick(mine, "sleep").icon == "👣")
        #expect(TrackerForm.pickKind(pick(mine, "sleep"), .amount, viewer: Self.metric).icon == "👣")
        // The sport's goes with it when the kind changes.
        #expect(TrackerForm.pickKind(run, .amount, viewer: Self.metric).icon == "")
        // A sensitive type names nothing and brings no emoji.
        let pulse = pick(start, "restingHeartRate")
        #expect(pulse.name == "" && pulse.icon == "")
    }

    // MARK: First run

    @Test func everyIdeaStartsWithAnEmoji() throws {
        let rows = Self.rows("ideas"), index = FirstRunIdeas.ideaIndex()
        #expect(rows.count == 145 && index.ideas.map(\.id) == rows.compactMap { Self.text($0, "id") })
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        for row in rows {
            let id = try #require(Self.text(row, "id")), idea = try #require(index[id])
            #expect(idea.label == Self.text(row, "label"), "\(id)")
            #expect((idea.preset.icon ?? "").utf8.elementsEqual((Self.text(row, "presetIcon") ?? "").utf8), "\(id)")
            let item = try #require(FirstRun.seedItems([idea], now: now, system: .metric, cal: Self.cal).first)
            let icon = try #require(item.fields["icon"]?.stringValue)
            #expect(icon.utf8.elementsEqual((Self.text(row, "icon") ?? "").utf8), "\(id)")
            #expect(!icon.isEmpty && TrackerGlyph.emoji(of: icon).utf8.elementsEqual(icon.utf8), "\(id)")
        }
    }

    @Test func aTypedIdeasEmojiIsTheOneItsWordsName() throws {
        let rows = Self.rows("typed")
        #expect(rows.count == 11)
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        for row in rows {
            let text = try #require(Self.text(row, "text")), idea = FirstRunIdeas.customIdea(text)
            #expect(idea?.id == Self.text(row, "id") && idea?.label == Self.text(row, "label"), "\(text)")
            let fields = idea.flatMap { FirstRun.seedItems([$0], now: now, system: .metric, cal: Self.cal).first?.fields }
            #expect((fields?["icon"]?.stringValue ?? "").utf8.elementsEqual((Self.text(row, "icon") ?? "").utf8), "\(text)")
            #expect(fields?["color"]?.stringValue == Self.text(row, "color"), "\(text)")
        }
    }

    // MARK: A challenge's row

    @Test func aChallengeWearsTheTrophyOrItsTrackersEmoji() {
        let rows = Self.rows("challenge")
        #expect(rows.count == 16)
        for row in rows {
            let type = Self.text(row, "type")
            let value: ChallengeValue? = row["noChallenge"] == true ? nil
                : ChallengeValue(raw: type.map { ["goal": ["type": .string($0)]] } ?? [:])
            #expect(Groups.challengeEmoji(value, trackerEmoji: Self.text(row, "trackerEmoji")) == Self.text(row, "emoji"),
                    "\(type ?? "none") \(Self.text(row, "trackerEmoji") ?? "nil")")
        }
    }
}
