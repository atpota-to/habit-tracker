// Which Apple Health types leave the device, and what the app offers to
// read (25 §2.3, §2.5, §9.4; 00 C-83).
//
// The policy is an allow-list. A metric on it is everyday: its figures may
// be copied into the account once the person agrees, what the person logs
// may be saved to Apple Health where HealthKit has a type for it, and its
// link is kept in the tracker record. Every other metric, one a later build
// adds included, is sensitive: read only, its figures only on this device,
// never saved, its link kept on the device. So a metric nobody ruled on
// fails safe.
//
// The web has no such feature, so nothing here follows a JS file. Nothing
// here knows HealthKit (00 §6.3).

/// 25 §2.3's two tiers.
public enum HealthTier: String, Sendable, Hashable, Codable {
    case everyday, sensitive
}

/// The switches the gate reads beside a link and a receipt.
///
/// `HealthFlags.shipping`, the pair the app runs with
/// (`FeatureFlags.healthCopying` and `HealthWords.consentVersion`), is
/// declared beside the words in `HealthWords.swift`. Every test passes its
/// own.
public struct HealthFlags: Sendable, Hashable {
    /// Whether figures may be copied into the account at all: the App
    /// Review fallback (25 §10.2). Off, the gate holds every publish and
    /// nothing offers copying.
    public var copying: Bool
    /// The words version a copy consent has to have been given under. A
    /// receipt older than this holds copying until the person agrees to
    /// the sentence as it now reads (25 §2.4).
    public var minimumWordsVersion: Int

    public init(copying: Bool, minimumWordsVersion: Int) {
        self.copying = copying
        self.minimumWordsVersion = minimumWordsVersion
    }
}

/// The headings of the picker (25 §2.5), in its order. `keptHere` is the
/// sensitive tier's: `Kept on this iPhone only`.
public enum HealthPresetGroup: String, Sendable, Hashable, CaseIterable {
    case activity, body, sleepAndMindfulness, workouts, foodAndDrink, selfCare, keptHere
}

/// One thing a tracker can be to Apple Health, as the person picks it
/// (25 §2.5). Its words are `HealthWords`', and its shape (substrate, input,
/// units) is the row of `HealthMapping` with the same id.
///
/// The presets are the ones of `HealthPresets.all` and no others: a preset
/// has words and a mapping row only there.
public struct HealthPreset: Sendable, Hashable, Identifiable {
    /// The preset's id, which is not always its metric's: `weight` reads
    /// `bodyMass`, and `mindfulSession` has three presets.
    public let id: String
    /// The `HealthMetric` id a link of the preset holds.
    public let metric: String
    public let group: HealthPresetGroup
    /// Whether each sample is a timed session of its own (workouts, mindful
    /// sessions), so the sentences read `each workout` where the others
    /// read `each day's steps` (25 §2.2).
    public let isEvent: Bool

    init(_ id: String, _ metric: HealthMetric, _ group: HealthPresetGroup, isEvent: Bool = false) {
        self.id = id
        self.metric = metric.rawValue
        self.group = group
        self.isEvent = isEvent
    }
}

/// The tier of a metric, and what follows from it (25 §2.3, C-83).
///
/// A metric is the id a link holds, as a string: a link may name one this
/// build does not know, and that one is sensitive.
public enum HealthPolicy {
    /// The everyday metrics: 25 §2.3's first row, exactly. Adding one here
    /// is an owner decision (I-42), because it lets that type's figures be
    /// copied into a public record.
    public static let everydayMetrics: Set<String> = [
        "steps", "walkingRunningDistance", "activeEnergy", "exerciseMinutes", "standHours", "flightsClimbed",
        "bodyMass", "bodyFat", "sleep", "mindfulSession", "workout", "water", "caffeine", "toothbrushing",
    ]

