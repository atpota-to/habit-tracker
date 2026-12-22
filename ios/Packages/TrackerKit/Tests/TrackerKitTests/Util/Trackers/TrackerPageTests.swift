// TrackerPage: why a record isn't here (docs/ios/port/05-utils-trackers.md
// §5.5, `missingState`; scripts/check-trackers.mjs `states and loose ends`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageTests {
    @Test func missingState() {
        let at = Date(timeIntervalSince1970: 5)
        let rows: [(LoadStatus?, Date?, Date?, Bool, MissingState)] = [
            (.idle, nil, nil, true, .wait), (.loading, nil, nil, true, .wait), (.loading, nil, nil, false, .wait),
            (.error, nil, nil, true, .failed), (.error, nil, at, true, .failed), (.error, nil, nil, false, .offline),
            // A snapshot, its load still out.
            (.ready, nil, nil, true, .wait), (.ready, nil, nil, false, .offline),
            // Its load failed or was partial.
            (.ready, nil, at, true, .failed), (.ready, nil, at, false, .offline),
            (.ready, at, at, true, .gone), (.ready, at, at, false, .gone), (.ready, at, nil, true, .gone),
            (nil, nil, nil, true, .wait),
        ]
        for (status, loaded, settled, online, want) in rows {
            #expect(TrackerPage.missingState(LoadFacts(status: status, loadedAt: loaded, settledAt: settled), online: online) == want,
                    "\(status?.rawValue ?? "nil") \(loaded != nil) \(settled != nil) \(online)")
        }
    }
}
