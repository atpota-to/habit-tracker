// A form that logs a sport (docs/ios/port/21-appintents-siri.md §6.3, §7.12).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct WorkoutTrackerEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workout"
    public static let defaultQuery = WorkoutTrackerQuery()

    public let id: String

    @Property(title: "Name")
    public var name: String

    let sport: String?

    static func accepts(_ s: TrackerSnapshot) -> Bool {
        s.substrate == .dataset && s.entryMode == FormEntryMode.workout.rawValue && !s.isArchived
    }

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        sport = s.sport
        name = s.name
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(Workout.sportEntry(sport).name)",
                              image: .init(systemName: TrackerSymbol.name(forSport: sport)))
    }
}
#endif
