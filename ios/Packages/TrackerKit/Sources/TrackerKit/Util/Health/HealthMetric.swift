// The Apple Health types a tracker can use, as this app names them
// (docs/ios/port/20-healthkit.md §4, §9; 25-health-opt-in.md §2.5, §11.2).
// Nothing here imports HealthKit: the app maps each id to Apple's types in
// `HealthMetric+HealthKit.swift`.
//
// `HealthMetric` is the id a link stores. `HealthMapping` is 20 §9's table as
// data: for each of 25 §2.5's presets, the tracker it makes (substrate, input,
// unit and scale) and how a local day's figure is worked out. The words are
// `HealthWords`, the tiers `HealthPolicy`, the picker's order `HealthPresets`.

import Foundation

/// Stable ids for a tracker's Health link. A link stores these, never Apple's
/// raw identifiers, so the record and the web app don't depend on HealthKit.
/// `HealthLink.metric` stays a string: an id this build doesn't know
/// round-trips untouched and links nothing on this device.
public enum HealthMetric: String, CaseIterable, Codable, Sendable {
    case steps, walkingRunningDistance, activeEnergy, exerciseMinutes, standHours, flightsClimbed
    case bodyMass, bodyFat, restingHeartRate, hrvSDNN, hrvRMSSD, bloodPressure
    case water, caffeine, alcoholicDrinks, mindfulSession, sleep, workout, stateOfMind
    case menstrualFlow, menopausalState, toothbrushing

    /// May this app write the type at all? False for what a device measures or
    /// Apple works out: writing one would duplicate it or make it up (App
    /// Review 5.1.3(ii)). Whether the app does is `HealthPolicy.maySave`.
    public var isWritable: Bool {
        switch self {
        case .steps, .walkingRunningDistance, .activeEnergy, .exerciseMinutes, .standHours, .flightsClimbed,
             .restingHeartRate, .hrvSDNN, .hrvRMSSD, .sleep:
            false
        case .bodyMass, .bodyFat, .bloodPressure, .water, .caffeine, .alcoholicDrinks, .mindfulSession, .workout,
             .stateOfMind, .menstrualFlow, .menopausalState, .toothbrushing:
            true
        }
    }

    /// The ways a link may go with this type: every type reads; one the app
    /// may write also saves, alone or with reading.
    public var directions: [HealthLinkDirection] {
        isWritable ? [.read, .write, .both] : [.read]
    }

    /// How a local day's samples become its one figure when a tracker asks for
    /// nothing else; nil for a type that keeps a row per sample (a blood
    /// pressure reading, a workout).
    public var defaultAggregation: HealthAggregation? {
        switch self {
        case .steps, .walkingRunningDistance, .activeEnergy, .exerciseMinutes, .flightsClimbed, .water, .caffeine,
             .alcoholicDrinks, .mindfulSession, .sleep:
            .sum
        case .standHours, .toothbrushing:
            .count
        case .bodyMass, .bodyFat, .restingHeartRate, .stateOfMind, .menstrualFlow, .menopausalState:
            .latest
        case .hrvSDNN, .hrvRMSSD:
            .mean
        case .bloodPressure, .workout:
            nil
        }
    }
}

/// One row of 20 §9's table: the tracker a preset makes and how it fills in.
/// New tracker seeds from it, first run's step names three of its rows, and
/// `HealthPresets.candidates(for:)` asks each row whether a tracker `fits`.
public struct HealthMapping: Sendable, Hashable, Identifiable {
    /// The preset's id (25 §2.5). A `workout-<sport>` one is also the id of the
    /// web's template (`OnboardingPresets`), which seeds its name, columns and
    /// metrics.
    public let id: String
    public let metric: HealthMetric
    public let substrate: Substrate
    /// The inputs the figures can go into; the first is what New tracker makes.
    public let inputs: [InputMethod]
    /// A day's figure; nil where each sample is its own entry or row.
    public let aggregation: HealthAggregation?
    /// The most a link of this preset may do: `read` for a type the app never
    /// saves, a sensitive one (25 §2.3) and a workout tracker (a row logged by
    /// hand has no start time to save, 20 §4); else `both`.
    public let direction: HealthLinkDirection
    /// The dimension whose base unit the tracker stores (20 §5.2). Each viewer
    /// reads their own units, so no unit is picked when linking.
    public let dimension: MeasureDimension?
    /// A free-text unit; nil on a measured preset and where the figure has none.
    public let unit: String?
    /// What stored figures are scaled by: the dimension's own on a measured preset.
    public let scale: Int
    /// A workout tracker's sport.
    public let sport: SportID?
    /// A choice tracker's words.
    public let vocabulary: [String]
    /// A form's columns, each a `#field`.
    public let fields: [JSONObject]
    /// A rating tracker's range.
    public let rating: ClosedRange<Int>?

