// What to watch in Apple Health, and what a change there is about
// (docs/ios/port/20-healthkit.md §5.4, §5.3; 25-health-opt-in.md §9.5 step 1).
// Pure: from the device file alone, which needs no store and no account, so
// the observers can start before launch ends.

import Foundation
import HealthKit
import TrackerKit

nonisolated enum HealthLinkRegistry {
    /// What is linked on this device, of every account.
    struct Linked: Sendable, Hashable {
        /// `HealthMetric` ids.
        var metrics: Set<String>
        /// A workout tracker reads its workouts' routes.
        var routes = false
    }

    /// The types to watch, each with the metrics it is part of. Every link's,
    /// one that only saves too: a sample deleted in Apple Health is news of
    /// both. An id this build doesn't know watches nothing.
    static func types(_ linked: Linked) -> [HKSampleType: Set<String>] {
        var types = linked.metrics.compactMap(HealthMetric.init(rawValue:)).reduce(into: [HKSampleType: Set<String>]()) { types, metric in
            for type in metric.sampleTypes { types[type, default: []].insert(metric.rawValue) }
        }
        // A route is news of its workout: it can be saved after it.
        if linked.routes { types[routes] = [HealthMetric.workout.rawValue] }
        return types
    }

    static let routes: HKSampleType = HKSeriesType.workoutRoute()

    /// Every type this build ever watches.
    static let all = Set(HealthMetric.allCases.flatMap(\.sampleTypes) + [routes])

    /// How soon the system may start the app: a total by the hour, as Apple
    /// keeps steps to anyway; a night, a session or a mood when it comes.
    static func frequency(_ type: HKSampleType) -> HKUpdateFrequency {
        type is HKQuantityType ? .hourly : .immediate
    }
}

/// What changed, as the store asks for it (`TrackerStore.healthChanged`, and
/// `healthRoutesChanged` for the routes of workouts).
nonisolated struct HealthChange: Sendable, Hashable {
    /// `HealthMetric` ids.
    var metrics: Set<String>
    /// The local days it is about; nil when it can't be told.
    var days: Set<String>?
    /// Samples deleted that say no day.
    var deleted: Set<String> = []
    /// Routes, which say nothing of whether their workouts are there.
    var isOfRoutes = false

    /// No older day is ever shown or copied by a change (25 §9.5).
    private static let oldest = 365

    init(metrics: Set<String>, days: Set<String>?, deleted: Set<String> = [], isOfRoutes: Bool = false) {
        self.metrics = metrics
        self.days = days
        self.deleted = deleted
        self.isOfRoutes = isOfRoutes
    }

    init(_ changes: HealthChanges, of type: HKSampleType, metrics: Set<String>, now: Date, cal: JSCalendar) {
        let today = cal.startOfDay(now), first = cal.dayKey(cal.addingDays(-Self.oldest, to: today))
        var days: Set<String> = [], deleted: Set<String> = []
        for sample in changes.added { days.formUnion(Self.days(sample, cal)) }
        for gone in changes.deleted {
            // One of this app's own says its day; of another's, only that it is gone.
            if let day = gone.syncID.flatMap(HealthSyncID.day(in:)) { days.insert(day) } else { deleted.insert(gone.uuid) }
        }
        self.init(metrics: metrics, days: days.filter { $0 >= first }, deleted: deleted, isOfRoutes: type == HealthLinkRegistry.routes)
    }

    /// Nothing to ask again.
    var isEmpty: Bool { days?.isEmpty == true && deleted.isEmpty }

    /// The days whose figure a sample is part of: a night's is the day woken up
    /// on, a session's the day it started, a total's every day it covers.
    private static func days(_ sample: HKSample, _ cal: JSCalendar) -> Set<String> {
        let start = sample.startDate, end = max(start, sample.endDate)
        let day: (Date) -> String
        switch sample {
        case let sample as HKCategorySample where sample.categoryType == HKCategoryType(.sleepAnalysis): day = { HealthDay.night(of: $0, cal) }
        case is HKQuantitySample: day = cal.dayKey
        default: return [cal.dayKey(start)]
        }
        var days: Set<String> = [day(end)], at = start
        while at < end, days.count <= oldest {
            days.insert(day(at))
            at = cal.addingDays(1, to: at)
        }
        return days
    }
}
