// A form: a workout too, whose columns can be named as any other's
// (docs/ios/port/21-appintents-siri.md §6.3, §7.9).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct DatasetTrackerEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Form"
    public static let defaultQuery = DatasetTrackerQuery()

    public let id: String

    @Property(title: "Name")
    public var name: String

    let sport: String?

    static func accepts(_ s: TrackerSnapshot) -> Bool { s.substrate == .dataset && !s.isArchived }

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        sport = s.entryMode == FormEntryMode.workout.rawValue ? s.sport : nil
        name = s.name
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: nil,
                              image: .init(systemName: sport.map { TrackerSymbol.name(forSport: $0) } ?? "tablecells"))
    }
}
#endif
