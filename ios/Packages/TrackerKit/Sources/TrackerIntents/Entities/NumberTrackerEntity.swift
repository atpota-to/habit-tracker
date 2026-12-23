// A number tracker that is logged by hand: a yes or no, a count, an amount or
// a rating (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct NumberTrackerEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Number tracker"
    public static let defaultQuery = NumberTrackerQuery()

    public let id: String

    @Property(title: "Name")
    public var name: String

    @Property(title: "Unit")
    public var unit: String?

    let inputMethod: String?
    let ratingRange: ClosedRange<Int>?

    static func accepts(_ s: TrackerSnapshot) -> Bool { s.substrate == .number && !s.isConnected && !s.isArchived }

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        inputMethod = s.inputMethod
        ratingRange = s.ratingRange
        name = s.name
        unit = s.unit
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: unit.map { "\($0)" }, image: .init(systemName: "number"))
    }
}
#endif
