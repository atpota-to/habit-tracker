// The Apple Health types a tracker can link to, and what each makes of a
// tracker (20 §4 "Type catalog", §9; 25 §2.3, §2.5, §11.2).
//
// This is the half of 20's catalog that needs no HealthKit (00 §6.3, C-8):
// the ids, which of them the app may save, and 20 §9's mapping table as
// data. The HealthKit types behind each id (`readTypes`, `shareTypes`), the
// statistics options and the units as HealthKit objects are the app
// target's (`Platform/Health/HealthMetric+HealthKit.swift`, 00 §4.3).
//
// The web has no such feature, so nothing here follows a JS file.

/// The stable id of an Apple Health data type, as a link's `metric` holds
/// it (20 §4). A record never holds Apple's own identifier, so the lexicon
/// and the web do not depend on HealthKit.
///
/// A link may name an id that is no case here: one a newer build added, or
/// a hand edit. It stays a string in the link (`HealthLink.metric`), and
/// `HealthPolicy` treats what it does not know as sensitive (25 §2.3).
public enum HealthMetric: String, LexEnum {
    case steps, walkingRunningDistance, activeEnergy, exerciseMinutes, standHours, flightsClimbed
    case bodyMass, bodyFat, restingHeartRate, hrvSDNN, hrvRMSSD, bloodPressure
    case water, caffeine, alcoholicDrinks, mindfulSession, sleep, workout, stateOfMind
    case menstrualFlow, menopausalState, toothbrushing

    /// Whether HealthKit has a type this app may save for the metric: 20
    /// §4's `shareTypes` is not empty. The ten that are not writable are
    /// measured by a device or worked out by Apple, and writing one would
    /// duplicate or make up data (App Review 5.1.3(ii)).
    ///
    /// This is the HealthKit half of the question only. Whether the app
    /// does save is `HealthPolicy.maySave`, which also wants an everyday
    /// metric (25 §2.3), and a mapping's own `directions`.
    ///
    /// Each case is named, with no `default`, so a metric added later has
    /// to be put on one side or the other here.
    public var isWritable: Bool {
        switch self {
        case .steps, .walkingRunningDistance, .activeEnergy, .exerciseMinutes, .standHours,
             .flightsClimbed, .restingHeartRate, .hrvSDNN, .hrvRMSSD, .sleep:
            false
        case .bodyMass, .bodyFat, .bloodPressure, .water, .caffeine, .alcoholicDrinks, .mindfulSession,
             .workout, .stateOfMind, .menstrualFlow, .menopausalState, .toothbrushing:
            true
        }
    }

    /// The rows of 20 §9's table that read or save this metric, in table
    /// order. Empty for `hrvRMSSD`, which v1 does not offer (25 §2.5).
    public var mappings: [HealthMapping] {
        HealthMapping.all.filter { $0.metric == self }
    }
}

public extension HealthLink {
    /// `metric` as a `HealthMetric`, or nil for an id this build does not
    /// know and for a link with none.
    var knownMetric: HealthMetric? {
        metric.flatMap(HealthMetric.init(rawValue:))
    }
}

/// How a region measures, for the unit a new tracker from Apple Health
/// starts in (25 §3.2). The app reads it from the locale's measurement
/// system: US, UK, and everything else.
public enum HealthUnitSystem: String, Sendable, Hashable, CaseIterable {
    case metric, uk, us
}

/// One unit a mapping's figures can be counted in (20 §9 "HKUnit → tracker
/// unit (scale)").
public struct HealthUnit: Sendable, Hashable {
    /// The tracker's `unit`, as a new tracker is given it. Where the web's
    /// presets have a spelling for the unit, this is it (`hrs`, `steps`).
    public let unit: String
    /// Other spellings of the same unit a tracker may have. Only where the
    /// specs themselves spell it two ways: 20 §9 writes `hours`.
    public let alsoWritten: [String]
    /// HealthKit's string for the unit the figures are read in, which is
    /// what a link's `unit` holds (20 §10: `mL`, `kg`, `count/min`). For a
    /// type with no quantity (a night's sleep, an hour stood), the unit the
    /// app works the figure out in.
    ///
    /// The app target builds its `HKUnit` from this catalogued string and
    /// never from a link's `unit` as a record holds it: `HKUnit(from:)`
    /// raises an Objective-C exception on a string it cannot parse, which
    /// Swift cannot catch, so one odd record would stop the app on every
    /// sync. A link's `unit` only finds the catalogued unit
    /// (`HealthMapping.unit(for:)`), and a link whose unit finds none is one
    /// the app cannot read.
    public let healthUnit: String
    /// The decimal places a new tracker starts with. A tracker that exists
    /// keeps its own.
    public let scale: Int
    /// What a figure in `healthUnit` is multiplied by to be one in `unit`:
    /// 100 for a percentage, which HealthKit holds as a fraction of 1
    /// (20 §5.2). 1 everywhere else.
    public let multiplier: Int
    /// Whether New tracker offers the unit (25 §3.2). One that is not
    /// offered still fits a tracker that already counts in it: cups of
    /// water (20 §9).
    public let offered: Bool
    /// The measurement systems the unit is the starting one for (25 §3.2).
    /// None for a unit that is not offered.
    public let startsIn: Set<HealthUnitSystem>