    /// `everyday` for a metric on the allow-list, `sensitive` for every
    /// other string, the empty one included.
    ///
    /// The id is compared by its bytes. Swift's `==` also calls two
    /// spellings equal when Unicode says they are the same text, and an id
    /// that only reads like an everyday one is not on the list.
    public static func tier(of metric: String) -> HealthTier {
        everydayMetrics.contains { JSText.utf8Equal($0, metric) } ? .everyday : .sensitive
    }

    /// Whether the metric's figures may be copied into the account: an
    /// everyday metric, while copying ships at all. The gate asks for more
    /// before it publishes one (`HealthGate.publish`).
    public static func mayCopy(_ metric: String, flags: HealthFlags) -> Bool {
        tier(of: metric) == .everyday && flags.copying
    }

    /// Whether what the person logs may be saved to Apple Health: an
    /// everyday metric that HealthKit has a type to save for
    /// (`HealthMetric.isWritable`). Never a sensitive one in v1: what is
    /// logged here is a record in the account first, so saving a mood from
    /// the app would publish it on the way (25 §2.3).
    public static func maySave(_ metric: String) -> Bool {
        tier(of: metric) == .everyday && HealthMetric(rawValue: metric)?.isWritable == true
    }

    /// Whether the link is kept in the tracker record (the `health` key,
    /// C-8). A sensitive metric's link stays in the device file, so no
    /// record says the tracker reads it (25 §9.3).
    public static func linkLivesInRecord(_ metric: String) -> Bool {
        tier(of: metric) == .everyday
    }
}

/// The presets the app offers in v1 (25 §2.5).
public enum HealthPresets {
    /// 25 §2.5's table, in the picker's order. `HealthMapping.all` has a
    /// row for each, in the same order.
    public static let all: [HealthPreset] = [
        HealthPreset("steps", .steps, .activity),
        HealthPreset("distance", .walkingRunningDistance, .activity),
        HealthPreset("activeEnergy", .activeEnergy, .activity),
        HealthPreset("exerciseMinutes", .exerciseMinutes, .activity),
        HealthPreset("standHours", .standHours, .activity),
        HealthPreset("flights", .flightsClimbed, .activity),
        HealthPreset("weight", .bodyMass, .body),
        HealthPreset("bodyFat", .bodyFat, .body),
        HealthPreset("sleep", .sleep, .sleepAndMindfulness),
        HealthPreset("mindfulMinutes", .mindfulSession, .sleepAndMindfulness),
        HealthPreset("meditated", .mindfulSession, .sleepAndMindfulness),
        HealthPreset("mindfulSessions", .mindfulSession, .sleepAndMindfulness, isEvent: true),
        HealthPreset("workouts", .workout, .workouts, isEvent: true),
        HealthPreset("workedOut", .workout, .workouts),
        HealthPreset("water", .water, .foodAndDrink),
        HealthPreset("caffeine", .caffeine, .foodAndDrink),
        HealthPreset("brushedTeeth", .toothbrushing, .selfCare),
        HealthPreset("stateOfMind", .stateOfMind, .keptHere),
        HealthPreset("menstrualFlow", .menstrualFlow, .keptHere),
        HealthPreset("menopause", .menopausalState, .keptHere),
        HealthPreset("restingHeartRate", .restingHeartRate, .keptHere),
        HealthPreset("hrv", .hrvSDNN, .keptHere),
        HealthPreset("bloodPressure", .bloodPressure, .keptHere),
        HealthPreset("alcoholicDrinks", .alcoholicDrinks, .keptHere),
    ]

    /// The preset with this id, or nil for an id that is none.
    public static func preset(_ id: String) -> HealthPreset? {
        all.first { JSText.utf8Equal($0.id, id) }
    }

