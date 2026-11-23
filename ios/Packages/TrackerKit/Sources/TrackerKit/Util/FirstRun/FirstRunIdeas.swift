// utils/firstRunIdeas.js (05 §2.28): what a new person can pick to start
// tracking, in plain words.
//
// Two layers. `ideas` are first run's chips, in the artboard's order:
// everyday things anyone tracks, each a ready tracker with the question a
// check-in asks about it. `ideaGroups()` is "More ideas": the personas'
// presets, each once, minus the ones a chip already stands for. And a third
// kind is typed under "Something else?": a yes or no a day, under the typed
// name (`customIdea`).

/// One idea: a tracker a new person can pick, and how first run treats it.
public struct FirstRunIdea: Sendable, Hashable, Identifiable {
    /// Which check-in asks about it when both are on.
    public enum Slot: String, Sendable, CaseIterable {
        case morning, evening
    }

    /// `idea:<key>` for a chip, `preset:<preset id>` for one from the
    /// catalogue, `custom:<words>` for a typed one.
    public var id: String
    /// A chip's key (`running`); nil for the rest.
    public var key: String?
    /// The chip's words, and the tracker's name.
    public var label: String
    /// A short second word on the chip ("counts itself").
    public var note: String?
    /// The question a check-in asks, or nil for the usual one of its kind.
    public var prompt: String?
    public var slot: Slot
    /// A word ("mood", "weight") when it starts off your profile whatever
    /// the account's default.
    public var sensitive: String?
    /// True for an idea typed under "Something else?".
    public var custom: Bool
    /// False when a check-in cannot ask about it (it counts itself, or it
    /// is a project), so it stays on Trackers.
    public var asked: Bool
    /// What the tracker is made from, in real figures.
    public var preset: OnboardingPreset

    public init(id: String, key: String? = nil, label: String, note: String? = nil, prompt: String? = nil, slot: Slot = .evening,
                sensitive: String? = nil, custom: Bool = false, asked: Bool, preset: OnboardingPreset) {
        self.id = id
        self.key = key
        self.label = label
        self.note = note
        self.prompt = prompt
        self.slot = slot
        self.sensitive = sensitive
        self.custom = custom
        self.asked = asked
        self.preset = preset
    }
}

/// A group of "More ideas": a persona's id and label, and its presets as
/// ideas.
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

/// Ideas by id, in the order they were added (the JS's `Map`). An id is
/// there once: the first idea added under it stays. Two ids are the same
/// when their code units are, as in JS: a typed idea's id holds what was
/// typed.
public struct IdeaIndex: Sendable {
    /// `map.values()`: the ideas, in order.
    public private(set) var values: [FirstRunIdea] = []
    private var places: [OrderedJSON.ExactKey: Int] = [:]

    public init() {}

    /// `map.get(id)`.
    public subscript(id: String) -> FirstRunIdea? {
        places[OrderedJSON.ExactKey(id)].map { values[$0] }
    }

    /// `map.has(id)`.
    public func has(_ id: String) -> Bool {
        places[OrderedJSON.ExactKey(id)] != nil
    }

    /// `if (!map.has(i.id)) map.set(i.id, i)`.
    mutating func add(_ idea: FirstRunIdea) {
        let key = OrderedJSON.ExactKey(idea.id)
        guard places[key] == nil else { return }
        places[key] = values.count
        values.append(idea)
    }
}

