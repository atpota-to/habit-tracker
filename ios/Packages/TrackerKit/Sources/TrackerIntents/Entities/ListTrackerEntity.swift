// A journal or a choice (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct ListTrackerEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "List tracker"
    public static let defaultQuery = ListTrackerQuery()

    public let id: String

    @Property(title: "Name")
    public var name: String

    /// What a choice can be; none for a journal.
    public let vocabulary: [String]

    static func accepts(_ s: TrackerSnapshot) -> Bool { s.substrate == .list && !s.isConnected && !s.isArchived }

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        vocabulary = s.vocabulary
        name = s.name
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: nil, image: .init(systemName: "list.bullet"))
    }
}
#endif
