// New tracker's From Apple Health (docs/ios/port/25-health-opt-in.md §2.5,
// §3.2): one kind whose second step asks what it reads, and that seeds the rest
// of the draft: `HealthMapping`'s substrate, input and unit, and a workout's
// columns and metrics from the web's own template. The draft is then an
// ordinary one, so the goal, the areas and Create work as they do for any
// other. The link is made with the tracker, never written by `buildFields`.

import Foundation

/// What From Apple Health has settled.
public struct DraftHealth: Sendable, Hashable {
    /// A `HealthPresets` id; nil until What it reads is answered.
    public var preset: String?
    /// Save what is logged here to Apple Health.
    public var save = false
    /// Where its figures go: on this device until told otherwise.
    public var destination = HealthWhere.device
    /// What the preset filled in, which another one may replace. What was
    /// typed over it stays.
    var seededName = "", seededColor = ""

    public init(preset: String? = nil, save: Bool = false, destination: HealthWhere = .device) {
        self.preset = preset
        self.save = save
        self.destination = destination
    }

    /// What the link sheet is to settle; nil without a preset.
    public var choice: HealthChoice? {
        preset.map { HealthChoice(preset: $0, read: true, save: save, destination: destination, copyPast: false) }
    }
}

extension TrackerForm {
    /// The card under From another app, where there is Apple Health.
    public static let healthKind = KindDef(id: .health, title: HealthWords.kindCard.title, sub: HealthWords.kindCard.description, icon: "health")

    /// The card New tracker has pressed: `kindOf`, but for a draft From Apple
    /// Health, which is also one of the others.
    public static func pickedKind(_ d: TrackerDraft) -> KindID? { d.health == nil ? kindOf(d) : .health }

    public static func healthPreset(_ d: TrackerDraft) -> HealthPreset? { (d.health?.preset).flatMap(HealthPresets.preset) }

    /// One of What it reads.
    public struct HealthCard: Sendable, Hashable, Identifiable {
        public let id: String
        public let title: String
        /// What it is, or why it can't be picked.
        public let description: String
        /// The emoji the card wears: a workout's sport's, which its tracker
        /// starts with, else the one a tracker of its name stands in as.
        public let emoji: String
        public let isTaken: Bool
    }

    /// The cards under one heading.
    ///
    /// - Parameter reader: the workout tracker that already reads a sport on
    ///   this device (`TrackerStore.healthReaderName`): only one can.
    public static func healthCards(_ group: HealthPresetGroup, reader: (SportID) -> String?) -> [HealthCard] {
        HealthPresets.all.filter { $0.group == group }.map { preset in
            let taken = preset.sport.flatMap(SportID.init(rawValue:)).flatMap(reader)
            return HealthCard(id: preset.id, title: HealthWords.title(preset),
                              description: taken.map(HealthWords.sportTaken) ?? HealthWords.description(preset),
                              emoji: healthEmoji[preset.id] ?? TrackerGlyph.emoji(.amount), isTaken: taken != nil)
        }
    }

    private static let healthEmoji = Dictionary(uniqueKeysWithValues: HealthPresets.all.map { preset in
        var draft = pickHealth(startHealth(.empty), preset.id, viewer: UnitsViewer(system: .metric, did: nil))
        draft.name = HealthWords.title(preset)
        return (preset.id, TrackerGlyph.emoji(for: TrackerGlyph.draftAsTracker(draft)))
    })

    /// From Apple Health was pressed: nothing is known but what was typed.
    static func startHealth(_ d: TrackerDraft) -> TrackerDraft {
        var out = kept(d)
        out.health = DraftHealth()
        return out
    }

