// First run's ideas (docs/ios/port/05-utils-trackers.md §2.28, §3.3;
// `src/utils/firstRunIdeas.js`; vectors §5.13.1): the fifteen everyday things
// on its first page, More ideas behind them (the preset catalogue by persona,
// less what the fifteen already cover) and the ones a person types.
//
// The row type is `FirstRunIdea` (00 §5; 22's `TrackerIdea` keeps that name).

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
    /// A short second word on the chip ("counts itself").
    public var note: String?
    /// The tracker it makes, in real figures (`Drafts.draftFromPreset`).
    public var preset: OnboardingPreset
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

    public init(id: String, label: String, note: String? = nil, preset: OnboardingPreset, prompt: String? = nil,
                slot: IdeaSlot, asked: Bool, isCustom: Bool = false, suggestion: AppSuggestion? = nil) {
        self.id = id
        self.label = label
        self.note = note
        self.preset = preset
        self.prompt = prompt
        self.slot = slot
        self.asked = asked
        self.isCustom = isCustom
        self.suggestion = suggestion
    }
}

/// One persona's ideas under More ideas.
public struct IdeaGroup: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String
    public var ideas: [FirstRunIdea]

    public init(id: String, label: String, ideas: [FirstRunIdea]) {
        self.id = id
        self.label = label
        self.ideas = ideas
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

    /// `IDEAS`: the first page's, in the artboard's order. An idea that
    /// measures names its figures in the metric unit; its owner gets their
    /// own, and its labels stay as written (D-24, D-25).
    public static let ideas: [FirstRunIdea] = [
        idea("running", "Running", "How far did you run?", preset: [
            "substrate": "number", "inputMethod": "value", "name": "Running", "icon": "\u{1F3C3}", "dimension": "distance", "unit": "km",
            "color": "brick",
            "presets": [
                ["id": "easy", "label": "5 km", "value": 5, "op": "set"],
                ["id": "long", "label": "10 km", "value": 10, "op": "set"],
            ],
        ]),
        idea("water", "Water", "How many glasses of water today?", from: "gen-water", color: "slate"),
        idea("mood", "Mood", "How was today, overall?", preset: [
            "substrate": "number", "inputMethod": "rating", "name": "Mood", "icon": "\u{1F642}", "color": "plum",
            "rating": ["min": 1, "max": 5, "labels": ["Awful", "Low", "Okay", "Good", "Great"]],
        ]),
        idea("reading", "Reading", "How long did you read today?", preset: [
            "substrate": "time", "name": "Reading", "icon": "\u{1F4D6}", "color": "mustard", "categories": ["Fiction", "Non-fiction"],
        ]),
        idea("sleep", "Sleep", "How long did you sleep?", slot: .morning, from: "gen-sleep", color: "slate"),
        idea("meditation", "Meditation", "Did you meditate today?", slot: .morning, from: "gen-meditate", color: "moss"),
        idea("workouts", "Workouts", "Did you train today?", preset: [
            "substrate": "dataset", "name": "Workouts", "icon": "\u{1F3CB}\u{FE0F}", "color": "kraft",
            "fields": [
                ["key": "exercise", "label": "Exercise", "type": "text", "required": true],
                ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
                ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "kg"],
            ],
            "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps * weight", "dimension": "mass"]],
        ]),
        idea("steps", "Steps", "How many steps today?", from: "gen-steps", color: "brick"),
        idea("weight", "Weight", "What did you weigh this morning?", slot: .morning, preset: [
            "substrate": "number", "inputMethod": "value", "name": "Weight", "icon": "\u{2696}\u{FE0F}", "dimension": "mass", "unit": "kg",
        ]),
        idea("journal", "Journal", "Anything to write down today?", preset: [
            "substrate": "list", "inputMethod": "composer", "name": "Journal", "icon": "\u{1F4D3}", "color": "kraft",
        ]),
        idea("stretching", "Stretching", "Did you stretch today?", preset: [
            "substrate": "number", "inputMethod": "toggle", "name": "Stretching", "icon": "\u{1F938}", "color": "moss",
            "goal": ["type": "streak", "frequency": "daily"],
        ]),
        idea("gardening", "Gardening", "Anything from the garden today?", preset: [
            "substrate": "list", "inputMethod": "note", "name": "Gardening", "icon": "\u{1F331}", "color": "moss",
        ]),
        idea("guitar", "Guitar practice", "How long did you play today?", preset: [
            "substrate": "time", "name": "Guitar practice", "icon": "\u{1F3B8}", "color": "plum", "categories": [],
        ]),
        idea("coffee", "Coffee", "How many cups of coffee today?", from: "coffee-cups", color: "kraft"),
        idea("bluesky", "Bluesky posts", nil, note: "counts itself", preset: [
            "substrate": "number", "inputMethod": "value", "name": "Bluesky posts", "icon": "\u{1F98B}", "unit": "posts", "color": "slate",
            "connection": ["collection": "app.bsky.feed.post", "metric": "count"],
        ]),
    ].compactMap { $0 }

    /// The catalogue's presets the fifteen already stand for.
    private static let covered: Set<String> = [
        "gen-water", "gen-sleep", "gen-mood", "gen-meditate", "gen-steps", "coffee-cups",
    ]

    private static func idea(_ key: String, _ label: String, _ prompt: String?, slot: IdeaSlot = .evening,
                             note: String? = nil, preset: JSONObject) -> FirstRunIdea? {
        OnboardingPreset(raw: preset).map {
            FirstRunIdea(id: "idea:\(key)", label: label, note: note, preset: $0, prompt: prompt, slot: slot, asked: asked($0))
        }
    }

    /// One made from the catalogue's preset, under its own name and colour,
    /// with the preset's emoji (D-37).
    private static func idea(_ key: String, _ label: String, _ prompt: String?, slot: IdeaSlot = .evening,
                             from id: String, color: String) -> FirstRunIdea? {
        guard var raw = OnboardingPresets.preset(id)?.raw else { return nil }
        raw["name"] = .string(label)
        raw["color"] = .string(color)
        return idea(key, label, prompt, slot: slot, preset: raw)
    }

    /// `asked(preset)`: a check-in can ask it. One that counts itself needs
    /// no asking, and a project's steps are its own page's job.
    private static func asked(_ preset: OnboardingPreset) -> Bool {
        !jsTruthy(preset.raw["connection"]) && preset.substrate != .project
    }

    // MARK: More ideas

    /// `ideaGroups()`: a group per persona, in the catalogue's order, each
    /// preset once (under the first persona naming it) and none the fifteen
    /// cover. An empty group is dropped.
    public static func ideaGroups() -> [IdeaGroup] {
        var seen = covered
        return OnboardingPresets.personas.compactMap { persona in
            let ideas = persona.presetIds.compactMap { id -> FirstRunIdea? in
                guard !seen.contains(id), let preset = OnboardingPresets.preset(id) else { return nil }
                seen.insert(id)
                return presetIdea(preset)
            }
            return ideas.isEmpty ? nil : IdeaGroup(id: persona.id, label: persona.label, ideas: ideas)
        }
    }

    private static func presetIdea(_ p: OnboardingPreset) -> FirstRunIdea? {
        FirstRunIdea(id: "preset:\(p.id)", label: p.name, note: jsTruthy(p.raw["connection"]) ? "counts itself" : nil,
                     preset: p, slot: .evening, asked: asked(p))
    }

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
