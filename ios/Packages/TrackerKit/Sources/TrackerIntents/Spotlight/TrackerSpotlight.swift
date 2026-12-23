// The account's trackers in Spotlight (docs/ios/port/21-appintents-siri.md
// §6.4): one named index, holding only those of the account you're in.

#if canImport(AppIntents)
import AppIntents
import CoreSpotlight
import TrackerKit

public enum TrackerSpotlight {
    static let indexName = "to.atpota.tracker.trackers"

    /// Puts them in, or up to date; an archived one is left out.
    public static func index(_ trackers: [TrackerSnapshot]) async throws {
        let entities = trackers.filter { !$0.isArchived }.map(TrackerEntity.init(snapshot:))
        guard !entities.isEmpty else { return }
        try await CSSearchableIndex(name: indexName).indexAppEntities(entities)
    }

    public static func remove(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        try await CSSearchableIndex(name: indexName).deleteAppEntities(identifiedBy: ids, ofType: TrackerEntity.self)
    }

    /// Takes out every one, whoever's they were.
    public static func removeAll() async throws {
        try await CSSearchableIndex(name: indexName).deleteAppEntities(ofType: TrackerEntity.self)
    }
}
#endif
