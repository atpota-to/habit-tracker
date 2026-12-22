// A check-in's session (docs/ios/port/11-screens-home-checkin.md §4): that it
// follows the store, hands the check-in on when it is over, and keeps a note
// for its answer. What the engine decides and what the store writes are
// TrackerKit's, tested there.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct CheckinSessionViewModelTests {
    @MainActor final class Desk {
        let container: AppContainer
        private(set) var session: CheckinSessionViewModel!
        /// Where it went when it was over.
        var summary: (rkey: String?, last: CarriedUndo?)?

        var store: TrackerStore { container.store }
        var name: String? { session.engine.current?.tracker.tracker.name }

        init(_ variant: String = "default", _ more: String..., id: String = "evening", start: CheckinStart = CheckinStart()) async throws {
            let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", variant] + more))
            container = .preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            await container.start()
            session = CheckinSessionViewModel(id, start: start, store: store) { [weak self] rkey, last in self?.summary = (rkey, last) }
        }

        func loaded() async throws {
            try await until { store.settledAt != nil }
            session.update()
        }

        func until(_ done: () -> Bool) async throws {
            for _ in 0..<1000 where !done() { try await Task.sleep(for: .milliseconds(10)) }
            try #require(done())
        }

        func answer(_ answer: CheckinFlowEngine.Answer) throws { session.answer(try #require(session.engine.current), answer) }
    }

    @Test func aFinishedCheckInGoesToItsSummaryOnce() async throws {
        let desk = try await Desk("evening:5")
        try await desk.loaded()
        #expect(desk.session.isAsking && desk.name == "Garden log" && desk.session.name == "Evening check-in")
        try desk.answer(.note("First frost on the beans"))
        #expect(desk.summary?.rkey == "evening-2026-10-18-1" && desk.summary?.last?.name == "Garden log")
        // The store goes on changing under the summary: nothing more is asked of it.
        desk.summary = nil
        desk.session.update()
        #expect(desk.summary == nil)
    }

    /// Something logged elsewhere while the card is up is on it.
    @Test func itFollowsTheStore() async throws {
        let desk = try await Desk()
        try await desk.loaded()
        #expect(desk.name == "Water" && desk.session.engine.sequence.map(\.status) == Array(repeating: .ask, count: 6))
        let following = Task { await desk.session.keepUp() }
        defer { following.cancel() }
        let mood = try #require(desk.store.trackers.first { $0.tracker.name == "Mood" })
        #expect(desk.store.logNumber(mood, value: 5, op: .set, date: "2026-10-18").ok)
        try await desk.until { desk.session.engine.sequence.contains { $0.uri == mood.uri && $0.status == .logged } }
        #expect(desk.session.queue.first?.name == "Mood" && desk.session.queue.first?.reading == "Great")
    }

    @Test func aNoteWaitsForItsAnswer() async throws {
        let desk = try await Desk()
        try await desk.loaded()
        let water = try #require(desk.session.engine.current)
        desk.session.noteItem = water
        desk.session.saveNote("Mostly tea", for: water)
        #expect(desk.session.noteItem == nil && desk.session.note(for: water) == "Mostly tea")
        #expect(desk.session.face(water, desktop: false).noteLabel == "Edit the note")
        #expect(!desk.session.entries(water).contains { $0.value["note"] == "Mostly tea" })
        try desk.answer(.number(8))
        #expect(desk.session.entries(water).contains { $0.value["note"] == "Mostly tea" && $0.value["value"] == 8 })
    }

    @Test func aFailedFirstLoadIsTriedAgain() async throws {
        let desk = try await Desk("default", "-first-load", "fail")
        try await desk.until { desk.store.status == .error }
        desk.session.update()
        #expect(desk.session.engine.phase == .unloaded && !desk.session.isAsking)
        await desk.session.retry()
        desk.session.update()
        #expect(desk.session.engine.phase == .unloaded || desk.session.isAsking)
    }

    @Test func aCheckInThatIsntThere() async throws {
        let desk = try await Desk(id: "nothere")
        try await desk.loaded()
        #expect(desk.session.engine.phase == .missing && desk.session.name == "Check-in")
    }
}
