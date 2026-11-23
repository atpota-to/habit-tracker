import Foundation
import Testing
import TrackerKit

/// Reads the `js-catalogues-*.json` fixtures: cases and what the web's own
/// onboardingPresets.js, presetShape.js, emojiSearch.js, trackerGlyph.js and
/// firstRunIdeas.js answered for them, written by
/// `ios/Tools/trackerkit-data/trackers-catalogues.mjs` (Fixtures/README.md).
/// Not a suite; the suites of 05's catalogues run every row, with
/// `Mismatches`.
enum JSCataloguesFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`trackers-catalogues.mjs#build`). The
    /// committed files are a few hundred rows a function; this is how
    /// thousands are compared without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_CATALOGUES_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// The moment 05 §2.33.4 and §5.13.1 pin, and `preset-fields.json` with
    /// them: Sunday 18 October 2026, 20:20 in London.
    static let pinned = Date(timeIntervalSince1970: 1_792_351_200)

    /// A list of strings as JS compares them: by code unit.
    static func units(_ list: [String]) -> [[UInt8]] {
        list.map { Array($0.utf8) }
    }

    /// A record's fields without the `id` of each step and quick pick,
    /// which `generateRkey` makes at random: the fixtures leave them out.
    /// `buildPresetFields` makes a step's id and hands a quick pick's on
    /// as the preset wrote it, so its rows ask for `milestones` alone.
    static func withoutRowIds(_ fields: JSONObject, in keys: [String] = ["milestones", "presets"]) -> JSONObject {
        var out = fields
        for key in keys {
            guard let rows = out[key]?.arrayValue else { continue }
            out[key] = .array(rows.map { row in
                guard var object = row.objectValue else { return row }
                object.removeValue(forKey: "id")
                return .object(object)
            })
        }
        return out
    }
}

/// 05 §2.33.4's first column: for each preset, in the catalogue's order, its
/// id, the shape it draws and the glyph the tracker it makes wears
/// (`id [shape, glyph]` in the spec).
enum SpecPresetTable {
    static let text = """
    gen-water ticks water, gen-sleep bars sleep, gen-mood steps mood, gen-meditate yesno meditate
    gen-steps bars run, farmer-chores yesno yesNo, farmer-harvest bars amount, farmer-rain bars amount
    farmer-planting project garden, gardener-log notes garden, gardener-water yesno water, gardener-seedlings bars garden
    gardener-harvest bars garden, gardener-beds project project, writer-log notes notes, writer-daily yesno yesNo
    writer-words bars notes, writer-wpd bars amount, writer-draft project book, artist-sketch yesno notes
    artist-sketchbook bars notes, artist-hours bars amount, artist-series project project, engineer-log notes project
    engineer-ship yesno yesNo, engineer-problems bars amount, engineer-focus bars amount, engineer-side project project
    parent-read yesno book, parent-dinner yesno yesNo, parent-outings bars amount, parent-party project project
    athlete-workout yesno strength, athlete-run bars run, athlete-strength rows strength, athlete-rhr bars amount
    athlete-race project trophy, student-study yesno book, student-books bars book, student-hours bars time
    student-paper project project, musician-practice yesno yesNo, musician-minutes bars amount, musician-songs bars amount
    musician-ep project project, cook-home yesno yesNo, cook-recipes bars amount, cook-grocery bars amount
    cook-preserve project project, reader-daily yesno book, reader-books bars book, reader-pages bars amount
    reader-shelf rows book, reader-progress rows book, reader-timer clips book, film-log rows form
    film-count bars amount, tv-log rows form, music-scrobbles bars plug, music-artists bars plug
    music-albums rows form, wine-journal rows form, coffee-cups ticks count, coffee-log rows form
    games-backlog rows form, games-score game trophy, games-playtime clips time, athlete-timer clips time
    musician-timer clips time, engineer-focus-timer clips time
    """

    static let rows: [(id: String, shape: String, glyph: String)] = text
        .split(whereSeparator: { $0 == "," || $0 == "\n" })
        .map { $0.split(separator: " ").map(String.init) }
        .filter { $0.count == 3 }
        .map { (id: $0[0], shape: $0[1], glyph: $0[2]) }
}

/// `preset-fields.json` (05 §2.33.4): for every preset, in the catalogue's
/// order, its shape, the fields `trackerDraft.js#presetFields` writes at the
/// pinned moment and the glyph a tracker with those fields wears.
struct JSPresetFieldsFixture: Decodable {
    var zone: String
    var now: String
    var presets: [Row]

    struct Row: Decodable {
        var id: String
        var substrate: String
        var shape: String
        var glyph: String
        var fields: JSONObject
    }

    static func load() throws -> JSPresetFieldsFixture {
        try JSCoreFixture.load("preset-fields")
    }
}

/// `js-catalogues-presets.json` (OnboardingPresetsTests, PresetShapeTests).
struct JSPresetsFixture: Decodable {
    var zone: String
    var now: Int
    var order: [String]
    var presets: [String: JSONValue]
    var personas: [PersonaRow]
    var essentials: PersonaRow
    var labels: [String]
    var lookups: [Lookup]
    var shapes: [Shape]
    var catalogueShapes: [IdShape]
    var personaShapes: [IdShape]
    var drawnShapes: [Drawn]
    var built: [Built]

    struct PersonaRow: Decodable, Equatable {
        var id: String
        var label: String
        var emoji: String
        var blurb: String
        var presetIds: [String]
    }

