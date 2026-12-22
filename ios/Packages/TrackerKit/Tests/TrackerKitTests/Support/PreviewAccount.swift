// The preview harness's account at the artboards' moment, Sunday 18 October
// 2026, 20:20 in London (`scripts/preview/fixture.mjs`, exported to
// `preview-london-2026-10-18T2020.json`; docs/ios/port/00-conventions.md
// §4.6), as the store holds it. A helper, not a suite.
//
//     let alex = try PreviewAccount("workouts")

import Foundation
import Testing
@testable import TrackerKit

struct PreviewAccount {
    static let zone = TimeZone(identifier: "Europe/London")!
    static let cal = JSCalendar(timeZone: zone)
    static let locale = Locale(identifier: "en_GB")
    /// 2026-10-18T19:20:00Z.
    static let now = JSEpoch.date(ms: 1_792_351_200_000)

    let did: String
    let handle: String
    /// The snapshot's own JSON, for its key names.
    let json: JSONObject
    let state: StoreSnapshot

    init(_ variant: String = "artboard") throws {
        let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json"))
        let v = try #require(file.objectValue?["variants"]?.objectValue?[variant]?.objectValue)
        did = try #require(v["did"]?.stringValue)
        handle = try #require(v["handle"]?.stringValue)
        json = try #require(v["snapshot"]?.objectValue)
        state = StoreSnapshot(json: json, did: did)
    }

    var trackers: [TrackerRef] { state.trackers ?? [] }

    func tracker(_ name: String) throws -> TrackerRef {
        try #require(trackers.first { $0.value["name"] == .string(name) })
    }

    func entries(_ t: TrackerRef) -> [EntryRef] { state.entriesByTracker?[t.uri] ?? [] }

    /// What its levels are read from.
    var levelingInput: LevelingInput {
        LevelingInput(trackers: trackers, entriesByTracker: state.entriesByTracker ?? [:], folders: state.folders ?? [],
                      challenges: state.challenges?.count ?? 0, participations: state.participations?.count ?? 0,
                      dashboards: state.dashboards?.count ?? 0, follows: state.follows?.count ?? 0,
                      likes: state.likes?.count ?? 0)
    }
}