    init(_ unit: String, healthUnit: String, scale: Int, multiplier: Int = 1, alsoWritten: [String] = [],
         offered: Bool = true, startsIn: Set<HealthUnitSystem> = Set(HealthUnitSystem.allCases)) {
        self.unit = unit
        self.alsoWritten = alsoWritten
        self.healthUnit = healthUnit
        self.scale = scale
        self.multiplier = multiplier
        self.offered = offered
        self.startsIn = startsIn
    }

    /// Whether a tracker's `unit` as written is this unit: one of its
    /// spellings, whatever the case and the space around it (`ml`, ` Kg`).
    public func isWritten(_ written: String?) -> Bool {
        guard let written else { return false }
        let key = JSText.lowercased(JSText.trim(written))
        return ([unit] + alsoWritten).contains { JSText.lowercased($0) == key }
    }
}

/// A row of 20 §9's mapping table: one thing a tracker can be to Apple
/// Health, under the id of 25 §2.5's preset.
///
/// The rows are the ones 25 §2.5 offers in v1. 20 §9's other rows wait for
/// their words there, and some for a `HealthMetric` (time in daylight,
/// walking heart rate, calories eaten, the workout log, the emotions log,
/// bleeding after menopause, medications, symptoms, and `hrvRMSSD`).
public struct HealthMapping: Sendable, Hashable, Identifiable {
    /// The preset's id (25 §2.5), which is not always the metric's:
    /// `weight` reads `bodyMass`, and `mindfulSession` has three presets.
    public let id: String
    public let metric: HealthMetric
    public let substrate: Substrate
    /// The input method a new tracker for the row starts with.
    public let input: InputMethod
    /// Other input methods 20 §9 gives the row: brushed teeth is a toggle
    /// or a counter.
    public let otherInputs: [InputMethod]
    /// How a day's samples become the day's figure, for a tracker logged
    /// with `input`. nil where each sample is an entry of its own and no
    /// day is added up: a session, a workout, a blood pressure reading.
    ///
    /// A link's own `aggregation` may differ where 20 §9 allows it: a
    /// weight tracker with a goal on its average reads `mean`.
    public let aggregation: HealthAggregation?
    /// The units the figures can be counted in. Empty for a row with no
    /// unit: yes or no, a rating, a session, a choice.
    public let units: [HealthUnit]
    /// The directions a link of the row may have: `read` alone for a row
    /// 20 §9 marks R and for every sensitive metric's row (25 §11.2), else
    /// all three. A writable metric can have a row that only reads: minutes
    /// of mindfulness a day are worked out, never logged.
    public let directions: [HealthLinkDirection]
    /// A choice list's words, in 20 §9's order. These are what an entry's
    /// `choice` holds, and the app target maps each to HealthKit's value.
    public let vocabulary: [String]
    /// The keys of a form's number columns, each in the row's unit: a
    /// blood pressure reading's two.
    public let fields: [String]
    /// The steps of a rating a new tracker starts with: 20 §9's "e.g. 1–5".
    public let rating: ClosedRange<Int>?

    init(_ id: String, _ metric: HealthMetric, _ substrate: Substrate, _ input: InputMethod,
         _ aggregation: HealthAggregation?, units: [HealthUnit] = [], saves: Bool = false,
         otherInputs: [InputMethod] = [], vocabulary: [String] = [], fields: [String] = [], rating: ClosedRange<Int>? = nil) {
        self.id = id
        self.metric = metric
        self.substrate = substrate
        self.input = input
        self.otherInputs = otherInputs
        self.aggregation = aggregation
        self.units = units
        self.directions = saves ? [.read, .write, .both] : [.read]
        self.vocabulary = vocabulary
        self.fields = fields
        self.rating = rating
    }

    /// `input`, then `otherInputs`.
    public var inputs: [InputMethod] { [input] + otherInputs }

    /// Whether each sample is an entry of its own (`HealthSource.events`),
    /// where the other rows have one figure a day (`dailyValues`).
    ///
    /// Not 25's `HealthPreset.isEvent`, which is about its words and marks
    /// the two timed presets only: a blood pressure reading is an entry of
    /// its own too.
    public var isPerSample: Bool { aggregation == nil }

    /// Whether a link of the row may save what the person logs: the rows
    /// with a save line in 25 §2.5.
    public var canSave: Bool { directions.contains(.write) }

