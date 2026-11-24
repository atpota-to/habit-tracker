import Foundation

// constants/onboardingPresets.js (05 §2.33): the ready-made trackers first
// run and New tracker's ideas offer, and the personas that group them.
//
// The catalogue is `Resources/onboarding-presets.json`, written from the JS
// module by ios/Tools/export-trackerkit-data.mjs and never typed by hand:
// `{ order, presets, personas, essentials }`, each preset with its id and
// its label colour already in it (the JS's `PRESET_COLOR`: a persona's
// presets take the six labels in turn, and the first persona to name a
// shared preset gives it its colour).
//
// A preset's figures are REAL (a goal of 8 hours is 8, whatever the
// scale). They become stored whole numbers when a tracker is made of it:
// `Drafts.presetFields` in the app, and `buildPresetFields` below, the
// builder the web kept as its reference.

/// One ready-made tracker: its id, its substrate, and every key the
/// catalogue gives it, as the JS has them (`name`, `icon`, `color`,
/// `inputMethod`, `unit`, `scale`, `rating`, `presets`, `categories`,
/// `vocabulary`, `fields`, `rollups`, `roundFields`, `scoring`, `format`,
/// `entryMode`, `resultMode`, `milestones`, `connection`, `goal`, `blurb`,
/// `description`).
///
/// It keeps the raw object because what reads a preset reads the keys of
/// its substrate, and the typed members below are what a screen shows. The
/// same shape carries the trackers `FirstRunIdeas` offers, which are not in
/// the catalogue and may have no id.
public struct OnboardingPreset: Sendable, Hashable, Identifiable {
    /// The catalogue id (`gen-water`), or `""` for a preset that has none.
    public let id: String
    public let substrate: Substrate
    public let raw: JSONObject

