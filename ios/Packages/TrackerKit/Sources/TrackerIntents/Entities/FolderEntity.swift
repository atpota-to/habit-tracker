// An area (docs/ios/port/21-appintents-siri.md §6.3). The code says folder, as
// its record does; every word a person reads says area.

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct FolderEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Area"
    public static let defaultQuery = FolderQuery()

    /// The area's AT-URI.
    public let id: String

    @Property(title: "Name")
    public var name: String

    /// Its trackers, in its own order.
    public let memberIDs: [String]

    public init(_ f: FolderSnapshot) {
        id = f.id
        memberIDs = f.memberIDs
        name = f.name
    }

    public var displayRepresentation: DisplayRepresentation {
        let words = memberIDs.isEmpty ? "No trackers yet" : JSFormat.pluralize(memberIDs.count, "tracker")
        return DisplayRepresentation(title: "\(name)", subtitle: "\(words)", image: .init(systemName: "square.grid.2x2"))
    }
}
#endif
