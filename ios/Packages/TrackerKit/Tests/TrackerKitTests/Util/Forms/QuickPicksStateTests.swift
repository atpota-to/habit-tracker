// QuickPicksState against `src/screens/tracker/settings/PicksEditor.jsx`: the
// vectors of docs/ios/port/12-screens-trackers.md §10.5 item 3.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct QuickPicksStateTests {
    static let locale = FormsFixture.locale
    static let km = TrackerDraft(#"{"substrate":"number","inputMethod":"value","config":{"dimension":"distance","unitPick":"km","presets":[{"id":"a","value":"5"},{"id":"b","value":"10"}]}}"#)
    static let pages = TrackerDraft(#"{"substrate":"number","inputMethod":"value","config":{"unit":"pages","scale":1,"presets":[{"id":"a","value":"10"},{"id":"b","value":" "}]}}"#)

    static func words(_ d: TrackerDraft) -> [String] { QuickPicksState.picks(d, system: .metric, locale: locale).map(\.words) }

    static func add(_ typed: String, to d: TrackerDraft) -> (draft: TrackerDraft?, state: QuickPicksState) {
        var s = QuickPicksState()
        s.open()
        s.type(typed)
        let next = s.add(to: d, makeId: { "new" }, system: .metric, locale: locale)
        return (next, s)
    }

    @Test func theChips() {
        #expect(Self.words(Self.km) == ["5 km", "10 km"])
        // The same picks after switching to miles.
        #expect(Self.words(TrackerForm.setMeasure(Self.km, "distance", unit: "mi", system: .metric)) == ["3.11 mi", "6.21 mi"])
        // A blank one is left out.
        #expect(Self.words(Self.pages) == ["10 pages"])
        #expect(QuickPicksState.picks(Self.km, system: .metric, locale: Self.locale).first?.removeLabel == "Remove 5 km")
        #expect(QuickPicksState.unit(Self.km, system: .metric) == "km")
        #expect(QuickPicksState.unit(Self.pages, system: .metric) == "pages")
    }

    /// In order of size, rounded to the places shown; a comma is the point,
    /// but where it groups thousands as the viewer's language does.
    @Test func adding() {
        let added = Self.add("7,2561", to: Self.km)
        #expect(added.draft.map(Self.words) == ["5 km", "7.26 km", "10 km"])
        #expect(added.state.adding && added.state.text.isEmpty)
        #expect(Self.add("2.55", to: Self.pages).draft?.config.presets?.map(\.value) == ["2.6", "10"])
        #expect(Self.add("1,500", to: Self.pages).draft?.config.presets?.map(\.value) == ["10", "1500"])
    }

    @Test func whatStopsOne() {
        for typed in ["", "  ", "lots", "1e999"] {
            let r = Self.add(typed, to: Self.km)
            #expect(r.draft == nil && r.state.error == "Use a number, like 5.")
        }
        #expect(Self.add("5.001", to: Self.km).state.error == "5 km is already a quick pick.")
        #expect(Self.add("10", to: Self.pages).state.error == "10 is already a quick pick.")
        // Compared at the places shown: a pick typed in kilometres, read in miles.
        let miles = TrackerForm.setMeasure(Self.km, "distance", unit: "mi", system: .metric)
        #expect(Self.add("3.11", to: miles).state.error == "3.11 mi is already a quick pick.")
        var s = Self.add("5", to: Self.km).state
        s.type("6")
        #expect(s.error.isEmpty)
    }

    /// At 12 the field closes and Add goes.
    @Test func theMost() {
        var d = Self.pages
        d.config.presets = (1 ... 11).map { PresetRow(id: "\($0)", value: "\($0)") }
        #expect(QuickPicksState().offersAdd(d))
        let r = Self.add("40", to: d)
        #expect(r.draft?.config.presets?.count == 12 && !r.state.adding)
        #expect(r.draft.map { QuickPicksState().offersAdd($0) } == false)
        var open = QuickPicksState()
        open.open()
        #expect(!open.offersAdd(d))
        open.close()
        #expect(open == QuickPicksState())
    }

    @Test func removing() {
        let first = QuickPicksState.remove(0, from: Self.km)
        #expect(Self.words(first.draft) == ["10 km"] && first.focus == 0)
        let last = QuickPicksState.remove(1, from: Self.km)
        #expect(Self.words(last.draft) == ["5 km"] && last.focus == 0)
        #expect(QuickPicksState.remove(0, from: last.draft).focus == nil)
        #expect(QuickPicksState.remove(9, from: Self.km).draft == Self.km)
    }
}