    init(_ id: String, _ metric: HealthMetric, _ substrate: Substrate, _ inputs: [InputMethod],
         _ aggregation: HealthAggregation?, _ direction: HealthLinkDirection, dimension: MeasureDimension? = nil,
         unit: String? = nil, scale: Int = 0, sport: SportID? = nil, vocabulary: [String] = [],
         fields: [JSONObject] = [], rating: ClosedRange<Int>? = nil) {
        self.id = id
        self.metric = metric
        self.substrate = substrate
        self.inputs = inputs
        self.aggregation = aggregation
        self.direction = direction
        self.dimension = dimension
        self.unit = unit
        self.scale = dimension?.scale ?? scale
        self.sport = sport
        self.vocabulary = vocabulary
        self.fields = fields
        self.rating = rating
    }

    /// The input New tracker makes.
    public var input: InputMethod { inputs[0] }

    /// A yes-or-no tracker asks only whether there was one that day.
    public func aggregation(for input: InputMethod?) -> HealthAggregation? {
        input == .toggle ? .any : aggregation
    }

    // MARK: The table

    /// 25 §2.5's presets, in its order.
    public static let all: [HealthMapping] = [
        HealthMapping("steps", .steps, .number, [.counter, .value], .sum, .read, unit: "steps"),
        HealthMapping("distance", .walkingRunningDistance, .number, [.value], .sum, .read, dimension: .distance),
        HealthMapping("activeEnergy", .activeEnergy, .number, [.value, .counter], .sum, .read, unit: "kcal"),
        HealthMapping("exerciseMinutes", .exerciseMinutes, .number, [.value, .counter], .sum, .read, unit: "min"),
        HealthMapping("standHours", .standHours, .number, [.counter, .value], .count, .read, unit: "hours"),
        HealthMapping("flights", .flightsClimbed, .number, [.counter, .value], .sum, .read, unit: "flights"),
        HealthMapping("weight", .bodyMass, .number, [.value], .latest, .both, dimension: .mass),
        HealthMapping("bodyFat", .bodyFat, .number, [.value], .latest, .both, unit: "%", scale: 1),
        HealthMapping("sleep", .sleep, .number, [.value], .sum, .read, unit: "hours", scale: 1),
        HealthMapping("mindfulMinutes", .mindfulSession, .number, [.value, .counter], .sum, .read, unit: "min"),
        HealthMapping("meditated", .mindfulSession, .number, [.toggle], .any, .read),
        HealthMapping("mindfulSessions", .mindfulSession, .time, [.clock], nil, .both),
        HealthMapping("workouts", .workout, .time, [.clock], nil, .both),
        HealthMapping("workedOut", .workout, .number, [.toggle], .any, .read),
    ] + Workout.sports.compactMap { sport in
        sport.id.map { HealthMapping("workout-\($0.rawValue)", .workout, .dataset, [.form], nil, .read, sport: $0) }
    } + [
        HealthMapping("water", .water, .number, [.value], .sum, .both, dimension: .volume),
        // Never a mass: grams at one place would store 95 mg as 0.1 g (20 §5.2).
        HealthMapping("caffeine", .caffeine, .number, [.value, .counter], .sum, .both, unit: "mg"),
        HealthMapping("brushedTeeth", .toothbrushing, .number, [.toggle, .counter], .count, .both),
        HealthMapping("stateOfMind", .stateOfMind, .number, [.rating], .latest, .read, rating: 1...5),
        HealthMapping("menstrualFlow", .menstrualFlow, .list, [.choice], .latest, .read,
                      vocabulary: ["none", "light", "medium", "heavy", "unspecified"]),
        HealthMapping("menopause", .menopausalState, .list, [.choice], .latest, .read,
                      vocabulary: ["perimenopause", "menopause", "none"]),
        HealthMapping("restingHeartRate", .restingHeartRate, .number, [.value], .latest, .read, unit: "bpm"),
        HealthMapping("hrv", .hrvSDNN, .number, [.value], .mean, .read, unit: "ms"),
        HealthMapping("bloodPressure", .bloodPressure, .dataset, [.form], nil, .read, fields: [
            ["key": "systolic", "label": "Systolic", "type": "number", "unit": "mmHg", "scale": 0],
            ["key": "diastolic", "label": "Diastolic", "type": "number", "unit": "mmHg", "scale": 0],
        ]),
        HealthMapping("alcoholicDrinks", .alcoholicDrinks, .number, [.counter, .value], .sum, .read, unit: "drinks"),
    ]

