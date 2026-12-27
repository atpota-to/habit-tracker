// One of your boards: `src/screens/boards/DashboardView.jsx`,
// `ArrangeList.jsx`, `BoardControls.jsx`, `BoardSheets.jsx` and `undoToast.js`
// (docs/ios/port/12-screens-trackers.md §5.2, §5.3, §5.5, §13).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct BoardChartsStateTests {
    typealias D = DashboardTests
    static func chart(_ rkey: String, _ title: String?, _ tracker: TrackerRef) -> WidgetRef {
        let w = D.widget("bar", D.weekly, title: title, tracker: tracker.uri)
        return RepoRecord(uri: "at://w/\(rkey)", rkey: rkey, collection: w.collection, value: w.value)
    }
    static let charts = [chart("1", "Weekly km", D.run), chart("2", nil, D.mood), chart("3", nil, D.water)]
    static let trackers = [D.run, D.mood]
    static let order = ["at://w/1", "at://w/2", "at://w/3"]

    @Test func search() {
        func found(_ q: String) -> [String] {
            BoardChartsState.search(Self.charts, query: q, trackers: Self.trackers).map(\.rkey)
        }
        #expect(found("") == ["1", "2", "3"] && found("  ") == ["1", "2", "3"])
        #expect(found(" WEEK") == ["1"] && found("run") == ["1"] && found("mood") == ["2"])
        // A deleted tracker has no name to find.
        #expect(found("water").isEmpty)
        #expect(BoardChartsState.emptyTitle(D.boards[0]) == "No charts on Garden yet")
        #expect(BoardChartsState.noMatchText(query: " tea ", D.boards[0]) == "Nothing called “tea” on Garden.")
    }

    /// A drag goes any distance; one that lands where it stood writes nothing.
    @Test func dropping() {
        var state = BoardChartsState(boardUri: D.boards[0].uri)
        let last = state.drop("at://w/1", before: nil, heading: "Weekly km", order: Self.order)
        #expect(last == ["at://w/2", "at://w/3", "at://w/1"] && state.said == "Weekly km moved to 3 of 3.")
        let up = state.drop("at://w/3", before: "at://w/1", heading: "Water", order: Self.order)
        #expect(up == ["at://w/3", "at://w/1", "at://w/2"] && state.said == "Water moved to 1 of 3.")
        for (uri, next) in [("at://w/1", "at://w/2"), ("at://w/3", nil), ("at://w/1", "at://w/1"), ("at://w/9", nil)] as [(String, String?)] {
            #expect(state.drop(uri, before: next, heading: "X", order: Self.order) == nil)
        }
        #expect(state.said == "Water moved to 1 of 3.")
    }

    @Test func arranging() {
        var state = BoardChartsState(boardUri: D.boards[0].uri)
        state.toggleArrange(charts: 1, query: "")
        #expect(!state.arranging)
        state.toggleArrange(charts: 3, query: "km")
        #expect(!state.arranging)
        state.toggleArrange(charts: 3, query: " ")
        #expect(state.arranging)

        let none = state.move("at://w/1", by: -1, heading: "Weekly km", order: Self.order)
        #expect(none == nil && state.said.isEmpty)
        let next = state.move("at://w/1", by: 1, heading: "Weekly km", order: Self.order)
        #expect(next == ["at://w/2", "at://w/1", "at://w/3"] && state.said == "Weekly km moved to 2 of 3.")
        let gone = state.move("at://w/9", by: 1, heading: "X", order: Self.order)
        #expect(gone == nil)

        state.keepArranging(charts: 3, query: "")
        #expect(state.arranging)
        state.keepArranging(charts: 1, query: "")
        #expect(!state.arranging)
        state.toggleArrange(charts: 3, query: "")
        #expect(state.arranging && state.said.isEmpty)
        state.toggleArrange(charts: 3, query: "")
        #expect(!state.arranging)

        // Another board starts over; the same one doesn't.
        state.toggleArrange(charts: 3, query: "")
        state.show(D.boards[0].uri)
        #expect(state.arranging)
        state.show(D.boards[1].uri)
        #expect(state == BoardChartsState(boardUri: D.boards[1].uri))
    }

    @Test func aRowInArrange() {
        let tile = DashboardTests().tile(Self.charts[0], D.run)
        #expect(BoardChartsState.arrangeMeta(tile, tracker: D.run) == tile.kindWord)
        #expect(BoardChartsState.arrangeMeta(tile, tracker: nil) == "\(tile.kindWord) · Tracker deleted")
    }

    @Test func removingAChartAndItsUndo() {
        var state = BoardChartsState(boardUri: D.boards[0].uri)
        state.sheet.open(Self.charts[1], on: D.boards[0], trackers: Self.trackers)
        let removed = state.remove(Self.charts[1], heading: "Mood", order: Self.order, drawn: ["at://w/2", "at://w/3"])
        #expect(!state.sheet.isOpen && removed.toast == "Removed Mood" && removed.index == 1 && removed.at == 0)
        #expect(removed.fields == ["tracker": .string(D.mood.uri), "type": "bar", "config": .object(D.weekly)])
        #expect(removed.restored(["at://w/1", "at://w/3", "at://w/4"], uri: "at://w/4") == ["at://w/1", "at://w/4", "at://w/3"])

        #expect(BoardChartsState.focus(after: 0, drawn: ["at://w/3"]) == "at://w/3")
        #expect(BoardChartsState.focus(after: 1, drawn: ["at://w/3"]) == "at://w/3")
        #expect(BoardChartsState.focus(after: 0, drawn: []) == nil)
    }

    @Test func aFullBoardSaysSo() {
        #expect(BoardChartsState.fullWords(charts: Dashboard.boardMaxCharts - 1) == nil)
        #expect(BoardChartsState.fullWords(charts: Dashboard.boardMaxCharts)
            == "A board holds 100 charts. Remove one to add another.")
    }

    @Test func oneUndoAtATime() {
        var undo = HeldUndo()
        let none = undo.drop(), first = undo.hold(4), same = undo.hold(4), second = undo.hold(5)
        #expect(none == nil && first == nil && same == nil && second == 4)
        let last = undo.drop()
        #expect(last == 5 && undo.toast == nil && HeldUndo.ttl == .seconds(6))
    }

    @Test func namingABoard() {
        var new = BoardNameState()
        #expect(new.title == "New board" && new.saveLabel == "Make the board" && new.privacyNote != nil)
        #expect(new.error(D.boards).isEmpty)
        let blank = new.save(D.boards)
        #expect(blank == nil && new.error(D.boards) == "Give the board a name." && !new.busy)
        new.name = " Garden "
        #expect(!new.error(D.boards).isEmpty)
        new.name = " Strength block "
        let made = new.save(D.boards), twice = new.save(D.boards)
        #expect(made == .create(title: "Strength block") && twice == nil && new.busy)
        new.finish()
        #expect(!new.busy)

        var rename = BoardNameState(renaming: D.boards[0])
        #expect(rename.name == "Garden" && rename.title == "Rename the board" && rename.saveLabel == "Save"
            && rename.privacyNote == nil)
        // Its own name is no clash.
        let kept = rename.save(D.boards)
        #expect(kept == .rename(D.boards[0], title: "Garden"))
    }
}
