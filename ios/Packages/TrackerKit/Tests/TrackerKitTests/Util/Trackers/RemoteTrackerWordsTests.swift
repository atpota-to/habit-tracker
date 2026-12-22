// RemoteTrackerWords against `RemoteTracker.jsx` and `MetricTiles.jsx` (run by
// Node 22 over a drawing stub) and docs/ios/port/12-screens-trackers.md §7.11,
// §9.3 and §9.4.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RemoteTrackerWordsTests {
    typealias W = RemoteTrackerWords

    static func tracker(_ substrate: Substrate, _ value: String = "{}") -> TrackerRef {
        StoreVectors.row(substrate.rawValue, "t", StoreVectors.object(value))
    }

    @Test func whatItTracks() {
        let inputs = ["toggle": "Yes or no", "counter": "A count", "value": "An amount", "rating": "A rating"]
        for (input, words) in inputs { #expect(W.whatItTracks(Self.tracker(.number, #"{"inputMethod":"\#(input)"}"#)) == words) }
        #expect(W.whatItTracks(Self.tracker(.number)) == "An amount")
        #expect(W.whatItTracks(Self.tracker(.number, #"{"inputMethod":"dial"}"#)) == "An amount")
        #expect(W.whatItTracks(Self.tracker(.time)) == "A timer")
        #expect(W.whatItTracks(Self.tracker(.list)) == "Notes")
        #expect(W.whatItTracks(Self.tracker(.dataset)) == "Rows of fields")
        #expect(W.whatItTracks(Self.tracker(.game)) == "Games and matches")
        #expect(W.whatItTracks(Self.tracker(.project)) == "Steps")
    }

    @Test func aWorkoutInItsSportsWord() {
        for (sport, words) in ["run": "Runs", "ride": "Rides", "swim": "Swims", "ski": "Workouts"] {
            #expect(W.whatItTracks(Self.tracker(.dataset, #"{"entryMode":"workout","sport":"\#(sport)"}"#)) == words)
        }
    }

    @Test func whoseItIs() {
        let mira = PersonRef(did: "did:plc:mira", handle: "mira.test", name: "Mira")
        #expect(W.eyebrow(mira, signedOut: false) == "Someone else's tracker")
        #expect(W.eyebrow(mira, signedOut: true) == "Mira’s tracker")
        #expect(W.eyebrow(PersonRef(did: "did:plc:mira", handle: "mira.test", name: " "), signedOut: true) == "@mira.test’s tracker")
        // Their profile hasn't answered.
        #expect(W.eyebrow(PersonRef(did: "did:plc:mira"), signedOut: true) == "Tracker")
        #expect(W.more("Swim", mira, canReport: true) == "More: report Swim or block Mira")
        #expect(W.more("Swim", mira, canReport: false) == "More: block Mira")
    }

    @Test func trackThisToo() {
        func note(_ own: OwnRecordsState, inSpace: Bool = false) -> String { W.copyNote(inSpace: inSpace, waits: TrackThisToo.waits(own), own: own) }
        let copies = "Track this too makes your own copy: the same setup, none of their entries."
        #expect(note(.known) == copies && note(.wait) == copies)
        #expect(note(.known, inSpace: true) == "Track this too makes your own copy in this group: the same setup, none of their entries.")
        // Until your own trackers are known, the line is why it holds.
        #expect(note(.failed) == "Couldn’t load your trackers, so whether you track this already isn’t known.")
        #expect(note(.offline) == "Your trackers load when you’re back online, and then you can track this too.")
        #expect(W.openYourCopy("Swim") == "Tracking it. Open your copy of Swim")
        #expect(W.made("Swim") == "Swim is in your trackers now.")
    }

    @Test func itsTilesWait() {
        #expect(W.hold(.loading) == nil)
        #expect(W.hold(.failed) == "These figures didn’t load." && W.hold(.partial) == W.hold(.failed))
        #expect(W.hold(.offline) == "These figures load once you’re back online.")
    }
}
