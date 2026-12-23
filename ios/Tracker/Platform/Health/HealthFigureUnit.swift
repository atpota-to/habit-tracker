// The unit a tracker's figures are asked for and saved in (docs/ios/port/
// 20-healthkit.md §5.2, §6.2; 00-conventions.md C-161, C-212). A tracker that
// measures takes its dimension's base unit, whoever reads it in what; one from
// before units, a free-text `kg`, takes the unit it names; the rest take the
// one their type has in 20 §9's table.
//
// No display unit and no pin comes into it: a figure is changed once, and
// printing is someone else's.

import HealthKit
import TrackerKit

/// `figure × times ÷ over` is the tracker's. Two factors, not one, so that a
/// gram is a thousandth of a kilogram and not 0.001 of it.
nonisolated struct HealthFigureUnit: Sendable, Hashable {
    var unit: HKUnit
    var times = 1.0
    var over = 1.0

    /// Apple Health's figure in the tracker's unit.
    func read(_ figure: Double) -> Double { figure * times / over }
    /// And back.
    func write(_ figure: Double) -> Double { figure * over / times }

    /// - Throws: `doesNotFit` for a tracker whose unit can't say it, which no
    ///   link made in the app has.
    static func of(_ metric: HealthMetric, for tracker: TrackerRef) throws -> HealthFigureUnit {
        switch metric {
        case .walkingRunningDistance: try measured(.meter(), .distance, tracker)
        case .bodyMass: try measured(.gram(), .mass, tracker)
        case .water: try measured(.literUnit(with: .milli), .volume, tracker)
        case .steps, .flightsClimbed, .alcoholicDrinks: HealthFigureUnit(unit: .count())
        case .activeEnergy: HealthFigureUnit(unit: .kilocalorie())
        case .exerciseMinutes: HealthFigureUnit(unit: .second(), over: try seconds(tracker))
        // A fraction, said in hundredths.
        case .bodyFat: HealthFigureUnit(unit: .percent(), times: 100)
        case .caffeine: HealthFigureUnit(unit: .gramUnit(with: .milli))
        case .restingHeartRate: HealthFigureUnit(unit: beats)
        case .hrvSDNN, .hrvRMSSD: HealthFigureUnit(unit: .secondUnit(with: .milli))
        case .bloodPressure: HealthFigureUnit(unit: .millimeterOfMercury())
        case .standHours, .mindfulSession, .sleep, .workout, .stateOfMind, .menstrualFlow, .menopausalState, .toothbrushing:
            throw HealthSyncError.notQuantity
        }
    }

    /// Beats a minute, and a ride's turns.
    static var beats: HKUnit { .count().unitDivided(by: .minute()) }

    /// Seconds in the unit a tracker counts time in.
    static func seconds(_ tracker: TrackerRef) throws -> Double {
        guard let seconds = Workout.timeUnitSeconds(tracker.tracker.unit) else { throw HealthSyncError.doesNotFit }
        return Double(seconds)
    }

    private static func measured(_ base: HKUnit, _ dimension: MeasureDimension, _ tracker: TrackerRef) throws -> HealthFigureUnit {
        if let measure = Units.measureOf(FigureHolder(tracker)) {
            guard measure.dimension == dimension else { throw HealthSyncError.doesNotFit }
            return HealthFigureUnit(unit: base)
        }
        guard let named = Units.recogniseUnit(tracker.tracker.unit), named.dimension == dimension, let factor = named.unit.factor else {
            throw HealthSyncError.doesNotFit
        }
        return HealthFigureUnit(unit: base, over: factor)
    }
}
