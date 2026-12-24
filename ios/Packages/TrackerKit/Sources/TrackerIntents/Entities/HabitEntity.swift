// A yes or no logged by hand (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct HabitEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Habit"
    public static let defaultQuery = HabitQuery()

    public let id: String

    @Property(title: "Name")
    public var name: String

    static func accepts(_ s: TrackerSnapshot) -> Bool {
        s.substrate == .number && s.inputMethod == InputMethod.toggle.rawValue && !s.isConnected && !s.isArchived
    }

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        name = s.name
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: nil, image: .init(systemName: "checkmark.circle"))
    }
}
#endif
