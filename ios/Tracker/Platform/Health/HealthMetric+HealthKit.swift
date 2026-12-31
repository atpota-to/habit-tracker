// The app's names for Apple Health's types, as HealthKit's own
// (docs/ios/port/20-healthkit.md §4, §5.2, §7.6; 25-health-opt-in.md §9.7).
//
// A BLOOD PRESSURE READING IS TWO TYPES here, never the correlation: HealthKit
// takes no correlation type when permission is asked for, nor wakes for one.

import HealthKit
import TrackerKit

nonisolated enum HealthSyncError: Error, Hashable, Sendable {
    /// There is no Apple Health on this device.
    case unavailable
    /// The app never saves this.
    case notWritable
    /// Not a figure of this type: a mean of steps, a sum of heart rates.
    case notQuantity
    /// A tracker of a kind or a unit its figures can't go into.
    case doesNotFit
    /// Asked too late: saving was turned off while it was being worked out.
    case notAllowed
    /// More than a sample for each could honestly say.
    case tooMany
}

nonisolated extension HealthMetric {
    /// The types asked for, watched and woken for.
    var sampleTypes: [HKSampleType] {
        switch self {
        case .steps: [HKQuantityType(.stepCount)]
        case .walkingRunningDistance: [HKQuantityType(.distanceWalkingRunning)]
        case .activeEnergy: [HKQuantityType(.activeEnergyBurned)]
        case .exerciseMinutes: [HKQuantityType(.appleExerciseTime)]
        case .standHours: [HKCategoryType(.appleStandHour)]
        case .flightsClimbed: [HKQuantityType(.flightsClimbed)]
        case .bodyMass: [HKQuantityType(.bodyMass)]
        case .bodyFat: [HKQuantityType(.bodyFatPercentage)]
        case .restingHeartRate: [HKQuantityType(.restingHeartRate)]
        case .hrvSDNN: [HKQuantityType(.heartRateVariabilitySDNN)]
        case .hrvRMSSD: [HKQuantityType(.heartRateVariabilityRMSSD)]
        case .bloodPressure: [HKQuantityType(.bloodPressureSystolic), HKQuantityType(.bloodPressureDiastolic)]
        case .water: [HKQuantityType(.dietaryWater)]
        case .caffeine: [HKQuantityType(.dietaryCaffeine)]
        case .alcoholicDrinks: [HKQuantityType(.numberOfAlcoholicBeverages)]
        case .mindfulSession: [HKCategoryType(.mindfulSession)]
        case .sleep: [HKCategoryType(.sleepAnalysis)]
        case .workout: [.workoutType()]
        case .stateOfMind: [.stateOfMindType()]
        case .menstrualFlow: [HKCategoryType(.menstrualFlow)]
        case .menopausalState: [HKCategoryType(.menopausalState)]
        case .toothbrushing: [HKCategoryType(.toothbrushingEvent)]
        }
    }

    var readTypes: [HKObjectType] { sampleTypes }

    /// None for a type the app may not write (`isWritable`).
    var shareTypes: [HKSampleType] { isWritable ? sampleTypes : [] }

    /// A day's figure's type; nil for one whose samples are told apart or
    /// counted.
    var quantityType: HKQuantityType? {
        self == .bloodPressure ? nil : sampleTypes[0] as? HKQuantityType
    }
}

nonisolated enum HealthTypes {
    /// What to ask to read for these metrics, and for what workout trackers
    /// read beyond the workout itself. An id this build doesn't know asks for
    /// nothing.
    static func read(_ metrics: Set<String>, workouts: [HealthWorkoutReads] = []) -> Set<HKObjectType> {
        Set(metrics.compactMap(HealthMetric.init(rawValue:)).flatMap(\.readTypes)).union(workouts.flatMap(read))
    }

    /// What to ask to save: only what the app ever does (25 §2.3).
    static func share(_ metrics: Set<String>) -> Set<HKSampleType> {
        Set(metrics.filter(HealthPolicy.maySave).compactMap(HealthMetric.init(rawValue:)).flatMap(\.shareTypes))
    }

    /// A workout tracker's: the type of each column that is on, and of no
    /// other. iOS gives a workout's own figures whether or not their types were
    /// asked for, or were refused; asking says which of them are read.
    static func read(_ tracker: HealthWorkoutReads) -> Set<HKObjectType> {
        var types: Set<HKObjectType> = [.workoutType()]
        guard let sport = SportID(rawValue: tracker.sport) else { return types }
        for column in tracker.columns.compactMap(WorkoutKey.init(rawValue:)) {
            switch column {
            case .distance: types.insert(sport.distanceType)
            case .calories: types.insert(HKQuantityType(.activeEnergyBurned))
            case .cadence: if let cadence = sport.cadenceType { types.insert(cadence) }
            case .hr, .hrMax: types.insert(HKQuantityType(.heartRate))
            // The workout's own.
            case .moving, .elevation: break
            }
        }
        if tracker.route { types.insert(HKSeriesType.workoutRoute()) }
        return types
    }
}

nonisolated extension SportID {
    var activity: HKWorkoutActivityType {
        switch self {
        case .run: .running
        case .ride: .cycling
        case .swim: .swimming
        case .walk: .walking
        case .hike: .hiking
        case .row: .rowing
        }
    }

    init?(_ activity: HKWorkoutActivityType) {
        guard let sport = SportID.allCases.first(where: { $0.activity == activity }) else { return nil }
        self = sport
    }

    var distanceType: HKQuantityType {
        switch self {
        case .run, .walk, .hike: HKQuantityType(.distanceWalkingRunning)
        case .ride: HKQuantityType(.distanceCycling)
        case .swim: HKQuantityType(.distanceSwimming)
        case .row: HKQuantityType(.distanceRowing)
        }
    }

    /// Only a ride's: a run's steps a minute aren't a type of their own.
    var cadenceType: HKQuantityType? { self == .ride ? HKQuantityType(.cyclingCadence) : nil }
}

nonisolated extension HealthAggregation {
    /// nil for a count and a yes or no, which are made of samples counted.
    var statisticsOptions: HKStatisticsOptions? {
        switch self {
        case .sum: .cumulativeSum
        case .mean: .discreteAverage
        case .latest: .mostRecent
        case .min: .discreteMin
        case .max: .discreteMax
        case .count, .any: nil
        }
    }

    /// The figure asked for, of what the query gave.
    func quantity(in s: HKStatistics) -> HKQuantity? {
        switch self {
        case .sum: s.sumQuantity()
        case .mean: s.averageQuantity()
        case .latest: s.mostRecentQuantity()
        case .min: s.minimumQuantity()
        case .max: s.maximumQuantity()
        case .count, .any: nil
        }
    }

    /// May this type be asked for this? A type that adds up has no mean, and
    /// one that doesn't has no sum: HealthKit raises an exception for either,
    /// which nothing here could catch.
    func suits(_ type: HKQuantityType) -> Bool {
        switch self {
        case .sum: type.aggregationStyle == .cumulative
        case .mean, .min, .max: type.aggregationStyle != .cumulative
        case .latest: true
        case .count, .any: false
        }
    }
}
