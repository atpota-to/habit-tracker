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
            "Start empty", "Training", "Health", "Mind", "Reading", "Film and TV", "Listening", "Writing", "Art", "Music", "Study", "Work",
            "Money", "Home", "Family", "Garden", "Farm", "Kitchen", "Tasting", "Outdoors", "Pets", "Games", "Online", "Cutting back",
            "Running", "Cycling",
        ])
        #expect(NewAreaDraft.choices[0].description == nil && NewAreaDraft.choices[1].description == "Runs, rides and strength work")
        #expect(NewAreaDraft.choices[25].description == "Rides, recovery and bike upkeep")
        #expect(NewAreaDraft.choices[24].id == .template("running"))
    }

    @Test func startingEmpty() {
        var s = NewAreaDraft()
        // Choosing only chooses.
        s.from = .template("running")
        #expect(s.step == .from && s.name.isEmpty)
        s.from = .empty
        #expect(s.press(trackers: []) == .moved(.name))
        #expect(s.step == .area && s.rows.isEmpty && s.error == nil)
        #expect(s.press(trackers: []) == .stopped(.name))
        #expect(s.error == "Give the area a name")
        s.name = "  Body  "
        #expect(s.error == nil && s.press(trackers: []) == .make(.create(name: "Body")))
        #expect(s.isMaking && s.press(trackers: []) == .busy)
        // With no account nothing happens, and it stays as it was.
        s.finished()
        #expect(!s.isMaking && s.step == .area && s.name == "  Body  ")
    }

    /// A template fills the name and the checklist, its starter rows ticked
    /// (D-60: the farm's first three of six); one you have already joins.
    @Test func fromATemplate() {
        var s = NewAreaDraft()
        s.from = .template("farmer")
        #expect(s.press(trackers: [AreasFixture.tracker(.number, "3ke", "Eggs")]) == .moved(.back))
        #expect(s.name == "Farm" && s.rows.map(\.checked) == [true, true, true, true, false, false])
        #expect(s.rows.compactMap(\.description) == ["You have Eggs: it joins the area."])
        let first = s.rows[0].presetId
        s.tick(first, false)
        guard case .make(.seed(let name, let rows)) = s.press(trackers: []) else { return #expect(Bool(false)) }
        #expect(name == "Farm" && rows.map(\.checked) == [false, true, true, true, false, false])
        // Its rows are inert while it is made.
        s.tick(first, true)
        #expect(!s.rows[0].checked && s.back() == nil)
    }

    /// The health ones, and a Public workout's heart rate, are picked first
    /// (D-35).
    @Test func whoCanSeeThem() throws {
        var s = Self.opened(.template("cycling"))
        #expect(s.picks.map(\.name) == ["Cycling’s heart rate", "Resting heart rate", "Sleep"] && s.pickNote.isEmpty)
        s.name = ""
        #expect(s.press(trackers: []) == .stopped(.name))
        s.name = "Cycling"
        #expect(s.press(trackers: []) == .stopped(.pick("workout-ride:heart")) && s.pickNote == "Pick who can see each one to go on.")
        s.pick(s.picks[0], .public)
        s.pick(s.picks[1], .unlisted)
        #expect(s.press(trackers: []) == .stopped(.pick("gen-sleep:visibility")) && s.pickNote == "Pick who can see Sleep to go on.")
        // One left out isn't asked about.
        var without = s
        without.tick("gen-sleep", false)
        guard case .make = without.press(trackers: []) else { return #expect(Bool(false)) }
        s.pick(s.picks[2], .unlisted)
        #expect(s.pickNote.isEmpty)
        guard case .make(.seed(_, let rows)) = s.press(trackers: []) else { return #expect(Bool(false)) }
        #expect(rows.map(\.visibility) == [nil, .unlisted, .unlisted, nil] && rows[0].heart == .public)
        // Heart rate only where the workout would be Public.
        var off = NewAreaDraft()
        off.from = .template("cycling")
        _ = off.press(trackers: [], starts: .unlisted)
        #expect(off.picks.map(\.name) == ["Resting heart rate", "Sleep"])
    }

    /// §3.2's vectors, over the harness's own trackers.
    @Test func oneYouHaveJoins() throws {
        func joins(_ id: String, _ account: PreviewAccount) -> [String] {
            Self.opened(.template(id), trackers: account.trackers).rows.compactMap(\.description)
        }
        let alex = try PreviewAccount()
        #expect(joins("health", alex) == ["You have Water: it joins the area.", "You have Weight: it joins the area."])
        #expect(joins("gardener", alex) == ["You have Garden log: it joins the area."])
        #expect(joins("mind", alex) == ["You have Mood: it joins the area."])
        // Water and Mood are Health's and Mind's alone now (D-60).
        for id in ["farmer", "cook", "artist", "cinephile", "musiclover"] { #expect(joins(id, alex).isEmpty, "\(id)") }
        let sporty = try PreviewAccount("workouts")
        #expect(joins("athlete", sporty) == ["You have Running: it joins the area.", "You have Cycling: it joins the area."])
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
        #expect(blank.press(trackers: []) == .stopped(.name) && blank.tried)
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
