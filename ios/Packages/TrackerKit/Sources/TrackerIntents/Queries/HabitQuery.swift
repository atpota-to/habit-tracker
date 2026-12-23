// The yes or no trackers (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct HabitQuery: EntityStringQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func entities(for identifiers: [HabitEntity.ID]) async throws -> [HabitEntity] {
        try await backend.service.found(identifiers, where: HabitEntity.accepts).map(HabitEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [HabitEntity] {
        try await backend.service.suggested(where: HabitEntity.accepts).map(HabitEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [HabitEntity] {
        try await backend.service.named(string, where: HabitEntity.accepts).map(HabitEntity.init(snapshot:))
    }
}
#endif
