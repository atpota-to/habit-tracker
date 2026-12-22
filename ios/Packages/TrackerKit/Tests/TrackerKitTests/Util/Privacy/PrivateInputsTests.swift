// PrivateInputs: the pure half of `src/hooks/usePrivateInputLocks.js`
// (docs/ios/port/08-utils-privacy-areas.md §2.3, §3.4, vectors §5.3.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PrivateInputsTests {
    typealias F = PrivacyFixtures

    private func locks(_ t: TrackerRef?, _ row: EntryRef?, _ space: String?, read: Bool) -> InputLocks {
        PrivateInputs.locks(t, row: row, partSpace: space, partsRead: read)
    }

    @Test func lockRows() {
        let hr = { (hold: PartsHold) in InputLocks([InputLock(key: "hr", words: FieldPrivacy.lockWords[hold]!)]) }
        // A new row needs only the space.
        #expect(locks(F.ride, nil, F.personal, read: false) == .empty)
        #expect(locks(F.ride, F.a.entry, F.personal, read: false) == hr(.loading))
        // A row that carries its part counts as read.
        #expect(locks(F.ride, F.joined1, F.personal, read: false) == .empty)
        #expect(locks(F.ride, F.a.entry, F.personal, read: true) == .empty)
        #expect(locks(F.ride, nil, nil, read: true) == hr(.unavailable))
        #expect(locks(F.strength, nil, nil, read: false) == .empty)
        #expect(locks(F.spaceRide, nil, nil, read: false) == .empty)
        #expect(locks(nil, nil, nil, read: false) == .empty)
    }

    @Test func partsState() {
        #expect(PartsState() == PartsState(read: false, reachable: true))
    }

    /// 5.1.14's and 5.1.15's rows through a `PartsState`.
    @Test func holds() throws {
        let entry = F.a.entry, joined = try #require(F.joined1)
        let states: [(PartsState, PartsHold?)] = [
            (PartsState(), .loading), (PartsState(read: true), nil), (PartsState(reachable: false), .unavailable),
            (PartsState(read: true, reachable: false), nil),
        ]
        for (state, hold) in states {
            #expect(PrivateInputs.partsHold(F.ride, entries: [entry], state: state) == hold)
            #expect(PrivateInputs.partsHold(F.ride, entries: nil, state: state) == hold)
            #expect(PrivateInputs.partsHold(F.ride, entries: [entry, joined], state: state) == nil)
            for t in [F.strength, F.spaceRide, nil] {
                #expect(PrivateInputs.partsHold(t, entries: [], state: state) == nil)
            }
            let run = F.entryRow(F.privRun, "3kr1", F.runFields(1))
            #expect(PrivateInputs.routeHold(F.privRun, entries: [run], state: state) == hold)
            #expect(PrivateInputs.routeHold(F.privRun, entries: [try #require(F.j1)], state: state) == nil)
            for t in [F.pubRun, F.offRun, F.spaceRun] {
                #expect(PrivateInputs.routeHold(t, entries: [], state: state) == nil)
            }
        }
    }
}
