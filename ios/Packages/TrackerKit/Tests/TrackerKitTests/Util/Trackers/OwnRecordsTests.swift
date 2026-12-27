// OwnRecords: `src/utils/ownRecords.js` (docs/ios/port/05-utils-trackers.md
// §2.36, vectors §5.18, from check-social-models.mjs and Node 22).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OwnRecordsTests {
    static func state(_ status: LoadStatus?, loadedAt: Double? = nil, settledAt: Double? = nil,
                      online: Bool = true) -> OwnRecordsState {
        OwnRecords.ownRecordsState(LoadFacts(status: status, loadedAt: loadedAt.map(Date.init(timeIntervalSince1970:)),
                                             settledAt: settledAt.map(Date.init(timeIntervalSince1970:))), online: online)
    }

    @Test func aWholeLoadIsKnown() {
        #expect(Self.state(.ready, loadedAt: 1, settledAt: 1) == .known)
        #expect(Self.state(.ready, loadedAt: 3, settledAt: 5, online: false) == .known,
                "a later partial load keeps a complete one")
    }

    @Test func aFailedLoadProvesNothing() {
        #expect(Self.state(.error, settledAt: 1) == .failed)
        #expect(Self.state(.error, settledAt: 1, online: false) == .offline)
        #expect(Self.state(.error) == .failed)
        #expect(Self.state(.error, online: false) == .offline)
        #expect(Self.state(.ready, settledAt: 5) == .failed, "a partial load proves nothing")
        #expect(Self.state(.ready, settledAt: 5, online: false) == .offline)
    }

    @Test func aLoadStillOutWaits() {
        #expect(Self.state(.loading) == .wait)
        #expect(Self.state(.idle) == .wait)
        #expect(Self.state(.loading, online: false) == .wait)
        #expect(Self.state(nil) == .wait)
        #expect(Self.state(nil, online: false) == .wait)
    }

    @Test func aSnapshot() {
        #expect(Self.state(.ready) == .wait, "its load is on its way")
        #expect(Self.state(.ready, online: false) == .known, "offline with no load yet, it stands")
    }

    /// Every state there is, against `missingState`, whose words it keeps but
    /// for the two that read as known.
    @Test func everyState() {
        for status in [nil, LoadStatus.idle, .loading, .ready, .error] {
            for loaded in [nil, 1.0] {
                for settled in [nil, 1.0] {
                    for online in [true, false] {
                        let facts = LoadFacts(status: status, loadedAt: loaded.map(Date.init(timeIntervalSince1970:)),
                                              settledAt: settled.map(Date.init(timeIntervalSince1970:)))
                        let why = TrackerPage.missingState(facts, online: online)
                        let known = why == .gone || (why == .offline && status == .ready && settled == nil)
                        #expect(OwnRecords.ownRecordsState(facts, online: online).rawValue == (known ? "known" : why.rawValue))
                    }
                }
            }
        }
    }
}
