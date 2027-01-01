// The Trackers tab's own state: `src/screens/trackers/useTrackersView.js`,
// `Board.jsx` and `src/hooks/useDashboardBoard.js`
// (docs/ios/port/12-screens-trackers.md §1.3, §1.6, §4.5, §4.6, §13).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackersViewStateTests {
    typealias D = DashboardTests
    static let loaded = LoadFacts(status: .ready, loadedAt: D.now, settledAt: D.now)
    static let loading = LoadFacts(status: .loading, loadedAt: nil, settledAt: nil)

    @Test func whatTheSceneKept() {
        #expect(TrackersViewState(storedMode: nil, storedGrouping: nil, storedBoard: nil) == TrackersViewState())
        #expect(TrackersViewState(storedMode: "grid", storedGrouping: "colour", storedBoard: "") == TrackersViewState())
        let kept = TrackersViewState(storedMode: "board", storedGrouping: "folder", storedBoard: "b2")
        #expect(kept.mode == .board && kept.grouping == .folder && kept.boardKey == "b2" && kept.week == .this)
        #expect(TrackersViewState().boardKey == Dashboard.defaultBoard)
        // The place opens on its board (web D-39); a scene that was on the list keeps it.
        #expect(TrackersViewState().mode == .board)
        #expect(TrackersViewState(storedMode: "list", storedGrouping: nil, storedBoard: nil).mode == .list)
        // And grouped by area (web D-53, C-320); a scene that chose by check-in keeps that.
        #expect(TrackersViewState().grouping == .folder)
        #expect(TrackersViewState(storedMode: nil, storedGrouping: "checkin", storedBoard: nil).grouping == .checkin)
        #expect(TrackersViewState(storedMode: "list", storedGrouping: "colour", storedBoard: nil).grouping == .folder)
    }

    /// How Trackers is grouped until you choose, what an address asks for and
    /// the select's words, against `src/utils/boardGroups.js`'s own answers
    /// (`trackers-grouping.json`, written by
    /// `ios/Tools/export-trackerkit-data.mjs`; web D-53, C-320).
    @Test func groupedByAreaUntilYouChoose() throws {
        typealias Grouping = TrackersViewState.Grouping
        let fixture = try #require(try TrackerJSON.decode(Fixtures.data("trackers-grouping.json")).objectValue)
        func rows(_ key: String) throws -> [JSONObject] {
            let list = (fixture[key]?.arrayValue ?? []).compactMap(\.objectValue)
            try #require(!list.isEmpty, "\(key)")
            return list
        }

        #expect(Grouping.start.rawValue == fixture["default"]?.stringValue)
        #expect(TrackersViewState().grouping == Grouping.start)

        let choices = try rows("choices")
        #expect(Grouping.choices.map(\.rawValue) == choices.map { $0["value"]?.stringValue })
        #expect(Grouping.choices.map(\.label) == choices.map { $0["label"]?.stringValue })
        #expect(Grouping.choices.map(\.phrase) == choices.map { $0["phrase"]?.stringValue })
        #expect(Grouping.choices.first == Grouping.start && Set(Grouping.choices) == Set(Grouping.allCases))

        for row in try rows("from") {
            // null in the fixture is an address with no `group` at all.
            let value = row["value"]?.stringValue
            #expect(Grouping(address: value).rawValue == row["group"]?.stringValue, "\(value ?? "nil")")
        }
        #expect(Grouping(address: nil) == .folder)

        let queries = try rows("query")
        #expect(queries.count == Grouping.allCases.count)
        for row in queries {
            let grouping = try #require(row["group"]?.stringValue.flatMap(Grouping.init(rawValue:)))
            #expect(grouping.query == row["query"]?.stringValue, "\(grouping)")
        }
        // Each comes back from its own address, and `Paths.areasPath` still says by area.
        for grouping in Grouping.allCases {
            let value = FormURLEncoding.decodeForm(grouping.query).first { $0.0 == "group" }?.1
            #expect(Grouping(address: value) == grouping)
        }
        let areas = Paths.areasPath.split(separator: "?", maxSplits: 1).last.map(String.init) ?? ""
        #expect(Grouping(address: FormURLEncoding.decodeForm(areas).first { $0.0 == "group" }?.1) == .folder)
    }

    @Test func arriving() {
        var view = TrackersViewState()
        view.openBoard(key: "b2")
        #expect(view.mode == .board && view.boardKey == "b2" && view.grouping == .folder)
        view.openList(grouping: .checkin)
        #expect(view.mode == .list && view.grouping == .checkin)
        // A plain address is by area, over what was chosen (web D-53).
        view.openList()
        #expect(view.mode == .list && view.grouping == .folder)
        view.openBoard(key: "b2", grouping: .checkin)
        #expect(view.mode == .board && view.grouping == .checkin)
        view.openBoard()
        #expect(view.grouping == .folder && view.boardKey == Dashboard.defaultBoard)
        view.showBoard(nil)
        #expect(view.boardKey == Dashboard.defaultBoard)
        view.openBoard()
        view.seeArchived()
        #expect(view.mode == .list && view.archivedOpen)
        view.query = "  run "
        view.week = .last
        #expect(view.search == "run")
        #expect(TrackersViewState.Week.allCases.map(\.label) == ["This week", "Last week"])
        view.reset()
        #expect(view == TrackersViewState())
    }

    @Test func theInspector() {
        var view = TrackersViewState(mode: .board)
        let opened = view.select("at://run"), again = view.select("at://run"), other = view.select("at://swim")
        #expect(opened == .opened && again == .refocus && other == .opened)
        let stays = view.keepSelection(in: ["at://run", "at://swim"])
        #expect(!stays && view.selection == "at://swim")
        let left = view.keepSelection(in: ["at://run"])
        #expect(left && view.selection == nil)
        let nothing = view.keepSelection(in: [])
        #expect(!nothing)

        _ = view.select("at://run")
        let back = view.closePanel(), none = view.closePanel()
        #expect(back == "at://run" && none == nil && view.selection == nil)

        // The list, a custom board and a narrow window have no panel.
        for leave in [{ $0.mode = .list }, { $0.boardKey = "b1" }, { $0.becameCompact() }] as [(inout TrackersViewState) -> Void] {
            var view = TrackersViewState(mode: .board)
            _ = view.select("at://run")
            leave(&view)
            #expect(view.selection == nil)
        }
        _ = view.select("at://run")
        view.grouping = .folder
        view.query = "r"
        view.week = .last
        #expect(view.selection == "at://run")
    }

    /// Turning an iPad puts the panel away and shows it again in the same turn.
    @Test func thePanelComesBackAsTheSystemShowsIt() {
        var view = TrackersViewState(mode: .board)
        _ = view.select("at://run")
        let heard = view.systemPanel(isShown: false)
        #expect(heard == "at://run" && view.selection == nil)
        _ = view.systemPanel(isShown: true)
        #expect(view.selection == "at://run")
        // Only once, and never what the person closed or has left.
        _ = view.closePanel()
        _ = view.systemPanel(isShown: true)
        #expect(view.selection == nil)
        _ = view.select("at://run")
        _ = view.systemPanel(isShown: false)
        view.mode = .list
        _ = view.systemPanel(isShown: true)
        #expect(view.selection == nil)
        // One picked meanwhile stays.
        view.mode = .board
        _ = view.select("at://run")
        _ = view.systemPanel(isShown: false)
        _ = view.select("at://swim")
        _ = view.systemPanel(isShown: true)
        #expect(view.selection == "at://swim")
    }

    @Test func whichBoardIsShown() {
        var view = TrackersViewState(mode: .board, boardKey: "b2")
        let boards = D.boards
        #expect(view.shown(boards, facts: Self.loaded, online: true) == .board(boards[0]))
        // Held from the snapshot, before any load.
        #expect(view.shown(boards, facts: Self.loading, online: true) == .board(boards[0]))
        #expect(view.shown(nil, facts: Self.loading, online: true) == .pending(.wait))
        #expect(view.shown([], facts: LoadFacts(status: .error, loadedAt: nil, settledAt: nil), online: false) == .pending(.offline))
        #expect(view.shown([], facts: LoadFacts(status: .error, loadedAt: nil, settledAt: nil), online: true) == .pending(.failed))
        let early = view.dropGoneBoard(nil, facts: Self.loading, online: true)
        #expect(!early && view.boardKey == "b2")

        // A whole load without it, or with it archived: Your trackers.
        view.boardKey = "b3"
        #expect(view.shown(boards, facts: Self.loaded, online: true) == .trackers)
        let dropped = view.dropGoneBoard(boards, facts: Self.loaded, online: true)
        let twice = view.dropGoneBoard(boards, facts: Self.loaded, online: true)
        #expect(dropped && !twice && view.boardKey == Dashboard.defaultBoard)
        #expect(view.shown(boards, facts: Self.loading, online: true) == .trackers)
    }

    @Test func aBoardThatIsNotHereYet() {
        #expect(TrackersViewState.pendingWords(.wait) == nil && TrackersViewState.pendingWords(.gone) == nil)
        #expect(TrackersViewState.pendingWords(.offline) == .init(
            title: "This board isn’t on this device yet",
            text: "It needs a connection to load. It opens once you’re back online."))
        #expect(TrackersViewState.pendingWords(.failed) == .init(title: "This board didn’t load", text: nil))
        #expect(TrackersViewState.boardLoadingLabel == "Loading the board" && TrackersViewState.boardWayOn == "Show your trackers")
    }
}
