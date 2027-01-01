// First run's ideas (docs/ios/port/05-utils-trackers.md §2.28, §2.33.0, §3.3;
// `src/utils/firstRunIdeas.js`; vectors §5.13.1 and `Fixtures/ideas.json`;
// D-60). Two layers, both made of the catalogue's presets:
//
//   ideas         the fifteen chips the step opens on: everyday things anyone
//                 tracks, one of nearly every kind of tracker between them.
//                 Each is a catalogue preset under the chip's own name, with
//                 the question its check-in asks.
//   ideaGroups()  "More ideas": the catalogue's groups (Fitness, Health and
//                 body, …), each with all of its presets as ideas. A preset a
//                 chip stands for is that same idea, so picking it in either
//                 place is one pick.
//
// and the ones a person types. The row type is `FirstRunIdea` (00 §5; 22's
// `TrackerIdea` keeps that name).

import Foundation

/// Which check-in an idea joins when both are on.
public enum IdeaSlot: String, Sendable, CaseIterable {
    case morning, evening
}

/// Something a new person can pick to start tracking.
public struct FirstRunIdea: Sendable, Hashable, Identifiable {
    /// `idea:<key>`, `preset:<preset id>`, `custom:<words>` or `app:<key>`
    /// (`AppSuggestions`).
    public var id: String
    /// The chip's words, and the tracker's name.
    public var label: String
    /// A note of its own for the chip: "counts itself" on one another app's
    /// records suggest, a typed idea's kind once it is shaped. nil for a
    /// catalogue idea, whose note is worked out for its reader
    /// (`note(system:locale:)`).
    public var note: String?
    /// The tracker it makes, in real figures (`Drafts.draftFromPreset`).
    public var preset: OnboardingPreset
    /// The catalogue preset it is (`Areas.presetIdOfIdea`); nil for a typed
    /// or a suggested one.
    public var presetId: String?
    /// The question a check-in asks; nil has the check-in word one.
    public var prompt: String?
    public var slot: IdeaSlot
    /// False when a check-in can't ask it (it counts itself, or it's a
    /// project), so it stays on Trackers.
    public var asked: Bool
    /// Typed by the person.
    public var isCustom: Bool
    /// What another app's records suggest it from (`AppSuggestions`); nil for
    /// any other idea.
    public var suggestion: AppSuggestion?

    public init(id: String, label: String, note: String? = nil, preset: OnboardingPreset, presetId: String? = nil,
                prompt: String? = nil, slot: IdeaSlot, asked: Bool, isCustom: Bool = false, suggestion: AppSuggestion? = nil) {
        self.id = id
        self.label = label
        self.note = note
        self.preset = preset
        self.presetId = presetId
        self.prompt = prompt
        self.slot = slot
        self.asked = asked
        self.isCustom = isCustom
        self.suggestion = suggestion
    }

    /// What it will be, under the name on its chip ("8 a day", "24 a year",
    /// "a clock", "counts itself": `PresetNotes`); nil for nothing to say. A
    /// measure's words are its reader's ("500 km a year", "310 mi a year").
    public func note(system: UnitSystem, locale: Locale) -> String? {
        if let note { return note }
        guard presetId != nil else { return nil }
        let said = PresetNotes.note(preset, system: system, locale: locale)
        return said.isEmpty ? nil : said
    }
}

/// One of the catalogue's groups under More ideas.
public struct IdeaGroup: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String
    public var emoji: String
    public var ideas: [FirstRunIdea]

    public init(id: String, label: String, emoji: String = "", ideas: [FirstRunIdea]) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.ideas = ideas
    }

    /// `pickedCount(group, picked)`: how many of its ideas are picked.
    public func pickedCount(_ picked: some Sequence<String>) -> Int {
        let ids = Set(picked.map { Array($0.utf8) })
        return ideas.count { ids.contains(Array($0.id.utf8)) }
    }
}

/// `ideaIndex()`'s Map: every idea by id, and in the order it was added.
public struct IdeaIndex: Sendable, Hashable {
    /// `index.values()`.
    public private(set) var ideas: [FirstRunIdea] = []
    /// By the id's code units, as a Map's key: a typed idea's id holds its
    /// words, and "Café" composed and decomposed are two ideas.
    private var places: [[UInt8]: Int] = [:]

    /// The first idea of an id wins.
    public init(_ ideas: [FirstRunIdea] = []) {
        for idea in ideas where places[Array(idea.id.utf8)] == nil {
            places[Array(idea.id.utf8)] = self.ideas.count
            self.ideas.append(idea)
        }
    }

    public subscript(id: String) -> FirstRunIdea? { places[Array(id.utf8)].map { ideas[$0] } }
}

public enum FirstRunIdeas {
    // MARK: The fifteen

    /// A chip: the catalogue preset it stands for, and what the chip changes
    /// of it (its name and emoji, its colour, the question asked).
    private struct Chip {
        let key: String
        let presetId: String
        var label: String?
        var icon: String?
        var prompt: String?
        var slot: IdeaSlot?
        let color: String
    }

