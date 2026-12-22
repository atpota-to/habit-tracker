// NewAreaDraft against `src/screens/trackers/NewArea.jsx`: the vectors of
// docs/ios/port/12-screens-trackers.md §3.2.

import Testing
@testable import TrackerKit

@Suite struct NewAreaDraftTests {
    static let water = AreasFixture.water

    static func opened(_ from: NewAreaDraft.From, trackers: [TrackerRef] = []) -> NewAreaDraft {
        var s = NewAreaDraft()
        s.from = from
        _ = s.press(trackers: trackers)
        return s
    }

    @Test func whatItStartsFrom() {
        let s = NewAreaDraft()
        #expect(s.step == .from && s.from == .empty)
        #expect(NewAreaDraft.choices.map(\.title) == [
            "Start empty", "Training", "Writing", "Art", "Engineering", "Family", "Study", "Garden", "Farm", "Kitchen", "Music", "Reading",
            "Film and TV", "Listening", "Tasting", "Games", "Running", "Cycling",
        ])
        #expect(NewAreaDraft.choices[0].description == nil && NewAreaDraft.choices[1].description == "Workouts, runs and recovery")
        #expect(NewAreaDraft.choices[17].description == "Rides, recovery and bike upkeep")
        #expect(NewAreaDraft.choices[16].id == .template("running"))
    }

    @Test func startingEmpty() {
        var s = NewAreaDraft()
        // Choosing only chooses.
        s.from = .template("running")
        #expect(s.step == .from && s.name.isEmpty)
        s.from = .empty
        #expect(s.press(trackers: []) == .moved(.name))
        #expect(s.step == .area && s.rows.isEmpty && s.error == nil)
        #expect(s.press(trackers: []) == .stopped)
        #expect(s.error == "Give the area a name")
        s.name = "  Body  "
        #expect(s.error == nil && s.press(trackers: []) == .make(.create(name: "Body")))
        #expect(s.isMaking && s.press(trackers: []) == .busy)
        // With no account nothing happens, and it stays as it was.
        s.finished()
        #expect(!s.isMaking && s.step == .area && s.name == "  Body  ")
    }

    /// A template fills the name and the checklist, every row ticked; one you
    /// have already joins.
    @Test func fromATemplate() {
        var s = NewAreaDraft()
        s.from = .template("farmer")
        #expect(s.press(trackers: [Self.water]) == .moved(.back))
        #expect(s.name == "Farm" && !s.rows.isEmpty && s.rows.allSatisfy(\.checked))
        #expect(s.rows.compactMap(\.description) == ["You have Water: it joins the area."])
        let first = s.rows[0].presetId
        s.tick(first, false)
        guard case .make(.seed(let name, let rows)) = s.press(trackers: []) else { return #expect(Bool(false)) }
        #expect(name == "Farm" && rows.map(\.checked) == [false] + rows.dropFirst().map { _ in true })
        // Its rows are inert while it is made.
        s.tick(first, true)
        #expect(!s.rows[0].checked && s.back() == nil)
    }

    /// §3.2's vectors, over the harness's own trackers.
    @Test func oneYouHaveJoins() throws {
        func joins(_ id: String, _ account: PreviewAccount) -> [String] {
            Self.opened(.template(id), trackers: account.trackers).rows.compactMap(\.description)
        }
        let alex = try PreviewAccount()
        #expect(joins("farmer", alex) == ["You have Water: it joins the area."] && joins("cook", alex) == ["You have Water: it joins the area."])
        #expect(joins("gardener", alex) == ["You have Garden log: it joins the area."])
        for id in ["artist", "cinephile", "musiclover"] { #expect(joins(id, alex) == ["You have Mood: it joins the area."]) }
        let sporty = try PreviewAccount("workouts")
        #expect(joins("running", sporty) == ["You have Running: it joins the area."])
        #expect(joins("cycling", sporty) == ["You have Cycling: it joins the area."])
    }

    /// Back keeps the name and the ticks for the same choice; another makes
    /// them again.
    @Test func goingBack() {
        var s = Self.opened(.template("running"))
        s.name = "Miles"
        s.tick(s.rows[1].presetId, false)
        #expect(s.back() == .choice && s.step == .from && s.back() == nil)
        #expect(s.press(trackers: []) == .moved(.back))
        #expect(s.name == "Miles" && !s.rows[1].checked)
        _ = s.back()
        s.from = .template("cycling")
        _ = s.press(trackers: [])
        #expect(s.name == "Cycling" && s.rows.allSatisfy(\.checked))
        _ = s.back()
        s.from = .empty
        _ = s.press(trackers: [])
        #expect(s.name.isEmpty && s.rows.isEmpty && s.seeded == .empty)
    }

    /// Nothing ticked is still an area, with its name.
    @Test func nothingTicked() {
        var s = Self.opened(.template("reader"))
        for row in s.rows { s.tick(row.presetId, false) }
        s.tick("no-such-preset", true)
        guard case .make(.seed(_, let rows)) = s.press(trackers: []) else { return #expect(Bool(false)) }
        #expect(!rows.isEmpty && rows.allSatisfy { !$0.checked })
        // A blank name stops it, on a template too.
        var blank = Self.opened(.template("reader"))
        blank.name = " \n "
        #expect(blank.press(trackers: []) == .stopped && blank.tried)
    }

    /// A template this app hasn't got is an empty start.
    @Test func anUnknownTemplate() {
        let s = Self.opened(.template("gone"))
        #expect(s.from == .empty && s.seeded == .empty && s.name.isEmpty)
    }

    @Test func aLongName() {
        var s = Self.opened(.empty)
        s.name = String(repeating: "é", count: 150)
        #expect(s.cleanName.count == 100)
        s.name = String(repeating: "a", count: 99) + " b"
        #expect(s.cleanName == String(repeating: "a", count: 99))
    }
}