    /// The day's figure for a tracker logged with `input`. A yes-or-no
    /// tracker reads "any that day" where the row counts (20 §9, Brushed
    /// teeth: "count (or 1 if any)"); every other input reads the row's own.
    public func aggregation(for input: InputMethod?) -> HealthAggregation? {
        input == .toggle && aggregation == .count ? .any : aggregation
    }

    /// Whether a tracker of this substrate, logged this way, has the row's
    /// shape. Pass the tracker's effective input method
    /// (`TrackerValue.effectiveInputMethod`).
    ///
    /// A counter and a typed value hold the same thing to a link, the
    /// day's number, so a row for one takes the other: 20 §9 makes Steps a
    /// counter and first run's Steps is typed (25 §3.1).
    ///
    /// The shape only. Whether the tracker's unit is one of the row's
    /// (`unit(written:)`), a choice list has the row's words or a form its
    /// columns is the caller's to ask.
    public func fits(substrate: Substrate, input: InputMethod?) -> Bool {
        guard substrate == self.substrate, let input else { return false }
        if inputs.contains(input) { return true }
        return Self.dayNumberInputs.contains(input) && Self.dayNumberInputs.contains(self.input)
    }

    /// The same for a tracker record. False for a record that is no
    /// tracker.
    public func fits(_ tracker: TrackerRef) -> Bool {
        guard let substrate = tracker.substrate else { return false }
        return fits(substrate: substrate, input: tracker.tracker.effectiveInputMethod(substrate))
    }

    /// Which of the row's units a tracker counts in, going by its `unit`
    /// as written. nil when it is none of them (water in glasses, 25 §5.2),
    /// when the tracker has no unit, and for a row with no units.
    public func unit(written: String?) -> HealthUnit? {
        units.first { $0.isWritten(written) }
    }

    /// The row's unit whose HealthKit string (`HealthUnit.healthUnit`) is
    /// `healthUnit`, byte for byte, or nil: what a link's `unit` names.
    /// Not forgiving as `unit(written:)` is: a link's unit is written by
    /// this app, from this table, so anything else is not one of its units.
    public func unit(healthUnit: String?) -> HealthUnit? {
        guard let healthUnit else { return nil }
        return units.first { JSText.utf8Equal($0.healthUnit, healthUnit) }
    }

    /// The unit a new tracker starts in where the region measures by
    /// `system` (25 §3.2): lb, mi and fl oz in the US; kg, mi and mL in the
    /// UK; kg, km and mL elsewhere. The one unit of a row with no choice,
    /// and nil for a row with none.
    public func startingUnit(for system: HealthUnitSystem) -> HealthUnit? {
        units.first { $0.startsIn.contains(system) } ?? units.first
    }

    private static let dayNumberInputs: Set<InputMethod> = [.counter, .value]
}

