// A challenge the account made or joined
// (docs/ios/port/13-screens-social-you.md §18).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct ChallengeEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Challenge"
    public static let defaultQuery = ChallengeQuery()

    /// The challenge's AT-URI.
    public let id: String

    @Property(title: "Name")
    public var name: String

    let ruleLine: String

    public init(_ c: ChallengeSnapshot) {
        id = c.id
        ruleLine = c.ruleLine
        name = c.name
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: ruleLine.isEmpty ? nil : "\(ruleLine)", image: .init(systemName: "trophy"))
    }
}
#endif
