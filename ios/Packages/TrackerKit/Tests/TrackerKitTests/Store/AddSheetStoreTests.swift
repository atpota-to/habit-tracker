// A log made by a press in the sheet behind the plus, over the store (web
// D-73; docs/ios/port/11-screens-home-checkin.md §2.20; `scripts/check-add-sheet.mjs`,
// "the log itself"): what it writes and says, and what its Undo takes back.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AddSheetStoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }
    private static let today = "2026-10-18"

    private func own(_ rkey: String, _ value: JSONObject) async -> RepoRecord {
        if store.did == nil { await world.signIn() }
        let tracker = V.row("number", rkey, value)
        store.trackers.append(tracker)
        return tracker
    }
    private func water() async -> RepoRecord { await own("water", ["name": "Water", "inputMethod": "counter", "unit": "glasses"]) }
    private func stretch() async -> RepoRecord { await own("stretch", ["name": "Stretch", "inputMethod": "toggle"]) }

    /// The tile as the sheet draws it now.
    private func tile(_ tracker: RepoRecord) throws -> AddTile {
        try #require(AddSheet.tiles(trackers: store.trackers, entriesByTracker: store.entriesByTracker, config: nil, running: nil,
                                    now: world.clock.now(), cal: world.clock.cal, locale: world.clock.locale, device: { _ in nil })
            .first { $0.uri == tracker.uri })
    }
    private func day(_ tracker: RepoRecord) -> [Int?] {
        store.entries(for: tracker.uri).filter { $0.value["date"]?.stringValue == Self.today }.map(\.entry.value)
    }
    /// The toasts up, and not on their way out.
    private var up: [ToastCenter.Toast] { world.toasts.toasts.filter { !$0.leaving } }
    private func undo() throws { try #require(up.last?.action).perform() }

    @Test func aGlassAndAnother() async throws {
        let water = await water()
        #expect(try store.logNow(tile(water)) && day(water) == [1])
        #expect(up.map(\.message) == ["Added 1 to Water, 1 today"] && up[0].kind == .success && up[0].action?.label == "Undo")
        #expect(try store.logNow(tile(water)) && day(water) == [2])
        #expect(up.map(\.message) == ["Added 1 to Water, 2 glasses today"], "one toast, not two")
        try undo()
        #expect(day(water) == [1], "that one alone")
        #expect(world.queued.count == 1 && world.queued[0].record?["value"] == 1)
    }

    @Test func undoLeavesWhatCameSince() async throws {
        let water = await water()
        try store.logNow(tile(water))
        store.stepCounter(water)
        try undo()
        #expect(day(water) == [1])
        store.clearDay(water)
        try store.logNow(tile(water))
        try undo()
        #expect(day(water).isEmpty && world.queued.map(\.type) == [.delete], "the day's first leaves no zero behind")
        try undo()
        #expect(day(water).isEmpty, "nothing left to take back")
    }

    @Test func aYesOrNo() async throws {
        let stretch = await stretch(), asDrawn = try tile(stretch)
        #expect(store.logNow(asDrawn) && day(stretch) == [1] && up.map(\.message) == ["Stretch done"])
        // Ticked since the sheet was drawn: a press never takes it back.
        #expect(store.logNow(asDrawn) && day(stretch) == [1])
        #expect(up.map(\.message) == ["Stretch done"] && up[0].action == nil)
        // And drawn again it only opens.
        #expect(try tile(stretch).press == .sheet && !store.logNow(tile(stretch)) && day(stretch) == [1])

        store.clearDay(stretch)
        store.logNow(asDrawn)
        try undo()
        #expect(day(stretch).isEmpty)
        // One that said no says no again.
        store.logNumber(stretch, value: 0, note: "Sore")
        #expect(try store.logNow(tile(stretch)) && day(stretch) == [1])
        try undo()
        #expect(day(stretch) == [0] && store.entries(for: stretch.uri)[0].value["note"] == "Sore")
    }

    /// Another app's record of the day stays when a log of ours is undone (D-59).
    @Test func anotherAppsDayStays() async throws {
        let stretch = await stretch()
        let theirs = V.row("entry", "3ktheirs", ["tracker": .string(stretch.uri), "date": .string(Self.today), "value": 0])
        store.entriesByTracker[stretch.uri] = [theirs]
        #expect(try store.logNow(tile(stretch)) && day(stretch) == [1])
        try undo()
        #expect(day(stretch).first == 0, "it said no before")
        #expect(!world.queuedKeys.contains("delete entry/3ktheirs"))
    }

    @Test func whatIsRefusedSaysWhyAndNothingElse() async throws {
        let water = await water(), asDrawn = try tile(water)
        #expect(store.toggleArchive(water).ok)
        let before = up.count
        #expect(!store.logNow(asDrawn) && day(water).isEmpty)
        #expect(up.count == before + 1 || up.last?.message == "This tracker is archived. Unarchive it to log.")
        #expect(up.allSatisfy { !$0.message.hasPrefix("Added") })
        // One that has gone says nothing.
        store.trackers = []
        #expect(!store.logNow(asDrawn))
    }
}