public extension HealthMapping {
    /// 20 §9's rows for the presets of 25 §2.5, in that table's order (the
    /// picker's). Every sensitive metric's row is read only (25 §11.2).
    static let all: [HealthMapping] = [
        // Activity
        HealthMapping("steps", .steps, .number, .counter, .sum, units: [HealthUnit("steps", healthUnit: "count", scale: 0)]),
        HealthMapping("distance", .walkingRunningDistance, .number, .value, .sum, units: [
            HealthUnit("km", healthUnit: "km", scale: 2, startsIn: [.metric]),
            HealthUnit("mi", healthUnit: "mi", scale: 2, startsIn: [.uk, .us]),
        ]),
        HealthMapping("activeEnergy", .activeEnergy, .number, .value, .sum, units: [HealthUnit("kcal", healthUnit: "kcal", scale: 0)]),
        HealthMapping("exerciseMinutes", .exerciseMinutes, .number, .value, .sum, units: [HealthUnit("min", healthUnit: "min", scale: 0)]),
        // An hour counts when it holds a "stood" sample: a count, not a quantity.
        HealthMapping("standHours", .standHours, .number, .counter, .count,
                      units: [HealthUnit("hrs", healthUnit: "count", scale: 0, alsoWritten: ["hours"])]),
        HealthMapping("flights", .flightsClimbed, .number, .counter, .sum, units: [HealthUnit("flights", healthUnit: "count", scale: 0)]),
        // Body
        HealthMapping("weight", .bodyMass, .number, .value, .latest, units: [
            HealthUnit("kg", healthUnit: "kg", scale: 1, startsIn: [.metric, .uk]),
            HealthUnit("lb", healthUnit: "lb", scale: 1, startsIn: [.us]),
        ], saves: true),
        HealthMapping("bodyFat", .bodyFat, .number, .value, .latest,
                      units: [HealthUnit("%", healthUnit: "%", scale: 1, multiplier: 100)], saves: true),
        // Sleep and mindfulness
        // The time asleep in the night that ends on the day (`Intervals.nightWindow`), in hours.
        HealthMapping("sleep", .sleep, .number, .value, .sum, units: [HealthUnit("hrs", healthUnit: "hr", scale: 1, alsoWritten: ["hours"])]),
        HealthMapping("mindfulMinutes", .mindfulSession, .number, .value, .sum, units: [HealthUnit("min", healthUnit: "min", scale: 0)]),
        HealthMapping("meditated", .mindfulSession, .number, .toggle, .any),
        HealthMapping("mindfulSessions", .mindfulSession, .time, .clock, nil, saves: true),
        // Workouts
        HealthMapping("workouts", .workout, .time, .clock, nil, saves: true),
        HealthMapping("workedOut", .workout, .number, .toggle, .any),
        // Food and drink
        HealthMapping("water", .water, .number, .value, .sum, units: [
            HealthUnit("mL", healthUnit: "mL", scale: 0, startsIn: [.metric, .uk]),
            HealthUnit("fl oz", healthUnit: "fl_oz_us", scale: 1, startsIn: [.us]),
            HealthUnit("cups", healthUnit: "cup_us", scale: 1, offered: false, startsIn: []),
        ], saves: true),
        HealthMapping("caffeine", .caffeine, .number, .value, .sum, units: [HealthUnit("mg", healthUnit: "mg", scale: 0)], saves: true),
        // Self care
        HealthMapping("brushedTeeth", .toothbrushing, .number, .toggle, .count, saves: true, otherInputs: [.counter]),
        // Kept on this iPhone only
        HealthMapping("stateOfMind", .stateOfMind, .number, .rating, .latest, rating: 1...5),
        HealthMapping("menstrualFlow", .menstrualFlow, .list, .choice, .latest,
                      vocabulary: ["none", "light", "medium", "heavy", "unspecified"]),
        HealthMapping("menopause", .menopausalState, .list, .choice, .latest, vocabulary: ["perimenopause", "menopause", "none"]),
        HealthMapping("restingHeartRate", .restingHeartRate, .number, .value, .latest,
                      units: [HealthUnit("bpm", healthUnit: "count/min", scale: 0)]),
        HealthMapping("hrv", .hrvSDNN, .number, .value, .mean, units: [HealthUnit("ms", healthUnit: "ms", scale: 0)]),
        HealthMapping("bloodPressure", .bloodPressure, .dataset, .form, nil,
                      units: [HealthUnit("mmHg", healthUnit: "mmHg", scale: 0)], fields: ["systolic", "diastolic"]),
        HealthMapping("alcoholicDrinks", .alcoholicDrinks, .number, .counter, .sum, units: [HealthUnit("drinks", healthUnit: "count", scale: 0)]),
    ]

    /// The row of a preset id, or nil for an id that is none.
    static func row(_ preset: String) -> HealthMapping? {
        all.first { $0.id == preset }
    }

    /// The rows of a metric id as a link holds it, in table order. Empty
    /// for an id this build does not know.
    static func rows(metric: String) -> [HealthMapping] {
        all.filter { $0.metric.rawValue == metric }
    }

    /// The row a link is of. A link names its metric, not its preset, so
    /// where a metric has several rows the link's `aggregation` tells them
    /// apart: a mindful-session link that adds up is Mindful minutes, one
    /// that reads "any" is Meditated, and one with none is each session.
    ///
    /// A metric with one row is that row whatever the link's aggregation
    /// (weight may read `mean`, brushed teeth `any`). nil for a metric
    /// with no row, and for an aggregation none of its rows has.
    ///
    /// Where the rows have to be told apart, only a link with no
    /// `aggregation` key is a per-sample row's. A key that is there and
    /// holds nothing this build can read (a name a later build added, a
    /// number, a `null`) tells no row, so the link is none: read as "no
    /// aggregation" it would be the row that saves each session, and a
    /// daily figure would be saved as sessions (25 §9.4's `noSave`).
    static func row(for link: HealthLink) -> HealthMapping? {
        guard let metric = link.metric else { return nil }
        let rows = rows(metric: metric)
        guard rows.count > 1 else { return rows.first }
        if link.has("aggregation"), link.aggregation == nil { return nil }
        return rows.first { $0.aggregation == link.aggregation }
    }

    /// The catalogued unit a link's figures are read in: its row's unit
    /// whose HealthKit string is the link's `unit`. nil for a link whose
    /// row cannot be told, for one with no `unit`, and for a `unit` that is
    /// none of its row's. The app builds its `HKUnit` from what this
    /// returns, never from the record's string (`HealthUnit.healthUnit`).
    static func unit(for link: HealthLink) -> HealthUnit? {
        row(for: link)?.unit(healthUnit: link.unit)
    }
}
