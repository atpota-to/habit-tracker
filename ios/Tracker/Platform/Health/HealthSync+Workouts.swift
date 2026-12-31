// Apple Health's workouts as a workout tracker reads them (docs/ios/port/
// 20-healthkit.md §4, §7.6): each one's own figures in base units, and its
// route only once it is known to be kept.
//
// THE TRACK LIVES AS LONG AS THE CALL. What comes back of it is the record's
// own route, made by the one maker there is (`WorkoutRoute.storedRoute`), so a
// public one has its ends cut off before anything else sees it.

import Foundation
import HealthKit
import TrackerKit

extension HealthSync {
    func workouts(sport: SportID, since: Date, until: Date, cal: JSCalendar) async throws -> [HealthWorkout] {
        guard kit.isAvailable else { throw HealthSyncError.unavailable }
        let query = HealthQuery(type: .workoutType(), from: since, until: until, isByStart: true, activity: sport.activity)
        return try await kit.samples(query).compactMap { ($0 as? HKWorkout).map { Self.read($0, sport) } }
    }

    private static func read(_ w: HKWorkout, _ sport: SportID) -> HealthWorkout {
        let start = ISOTime.string(w.startDate), end = ISOTime.string(w.endDate)
        func total(_ type: HKQuantityType, _ unit: HKUnit) -> Double? { w.statistics(for: type)?.sumQuantity()?.doubleValue(for: unit) }
        let heart = w.statistics(for: HKQuantityType(.heartRate)), beats = HealthFigureUnit.beats
        let turns = sport.cadenceType.flatMap { w.statistics(for: $0)?.averageQuantity()?.doubleValue(for: beats) }
        let summary = WorkoutSummary(
            sport: sport, sportNamed: true, startedAt: start, endedAt: end, distance: total(sport.distanceType, .meter()), moving: w.duration,
            elevation: (w.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter()),
            hr: heart?.averageQuantity()?.doubleValue(for: beats), hrMax: heart?.maximumQuantity()?.doubleValue(for: beats),
            cadence: turns, cadenceUnit: turns == nil ? nil : .rpm, calories: total(HKQuantityType(.activeEnergyBurned), .kilocalorie()))
        // Whichever of this app's trackers saved it, and on whichever device.
        let isOurs = w.sourceRevision.source == .default() || w.syncID?.hasPrefix(HealthSyncID.prefix) == true
        return HealthWorkout(uuid: w.uuid.uuidString, sport: sport, startedAt: start, endedAt: end, summary: summary, fromThisApp: isOurs)
    }

    func route(of uuid: String, visibility: RouteVisibility) async throws -> JSONObject? {
        guard kit.isAvailable else { throw HealthSyncError.unavailable }
        guard let uuid = UUID(uuidString: uuid) else { return nil }
        do {
            return try await kit.line(of: uuid) { WorkoutRoute.storedRoute($0, visibility: visibility)?.raw }
        } catch HKError.errorAuthorizationNotDetermined {
            // Routes were turned on where Apple's sheet hasn't asked for them.
            throw HealthSourceError.notAsked
        } catch let error as HKError where error.code != .errorDatabaseInaccessible {
            // Its routes aren't shared, or it has none that can be given. Only
            // a locked phone is asked again.
            return nil
        }
    }
}
