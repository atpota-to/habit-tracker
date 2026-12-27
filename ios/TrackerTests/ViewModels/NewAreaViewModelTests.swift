// New area over the store (docs/ios/port/12-screens-trackers.md §3.2;
// `NewArea.jsx`): what a press writes, and where focus goes. The steps and
// their words are `NewAreaDraft`'s, tested in TrackerKit.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct NewAreaViewModelTests {
    typealias Desk = TrackersViewModelTests.Desk

    /// The sheet over the fixture's account, and the areas it made.
    @MainActor final class Sheet {
        let desk: Desk
        let model = NewAreaViewModel()
        private(set) var made: [FolderRef] = []

        init(_ variant: String = "default") async throws {
            desk = try await Desk(variant)
            model.bind(store: desk.store) { [weak self] in self?.made.append($0) }
        }

        func names(_ folder: FolderRef) -> [String] {
            desk.store.areaMembers(of: folder).members.compactMap { $0.record?.tracker.name }
        }
    }

    @Test func anEmptyOne() async throws {
        let sheet = try await Sheet()
        sheet.model.press()
        #expect(sheet.model.draft.step == .area && sheet.model.focus?.on == .name)
        let first = try #require(sheet.model.focus)
        // Nameless, it says so and goes back to the name.
        sheet.model.press()
        #expect(sheet.model.draft.error == NewAreaDraft.blankName && sheet.model.focus?.on == .name && sheet.model.focus != first)
        sheet.model.draft.name = "  Winter "
        sheet.model.press()
        try await sheet.desk.until { !sheet.made.isEmpty }
        let area = try #require(sheet.made.first)
        #expect(area.value["name"] == "Winter" && sheet.names(area).isEmpty && !sheet.model.draft.isMaking)
        #expect(sheet.desk.store.folders.contains { $0.uri == area.uri })
    }

    /// Water is one you have: it joins the area and isn't made twice.
    @Test func oneFromATemplate() async throws {
        let sheet = try await Sheet(), before = sheet.desk.store.trackers.count
        let farm = try #require(NewAreaDraft.choices.first { $0.title == "Farm" })
        sheet.model.draft.from = farm.id
        sheet.model.press()
        #expect(sheet.model.draft.name == "Farm" && sheet.model.focus?.on == .back)
        let rows = sheet.model.draft.rows, unticked = try #require(rows.first { $0.existing == nil })
        sheet.model.draft.tick(unticked.presetId, false)
        sheet.model.press()
        try await sheet.desk.until { !sheet.made.isEmpty }
        let area = try #require(sheet.made.first)
        #expect(sheet.names(area).count == rows.count - 1 && sheet.names(area).contains("Water"))
        #expect(sheet.desk.store.trackers.count == before + rows.count - 2)
        #expect(sheet.desk.store.trackers.count { $0.tracker.name == "Water" } == 1)
        #expect(sheet.desk.toasts.isEmpty, "its page is the confirmation")
    }

    /// Running's Sleep and Resting heart rate, and the run's own heart rate,
    /// have no default (D-34): the press goes to the first, and nothing is made
    /// until each is picked.
    @Test func itsHealthTrackersAsk() async throws {
        let sheet = try await Sheet("first-run")
        sheet.model.draft.from = try #require(NewAreaDraft.choices.first { $0.title == "Running" }).id
        sheet.model.press()
        let picks = sheet.model.draft.picks
        #expect(!picks.isEmpty && picks.allSatisfy { $0.value == nil } && sheet.model.draft.pickNote.isEmpty)
        sheet.model.press()
        #expect(sheet.model.focus?.on == .pick(try #require(picks.first).id) && !sheet.model.draft.pickNote.isEmpty)
        #expect(sheet.made.isEmpty && sheet.desk.store.trackers.isEmpty)
        for pick in picks { sheet.model.draft.pick(pick, .unlisted) }
        sheet.model.press()
        try await sheet.desk.until { !sheet.made.isEmpty }
        let made = sheet.desk.store.trackers
        #expect(made.first { $0.tracker.name == "Sleep" }?.tracker.visibility == .unlisted)
        #expect(made.first { $0.tracker.name == "Running" }?.tracker.visibility == .public)
    }

    @Test func backGoesToTheChoice() async throws {
        let sheet = try await Sheet()
        sheet.model.press()
        sheet.model.back()
        #expect(sheet.model.draft.step == .from && sheet.model.focus?.on == .choice)
    }
}
