// The workouts (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct WorkoutTrackerQuery: EntityStringQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func entities(for identifiers: [WorkoutTrackerEntity.ID]) async throws -> [WorkoutTrackerEntity] {
        try await backend.service.found(identifiers, where: WorkoutTrackerEntity.accepts).map(WorkoutTrackerEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [WorkoutTrackerEntity] {
        try await backend.service.suggested(where: WorkoutTrackerEntity.accepts).map(WorkoutTrackerEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [WorkoutTrackerEntity] {
        try await backend.service.named(string, where: WorkoutTrackerEntity.accepts).map(WorkoutTrackerEntity.init(snapshot:))
    }
}
#endif
