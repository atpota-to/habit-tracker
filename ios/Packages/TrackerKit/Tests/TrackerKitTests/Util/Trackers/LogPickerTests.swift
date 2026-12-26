// LogPicker: `src/screens/log/LogSheet.jsx`'s picker, `pickerEmpty` and
// `emptyWords` (docs/ios/port/11-screens-home-checkin.md §8.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LogPickerTests {
    typealias B = PageBench

    static let run = B.record("number", "run", ["name": "Run"])
    static let put = B.record("number", "old", ["name": "Old", "archivedAt": "2026-10-01T00:00:00Z"])
    static let posts = B.record("number", "posts", ["name": "Posts", "connection": ["collection": "app.bsky.feed.post"]])
    static let shed = B.record("project", "shed", ["name": "Shed", "milestones": []])

    static func reading(_ trackers: [TrackerRef], status: LoadStatus = .ready, loaded: Bool = true, known: Bool = false,
                        online: Bool = true, health: [String: HealthDeviceEntry] = [:]) -> LogSheetState.Reading {
        LogSheetState.Reading(context: ProjectContext(trackers: trackers, entriesByTracker: [:]),
                              load: LoadFacts(status: status, loadedAt: nil, settledAt: loaded ? Date(timeIntervalSince1970: 1) : nil),
                              checkinsKnown: known, online: online, writable: true, health: health, now: B.metric.now, cal: B.utc,
                              locale: B.en, viewer: B.metric.viewer)
    }

    /// 11 §8.1's vectors.
    @Test func whyThereIsNothingToPick() {
        func why(_ trackers: [TrackerRef], failed: Bool = false, unloaded: Bool = false) -> (LogPicker.Empty?, String) {
            let reason = LogPicker.empty(trackers, failed: failed, unloaded: unloaded)
            return (reason, reason.map { LogPicker.words($0, trackers) } ?? "")
        }
        #expect(why([], failed: true) == (.failed, "Your trackers didn’t load. Check the connection and try again."))
        #expect(LogPicker.words(.failed, [], online: false) == "Your trackers didn’t load. They load when you’re back online.")
        #expect(why([], unloaded: true) == (.unloaded, "Your trackers haven’t loaded on this device yet. Connect once to load them."))
        #expect(why([Self.put]) == (.archived, "Your tracker is archived. Unarchive one to log it here again."))
        #expect(why([Self.put, Self.put]) == (.archived, "Every tracker is archived. Unarchive one to log it here again."))
        #expect(why([Self.posts]) == (.itself, "Your trackers log themselves, so there’s nothing to log by hand."))
        #expect(why([Self.shed]) == (.itself, "Your projects are ticked step by step on their pages, so there’s nothing to log here."))
        #expect(why([Self.posts, Self.shed])
            == (.itself, "Your trackers log themselves, or are projects ticked on their pages, so there’s nothing to log by hand."))
        #expect(why([Self.put, Self.posts]).0 == .itself, "one still live")
        #expect(why([]) == (.noTrackers, "No tracker takes an entry by hand yet. Make one, then log it here."))
        #expect(why([Self.run]) == (nil, "") && why([Self.run], failed: true) == (nil, ""))
    }

    @Test func booksAndFilmsAreAddedOnTheirPages() throws {
        let kept = try [B.library("books", "Books"), B.library("films", "Films")]
        let p = LogPicker(Self.reading(kept))
        #expect(p.trackers.isEmpty && p.empty == .itself && p.words == "Your books and films are added on their own pages, so there’s nothing to log here.")
        let mixed = "Your trackers log themselves, or are kept on their own pages, so there’s nothing to log here."
        #expect(LogPicker(Self.reading(kept + [Self.posts])).words == mixed && LogPicker(Self.reading(kept + [Self.shed])).words == mixed)
        #expect(p.offersNew && !p.offersArchived && !p.offersRetry)
    }

    @Test func whatItOffers() {
        let p = LogPicker(Self.reading([Self.put, Self.run, Self.posts, Self.shed]))
        #expect(p.trackers == [Self.run] && p.empty == nil && p.words == "" && p.detail == "Pick a tracker." && !p.isLoading)
        #expect(!p.offersNew && !p.offersArchived && !p.offersRetry)
        // This device's Apple Health link logs it here; another device logs it by hand.
        let steps = TrackerPageWordsTests.healthTracker
        #expect(LogPicker(Self.reading([steps.tracker])).trackers == [steps.tracker])
        #expect(LogPicker(Self.reading([steps.tracker], health: [steps.tracker.uri: steps.device])).empty == .itself)
    }

    @Test func waitingAndFailing() {
        // Never read, and still out: rows load, and nothing is said.
        var p = LogPicker(Self.reading([], loaded: false))
        #expect(p.isLoading && !p.ready && p.detail == "Pick a tracker." && !p.offersNew)
        #expect(LogPicker(Self.reading([], status: .loading, loaded: false)).isLoading)
        // Offline it never will.
        p = LogPicker(Self.reading([], loaded: false, online: false))
        #expect(p.empty == .unloaded && !p.isLoading && p.detail == "" && !p.offersNew && !p.offersRetry)
        #expect(LogPicker(Self.reading([], loaded: false, known: true, online: false)).empty == .noTrackers)
        p = LogPicker(Self.reading([], status: .error, loaded: false))
        #expect(p.empty == .failed && p.offersRetry && !p.isLoading && p.detail == "")
        p = LogPicker(Self.reading([], status: .error, loaded: false, online: false))
        #expect(!p.offersRetry && p.words == "Your trackers didn’t load. They load when you’re back online.")
        p = LogPicker(Self.reading([]))
        #expect(p.empty == .noTrackers && p.offersNew && p.detail == "")
        #expect(LogPicker(Self.reading([Self.put])).offersArchived)
    }
}
