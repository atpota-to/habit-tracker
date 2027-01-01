// LoadNotice (docs/ios/port/12-screens-trackers.md §1.5;
// `src/screens/shared/LoadNotice.jsx#loadNotice`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LoadNoticeTests {
    private func facts(_ status: LoadStatus?, loaded: Bool = false, settled: Bool = false) -> LoadFacts {
        let at = Date(timeIntervalSince1970: 5)
        return LoadFacts(status: status, loadedAt: loaded ? at : nil, settledAt: settled ? at : nil)
    }

    @Test func whatItSays() {
        let stale = LoadNotice(text: "These may be out of date. The server didn’t answer.", retry: true, offline: false)
        #expect(LoadNotice.make(facts(.error), total: 0, online: true) == nil)
        #expect(LoadNotice.make(facts(.error), total: 2, online: true)
            == LoadNotice(text: "Your other trackers didn’t load.", retry: true, offline: false))
        #expect(LoadNotice.make(facts(.error), total: 2, online: false)
            == LoadNotice(text: "Your other trackers load once you’re back online.", retry: false, offline: true))
        #expect(LoadNotice.make(facts(.ready, settled: true), total: 3, online: true) == stale)
        #expect(LoadNotice.make(facts(.ready, settled: true), total: 3, online: false) == nil)
        // The server did answer: the session is over, which the toast says.
        #expect(LoadNotice.make(facts(.ready, settled: true), total: 3, online: true, isOver: true)
            == LoadNotice(text: "These may be out of date.", retry: true, offline: false))
        #expect(LoadNotice.make(facts(.ready, loaded: true), total: 3, online: true, isOver: true) == nil)
        #expect(LoadNotice.make(facts(.ready, loaded: true), total: 3, online: true) == nil)
        #expect(LoadNotice.make(facts(.ready), total: 3, online: true) == nil)
        #expect(LoadNotice.make(facts(.loading), total: 3, online: true) == nil)
        #expect(LoadNotice.make(facts(.ready, settled: true), total: 1, online: true, stale: "These figures may be out of date.")
            == LoadNotice(text: "These figures may be out of date.", retry: true, offline: false))
    }
}
