// One of your boards on the Board screen
// (docs/ios/port/12-screens-trackers.md §5.2, §5.3, §5.5, §13;
// `src/screens/boards/DashboardView.jsx`, `ArrangeList.jsx`,
// `BoardControls.jsx`, `BoardSheets.jsx`, `undoToast.js`): Arrange, the chart
// sheet, a chart taken out and its Undo, and the sheets that name or delete a
// board. `Dashboard` has the list edits and the words of the charts.

import Foundation

public struct BoardChartsState: Sendable, Hashable {
    /// The board shown.
    public private(set) var boardUri: String
    /// Arrange is open: the charts as an ordered list.
    public private(set) var arranging = false
    public var sheet = ChartSheetState()
    /// The live line after a move.
    public private(set) var said = ""

    public init(boardUri: String) { self.boardUri = boardUri }

    /// Another board: Arrange and the sheet start over.
    public mutating func show(_ boardUri: String) {
        guard boardUri != self.boardUri else { return }
        self = BoardChartsState(boardUri: boardUri)
    }

    // MARK: The charts

    /// Search narrows a board's charts by their name or their tracker's.
    public static func search(_ charts: [WidgetRef], query: String, trackers: [TrackerRef]) -> [WidgetRef] {
        let q = GoalText.jsLowerCase(JSText.trim(query))
        guard !q.isEmpty else { return charts }
        let names = Dictionary(trackers.map { ($0.uri, Analytics.truthyString($0.value["name"]) ?? "") }) { first, _ in first }
        return charts.filter { chart in
            [Analytics.truthyString(chart.value["title"]) ?? "", chart.widget.tracker.flatMap { names[$0] } ?? ""]
                .contains { GoalText.jsLowerCase($0).contains(q) }
        }
    }

    public static func emptyTitle(_ board: DashboardRef) -> String { "No charts on \(Dashboard.boardName(board)) yet" }
    public static let noMatchTitle = "No charts match"
    public static func noMatchText(query: String, _ board: DashboardRef) -> String {
        "Nothing called “\(JSText.trim(query))” on \(Dashboard.boardName(board))."
    }

    // MARK: Arrange

    /// Two charts to order, and no search (it orders the whole board).
    public static func canArrange(charts: Int, query: String) -> Bool { charts > 1 && JSText.trim(query).isEmpty }

    /// Arrange or Done.
    public mutating func toggleArrange(charts: Int, query: String) {
        arranging = !arranging && Self.canArrange(charts: charts, query: query)
        said = ""
    }

    /// The charts or the search changed: Arrange ends by itself when there is
    /// nothing left to order.
    public mutating func keepArranging(charts: Int, query: String) {
        if !Self.canArrange(charts: charts, query: query) { arranging = false }
    }

    /// `move(uri, dir, heading)`: the board's new order to write, nil when it
    /// can go no further.
    public mutating func move(_ uri: String, by dir: Int, heading: String, order: [String]) -> [String]? {
        let next = Dashboard.moveChart(order, uri, by: dir)
        guard next != order, let to = next.firstIndex(of: uri) else { return nil }
        said = "\(heading) moved to \(to + 1) of \(next.count)."
        return next
    }

    /// A row dragged to stand before `next`, or last with nil: the same, over
    /// any distance (the web has only the buttons).
    public mutating func drop(_ uri: String, before next: String?, heading: String, order: [String]) -> [String]? {
        guard order.contains(uri), next != uri else { return nil }
        var list = order.filter { $0 != uri }
        let to = next.flatMap { list.firstIndex(of: $0) } ?? list.count
        list.insert(uri, at: to)
        guard list != order else { return nil }
        said = "\(heading) moved to \(to + 1) of \(list.count)."
        return list
    }

