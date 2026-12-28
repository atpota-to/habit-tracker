// Track this too's words: `src/screens/friends/trackToo.js`
// (docs/ios/port/12-screens-trackers.md §9.3, §13.1).

import Testing
@testable import TrackerKit

@Suite struct TrackThisTooTests {
    @Test func whyItHolds() {
        #expect(TrackThisToo.waits(.known) == nil)
        #expect(TrackThisToo.waits(.wait) == .init(toast: "Your trackers are still loading.", label: "your trackers are still loading"))
        #expect(TrackThisToo.waits(.failed)?.toast
            == "Couldn’t load your trackers, so whether you track this already isn’t known.")
        #expect(TrackThisToo.waits(.failed)?.label == "your trackers couldn’t be loaded")
        #expect(TrackThisToo.waits(.offline) == .init(
            toast: "Your trackers load when you’re back online, and then you can track this too.",
            label: "your trackers load when you’re back online"))
    }

    @Test func whatItMade() {
        let run = TrackerValue(raw: ["name": "Run"]), blank = TrackerValue(raw: [:])
        #expect(TrackThisToo.made(run, name: "Runs", visibility: .public) == "Run is in your trackers, public on your profile.")
        #expect(TrackThisToo.made(blank, name: "Runs", visibility: .unlisted) == "Runs is in your trackers, off your profile.")
        #expect(TrackThisToo.made(blank, visibility: .unlisted) == "It is in your trackers, off your profile.")
        #expect(TrackThisToo.failed == "Couldn’t copy that tracker. Try again." && TrackThisToo.open == "Open")
        #expect(TrackThisToo.failedTTL == .seconds(4) && TrackThisToo.madeTTL == .seconds(5))
    }
}
