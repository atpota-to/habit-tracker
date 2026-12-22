// What the Trackers tab draws: `src/screens/trackers/Trackers.jsx` and
// `Board.jsx` (docs/ios/port/12-screens-trackers.md §2.2, §2.7, §4.2, §4.5).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackersListTests {
    private static let at = Date(timeIntervalSince1970: 5)
    private static let ready = LoadFacts(status: .ready, loadedAt: at, settledAt: at)
    private static let stale = LoadFacts(status: .ready, loadedAt: nil, settledAt: at)
    private static let failed = LoadFacts(status: .error, loadedAt: nil, settledAt: at)
    private static let loading = LoadFacts(status: .loading, loadedAt: nil, settledAt: nil)

    private func tracker(_ name: String, archived: String? = nil, _ more: JSONObject = [:]) -> TrackerRef {
        var value: JSONObject = ["name": .string(name)]
        if let archived { value["archivedAt"] = .string(archived) }
        return RepoRecord(uri: "at://did:plc:me/t/\(name)", rkey: name, collection: Substrate.number.collection.nsid,
                          value: value.merging(more) { $1 })
    }
    private func group(_ key: String, _ state: BoardGroupState, _ names: [String], doneAt: String = "") -> BoardGroup {
        BoardGroup(key: key, kind: .checkin, checkinId: key, title: "\(key) check-in", state: state,
                   meta: state == .done ? "Done \(doneAt) · \(names.count)" : "20:30 · \(names.count) to go", doneAt: doneAt,
                   trackers: names.map { tracker($0) })
    }
    private func area(_ key: String, _ names: [String], empty: String? = nil) -> BoardGroup {
        BoardGroup(key: key, kind: .folder, title: key, state: .none, trackers: names.map { tracker($0) }, empty: empty)
    }
    private var groups: [BoardGroup] {
        [group("Evening", .active, ["Water", "Run"]), group("Morning", .done, ["Meditate", "Weight"], doneAt: "07:12"),
         BoardGroup(key: "none", kind: .none, title: "Not in a check-in", state: .none, trackers: [tracker("Reading")])]
    }
    private func list(_ groups: [BoardGroup], archived: [TrackerRef] = [], query: String = "", _ facts: LoadFacts = ready,
                      online: Bool = true) -> TrackersList {
        TrackersList(groups: groups, trackers: groups.flatMap(\.trackers) + archived, query: query, facts: facts, online: online)
    }
    private func board(_ groups: [BoardGroup], archived: [TrackerRef] = [], shown: TrackersViewState.BoardShown = .trackers,
                       query: String = "", _ facts: LoadFacts = ready, online: Bool = true) -> TrackersBoard {
        TrackersBoard(groups: groups, trackers: groups.flatMap(\.trackers) + archived, shown: shown, query: query, facts: facts, online: online)
    }

    // MARK: The list

    @Test func aFinishedCheckinFoldsFirst() {
        let list = list(groups, archived: [tracker("Old", archived: "2026-10-10T00:00:00Z"), tracker("Older", archived: "2026-09-01T00:00:00Z")])
        #expect(list.state == nil && list.notice == nil && list.noMatch == nil && list.allArchived == nil)
        #expect(list.folded.map(\.key) == ["Morning"])
        #expect(list.sections.map(\.key) == ["Evening", "none"])
        #expect(list.count == "5 trackers", "the archived ones are counted beside their own heading")
        #expect(list.archived.map(\.rkey) == ["Old", "Older"] && list.archivedMeta == "2 trackers" && !list.opensArchived)
    }

    /// Nothing folds while searching, and the archived ones count.
    @Test func aSearchShowsEveryMatch() {
        let list = list(groups, archived: [tracker("Waterfall", archived: "2026-10-10T00:00:00Z")], query: " WAT ")
        #expect(list.isSearching && list.folded.isEmpty && list.sections.map(\.key) == ["Evening"])
        #expect(list.sections[0].trackers.map(\.rkey) == ["Water"])
        #expect(list.count == "2 matches" && list.archivedMeta == "1 tracker" && list.opensArchived)
        let done = self.list(groups, query: "medi")
        #expect(done.folded.isEmpty && done.sections.map(\.key) == ["Morning"] && done.count == "1 match")
        // A blank search is none.
        #expect(!self.list(groups, query: "  ").isSearching && self.list(groups, query: "  ").count == "5 trackers")
    }

    /// One in two areas is drawn twice and counted once.
    @Test func eachTrackerCountsOnce() {
        let list = list([area("Body", ["Run", "Water"]), area("Home", ["Water"]), area("Kitchen", [], empty: "Nothing in it yet.")])
        #expect(list.count == "2 trackers" && list.sections.map(\.key) == ["Body", "Home", "Kitchen"])
        #expect(self.list([area("Body", ["Run"])]).count == "1 tracker")
    }

    @Test func nothingMatches() {
        let list = list(groups, archived: [tracker("Old", archived: "2026-10-10T00:00:00Z")], query: " tuba ")
        #expect(list.noMatch == .noMatch(" tuba ") && list.state == nil && list.count == "0 matches")
        #expect(list.noMatch?.title == "No trackers match")
        #expect(list.noMatch?.message == "Nothing called “tuba” in a name or description.")
        #expect(list.noMatch?.isAnnounced == true)
        // The same with only archived ones. (The web says "No trackers yet".)
        let archived = self.list([], archived: [tracker("Old", archived: "2026-10-10T00:00:00Z")], query: "tuba")
        #expect(archived.noMatch == .noMatch("tuba") && archived.state == nil && archived.allArchived == nil)
    }

    @Test func everyTrackerArchived() {
        let old = tracker("Old", archived: "2026-10-10T00:00:00Z"), older = tracker("Older", archived: "2026-09-01T00:00:00Z")
        let one = list([], archived: [old])
        #expect(one.allArchived?.title == "Your tracker is archived" && one.opensArchived && one.sections.isEmpty)
        let both = list([area("Body", [], empty: "Its trackers are archived.")], archived: [older, old])
        #expect(both.allArchived?.title == "Every tracker is archived" && both.archived.map(\.rkey) == ["Old", "Older"])
        #expect(both.sections.map(\.empty) == ["Its trackers are archived."], "an area's heading is still the way to its page")
        #expect(AllArchivedWords.list == "Unarchive one to log it again, or make a new one.")
        // Searching them is a search like any other.
        #expect(list([], archived: [old, older], query: "old").allArchived == nil)
        #expect(list([], archived: [old, older], query: "older").count == "1 match")
    }

    @Test func beforeThereIsAList() {
        func state(_ facts: LoadFacts, online: Bool = true) -> ListState? { list([], facts, online: online).state }
        #expect(state(Self.failed) == .failed && state(Self.failed, online: false) == .offline)
        #expect(state(Self.loading) == .loading && state(LoadFacts(status: .idle, loadedAt: nil, settledAt: nil)) == .loading)
        #expect(state(LoadFacts(status: nil, loadedAt: nil, settledAt: nil)) == .loading)
        #expect(state(Self.ready) == .empty)
        #expect(ListState.failed.title == "Your trackers didn’t load" && ListState.failed.message == "Check the connection and try again.")
        #expect(ListState.offline.title == ListState.failed.title && ListState.offline.message == "They load when you’re back online.")
        #expect(ListState.failed.isAnnounced && ListState.offline.isAnnounced && !ListState.empty.isAnnounced)
        #expect(ListState.empty.title == "No trackers yet" && ListState.empty.message == "Make one from scratch, or start from a few ideas.")
        #expect(ListState.loading.title == nil && ListState.loading.message == nil && ListState.loadingLabel == "Loading your trackers")
        // An archived one is a tracker.
        #expect(list([], archived: [tracker("Old", archived: "2026-10-10T00:00:00Z")], Self.failed).state == nil)
    }

    /// The line over a list that is there; the cards say their own.
    @Test func theLoadLine() {
        #expect(list(groups, Self.failed).notice?.text == "Your other trackers didn’t load.")
        #expect(list(groups, Self.failed, online: false).notice?.offline == true)
        #expect(list(groups, Self.stale).notice?.text == "These may be out of date. The server didn’t answer.")
        #expect(list(groups, Self.stale, online: false).notice == nil)
        #expect(list([], Self.failed).notice == nil)
        #expect(list(groups, Self.stale, query: "tuba").notice != nil, "whatever is searched for")
    }

    @Test func comingFromAnArea() {
        let areas = [area("Body", ["Run"]), area("Kitchen", [], empty: "Nothing in it yet.")]
        #expect(list(areas).arrival(at: "Kitchen", status: .ready) == .show("Kitchen"))
        #expect(list(areas).arrival(at: "Gone", status: .ready) == .letGo && list(areas).arrival(at: "Gone", status: .error) == .letGo)
        #expect(list(areas).arrival(at: "Gone", status: .loading) == .wait)
        #expect(list([], Self.loading).arrival(at: "Body", status: .loading) == .wait)
        #expect(list(groups).arrival(at: "none", status: .loading) == .wait, "a check-in's group is no area")
    }

    // MARK: The board

    @Test func theBoardsGroups() {
        let board = board(groups)
        #expect(board.content == .groups(groups) && !board.onlyPicksBoards && board.notice == nil)
        #expect(board.tiles.map { $0.split(separator: "/").last ?? "" } == ["Water", "Run", "Meditate", "Weight", "Reading"])
        #expect(groups.map(TrackersBoard.meta) == ["20:30 · 2 to go", "Done at 07:12", ""])
        #expect(TrackersBoard.meta(group("Noon", .done, ["Run"])) == "Done")
        #expect(self.board(groups, query: "run").tiles.count == 1)
        #expect(self.board(groups, query: "tuba").content == .noMatch(.noMatch("tuba")))
        #expect(self.board(groups, query: "tuba").tiles.isEmpty)
    }

    @Test func aBoardOfArchivedTrackers() {
        let old = [tracker("Old", archived: "2026-10-10T00:00:00Z")]
        let board = board([], archived: old)
        #expect(board.content == .allArchived(AllArchivedWords(count: 1)) && board.onlyPicksBoards)
        #expect(AllArchivedWords(count: 1).seeThem == "See it in the list" && AllArchivedWords(count: 2).seeThem == "See them in the list")
        #expect(AllArchivedWords.board == "Unarchive one to see it here.")
        let searched = self.board([], archived: old, query: "old")
        #expect(searched.content == .noMatch(.noMatch("old")) && !searched.onlyPicksBoards)
    }

    /// No trackers at all stands in for every board; one that is still to come
    /// says so itself.
    @Test func whichBoard() {
        let weekly = RepoRecord(uri: "at://did:plc:me/d/w", rkey: "w", collection: TrackerCollection.dashboard.nsid, value: ["title": "Weekly"])
        #expect(board(groups, shown: .board(weekly), Self.stale).content == .board(weekly))
        #expect(board(groups, shown: .board(weekly), Self.stale).notice != nil)
        #expect(board(groups, shown: .board(weekly), query: "tuba").content == .board(weekly), "it searches its own charts")
        #expect(board(groups, shown: .pending(.failed), Self.failed).content == .pending(.failed))
        #expect(board(groups, shown: .pending(.failed), Self.failed).notice == nil)
        #expect(board([], shown: .pending(.failed), Self.failed).content == .state(.failed))
        #expect(board([], shown: .board(weekly)).content == .state(.empty))
        #expect(board([], archived: [tracker("Old", archived: "2026-10-10T00:00:00Z")], shown: .board(weekly)).content == .board(weekly))
    }
}
