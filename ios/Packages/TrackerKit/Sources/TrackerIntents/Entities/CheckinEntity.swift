// A check-in (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct CheckinEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Check-in"
    public static let defaultQuery = CheckinQuery()

    /// Its id in the account's check-ins, the same on every device.
    public let id: String

    @Property(title: "Name")
    public var name: String

    let trackerCount: Int

    public init(_ c: CheckinSnapshot) {
        id = c.id
        trackerCount = c.trackerCount
        name = c.name
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(JSFormat.pluralize(trackerCount, "tracker"))",
                              image: .init(systemName: "sun.horizon"))
    }
}
#endif