    private static let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// The row with this preset id, or nil.
    public static func mapping(_ id: String) -> HealthMapping? {
        byId[id]
    }

    // MARK: Does a tracker take these figures?

    /// Can this tracker, as it is, be filled in by this row's figures? Its
    /// substrate and input take them, and it counts in a unit Apple Health's
    /// figure converts to: the row's dimension (measured, or a free-text unit
    /// of it kept from before units), or one of the free-text unit's words. A
    /// tracker with no unit takes a bare count. A choice tracker needs every
    /// word of the row, a form its number columns, and a workout tracker only
    /// its own sport's row. A connection isn't this rule's business:
    /// `HealthPresets.candidates(for:)` reads it first.
    public func fits(_ t: TrackerRef) -> Bool {
        guard t.substrate == substrate else { return false }
        if Workout.isWorkout(t) || sport != nil {
            return sport != nil && sport?.rawValue == Workout.storedSportOf(t)
        }
        let value = t.tracker
        switch substrate {
        case .number:
            // No input stored reads as an amount, as `MeasureRecord` has it.
            guard let input = value.raw["inputMethod"].flatMap({ $0 == .null ? nil : $0 }).map({
                $0.stringValue.flatMap(InputMethod.init(rawValue:))
            }) ?? .value, inputs.contains(input) else { return false }
            return input == .toggle || input == .rating || unitFits(value)
        case .time:
            return true
        case .list:
            guard value.inputMethod == .choice else { return false }
            let words = Set((value.vocabulary ?? []).map { JSText.trim($0).lowercased() })
            return vocabulary.allSatisfy(words.contains)
        case .dataset:
            let numbers = Set((value.fields ?? []).filter { $0.type == .number }.map(\.key))
            return !fields.isEmpty && fields.allSatisfy { numbers.contains($0["key"]?.stringValue ?? "") }
        case .game, .project:
            return false
        }
    }

    private func unitFits(_ value: TrackerValue) -> Bool {
        let text = JSText.trim(value.unit ?? "").lowercased()
        let measured = MeasureDimension.named(value.dimensionRaw)
        if let dimension { return (measured ?? Units.recogniseUnit(text)?.dimension) == dimension }
        guard measured == nil else { return false }
        if text.isEmpty { return Self.bareCounts.contains(metric) }
        return Self.unitWords[unit ?? "times"]?.contains(text) == true
    }

    /// The types whose figure is a plain count, which a tracker with no unit
    /// can hold without saying a wrong one.
    private static let bareCounts: Set<HealthMetric> = [.steps, .flightsClimbed, .alcoholicDrinks, .toothbrushing]

    /// The words a free-text unit may be typed as.
    private static let unitWords: [String: Set<String>] = [
        "steps": ["step", "steps"],
        "kcal": ["kcal", "kcals", "cal", "cals", "calorie", "calories"],
        "min": ["min", "mins", "minute", "minutes"],
        "hours": ["h", "hr", "hrs", "hour", "hours"],
        "flights": ["flight", "flights", "floor", "floors"],
        "%": ["%", "percent"],
        "mg": ["mg", "milligram", "milligrams"],
        "times": ["time", "times"],
        "bpm": ["bpm"],
        "ms": ["ms"],
        "drinks": ["drink", "drinks"],
    ]
}
