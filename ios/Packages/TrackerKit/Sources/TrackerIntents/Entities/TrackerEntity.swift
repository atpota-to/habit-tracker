// A tracker of any kind, as Siri, Shortcuts and Spotlight know it
// (docs/ios/port/21-appintents-siri.md §6.2). It is the one entity in the
// Spotlight index, so nothing is found twice; the typed ones beside it exist
// so that a phrase or a picker offers only what an intent can take.

#if canImport(AppIntents)
import AppIntents
import CoreSpotlight
import CoreTransferable
import TrackerKit

public struct TrackerEntity: IndexedEntity, SyncableEntity, OwnershipProvidingEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Tracker", numericFormat: "\(placeholder: .int) trackers")
    public static let defaultQuery = TrackerEntityQuery()

    /// The tracker's AT-URI, the same on every device.
    public let id: String

    @Property(title: "Name", indexingKey: \.displayName)
    public var name: String

    @Property(title: "Type")
    public var substrate: SubstrateKind

    /// The one its owner reads ("mi"), never the unit its record holds.
    @Property(title: "Unit")
    public var unit: String?

    @Property(title: "Description", indexingKey: \.contentDescription)
    public var details: String?

    /// Worked out only when something asks, and never put in the index. nil for
    /// one whose figures show only in the app.
    @DeferredProperty(title: "Current streak")
    public var currentStreak: Int? {
        get async throws {
            let service = AppDependency<TrackerBackend>().wrappedValue.service
            return try? await service.streak(trackerID: id, now: .now).count
        }
    }

    let symbolName: String
    let inSpace: Bool
    let inGroupSpace: Bool

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        symbolName = TrackerSymbol.name(for: s)
        inSpace = s.inSpace
        inGroupSpace = s.inGroupSpace
        name = s.name
        substrate = SubstrateKind(s.substrate)
        unit = s.unit
        details = s.summary
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: unit.map { "\($0)" } ?? substrate.title, image: .init(systemName: symbolName))
    }

    /// Anyone can read a tracker outside a space, one off your profile too; a
    /// group's space has its members; the account's own space, nobody.
    public var ownership: EntityOwnership {
        if inGroupSpace { return .shared }
        return inSpace ? [] : .public
    }

    /// Never its figures, nor its history.
    var plainText: String {
        [name, details, unit.map { "Unit: \($0)" }].compactMap { $0 }.joined(separator: "\n")
    }
}

extension TrackerEntity: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (entity: TrackerEntity) in entity.plainText })
    }
}

/// An SF Symbol for a tracker: the app's own glyphs aren't ones the system can
/// draw.
enum TrackerSymbol {
    static func name(for s: TrackerSnapshot) -> String {
        switch s.substrate {
        case .number:
            switch s.inputMethod {
            case InputMethod.toggle.rawValue: "checkmark.circle"
            case InputMethod.rating.rawValue: "star"
            default: "number"
            }
        case .time: "stopwatch"
        case .list: "list.bullet"
        case .dataset where s.entryMode == FormEntryMode.workout.rawValue: name(forSport: s.sport)
        case .dataset: "tablecells"
        case .game: "trophy"
        case .project: "checklist"
        }
    }

    static func name(forSport sport: String?) -> String {
        switch sport.flatMap(SportID.init(rawValue:)) {
        case .run, nil: "figure.run"
        case .ride: "figure.outdoor.cycle"
        case .swim: "figure.pool.swim"
        case .walk: "figure.walk"
        case .hike: "figure.hiking"
        case .row: "figure.rower"
        }
    }
}
#endif
