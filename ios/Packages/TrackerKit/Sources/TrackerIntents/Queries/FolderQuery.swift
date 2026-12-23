// The areas (docs/ios/port/21-appintents-siri.md §6.3). One that has gone, or
// is another account's, isn't there: a Focus or a widget set to it then shows
// every tracker.

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct FolderQuery: EnumerableEntityQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func allEntities() async throws -> [FolderEntity] {
        try await backend.service.folders().map(FolderEntity.init)
    }

    public func entities(for identifiers: [FolderEntity.ID]) async throws -> [FolderEntity] {
        try await allEntities().filter { identifiers.contains($0.id) }
    }

    public func suggestedEntities() async throws -> [FolderEntity] { try await allEntities() }
}
#endif
