// F-models (docs/ios/port/05-utils-trackers.md §5.0): the sixteen trackers of
// `scripts/check-tracker-models.mjs`, their entries, the running clock and
// the week they are read at, Saturday 19 September 2026, 14:32 in London. A
// helper, not a suite.

import Foundation
@testable import TrackerKit

struct ModelsFixture: Sendable {
    static let shared: ModelsFixture = {
        do { return try ModelsFixture() } catch { fatalError("models-fixture.json: \(error)") }
    }()

    static let did = "did:plc:test"
    let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    let locale = Locale(identifier: "en_US")
    let viewer = UnitsViewer(system: .metric, did: ModelsFixture.did)
    let now: Date
    let trackers: [TrackerRef]
    let entriesByTracker: [String: [EntryRef]]

    private init() throws {
        let json = try TrackerJSON.decode(Fixtures.data("models-fixture.json")).objectValue ?? [:]
        now = cal.make(2026, 8, 19, 14, 32)
        trackers = try (json["trackers"]?.arrayValue ?? []).compactMap(\.objectValue).map {
            try RepoRecord(persisted: $0, defaultCollection: "", did: Self.did)
        }
        entriesByTracker = try (json["entriesByTracker"]?.objectValue ?? [:]).mapValues { list in
            try (list.arrayValue ?? []).compactMap(\.objectValue).map {
                try RepoRecord(persisted: $0, defaultCollection: TrackerCollection.entry.nsid, did: Self.did)
            }
        }
    }

    /// The tracker with this record key (`run`, `water`, `old`, …).
    func tracker(_ rkey: String) -> TrackerRef {
        guard let t = trackers.first(where: { $0.rkey == rkey }) else { fatalError("F-models has no tracker \(rkey)") }
        return t
    }

    /// The bench's `eOf(t)`.
    func entries(_ rkey: String) -> [EntryRef] { entriesByTracker[tracker(rkey).uri] ?? [] }
    func entries(of t: TrackerRef) -> [EntryRef] { entriesByTracker[t.uri] ?? [] }

    /// The bench's `day(n)`: `n` days before now, as an entry names it.
    func day(_ n: Int) -> String { cal.dayKey(cal.addingDays(-n, to: now)) }

    /// The bench's `live`: the trackers not archived.
    var live: [TrackerRef] { trackers.filter { !$0.tracker.isArchived } }
}
