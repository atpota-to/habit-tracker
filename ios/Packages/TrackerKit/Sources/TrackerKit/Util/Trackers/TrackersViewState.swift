// The Trackers tab's own state (docs/ios/port/12-screens-trackers.md §1.3,
// §1.6, §4.5, §4.6, §13; `src/screens/trackers/useTrackersView.js`,
// `Board.jsx`, `src/hooks/useDashboardBoard.js`): List or Board, how both
// group, the search, which board, which week, and the tracker beside the
// board. The view model holds it; the scene keeps `mode`, `grouping` and
// `boardKey` (`sceneKeys`), never the search.

import Foundation

public struct TrackersViewState: Sendable, Hashable {
    public enum Mode: String, Sendable, CaseIterable { case list, board }

    /// How the list and the board group (`utils/boardGroups.js`): by area
    /// unless you choose by check-in (web D-53; it was by check-in, C-320).
    /// The record is a folder, so the value stays `folder`.
    public enum Grouping: String, Sendable, CaseIterable {
        case checkin, folder

        /// `DEFAULT_GROUP`: what a new scene, another account and a plain
        /// address get.
        public static let start = Grouping.folder

        /// `GROUP_CHOICES`: the two as the select offers them, the default
        /// first.
        public static let choices: [Grouping] = [.folder, .checkin]

        /// `groupFrom`: the grouping an address's `group` asks for. Only
        /// `checkin` is by check-in; none, `folder` (`Paths.areasPath`, and
        /// every link from before D-53) and a word nobody knows are by area.
        public init(address value: String?) { self = value == "checkin" ? .checkin : Self.start }

        /// `groupQuery`: the query a grouping travels in, `""` for the
        /// default, whose address is the plain one.
        public var query: String { self == Self.start ? "" : "group=\(rawValue)" }

        /// Under its "Group by" lead, where there is room for one.
        public var label: String {
            switch self {
            case .folder: "Area"
            case .checkin: "Check-in"
            }
        }

        /// With no lead: a phone's.
        public var phrase: String {
            switch self {
            case .folder: "Grouped by area"
            case .checkin: "Grouped by check-in"
            }
        }
    }

    /// The board's week.
    public enum Week: Int, Sendable, CaseIterable, Identifiable {
        case this = 0, last = -1

        public var id: Int { rawValue }
        public var label: String { self == .this ? "This week" : "Last week" }
    }

    /// Where focus goes when a tile is pressed.
    public enum PanelFocus: Sendable, Hashable {
        /// The panel opens on it, and its title takes focus.
        case opened
        /// It is shown already: its title takes focus again.
        case refocus
    }

    /// The `@SceneStorage` keys.
    public enum SceneKey {
        public static let mode = "trackers.view"
        public static let grouping = "trackers.group"
        public static let board = "trackers.board"
    }

    /// The list has no inspector, so leaving the board closes it.
    public var mode: Mode { didSet { closeUnlessBoard() } }
    public var grouping: Grouping
    public var query = ""
    /// A custom board's rkey; `Dashboard.defaultBoard` is Your trackers. A
    /// custom board has no inspector.
    public var boardKey: String { didSet { closeUnlessBoard() } }
    public var week = Week.this
    /// The tracker in the inspector, by URI.
    public private(set) var selection: String?
    /// What was in it when the system last put it away.
    private var putAway: String?
    /// The list opens with its Archived group open (the board's "See them in
    /// the list").
    public var archivedOpen = false

    /// The place opens on its board (web D-39; it was the list), grouped by
    /// area (web D-53; it was by check-in).
    public init(mode: Mode = .board, grouping: Grouping = .start, boardKey: String = Dashboard.defaultBoard) {
        self.mode = mode
        self.grouping = grouping
        self.boardKey = boardKey
    }

    /// What the scene kept; a word it doesn't know is the default.
    public init(storedMode: String?, storedGrouping: String?, storedBoard: String?) {
        self.init(mode: storedMode.flatMap(Mode.init(rawValue:)) ?? .board,
                  grouping: storedGrouping.flatMap(Grouping.init(rawValue:)) ?? .start,
                  boardKey: storedBoard ?? Dashboard.defaultBoard)
    }

    /// The search, trimmed; `""` when nothing is asked.
    public var search: String { JSText.trim(query) }

    /// Another account: everything as it starts (§1.6).
    public mutating func reset() { self = TrackersViewState() }

    // MARK: Arriving

