// The journals and choices (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct ListTrackerQuery: EntityStringQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func entities(for identifiers: [ListTrackerEntity.ID]) async throws -> [ListTrackerEntity] {
        try await backend.service.found(identifiers, where: ListTrackerEntity.accepts).map(ListTrackerEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [ListTrackerEntity] {
        try await backend.service.suggested(where: ListTrackerEntity.accepts).map(ListTrackerEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [ListTrackerEntity] {
        try await backend.service.named(string, where: ListTrackerEntity.accepts).map(ListTrackerEntity.init(snapshot:))
    }
}
#endif
