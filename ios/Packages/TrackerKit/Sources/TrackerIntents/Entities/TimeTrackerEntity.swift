// A time tracker (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct TimeTrackerEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Time tracker"
    public static let defaultQuery = TimeTrackerQuery()

    public let id: String

    @Property(title: "Name")
    public var name: String

    public let categories: [String]

    static func accepts(_ s: TrackerSnapshot) -> Bool { s.substrate == .time && !s.isConnected && !s.isArchived }

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        categories = s.categories
        name = s.name
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: nil, image: .init(systemName: "stopwatch"))
    }
}
#endif
