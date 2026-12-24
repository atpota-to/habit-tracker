// The number trackers logged by hand (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct NumberTrackerQuery: EntityStringQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func entities(for identifiers: [NumberTrackerEntity.ID]) async throws -> [NumberTrackerEntity] {
        try await backend.service.found(identifiers, where: NumberTrackerEntity.accepts).map(NumberTrackerEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [NumberTrackerEntity] {
        try await backend.service.suggested(where: NumberTrackerEntity.accepts).map(NumberTrackerEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [NumberTrackerEntity] {
        try await backend.service.named(string, where: NumberTrackerEntity.accepts).map(NumberTrackerEntity.init(snapshot:))
    }
}
#endif
