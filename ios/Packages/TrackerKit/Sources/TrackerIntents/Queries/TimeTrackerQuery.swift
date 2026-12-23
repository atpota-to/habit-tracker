// The time trackers (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct TimeTrackerQuery: EntityStringQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func entities(for identifiers: [TimeTrackerEntity.ID]) async throws -> [TimeTrackerEntity] {
        try await backend.service.found(identifiers, where: TimeTrackerEntity.accepts).map(TimeTrackerEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [TimeTrackerEntity] {
        try await backend.service.suggested(where: TimeTrackerEntity.accepts).map(TimeTrackerEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [TimeTrackerEntity] {
        try await backend.service.named(string, where: TimeTrackerEntity.accepts).map(TimeTrackerEntity.init(snapshot:))
    }
}
#endif
