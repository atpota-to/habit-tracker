// The forms (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct DatasetTrackerQuery: EntityStringQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func entities(for identifiers: [DatasetTrackerEntity.ID]) async throws -> [DatasetTrackerEntity] {
        try await backend.service.found(identifiers, where: DatasetTrackerEntity.accepts).map(DatasetTrackerEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [DatasetTrackerEntity] {
        try await backend.service.suggested(where: DatasetTrackerEntity.accepts).map(DatasetTrackerEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [DatasetTrackerEntity] {
        try await backend.service.named(string, where: DatasetTrackerEntity.accepts).map(DatasetTrackerEntity.init(snapshot:))
    }
}
#endif