    /// What it reads was answered. A sensitive type names nothing by itself: a
    /// name is public (§3.2).
    public static func pickHealth(_ d: TrackerDraft, _ id: String, viewer: UnitsViewer) -> TrackerDraft {
        guard var health = d.health, health.preset != id, let preset = HealthPresets.preset(id), let mapping = preset.mapping else { return d }
        var out: TrackerDraft
        if let sport = mapping.sport {
            // The template's own colour comes with its columns.
            out = pickSport(pickKind(.empty, .workout, viewer: viewer), sport.rawValue, system: viewer.system)
        } else {
            out = Drafts.preset(for: mapping.substrate, mapping.input).map { Drafts.applyPreset(.empty, $0) } ?? .empty
            configure(&out, mapping, system: viewer.system)
        }
        let name = preset.isSensitive ? "" : HealthWords.title(preset), color = mapping.sport == nil ? Self.color(of: id) : out.color
        let typed = JSText.trim(d.name), isOurs = typed.isEmpty || JSText.utf8Equal(typed, health.seededName)
        out.name = isOurs ? name : d.name
        out.color = d.color.isEmpty || d.color == health.seededColor ? color : d.color
        // A workout's type brings its sport's emoji, as the workout template
        // does (D-37); every other type asks for one, as any new tracker
        // does. One the person picked stays.
        (out.description, out.prompt, out.icon) = (d.description, d.prompt, seededIcon(d, out.icon))
        (out.visibility, out.engagement, out.space) = (d.visibility, d.engagement, d.space)
        health.preset = id
        if !preset.canSave { health.save = false }
        if preset.isSensitive { health.destination = .device }
        (health.seededName, health.seededColor) = (name, color)
        out.health = health
        return out
    }

    /// What a kind's settings leave of a draft: what was typed.
    static func kept(_ d: TrackerDraft) -> TrackerDraft {
        var out = TrackerDraft()
        (out.name, out.description, out.prompt, out.icon, out.color) = (d.name, d.description, d.prompt, d.icon, d.color)
        (out.visibility, out.engagement, out.space) = (d.visibility, d.engagement, d.space)
        return out
    }

    private static func configure(_ out: inout TrackerDraft, _ m: HealthMapping, system: UnitSystem) {
        out.inputMethod = m.input
        switch m.substrate {
        case .number:
            out.config.unit = m.unit
            out.config.scale = m.scale
            if let range = m.rating { out.config.rating = RatingDraft(min: Double(range.lowerBound), max: Double(range.upperBound), labels: []) }
            if let dimension = m.dimension { out = setMeasure(out, dimension.rawValue, system: system) }
        case .list:
            out.config.vocabulary = m.vocabulary
        case .dataset:
            out.config.fields = DatasetSchema.fieldsToRows(m.fields.map(FieldDef.init(raw:)), makeId: { generateRkey() }, system: system)
        case .time, .game, .project:
            break
        }
    }

    /// The web has a colour for the same thing twice, in first run's ideas and
    /// in its presets: the idea's where there is one, since first run makes
    /// its trackers of those. None for a type it has nothing for.
    private static func color(of preset: String) -> String {
        switch preset {
        case "steps", "distance": "brick"
        case "sleep", "water": "slate"
        case "mindfulMinutes", "meditated", "mindfulSessions": "moss"
        case "workouts", "workedOut", "caffeine": "kraft"
        case "stateOfMind", "restingHeartRate": "plum"
        default: ""
        }
    }

    /// What stops a draft From Apple Health before anything else does.
    static func healthBlocker(_ d: TrackerDraft) -> String { d.health != nil && d.health?.preset == nil ? HealthWords.presetBlocker : "" }

    /// What a link settles, on a draft of one: its sport on a workout, else how
    /// it is logged and its measure.
    public static func healthLocks(_ d: TrackerDraft) -> HealthFormLocks {
        guard let preset = healthPreset(d) else { return HealthFormLocks() }
        return preset.sport == nil ? HealthFormLocks(howLogged: true, unit: true, dimension: true) : HealthFormLocks(sport: true)
    }

    /// Its tile and row before it is made: nothing is read until then.
    public static func healthPreviewTile(_ d: TrackerDraft) -> AutoPreviewTile? {
        guard healthPreset(d) != nil else { return nil }
        let words = HealthWords.previewLine
        return AutoPreviewTile(value: "–", unit: "", note: words, values: [], subtitle: words, summary: words)
    }
}
