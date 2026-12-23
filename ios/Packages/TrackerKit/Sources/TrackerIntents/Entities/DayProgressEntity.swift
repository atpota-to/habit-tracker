// How today stands, for a shortcut to read on from
// (docs/ios/port/21-appintents-siri.md §6.3).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public struct DayProgressEntity: TransientAppEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Today’s progress"

    @Property(title: "Done")
    public var done: Int

    @Property(title: "Total")
    public var total: Int

    @Property(title: "Still to do")
    public var remaining: [String]

    public init() {
        done = 0
        total = 0
        remaining = []
    }

    init(_ progress: DayProgressSnapshot) {
        self.init()
        done = progress.done
        total = progress.total
        remaining = progress.remaining.map(\.name)
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(done) of \(total)", subtitle: nil, image: .init(systemName: "checklist"))
    }
}
#endif
