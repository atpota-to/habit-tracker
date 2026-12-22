// Add a chart to a board, or change one: `src/screens/boards/ChartSheet.jsx`
// (docs/ios/port/12-screens-trackers.md §5.6, §13).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChartSheetStateTests {
    typealias D = DashboardTests
    static let board = D.boards[0]
    static let all = [D.old, D.pulse, D.kitchen, D.run, D.reading]

    private func save(_ sheet: inout ChartSheetState, _ trackers: [TrackerRef] = all) -> ChartSheetState.Write? {
        sheet.save(on: Self.board, trackers: trackers, viewer: D.metric, now: D.now, cal: D.cal)
    }

    @Test func openingToAdd() {
        var sheet = ChartSheetState()
        sheet.open(nil, on: Self.board, trackers: Self.all)
        #expect(sheet.isOpen && !sheet.isEditing && sheet.title == "Add a chart")
        // The first by name this board can chart, never the archived one.
        #expect(sheet.draft.trackerUri == D.reading.uri)
        #expect(sheet.draft == Dashboard.defaultDraft(D.reading))
        // The one in a space sorts first, and can't go on this board.
        var other = ChartSheetState()
        other.open(nil, on: Self.board, trackers: [D.pulse, D.run])
        #expect(Dashboard.chartPickList([D.pulse, D.run]).first == D.pulse && other.draft.trackerUri == D.run.uri)
        #expect(sheet.refusal(on: Self.board, trackers: Self.all).isEmpty)
        #expect(ChartSheetState.description(Self.board) == "On Garden" && ChartSheetState.description(nil) == nil)

        // Open already on the same chart, it keeps what was typed.
        sheet.draft.title = "Weekly km"
        sheet.open(nil, on: Self.board, trackers: Self.all)
        #expect(sheet.draft.title == "Weekly km")
        sheet.close()
        #expect(!sheet.isOpen && sheet.draft.title == "Weekly km")
        sheet.open(nil, on: Self.board, trackers: Self.all)
        #expect(sheet.draft.title.isEmpty)
    }

    @Test func anotherTrackerKeepsATypedName() {
        var sheet = ChartSheetState()
        sheet.open(nil, on: Self.board, trackers: Self.all)
        sheet.draft.title = "Mine"
        sheet.pickTracker(D.run.uri, trackers: Self.all)
        var want = Dashboard.defaultDraft(D.run)
        want.title = "Mine"
        #expect(sheet.draft == want)
        sheet.pickTracker(D.pulse.uri, trackers: Self.all)
        #expect(sheet.refusal(on: Self.board, trackers: Self.all)
            == "Resting pulse is in a private space. Charts of private trackers can’t go on a board yet.")
        let held = save(&sheet)
        #expect(held == nil && !sheet.busy)
        sheet.pickTracker("at://nowhere", trackers: Self.all)
        #expect(sheet.refusal(on: Self.board, trackers: Self.all) == "Pick a tracker to chart.")
        let none = save(&sheet)
        #expect(none == nil)
    }

    @Test func onlyASpaceTrackerIsStillOffered() {
        // Listed first with the reason, when nothing else can be charted.
        var sheet = ChartSheetState()
        sheet.open(nil, on: Self.board, trackers: [D.pulse])
        #expect(sheet.draft.trackerUri == D.pulse.uri && !sheet.refusal(on: Self.board, trackers: [D.pulse]).isEmpty)
        #expect(ChartSheetState.trackerOptions([D.pulse, D.run]).map(\.label) == ["Resting pulse (private space)", "Run"])
        #expect(ChartSheetState.emptyWords([D.pulse]) == nil)
    }

    @Test func nothingToChart() {
        #expect(ChartSheetState.emptyWords([D.kitchen])
            == "No tracker can be charted yet. Make one that logs a number, a time, a note or a row, and chart it here.")
        #expect(ChartSheetState.emptyWords([]) == ChartSheetState.emptyWords([D.kitchen]))
        #expect(ChartSheetState.emptyWords([D.old]) == "Every tracker is archived. Unarchive one to chart it.")
        #expect(ChartSheetState.emptyWords([D.old, D.kitchen])
            == "Your trackers that log a number, a time, a note or a row are archived. Unarchive one to chart it.")
        var sheet = ChartSheetState()
        sheet.open(nil, on: Self.board, trackers: [])
        #expect(sheet.refusal(on: Self.board, trackers: []).isEmpty)
        let none = save(&sheet, [])
        #expect(none == nil)
    }

    @Test func savingANewOne() {
        var sheet = ChartSheetState()
        sheet.open(nil, on: Self.board, trackers: Self.all)
        sheet.pickTracker(D.run.uri, trackers: Self.all)
        sheet.draft.title = " Weekly km "
        let write = save(&sheet)
        let fields = Dashboard.draftFields(sheet.draft, tracker: D.run, viewer: D.metric, now: D.now, cal: D.cal).values
        #expect(write == .create(fields: fields) && fields["title"] == "Weekly km" && sheet.busy)
        let twice = save(&sheet)
        #expect(twice == nil)
        sheet.failed()
        #expect(!sheet.busy && sheet.isOpen && sheet.error == "That didn’t save. Try again.")
        let again = save(&sheet)
        #expect(again == write && sheet.error.isEmpty)
        // The store said why itself: the sheet stays.
        sheet.finish(saved: false)
        #expect(sheet.isOpen && !sheet.busy)
        _ = save(&sheet)
        sheet.finish(saved: true)
        #expect(!sheet.isOpen && !sheet.busy)
    }

    @Test func changingOne() {
        let chart = D.widget("bar", D.weekly, title: "Weekly km", tracker: D.run.uri)
        var sheet = ChartSheetState()
        sheet.open(chart, on: Self.board, trackers: Self.all)
        #expect(sheet.isEditing && sheet.title == "Change the chart")
        #expect(sheet.draft == Dashboard.draftFromWidget(chart, tracker: D.run))
        sheet.draft.title = ""
        guard case .update(let widget, let patch)? = save(&sheet) else { return #expect(Bool(false), "an update") }
        #expect(widget == chart && patch.changes["title"] == .set(""))
        sheet.finish(saved: true)

        // Another chart over it opens on that one.
        let other = D.widget("line", tracker: D.reading.uri)
        var next = sheet
        next.open(other, on: Self.board, trackers: Self.all)
        #expect(next.draft.trackerUri == D.reading.uri)
    }

    @Test func theGoalLineIsOfferedWhereThereIsOne() {
        var sheet = ChartSheetState()
        sheet.open(nil, on: Self.board, trackers: Self.all)
        func offers(_ t: TrackerRef?) -> Bool {
            sheet.offersGoalLine(t, entries: [], viewer: D.metric, now: D.now, cal: D.cal)
        }
        for (type, want) in [(.line, true), (.area, true), (.bar, true), (.heatmap, false), (.stat, false)] as [(ChartType, Bool)] {
            sheet.draft.type = type
            #expect(offers(D.run) == want)
        }
        sheet.draft.type = .bar
        #expect(!offers(D.weight) && !offers(nil))
    }

    @Test func sharingIsOfTheSavedChart() {
        let open = D.tracker("number", "Run", D.run.value.merging(["visibility": "public"]) { $1 })
        let off = D.tracker("number", "Sleep", ["visibility": "unlisted", "inputMethod": "value"])
        func sheet(_ t: TrackerRef) -> ChartSheetState {
            var sheet = ChartSheetState()
            sheet.open(D.widget("bar", D.weekly, tracker: t.uri), on: Self.board, trackers: [open, off, D.pulse])
            return sheet
        }
        let trackers = [open, off, D.pulse]
        var state = sheet(open)
        #expect(state.share(trackers: trackers, savedCanPost: true) == .ready)
        #expect(state.share(trackers: trackers, savedCanPost: false) == .hidden)
        state.draft.rangeDays = 30
        #expect(state.share(trackers: trackers, savedCanPost: true) == .held)
        #expect(ChartSheetState.saveFirst == "Save the chart first, then share it.")
        #expect(sheet(off).share(trackers: trackers, savedCanPost: false)
            == .locked("Sleep is off your profile, so this chart isn’t shared to Bluesky."))
        #expect(sheet(D.pulse).share(trackers: trackers, savedCanPost: false) == .hidden)
        #expect(sheet(open).share(trackers: [], savedCanPost: true) == .hidden)
        #expect(ChartSheetState().share(trackers: trackers, savedCanPost: true) == .hidden)
    }
}