    /// The preset first run offers for one of its ideas (25 §3.1), by the
    /// idea's key in `firstRunIdeas.js`: Steps, Sleep, Meditation (which
    /// reads "any mindful minutes that day") and Weight. nil for every
    /// other idea: Water counts glasses there and Coffee cups, Running is
    /// not walking, Workouts is a strength form and Mood a check-in rating
    /// (25's author's pass).
    public static func firstRun(ideaKey: String) -> HealthPreset? {
        guard let id = firstRunPresets.first(where: { JSText.utf8Equal($0.idea, ideaKey) })?.preset else { return nil }
        return preset(id)
    }

    /// The presets a tracker can link to as it stands, in the picker's
    /// order (25 §4.2 "What it uses", §5.1). Empty for a tracker nothing in
    /// Apple Health fits: a project, a game, a journal.
    ///
    /// A preset is a candidate when all of these hold for its row of
    /// `HealthMapping`:
    /// - the tracker has the row's substrate and is logged the row's way
    ///   (`HealthMapping.fits`);
    /// - the tracker counts in one of the row's units. A row with no unit
    ///   (yes or no, a rating, a session) takes a tracker with none: Water
    ///   in glasses is no candidate for brushed teeth, though both are
    ///   counters. A unit New tracker does not offer (cups of water) is
    ///   taken only at a scale that holds its figures: not by a
    ///   whole-number tracker (20 §9);
    /// - a choice list has every one of the row's words, and a form has
    ///   each of the row's columns as a number;
    /// - the tracker does not already fill in from another collection: a
    ///   Health link and a connection exclude each other (20 §10).
    ///
    /// This goes by the record's shape and nothing else. It does not read
    /// the tracker's name, so a tracker counted in cups to one decimal place
    /// is a candidate for water, whatever it is called. The link sheet
    /// names what it would read before anything is turned on.
    public static func candidates(for tracker: TrackerRef) -> [HealthPreset] {
        guard !Connections.hasConnection(tracker) else { return [] }
        let value = tracker.tracker
        return all.filter { preset in
            guard let row = HealthMapping.row(preset.id), row.fits(tracker) else { return false }
            return hasUnit(of: row, value) && hasWords(of: row, value) && hasColumns(of: row, value)
        }
    }

    /// First run's ideas that have a preset, by the idea's key.
    private static let firstRunPresets: [(idea: String, preset: String)] = [
        ("steps", "steps"), ("sleep", "sleep"), ("meditation", "meditated"), ("weight", "weight"),
    ]

    private static func hasUnit(of row: HealthMapping, _ tracker: TrackerValue) -> Bool {
        // A form's unit is each column's (`hasColumns`).
        guard row.fields.isEmpty else { return true }
        if row.units.isEmpty { return isBlank(tracker.unit) }
        guard let unit = row.unit(written: tracker.unit) else { return false }
        // A unit New tracker does not offer is taken only where the tracker
        // can hold its figures: 20 §9 rules out a whole-number counter in
        // cups, which would store 250 mL of water as 1 and 100 mL as 0.
        return unit.offered || tracker.effectiveScale >= unit.scale
    }

    private static func hasWords(of row: HealthMapping, _ tracker: TrackerValue) -> Bool {
        let words = tracker.vocabulary ?? []
        return row.vocabulary.allSatisfy { word in words.contains { JSText.utf8Equal($0, word) } }
    }

    /// Whether the tracker has each of the row's columns, as a number in
    /// the row's unit or in none. A column with no `type` is a number
    /// (JS `f.type || 'number'`); one of a type this app does not know is
    /// not.
    private static func hasColumns(of row: HealthMapping, _ tracker: TrackerValue) -> Bool {
        let columns = tracker.fields ?? []
        return row.fields.allSatisfy { key in
            columns.contains { column in
                guard let name = column.key, JSText.utf8Equal(name, key) else { return false }
                guard column.type == .number || !jsTruthy(column.raw["type"]) else { return false }
                return isBlank(column.unit) || row.units.contains { $0.isWritten(column.unit) }
            }
        }
    }

    private static func isBlank(_ text: String?) -> Bool {
        JSText.trim(text ?? "").isEmpty
    }
}
