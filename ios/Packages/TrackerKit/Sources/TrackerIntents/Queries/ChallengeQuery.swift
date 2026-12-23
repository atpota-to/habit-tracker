// The challenges the account made or joined
// (docs/ios/port/13-screens-social-you.md §18).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct ChallengeQuery: EnumerableEntityQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func allEntities() async throws -> [ChallengeEntity] {
        try await backend.service.challenges().map(ChallengeEntity.init)
    }

    public func entities(for identifiers: [ChallengeEntity.ID]) async throws -> [ChallengeEntity] {
        try await allEntities().filter { identifiers.contains($0.id) }
    }

    public func suggestedEntities() async throws -> [ChallengeEntity] { try await allEntities() }
}
#endif
