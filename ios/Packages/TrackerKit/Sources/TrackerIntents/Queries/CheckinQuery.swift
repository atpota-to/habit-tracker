// The check-ins (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct CheckinQuery: EnumerableEntityQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func allEntities() async throws -> [CheckinEntity] {
        try await backend.service.checkins().map(CheckinEntity.init)
    }

    public func entities(for identifiers: [CheckinEntity.ID]) async throws -> [CheckinEntity] {
        try await allEntities().filter { identifiers.contains($0.id) }
    }

    public func suggestedEntities() async throws -> [CheckinEntity] { try await allEntities() }
}
#endif
