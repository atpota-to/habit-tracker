// ClockWords: the clock's toasts, `src/hooks/useTrackerClock.js`
// (docs/ios/port/12-screens-trackers.md §1.4). Durations run in Node.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ClockWordsTests {
    static func tracker(_ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:me/to.atpota.tracker.time/reading", rkey: "reading", collection: "to.atpota.tracker.time", value: value)
    }

    static func session(_ choice: JSONValue?) -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/a", rkey: "a", collection: "to.atpota.tracker.entry",
                 value: choice.map { ["choice": $0] } ?? [:])
    }

    @Test("A stop says what it logged", arguments: [
        (0, "0m"), (42, "42s"), (2520, "42m"), (3600, "1h"), (3661, "1h 01m"), (3960, "1h 06m"),
    ])
    func stopped(_ seconds: Int, _ words: String) {
        #expect(ClockWords.stopped(seconds: seconds, of: "Reading") == "Logged \(words) of Reading")
    }

    @Test("A start that stopped another tracker's clock says both")
    func startedOver() {
        #expect(ClockWords.startedOver(seconds: 3960, of: "Reading", now: "Piano") == "Logged 1h 06m of Reading. Piano is running now.")
    }

    @Test("A tracker that is gone, or has no name")
    func unnamed() {
        #expect(ClockWords.stopped(seconds: 60, of: nil) == "Logged 1m of the other tracker")
        #expect(ClockWords.stopped(seconds: 60, of: "") == "Logged 1m of the other tracker")
        #expect(ClockWords.startedOver(seconds: 60, of: nil, now: "") == "Logged 1m of the other tracker. This tracker is running now.")
    }

    @Test("A start picks the last session's category, while the tracker still has it")
    func lastCategory() {
        let t = Self.tracker(["categories": ["Fiction", "Work"]])
        #expect(ClockWords.lastCategory(of: t, entries: [Self.session("Fiction"), Self.session("Work"), Self.session(nil)]) == "Work")
        #expect(ClockWords.lastCategory(of: t, entries: [Self.session("Fiction"), Self.session("Poetry"), Self.session("")]) == "Fiction")
        #expect(ClockWords.lastCategory(of: t, entries: [Self.session("Poetry")]) == nil)
        #expect(ClockWords.lastCategory(of: t, entries: []) == nil)
        #expect(ClockWords.lastCategory(of: Self.tracker([:]), entries: [Self.session("Work")]) == nil)
        // Two spellings of one word are two categories, as they are in a record.
        let cafe = Self.tracker(["categories": ["Caf\u{E9}"]])
        #expect(ClockWords.lastCategory(of: cafe, entries: [Self.session("Cafe\u{301}")]) == nil)
        #expect(ClockWords.lastCategory(of: cafe, entries: [Self.session("Caf\u{E9}"), Self.session("Cafe\u{301}")])?.utf8.count == 5)
    }

    // MARK: Its page (§8.1)

    static func clock(_ seconds: Int, category: String? = nil, since: String = "19:58") -> ClockModel {
        ClockModel(uri: "at://did:plc:me/to.atpota.tracker.time/piano", name: "Piano", category: category, categories: [], seconds: seconds,
                   since: since, mine: true, known: true)
    }

    @Test("The time that runs, as VoiceOver says it", arguments: [
        (0, "under a minute"), (59, "under a minute"), (60, "1 minute"), (2520, "42 minutes"), (3600, "1 hour"), (3960, "1 hour 6 minutes"),
        (7260, "2 hours 1 minute"),
    ])
    func running(_ seconds: Int, _ words: String) {
        #expect(ClockWords.running("Reading", seconds: seconds) == "Reading, running for \(words)")
    }

    @Test("Under the time: the category, since when, and where it is kept")
    func underTheTime() {
        #expect(ClockWords.line(Self.clock(0, category: "Fiction"), saysSince: false, isLocal: false) == "Fiction")
        #expect(ClockWords.line(Self.clock(0), saysSince: true, isLocal: false) == "No category · since 19:58")
        #expect(ClockWords.line(Self.clock(0, since: ""), saysSince: true, isLocal: true) == "No category · only on this device")
    }

    @Test("A clock running on another tracker")
    func elsewhere() {
        #expect(ClockWords.elsewhere(Self.clock(3960), starting: "Reading") == " is running (1h 06m). Starting Reading stops it and logs it.")
        #expect(ClockWords.elsewhere(Self.clock(2520), starting: "") == " is running (42m). Starting this one stops it and logs it.")
    }

    @Test("The foot's names")
    func foot() {
        #expect(ClockWords.categoryLabel("Reading", isRunning: false) == "Category for the next Reading session")
        #expect(ClockWords.categoryLabel("Reading", isRunning: true) == "Category of the running Reading session")
        #expect(ClockWords.pressLabel("Reading", isRunning: true, category: "Fiction") == "Stop Reading")
        #expect(ClockWords.pressLabel("Reading", isRunning: false, category: "Fiction") == "Start Reading, Fiction")
        #expect(ClockWords.pressLabel(nil, isRunning: false, category: "") == "Start this tracker")
    }

    @Test("What a discard and a kept stop say")
    func said() {
        #expect(ClockWords.discarded(seconds: 2520) == "Discarded the 42m session")
        #expect(ClockWords.kept(ConflictOption(value: "a", title: "Stopped at 20:30", description: "")) == "Kept the stop at 20:30")
        #expect(ClockWords.kept(ConflictOption(value: "a", title: "Stopped at ", description: "")) == "Kept the stop at that time")
    }
}