    private static let top: [Chip] = [
        Chip(key: "running", presetId: "fit-run", color: "brick"),
        Chip(key: "water", presetId: "gen-water", prompt: "How many glasses of water today?", color: "slate"),
        Chip(key: "mood", presetId: "gen-mood", prompt: "How was today, overall?", color: "plum"),
        Chip(key: "books", presetId: "reader-books", color: "mustard"),
        Chip(key: "sleep", presetId: "gen-sleep", prompt: "How long did you sleep?", color: "slate"),
        Chip(key: "meditation", presetId: "gen-meditate", prompt: "Did you meditate today?", slot: .morning, color: "moss"),
        Chip(key: "strength", presetId: "athlete-strength", label: "Strength training", prompt: "Did you train today?", color: "kraft"),
        Chip(key: "steps", presetId: "gen-steps", prompt: "How many steps today?", color: "brick"),
        Chip(key: "weight", presetId: "health-weight", prompt: "What did you weigh this morning?", color: "moss"),
        Chip(key: "journal", presetId: "mind-journal", prompt: "Anything to write down today?", color: "kraft"),
        Chip(key: "reading", presetId: "reader-timer", label: "Reading", icon: "\u{1F4D6}", prompt: "How long did you read today?",
             color: "mustard"),
        Chip(key: "films", presetId: "film-count", color: "plum"),
        Chip(key: "guitar", presetId: "musician-timer", label: "Guitar practice", icon: "\u{1F3B8}",
             prompt: "How long did you play today?", color: "plum"),
        Chip(key: "coffee", presetId: "coffee-cups", prompt: "How many cups of coffee today?", color: "kraft"),
        Chip(key: "bluesky", presetId: "online-posts", color: "slate"),
    ]

    /// `IDEAS`: the chips first run opens on, in order. An idea that measures
    /// names its figures in the metric unit, as the catalogue does; its owner
    /// gets their own, and its labels stay as written (D-24, D-25).
    public static let ideas: [FirstRunIdea] = top.compactMap { chip in
        guard let base = OnboardingPresets.preset(chip.presetId) else { return nil }
        var raw = base.raw
        if let label = chip.label { raw["name"] = .string(label) }
        if let icon = chip.icon { raw["icon"] = .string(icon) }
        raw["color"] = .string(chip.color)
        guard let preset = OnboardingPreset(raw: raw) else { return nil }
        return FirstRunIdea(id: "idea:\(chip.key)", label: preset.name, preset: preset, presetId: chip.presetId,
                            prompt: chip.prompt, slot: chip.slot ?? base.slot, asked: asked(preset))
    }

    /// `asked(preset)`: a check-in can ask it. One that counts itself needs
    /// no asking, and a project's steps are its own page's job.
    private static func asked(_ preset: OnboardingPreset) -> Bool {
        !jsTruthy(preset.raw["connection"]) && preset.substrate != .project
    }

    // MARK: More ideas

    /// `ideaGroups()`: one group per group of the catalogue, in its order,
    /// each with all of its presets as ideas, in its order. A preset two
    /// groups name is the same idea in both, and one a chip stands for is the
    /// chip's.
    public static func ideaGroups() -> [IdeaGroup] { groups }

    private static let groups: [IdeaGroup] = {
        var made: [String: FirstRunIdea] = [:]
        for chip in ideas { if let id = chip.presetId, made[id] == nil { made[id] = chip } }
        return OnboardingPresets.personas.compactMap { persona in
            let ideas = persona.presetIds.compactMap { id -> FirstRunIdea? in
                guard let preset = OnboardingPresets.preset(id) else { return nil }
                if let have = made[id] { return have }
                let idea = FirstRunIdea(id: "preset:\(id)", label: preset.name, preset: preset, presetId: id, slot: preset.slot,
                                        asked: asked(preset))
                made[id] = idea
                return idea
            }
            return ideas.isEmpty ? nil : IdeaGroup(id: persona.id, label: persona.label, emoji: persona.emoji, ideas: ideas)
        }
    }()

    // MARK: Something else?

    /// `customName(text)`: typed words as a name: trimmed, single spaces, at
    /// most 64 code points, the first letter a capital.
    public static func customName(_ text: String) -> String {
        let t = JSText.scalarPrefix(JSText.collapseWS(JSText.trim(text)), 64)
        // `t[0].toUpperCase()` reads one UTF-16 unit, so a letter past the
        // BMP stays as it is.
        guard let first = t.unicodeScalars.first, first.value <= 0xFFFF else { return t }
        return first.properties.uppercaseMapping + String(t.unicodeScalars.dropFirst())
    }

    /// `customIdea(text)`: a yes or no a day under the typed name, the one
    /// shape that fits anything; nil for nothing typed.
    public static func customIdea(_ text: String) -> FirstRunIdea? {
        let label = customName(text)
        guard !label.isEmpty,
              let preset = OnboardingPreset(raw: ["substrate": "number", "inputMethod": "toggle", "name": .string(label)])
        else { return nil }
        return FirstRunIdea(id: "custom:\(GoalText.jsLowerCase(label))", label: label, preset: preset, slot: .evening,
                            asked: true, isCustom: true)
    }

    /// `findIdea(text, index)`: the idea typed words already name, whatever
    /// their case and spacing, so typing "water" presses the Water chip
    /// instead of making a second one.
    public static func findIdea(_ text: String, _ index: IdeaIndex?) -> FirstRunIdea? {
        let key = GoalText.jsLowerCase(customName(text))
        guard !key.isEmpty, let index else { return nil }
        return index.ideas.first {
            JSText.utf8Equal(GoalText.jsLowerCase(JSText.collapseWS(JSText.trim($0.label))), key)
        }
    }

    /// `ideaIndex(extra, lead)`: what the account's other apps suggest
    /// (`lead`), so typed words that name one find it rather than a preset of
    /// the same name, every idea first run knows, then `extra`.
    public static func ideaIndex(_ extra: [FirstRunIdea] = [], lead: [FirstRunIdea] = []) -> IdeaIndex {
        IdeaIndex(lead + ideas + ideaGroups().flatMap(\.ideas) + extra)
    }
}