public enum FirstRunIdeas {
    /// IDEAS: first run's chips, in the artboard's order.
    public static let ideas: [FirstRunIdea] = {
        let rating: JSONValue = ["min": 1, "max": 5, "labels": ["Awful", "Low", "Okay", "Good", "Great"]]
        let workoutFields: JSONValue = [
            ["key": "exercise", "label": "Exercise", "type": "text", "required": true],
            ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
            ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
            ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1],
        ]
        let chips: [FirstRunIdea?] = [
            chip("running", "Running", prompt: "How far did you run?", preset: [
                "substrate": "number", "inputMethod": "value", "name": "Running", "unit": "km", "scale": 1, "color": "brick",
                // Stored (scaled) figures: 5.0 and 10.0 km at scale 1.
                "presets": [
                    ["id": "easy", "label": "5 km", "value": 50, "op": "set"],
                    ["id": "long", "label": "10 km", "value": 100, "op": "set"],
                ],
            ]),
            chip("water", "Water", prompt: "How many glasses of water today?", preset: catalogue("gen-water", name: "Water", color: "slate")),
            chip("mood", "Mood", prompt: "How was today, overall?", sensitive: "mood", preset: [
                "substrate": "number", "inputMethod": "rating", "name": "Mood", "color": "plum", "rating": rating,
            ]),
            chip("reading", "Reading", prompt: "How long did you read today?", preset: [
                "substrate": "time", "name": "Reading", "color": "mustard", "categories": ["Fiction", "Non-fiction"],
            ]),
            chip("sleep", "Sleep", prompt: "How long did you sleep?", slot: .morning, preset: catalogue("gen-sleep", name: "Sleep", color: "slate")),
            chip("meditation", "Meditation", prompt: "Did you meditate today?", slot: .morning,
                 preset: catalogue("gen-meditate", name: "Meditation", color: "moss")),
            chip("workouts", "Workouts", prompt: "Did you train today?", preset: [
                "substrate": "dataset", "name": "Workouts", "color": "kraft", "fields": workoutFields,
                "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps * weight"]],
            ]),
            chip("steps", "Steps", prompt: "How many steps today?", preset: catalogue("gen-steps", name: "Steps", color: "brick")),
            chip("weight", "Weight", prompt: "What did you weigh this morning?", slot: .morning, sensitive: "weight", preset: [
                "substrate": "number", "inputMethod": "value", "name": "Weight", "unit": "kg", "scale": 1,
            ]),
            chip("journal", "Journal", prompt: "Anything to write down today?", preset: [
                "substrate": "list", "inputMethod": "composer", "name": "Journal", "color": "kraft",
            ]),
            chip("stretching", "Stretching", prompt: "Did you stretch today?", preset: [
                "substrate": "number", "inputMethod": "toggle", "name": "Stretching", "color": "moss",
                "goal": ["type": "streak", "frequency": "daily"],
            ]),
            chip("gardening", "Gardening", prompt: "Anything from the garden today?", preset: [
                "substrate": "list", "inputMethod": "note", "name": "Gardening", "color": "moss",
            ]),
            chip("guitar", "Guitar practice", prompt: "How long did you play today?", preset: [
                "substrate": "time", "name": "Guitar practice", "color": "plum", "categories": [],
            ]),
            chip("coffee", "Coffee", prompt: "How many cups of coffee today?", preset: catalogue("coffee-cups", name: "Coffee", color: "kraft")),
            chip("bluesky", "Bluesky posts", note: "counts itself", preset: [
                "substrate": "number", "inputMethod": "value", "name": "Bluesky posts", "unit": "posts", "color": "slate",
                "connection": ["collection": "app.bsky.feed.post", "metric": "count"],
            ]),
        ]
        return chips.compactMap { $0 }
    }()

    /// COVERED: the catalogue presets a chip already stands for, so "More
    /// ideas" never offers the same thing twice.
    static let covered = ["gen-water", "gen-sleep", "gen-mood", "gen-meditate", "gen-steps", "coffee-cups"]

    /// ideaGroups: "More ideas". One group per persona, in the catalogue's
    /// order, each preset once (in the first group that suggests it) and
    /// none a chip covers. A group left empty is dropped.
    public static func ideaGroups() -> [IdeaGroup] {
        groups
    }

    /// customName: typed words as a name: trimmed, single spaces, at most 64
    /// characters (code points), the first letter capitalised.
    public static func customName(_ text: String?) -> String {
        let name = JSText.scalarPrefix(JSText.collapseWS(JSText.trim(text ?? "")), 64)
        // `t[0].toUpperCase()` is the first UTF-16 unit's capital. A
        // character outside the BMP is two units, and half of one has none.
        guard let first = name.unicodeScalars.first, first.value <= 0xFFFF else { return name }
        var out = String.UnicodeScalarView()
        out.append(contentsOf: first.properties.uppercaseMapping.unicodeScalars)
        out.append(contentsOf: name.unicodeScalars.dropFirst())
        return String(out)
    }

    /// customIdea: "Something else? Type it": a yes or no a day under the
    /// typed name, the one shape that fits anything, or nil for nothing
    /// typed.
    public static func customIdea(_ text: String?) -> FirstRunIdea? {
        let label = customName(text)
        guard !label.isEmpty,
              let preset = OnboardingPreset(raw: ["substrate": "number", "inputMethod": "toggle", "name": .string(label)])
        else { return nil }
        return FirstRunIdea(id: "custom:" + JSText.lowercased(label), label: label, custom: true, asked: true, preset: preset)
    }

    /// findIdea: the idea already on the page that typed words name ("water"
    /// and " Water " find the Water chip), or nil when none does. So
    /// "Something else?" presses the chip, and adds no second Water.
    public static func findIdea(_ text: String?, _ index: IdeaIndex?) -> FirstRunIdea? {
        let key = JSText.lowercased(customName(text))
        guard !key.isEmpty, let index else { return nil }
        return index.values.first { JSText.utf8Equal(JSText.lowercased(JSText.collapseWS(JSText.trim($0.label))), key) }
    }

    /// ideaIndex: every idea first run knows, by id: the chips, then the
    /// catalogue's, then `extra` (the typed ones). The first under an id
    /// stays.
    public static func ideaIndex(_ extra: [FirstRunIdea] = []) -> IdeaIndex {
        var index = IdeaIndex()
        for idea in ideas { index.add(idea) }
        for group in groups {
            for idea in group.ideas { index.add(idea) }
        }
        for idea in extra { index.add(idea) }
        return index
    }

    // MARK: Inside

    /// asked: can a check-in ask about it? Not one that counts itself, and
    /// not a project, whose steps are its own page's job.
    static func asked(_ preset: OnboardingPreset?) -> Bool {
        guard let preset else { return false }
        if jsTruthy(preset.raw["connection"]) { return false }
        return preset.substrate != .project
    }

    /// One of IDEAS, with `id: 'idea:' + key` and `asked` worked out. nil
    /// when the preset is missing (the catalogue did not load).
    private static func chip(_ key: String, _ label: String, note: String? = nil, prompt: String? = nil,
                             slot: FirstRunIdea.Slot = .evening, sensitive: String? = nil, preset: JSONObject?) -> FirstRunIdea? {
        guard let preset = preset.flatMap(OnboardingPreset.init(raw:)) else { return nil }
        return FirstRunIdea(id: "idea:" + key, key: key, label: label, note: note, prompt: prompt, slot: slot, sensitive: sensitive,
                            asked: asked(preset), preset: preset)
    }

    /// `{ ...PRESETS[id], name, color, icon: undefined }`: a catalogue
    /// preset under a chip's own name and colour. The chip's tracker
    /// carries no emoji.
    private static func catalogue(_ id: String, name: String, color: String) -> JSONObject? {
        guard var raw = OnboardingPresets.preset(id)?.raw else { return nil }
        raw["name"] = .string(name)
        raw["color"] = .string(color)
        raw.removeValue(forKey: "icon")
        return raw
    }

    /// presetIdea: a catalogue preset as an idea. It carries no emoji, joins
    /// the evening check-in, and says "counts itself" when it does.
    private static func presetIdea(_ preset: OnboardingPreset) -> FirstRunIdea? {
        var raw = preset.raw
        raw.removeValue(forKey: "icon")
        guard let bare = OnboardingPreset(raw: raw) else { return nil }
        return FirstRunIdea(id: "preset:" + preset.id, label: preset.name, note: jsTruthy(preset.raw["connection"]) ? "counts itself" : nil,
                            asked: asked(preset), preset: bare)
    }

    private static let groups: [IdeaGroup] = {
        var seen = Set(covered)
        var out: [IdeaGroup] = []
        for persona in OnboardingPresets.personas {
            var ideas: [FirstRunIdea] = []
            for id in persona.presetIds {
                guard !seen.contains(id), let preset = OnboardingPresets.preset(id), let idea = presetIdea(preset) else { continue }
                seen.insert(id)
                ideas.append(idea)
            }
            if !ideas.isEmpty { out.append(IdeaGroup(id: persona.id, label: persona.label, ideas: ideas)) }
        }
        return out
    }()
}