    /// `/trackers` (and `?group=folder`), `/trackers?group=checkin`: the
    /// list, by name.
    public mutating func openList(grouping: Grouping = .start) {
        mode = .list
        self.grouping = grouping
    }

    /// `/trackers/board`, `?board=<rkey>`, `?group=checkin`.
    public mutating func openBoard(key: String? = nil, grouping: Grouping = .start) {
        mode = .board
        self.grouping = grouping
        showBoard(key)
    }

    /// The Board Select: a board's rkey, or nil (or `""`) for Your trackers.
    public mutating func showBoard(_ key: String?) { boardKey = key ?? Dashboard.defaultBoard }

    /// "See them in the list", once every tracker is archived.
    public mutating func seeArchived() {
        mode = .list
        archivedOpen = true
    }

    // MARK: The inspector

    /// A tile pressed beside a panel.
    public mutating func select(_ uri: String) -> PanelFocus {
        putAway = nil
        guard selection != uri else { return .refocus }
        selection = uri
        return .opened
    }

    /// Close or Esc: the tile to hand focus back to, nil with none open.
    public mutating func closePanel() -> String? {
        putAway = nil
        defer { selection = nil }
        return selection
    }

    /// The system put the panel away, or shows it, by itself. A press on the
    /// board under it puts it away. Turning the iPad does too and, where there
    /// is room beside the board, shows it again, one pressed away as well: with
    /// what was in it, or it would be an empty column. One closed by its own
    /// button isn't brought back.
    ///
    /// - Returns: The tile to hand focus back to, as `closePanel()`.
    public mutating func systemPanel(isShown: Bool) -> String? {
        if isShown {
            if selection == nil, mode == .board, boardKey.isEmpty { selection = putAway }
            putAway = nil
            return nil
        }
        let was = closePanel()
        putAway = was
        return was
    }

    /// A narrow window has no room for the panel, so a tile opens the page.
    public mutating func becameCompact() { selection = nil }

    private mutating func closeUnlessBoard() {
        if mode != .board || !boardKey.isEmpty { selection = nil }
    }

    /// The trackers on the board now: a selection that left them (deleted,
    /// archived, searched away) closes. True when it did, so focus goes to
    /// the board rather than to a tile that is gone.
    @discardableResult
    public mutating func keepSelection(in shown: some Sequence<String>) -> Bool {
        guard let selection, !shown.contains(selection) else { return false }
        self.selection = nil
        return true
    }

    // MARK: Which board

    /// What the Board screen draws for `boardKey`.
    public enum BoardShown: Sendable, Hashable {
        /// Your trackers.
        case trackers
        case board(DashboardRef)
        /// A linked board that hasn't loaded: `.wait`, `.offline` or
        /// `.failed`.
        case pending(MissingState)
    }

    /// `useDashboardBoard`: the board shown. A board that is gone, once a
    /// whole load came back without it, reads as Your trackers;
    /// `dropGoneBoard` then forgets its key.
    public func shown(_ dashboards: [DashboardRef]?, facts: LoadFacts, online: Bool) -> BoardShown {
        guard !boardKey.isEmpty else { return .trackers }
        if let board = Dashboard.boardForKey(Dashboard.liveBoards(dashboards), boardKey) { return .board(board) }
        let why = TrackerPage.missingState(facts, online: online)
        return why == .gone ? .trackers : .pending(why)
    }

    /// Back to Your trackers once the board is gone; true when it was.
    @discardableResult
    public mutating func dropGoneBoard(_ dashboards: [DashboardRef]?, facts: LoadFacts, online: Bool) -> Bool {
        guard !boardKey.isEmpty, shown(dashboards, facts: facts, online: online) == .trackers else { return false }
        boardKey = Dashboard.defaultBoard
        return true
    }

    /// The words of a linked board that isn't here yet (`BoardPending`).
    public struct PendingWords: Sendable, Hashable {
        public let title: String
        /// nil: `MissingRecord`'s own line for that reason.
        public let text: String?

        public init(title: String, text: String?) {
            self.title = title
            self.text = text
        }
    }

    public static let boardLoadingLabel = "Loading the board"
    public static let boardWayOn = "Show your trackers"

    /// nil while it loads (the skeleton says `boardLoadingLabel`).
    public static func pendingWords(_ why: MissingState) -> PendingWords? {
        switch why {
        case .wait, .gone: nil
        case .offline: PendingWords(title: "This board isn’t on this device yet",
                                    text: "It needs a connection to load. It opens once you’re back online.")
        case .failed: PendingWords(title: "This board didn’t load", text: nil)
        }
    }
}