    /// A row's line in Arrange: "Bars, each week · Tracker deleted".
    public static func arrangeMeta(_ tile: WidgetTile, tracker: TrackerRef?) -> String {
        [tile.kindWord, tracker == nil ? "Tracker deleted" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Adding and removing

    /// "Add a chart" at the board's limit opens nothing and says why.
    public static func fullWords(charts: Int) -> String? {
        charts >= Dashboard.boardMaxCharts
            ? "A board holds \(Dashboard.boardMaxCharts) charts. Remove one to add another." : nil
    }

    /// A chart taken off the board, and what its Undo makes again.
    public struct Removed: Sendable, Hashable {
        /// "Removed Weekly km".
        public let toast: String
        /// The new chart's fields.
        public let fields: JSONObject
        /// Its place in the board's stored order.
        public let index: Int
        /// Its place among the charts drawn, for focus.
        public let at: Int

        public init(toast: String, fields: JSONObject, index: Int, at: Int) {
            self.toast = toast
            self.fields = fields
            self.index = index
            self.at = at
        }

        /// The order that puts the chart made again back in its place.
        public func restored(_ order: [String], uri: String) -> [String] { Dashboard.placeChart(order, uri, at: index) }
    }

    /// Remove, pressed in the chart sheet, which closes. `heading` is the
    /// chart's tile's; `drawn` the charts on screen, in order.
    public mutating func remove(_ chart: WidgetRef, heading: String, order: [String], drawn: [String]) -> Removed {
        sheet.close()
        var fields: JSONObject = [:]
        for key in ["tracker", "type", "title", "config"] { fields[key] = chart.value[key] }
        return Removed(toast: "Removed \(heading)", fields: fields, index: order.firstIndex(of: chart.uri) ?? 0,
                       at: drawn.firstIndex(of: chart.uri) ?? 0)
    }

    /// The chart whose Edit takes focus once the one at `at` went: the chart
    /// now there, else the one before; nil for Add a chart.
    public static func focus(after at: Int, drawn: [String]) -> String? {
        if drawn.indices.contains(at) { return drawn[at] }
        return drawn.indices.contains(at - 1) ? drawn[at - 1] : nil
    }
}

/// The board's one "Removed Mood · Undo" toast (`undoToast.js`). A sheet that
/// opens over the board takes it away: on a phone it would cover the sheet's
/// last lines, and opening one is moving on. Each call returns the toast to
/// dismiss.
public struct HeldUndo: Sendable, Hashable {
    /// How long an Undo is offered, everywhere it is.
    public static let ttl: Duration = .seconds(6)

    public private(set) var toast: Int?

    public init() {}

    /// `holdUndo(id)`: the last one goes.
    public mutating func hold(_ toast: Int) -> Int? {
        defer { self.toast = toast }
        return self.toast == toast ? nil : self.toast
    }

    /// `dropUndo()`.
    public mutating func drop() -> Int? {
        defer { toast = nil }
        return toast
    }
}

/// The sheet over the Board Select: name a board, or delete one.
public enum BoardSheet: Sendable, Hashable {
    case new
    case rename(DashboardRef)
    /// The board and how many charts it had when the sheet opened, kept so
    /// the sheet can close after the board is gone.
    case delete(DashboardRef, charts: Int)
}

/// New board, or Rename (`BoardNameSheet`): one field.
public struct BoardNameState: Sendable, Hashable {
    /// What Save writes; the title is trimmed.
    public enum Write: Sendable, Hashable {
        case create(title: String)
        case rename(DashboardRef, title: String)
    }

    /// nil makes a board.
    public let board: DashboardRef?
    public var name: String
    /// Save was pressed, so the field says what is wrong.
    public private(set) var tried = false
    public private(set) var busy = false

    /// Seeded once for each opening: a reload hands out the board again, and
    /// must not put the stored name back over what is typed.
    public init(renaming board: DashboardRef? = nil) {
        self.board = board
        name = board.map(Dashboard.boardName) ?? ""
    }

    public var title: String { board == nil ? "New board" : "Rename the board" }
    public var saveLabel: String { board == nil ? "Make the board" : "Save" }
    /// Said once, where the board is made.
    public var privacyNote: String? {
        board == nil ? "Boards are kept off your profile. Like everything you log, they can still be looked up." : nil
    }

    /// The field's error, `""` until Save is pressed.
    public func error(_ boards: [DashboardRef]?) -> String { tried ? problem(boards) : "" }

    /// Save: what to write, or nil, with the field saying why (or a save
    /// running). `finish` follows a write.
    public mutating func save(_ boards: [DashboardRef]?) -> Write? {
        tried = true
        guard problem(boards).isEmpty, !busy else { return nil }
        busy = true
        let title = JSText.trim(name)
        return board.map { .rename($0, title: title) } ?? .create(title: title)
    }

    public mutating func finish() { busy = false }

    private func problem(_ boards: [DashboardRef]?) -> String {
        Dashboard.boardNameError(name, dashboards: boards, selfUri: board?.uri)
    }
}