    /// `inherited`: the JS found something every object inherits under the
    /// id, which is no preset.
    struct Lookup: Decodable { var id: String; var preset: String?; var inherited: Bool?; var persona: String? }

    /// `none` is `shapeOf(null)`.
    struct Shape: Decodable { var none: Bool?; var substrate: String?; var inputMethod: String?; var r: String }

    struct IdShape: Decodable { var id: String; var r: String }

    /// `none` is `personaShape(null)`.
    struct Drawn: Decodable { var none: Bool?; var presetIds: [String]?; var r: String }

    /// One `buildPresetFields`: of the catalogue's preset `id`, of the first
    /// run idea `idea`, or of a drawn `preset`. `steps` counts the steps,
    /// whose ids are left out; `nanTarget` says the goal's target was NaN.
    struct Built: Decodable {
        var id: String?
        var idea: String?
        var preset: JSONValue?
        var r: JSONObject
        var steps: Int?
        var nanTarget: Bool?
    }
}

/// `js-catalogues-emoji.json` (EmojiSearchTests).
struct JSEmojiSearchFixture: Decodable {
    var limit: Int
    var search: [Search]
    var suggest: [Suggest]

    /// An argument the row leaves out was left to its default.
    struct Search: Decodable { var q: String?; var limit: Int?; var minScore: Int?; var total: Int; var emojis: [String] }
    struct Suggest: Decodable { var text: String?; var limit: Int?; var r: [String] }
}

/// `js-catalogues-glyphs.json` (TrackerGlyphTests).
struct JSGlyphsFixture: Decodable {
    var glyphs: [String]
    var fallback: String
    /// `[emoji, glyph]`.
    var emoji: [[String]]
    /// `[source, flags, glyph]`.
    var names: [[String]]
    var input: [String: String]
    var substrate: [String: String]
    var parts: [Parts]
    var picker: Picker
    var forName: [ForName]
    var patterns: Patterns
    var trackers: [Tracker]
    var fixtures: [Fixture]
    var drafts: [Draft]
    var challenges: [Challenge]

    struct Parts: Decodable { var none: Bool?; var icon: String?; var parts: [String]; var glyph: String? }

    /// `answered` is `[emoji, glyph]` for every emoji of the picker that
    /// picks a glyph; `none` is how many pick none.
    struct Picker: Decodable { var answered: [[String]]; var none: Int }

    struct ForName: Decodable { var none: Bool?; var name: String?; var r: String? }

    /// `matches[i]` has a `1` or a `0` for each of `texts`: whether
    /// `new RegExp(sources[i], 'i').test(text)`.
    struct Patterns: Decodable { var sources: [String]; var texts: [String]; var matches: [String] }

    /// `t` is `{ substrate?, kind?, value? }`, or missing for no tracker.
    struct Tracker: Decodable { var t: JSONValue?; var kind: String?; var r: String }

    struct Fixture: Decodable {
        var from: String
        var substrate: String
        var value: JSONObject
        var cardKind: String
        var r: String
        var color: String
    }

    struct Subject: Decodable { var substrate: String; var value: JSONObject }

    struct Draft: Decodable {
        var of: String?
        var draft: Bits?
        var kind: String?
        var subject: Subject?
        var r: String

        struct Bits: Decodable {
            var substrate: String?
            var name: String?
            var icon: String?
            var inputMethod: String?
            var connection: JSONObject?
        }
    }

    struct Challenge: Decodable { var v: JSONValue?; var subject: Subject?; var r: String? }

    /// The glyph subject a row's `{ substrate?, kind?, value? }` is: the
    /// JS's `substrateOf` is `t.substrate ?? t.kind`, and a tracker with no
    /// value reads as one with an empty one.
    static func subject(_ json: JSONValue?) -> GlyphSubject? {
        guard let t = json?.objectValue else { return nil }
        let substrate = [t["substrate"], t["kind"]].compactMap { $0?.stringValue }.first
        return GlyphSubject(substrate: substrate, value: TrackerValue(raw: t["value"]?.objectValue ?? [:]))
    }
}

/// `js-catalogues-ideas.json` (FirstRunIdeasTests).
struct JSIdeasFixture: Decodable {
    var zone: String
    var now: Int
    var ideas: [Idea]
    var groups: [Group]
    var made: [Made]
    var names: [Name]
    var index: [Index]
    var finds: [Find]

    struct Idea: Decodable {
        var id: String
        var key: String?
        var label: String
        var prompt: String?
        var note: String?
        var slot: String
        var sensitive: String?
        var custom: Bool?
        var asked: Bool
        var preset: JSONObject
    }

    struct Group: Decodable { var id: String; var label: String; var ideas: [Idea] }

    /// The tracker a chip makes: `fields` through `presetFields`, `seeded`
    /// through `firstRun.js#seedItemsFor`, each without its random ids.
    struct Made: Decodable {
        var id: String
        var shape: String
        var glyph: String
        var seededGlyph: String
        var fields: JSONObject
        var seeded: JSONObject
    }

    /// `id` is `customIdea(text)`'s, nil for no idea.
    struct Name: Decodable { var text: String?; var name: String; var id: String? }

    /// The ids of `ideaIndex(extra)`, `extra` being `customIdea` of each
    /// of `typed`.
    struct Index: Decodable { var typed: [String]; var ids: [String] }

    struct Find: Decodable { var text: String?; var typed: [String]?; var r: String? }
}
