// What HealthKit says of permission (docs/ios/port/25-health-opt-in.md §9.4,
// §9.7; 20-healthkit.md §4). It never says what may be read: only whether its
// sheet would show, what may be saved, and from which day on a type is shared.

import Foundation
import HealthKit
import TrackerKit

nonisolated struct HealthAccessProbe: HealthAccess {
    let kit: any HealthKitStore

    func isAvailable() -> Bool { kit.isAvailable }

    func requestStatus(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads]) async -> HealthRequestStatus {
        guard kit.isAvailable else { return .unknown }
        let read = HealthTypes.read(read, workouts: workouts), share = HealthTypes.share(save)
        // HealthKit takes an empty question for a mistake.
        guard !(read.isEmpty && share.isEmpty) else { return .unnecessary }
        return switch try? await kit.requestStatus(share: share, read: read) {
        case .shouldRequest: .shouldRequest
        case .unnecessary: .unnecessary
        default: .unknown
        }
    }

    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus {
        let statuses = HealthTypes.share(metrics).map(kit.shareStatus)
        if statuses.isEmpty { return .notApplicable }
        if statuses.allSatisfy({ $0 == .sharingAuthorized }) { return .allowed }
        return statuses.contains(.sharingDenied) ? .denied : .notDetermined
    }

    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String] {
        let types = HealthTypes.read(metrics)
        guard kit.isAvailable, !types.isEmpty, let shared = try? await kit.earliestShared(types), !shared.isEmpty else { return [:] }
        return metrics.reduce(into: [:]) { days, id in
            guard let metric = HealthMetric(rawValue: id), let from = metric.readTypes.compactMap({ shared[$0] }).max() else { return }
            // A day shared in part would read as a small one.
            let day = cal.startOfDay(from)
            days[id] = cal.dayKey(day == from ? from : cal.addingDays(1, to: day))
        }
    }
}
