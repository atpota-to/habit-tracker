// Finding a tracker by its id or its name (docs/ios/port/21-appintents-siri.md
// §6.3), and the rule every query here shares: only the account you're in is
// ever read, and an id of another one says so rather than "not found" (§3.5).

#if canImport(AppIntents)
import AppIntents
import CoreSpotlight
import TrackerKit

public struct TrackerEntityQuery: EntityStringQuery, IndexedEntityQuery {
    @Dependency private var backend: TrackerBackend

    public init() {}

    public func entities(for identifiers: [TrackerEntity.ID]) async throws -> [TrackerEntity] {
        try await backend.service.found(identifiers) { _ in true }.map(TrackerEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [TrackerEntity] {
        try await backend.service.trackers().map(TrackerEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [TrackerEntity] {
        try await backend.service.trackers()
            .filter { $0.name.localizedStandardContains(string) || $0.summary?.localizedStandardContains(string) ?? false }
            .map(TrackerEntity.init(snapshot:))
    }

    // Spotlight asks for these when its index has been lost.

    public func reindexEntities(for identifiers: [TrackerEntity.ID], indexDescription: CSSearchableIndexDescription) async throws {
        try await TrackerSpotlight.index(backend.service.trackers(ids: identifiers))
    }

    public func reindexAllEntities(indexDescription: CSSearchableIndexDescription) async throws {
        try await TrackerSpotlight.index(backend.service.trackers())
    }
}

extension TrackerIntentService {
    /// How many trackers of a kind are offered before any is searched for: a
    /// phrase is made for each of them.
    static var suggestedLimit: Int { 12 }

    /// The trackers with these ids that an entity takes.
    func found(_ ids: [String], where accepts: (TrackerSnapshot) -> Bool) async throws -> [TrackerSnapshot] {
        let found = try await trackers(ids: ids)
        if found.isEmpty { try await refuseAnothers(ids) }
        return found.filter(accepts)
    }

    func suggested(where accepts: (TrackerSnapshot) -> Bool) async throws -> [TrackerSnapshot] {
        try await Array(trackers().filter(accepts).prefix(Self.suggestedLimit))
    }

    func named(_ string: String, where accepts: (TrackerSnapshot) -> Bool) async throws -> [TrackerSnapshot] {
        try await trackers().filter { accepts($0) && $0.name.localizedStandardContains(string) }
    }

    /// Throws when every one of `ids` is another account's record.
    func refuseAnothers(_ ids: [String]) async throws {
        guard !ids.isEmpty, let did = await accountDID() else { return }
        if ids.allSatisfy({ IntentLogging.isAnothers($0, than: did) }) { throw IntentFailure.otherAccount }
    }
}
#endif