    /// nil unless `raw` names one of the six substrates: nothing can be
    /// made of a preset without one.
    public init?(raw: JSONObject) {
        guard let substrate = raw["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:)) else { return nil }
        self.id = raw["id"]?.stringValue ?? ""
        self.substrate = substrate
        self.raw = raw
    }

    public var name: String { raw["name"]?.stringValue ?? "" }
    /// The emoji, which only picks the tracker's glyph (`TrackerGlyph`).
    public var icon: String? { raw["icon"]?.stringValue }
    /// A label id, or `""` for none (grey).
    public var color: String { raw["color"]?.stringValue ?? "" }
    /// nil where the preset names none and its substrate's own applies
    /// (a time tracker's clock, a dataset's form), and for a project.
    public var inputMethod: InputMethod? { raw["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)) }
    public var blurb: String? { raw["blurb"]?.stringValue }
}

/// A persona: a kind of person, and the presets suggested to them, in the
/// order the review step lists them.
public struct Persona: Sendable, Hashable, Identifiable {
    public let id: String
    public let label: String
    public let emoji: String
    public let blurb: String
    public let presetIds: [String]

    public init(id: String, label: String, emoji: String, blurb: String, presetIds: [String]) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.blurb = blurb
        self.presetIds = presetIds
    }
}

public enum OnboardingPresets {
    /// PERSONAS: the fifteen, in order.
    public static let personas: [Persona] = loaded.personas

    /// ESSENTIALS: the starter set for someone who picks no persona. Not one
    /// of `personas`, and `persona(_:)` never answers it.
    public static let essentials: Persona = loaded.essentials

    /// `Object.keys(PRESETS)`: the catalogue's order.
    public static let order: [String] = loaded.presets.map(\.id)

    /// `Object.values(PRESETS)`: every preset, in the catalogue's order.
    public static let presets: [OnboardingPreset] = loaded.presets

    /// PRESETS: every preset by its id.
    public static let all: [String: OnboardingPreset] = Dictionary(loaded.presets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    /// getPreset: the preset with this id, or nil.
    ///
    /// The JS reads `PRESETS[id]`, which also finds what every object
    /// inherits (`getPreset('toString')` is a function); here an id that is
    /// no preset's is nil.
    public static func preset(_ id: String?) -> OnboardingPreset? {
        // The ids are lower-case ASCII, which no other spelling is
        // canonically equal to: the dictionary's lookup is the JS's.
        id.flatMap { all[$0] }
    }

    /// getPersona: the persona with this id, or nil. Never `essentials`.
    public static func persona(_ id: String?) -> Persona? {
        guard let id else { return nil }
        return personas.first { JSText.utf8Equal($0.id, id) }
    }

    // MARK: buildPresetFields

    /// buildPresetFields: a preset as the fields `createTracker` takes, its
    /// figures scaled. This is the builder first run used before
    /// `Drafts.presetFields` took over, and the web keeps it as the
    /// reference its benches hold the new one to. The two agree on every
    /// preset but for two defaults `presetFields` writes out: a yes-or-no's
    /// `scale: 0` and a manual step's `done: false`.
    ///
    /// Where the JS reads the clock (a connection's `connectedAt`, a
    /// project's `startDate`, a goal's deadline `dueInDays` from now) this
    /// takes `now`; where it makes a record key for a step, `newId`.
    ///
    /// A catalogue preset is well formed. For one that is not, each key is
    /// read as the JS reads it (`unit || …`, `Number(scale)`), with these
    /// differences, all where the JS would throw or cannot be followed:
    /// - `categories`, `fields`, `roundFields` or `milestones` that is no
    ///   list (the JS throws) reads as none, and a category that is not
    ///   text is left out;
    /// - a column or a total that is no object is written as `{}` (the JS
    ///   spreads a string's characters and a list's items by index);
    /// - a deadline that is no date (`dueInDays: 'soon'`; the JS throws) is
    ///   left out.
    public static func buildPresetFields(_ p: OnboardingPreset, now: Date, newId: () -> String) -> JSONObject {
        let raw = p.raw
        // `{ name: p.name }`: a preset with no name has no `name` key.
        var fields: JSONObject = [:]
        if let name = raw["name"] { fields["name"] = name }
        if let icon = truthy(raw["icon"]) { fields["icon"] = icon }
        if let color = truthy(raw["color"]) { fields["color"] = color }
        let stamp = ISOTime.string(now)

        switch p.substrate {
        case .number:
            let scale = clampScale(raw["scale"])
            let input = raw["inputMethod"]
            if let input { fields["inputMethod"] = input }
            if let unit = truthy(raw["unit"]) { fields["unit"] = unit }
            // A yes-or-no is 1 or 0 and has no scale; every other input
            // records one, 0 included.
            if input != .string("toggle") { fields["scale"] = .int(scale) }
            if input == .string("rating"), jsTruthy(raw["rating"]) {
                let rating = raw["rating"]?.objectValue ?? [:]
                var out: JSONObject = ["min": present(rating["min"]) ?? 1, "max": present(rating["max"]) ?? 5]
                if let labels = truthy(rating["labels"]) { out["labels"] = labels }
                fields["rating"] = .object(out)
            }
            if let presets = raw["presets"]?.arrayValue, !presets.isEmpty { fields["presets"] = .array(presets) }
            // connectedAt is "count from now", so the first sync brings in
            // no history as if it were logged today.
            if let draft = raw["connection"].flatMap(ConnectionConfig.init(json:)), let clean = Connections.cleanConnection(draft) {
                var connection = clean.raw
                connection["connectedAt"] = .string(stamp)
                fields["connection"] = .object(connection)
            }
            // A rating's target is a whole number on the rating's own scale.
            if let goal = presetGoal(raw["goal"], scale: input == .string("rating") ? 0 : scale, now: now) {
                fields["goal"] = .object(goal)
            }

        case .time:
            fields["inputMethod"] = "clock"
            // `(p.categories || []).map(c => (c || '').trim()).filter(Boolean)`
            let categories = (raw["categories"]?.arrayValue ?? []).compactMap { item -> JSONValue? in
                guard let text = item.stringValue else { return nil }
                let trimmed = JSText.trim(text)
                return trimmed.isEmpty ? nil : .string(trimmed)
            }
            fields["categories"] = .array(categories)
            if let goal = presetGoal(raw["goal"], scale: 0, now: now) { fields["goal"] = .object(goal) }

        case .list:
            fields["inputMethod"] = truthy(raw["inputMethod"]) ?? "composer"
            if let description = truthy(raw["description"]) { fields["description"] = description }
            if let vocabulary = raw["vocabulary"]?.arrayValue, !vocabulary.isEmpty { fields["vocabulary"] = .array(vocabulary) }
            if let goal = countGoal(raw["goal"], now: now) { fields["goal"] = .object(goal) }

        case .dataset:
            fields["inputMethod"] = "form"
            fields["fields"] = .array(rows(raw["fields"]))
            if let rollups = raw["rollups"]?.arrayValue, !rollups.isEmpty { fields["rollups"] = .array(rollups.map(copied)) }
            // The target is scaled by the bound column's own scale, which
            // the goal's descriptor carries.
            if let goal = presetGoal(raw["goal"], scale: clampScale(raw["goal"]?.objectValue?["scale"]), now: now) {
                fields["goal"] = .object(goal)
            }

        case .game:
            fields["inputMethod"] = "scorecard"
            fields["format"] = raw["format"] == .string("solo") ? "solo" : "versus"
            fields["roundFields"] = .array(rows(raw["roundFields"]))
            if let entryMode = truthy(raw["entryMode"]) { fields["entryMode"] = entryMode }
            if let rollups = raw["rollups"]?.arrayValue, !rollups.isEmpty { fields["rollups"] = .array(rollups.map(copied)) }
            if let scoring = raw["scoring"]?.objectValue, let key = truthy(scoring["key"]) {
                fields["scoring"] = [
                    "key": key,
                    "aggregation": truthy(scoring["aggregation"]) ?? "sum",
                    "direction": truthy(scoring["direction"]) ?? "high",
                ]
            }
            fields["resultMode"] = truthy(raw["resultMode"]) ?? "derived"
            if let goal = countGoal(raw["goal"], now: now) { fields["goal"] = .object(goal) }

        case .project:
            let titles = raw["milestones"]?.arrayValue ?? []
            fields["milestones"] = .array(titles.enumerated().map { index, title in
                ["id": .string(newId()), "title": title, "order": .int(index)]
            })
            fields["startDate"] = .string(stamp)
        }
        return fields
    }

    /// buildGoal (and trackerDraft.js#presetGoal, which is the same rule):
    /// a preset's goal descriptor, in real figures (`{ type, frequency,
    /// timesPerPeriod, rate, basis, key, aggregation, direction,
    /// targetValue, dueInDays }`), as the stored `goal`. nil for no goal,
    /// and for a type that is neither `streak` nor `reach`.
    ///
    /// A target is scaled into the record's units (`toStored`), or rounded
    /// to a whole number where the goal counts entries. A deadline is
    /// `dueInDays` days after `now`, as a full ISO datetime.
    static func presetGoal(_ descriptor: JSONValue?, scale: Int, now: Date) -> JSONObject? {
        guard let g = descriptor?.objectValue, jsTruthy(g["type"]) else { return nil }

        if g["type"] == .string("streak") {
            var cadence: JSONObject = ["frequency": truthy(g["frequency"]) ?? "daily"]
            if jsNumber(g["timesPerPeriod"]) > 1, let times = g["timesPerPeriod"] { cadence["timesPerPeriod"] = times }
            if let rate = present(g["rate"]) { cadence["rate"] = rate }
            return ["type": "streak", "cadence": .object(cadence)]
        }

        if g["type"] == .string("reach") {
            let basis = truthy(g["basis"]) ?? "value"
            var goal: JSONObject = [
                "type": "reach",
                "basis": basis,
                "aggregation": truthy(g["aggregation"]) ?? "sum",
                "direction": truthy(g["direction"]) ?? "increase",
            ]
            if let key = truthy(g["key"]) { goal["key"] = key }
            if let target = present(g["targetValue"]) {
                // `Math.round(target)` for a count, `toStored(target, scale)`
                // for the rest: the number JS holds, which for a target
                // that is no number is NaN (written as `null`).
                let real = jsNumber(target)
                let stored = basis == .string("count") ? jsRound(real) : jsRound(real * Scale.pow10[Scale.clamp(scale)])
                goal["targetValue"] = stored.json
            }
            if jsTruthy(g["dueInDays"]) {
                // `new Date(Date.now() + days * 86400000)`: cut to the whole
                // millisecond; past the range of a Date there is none.
                let ms = (JSTime.ms(now) + jsNumber(g["dueInDays"]) * JSTime.msPerDay).rounded(.towardZero)
                if ms.isFinite, abs(ms) <= JSTime.maxMs { goal["deadline"] = .string(ISOTime.string(JSTime.date(ms: ms))) }
            }
            return goal
        }

        return nil
    }

    // MARK: Private

    /// A list's or a game's goal: a streak, or a reach that counts entries.
    private static func countGoal(_ descriptor: JSONValue?, now: Date) -> JSONObject? {
        guard var goal = presetGoal(descriptor, scale: 0, now: now) else { return nil }
        if goal["type"] == .string("reach") { goal["basis"] = "count" }
        return goal
    }

    /// `Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))`: unlike
    /// `Scale.clamp`, this reads a number written as text (`"2"` is 2), and
    /// an infinity is held to 0...6 (`"Infinity"` is 6). trackerDraft.js's
    /// `clamp6(Math.trunc(Number(n) || 0))` is the same rule, so
    /// `Drafts.draftFromPreset` reads a preset's scale through this too.
    static func clampScale(_ value: JSONValue?) -> Int {
        let number = jsNumber(value)
        if number.isNaN { return 0 }
        return Int(max(0, min(6, number.rounded(.towardZero))))
    }

    /// `(list || []).map(f => ({ ...f }))`: a dataset's columns or a game's.
    private static func rows(_ value: JSONValue?) -> [JSONValue] {
        (value?.arrayValue ?? []).map(copied)
    }

    /// `{ ...row }`: the row itself when it is an object, else `{}`.
    private static func copied(_ row: JSONValue) -> JSONValue {
        .object(row.objectValue ?? [:])
    }

    /// JS `x || undefined`: the value when it is truthy.
    private static func truthy(_ value: JSONValue?) -> JSONValue? {
        jsTruthy(value) ? value : nil
    }

    /// JS `x ?? undefined`: the value unless it is missing or `null`.
    private static func present(_ value: JSONValue?) -> JSONValue? {
        guard let value, !value.isNull else { return nil }
        return value
    }

    // MARK: Loading

    /// The resource, read once. A bundle without it, or with a file that is
    /// not the generator's, gives an empty catalogue: in a release build
    /// first run offers nothing from it and nothing traps. A debug build
    /// stops there, so a target that was built without the file (the app,
    /// the widgets) says so the first time it is run, and not by five of
    /// first run's chips going missing. `OnboardingPresetsTests` holds the
    /// counts for the package itself.
    private static let loaded: (presets: [OnboardingPreset], personas: [Persona], essentials: Persona) = {
        let none = Persona(id: "essentials", label: "", emoji: "", blurb: "", presetIds: [])
        guard let url = TrackerKitResource.onboardingPresets.url, let data = try? Data(contentsOf: url),
              let root = (try? TrackerJSON.decode(data))?.objectValue
        else {
            assertionFailure("TrackerKit's bundle has no onboarding-presets.json it can read: run node ios/Tools/export-trackerkit-data.mjs and build again")
            return ([], [], none)
        }
        // A JSON object's keys have no order once read: `order` is the JS's.
        let byId = root["presets"]?.objectValue ?? [:]
        let presets = (root["order"]?.arrayValue ?? []).compactMap { id -> OnboardingPreset? in
            guard let id = id.stringValue, let raw = byId[id]?.objectValue else { return nil }
            return OnboardingPreset(raw: raw)
        }
        let personas = (root["personas"]?.arrayValue ?? []).compactMap(persona(from:))
        return (presets, personas, root["essentials"].flatMap(persona(from:)) ?? none)
    }()

    private static func persona(from value: JSONValue) -> Persona? {
        guard let object = value.objectValue, let id = object["id"]?.stringValue else { return nil }
        return Persona(id: id, label: object["label"]?.stringValue ?? "", emoji: object["emoji"]?.stringValue ?? "",
                       blurb: object["blurb"]?.stringValue ?? "", presetIds: (object["presetIds"]?.arrayValue ?? []).compactMap(\.stringValue))
    }
}
