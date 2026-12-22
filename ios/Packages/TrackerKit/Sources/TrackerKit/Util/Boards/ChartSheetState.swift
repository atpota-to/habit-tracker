// Add a chart to a board, or change one
// (docs/ios/port/12-screens-trackers.md §5.6, §13;
// `src/screens/boards/ChartSheet.jsx`): the draft, what it was opened on,
// what holds Save and Share back, and what a save writes. `Dashboard` has the
// drafts and the choices; the view model makes the store's calls.

import Foundation

public struct ChartSheetState: Sendable, Hashable {
    /// What Save writes.
    public enum Write: Sendable, Hashable {
        /// `createWidget(dashboardUri, fields)`.
        case create(fields: JSONObject)
        /// `updateWidget(widget, patch)`. A cleared name writes `""`, so the
        /// tracker's name shows.
        case update(widget: WidgetRef, patch: RecordPatch)
    }

    /// The sheet is up. The rest is kept while it closes, so it still shows
    /// its chart on the way out.
    public private(set) var isOpen = false
    /// The chart being changed; nil adds one.
    public private(set) var widget: WidgetRef?
    public var draft = Dashboard.defaultDraft(nil)
    /// A save is running.
    public private(set) var busy = false
    /// "That didn’t save. Try again.", `""` for none.
    public private(set) var error = ""

    public init() {}

    public var isEditing: Bool { widget != nil }

    // MARK: Opening

    /// Opens on a chart, or to add one: the first tracker this board can
    /// chart, else the first listed. Open on the same chart already, it keeps
    /// what was typed.
    public mutating func open(_ widget: WidgetRef?, on board: DashboardRef?, trackers: [TrackerRef]) {
        guard !isOpen || widget?.uri != self.widget?.uri else { return }
        isOpen = true
        self.widget = widget
        error = ""
        if let widget {
            draft = Dashboard.draftFromWidget(widget, tracker: Self.tracker(widget.widget.tracker, in: trackers))
        } else {
            let list = Dashboard.chartPickList(trackers)
            draft = Dashboard.defaultDraft(list.first { Dashboard.chartRefusal($0, dashboard: board).isEmpty } ?? list.first)
        }
    }

    public mutating func close() { isOpen = false }

    // MARK: The draft

    /// Another tracker: what fits it, under a name already typed.
    public mutating func pickTracker(_ uri: String, trackers: [TrackerRef]) {
        let title = draft.title
        draft = Dashboard.defaultDraft(Self.tracker(uri, in: trackers))
        draft.title = title
    }

    public func tracker(in trackers: [TrackerRef]) -> TrackerRef? { Self.tracker(draft.trackerUri, in: trackers) }

    /// Why this board can't hold the draft, `""` when it can (and when there
    /// is nothing to chart, which `emptyWords` says).
    public func refusal(on board: DashboardRef?, trackers: [TrackerRef]) -> String {
        if let tracker = tracker(in: trackers) { return Dashboard.chartRefusal(tracker, dashboard: board) }
        return Dashboard.chartPickList(trackers).isEmpty ? "" : "Pick a tracker to chart."
    }

    /// "Show the goal line" is offered: a line, an area or bars, over a goal
    /// with a target.
    public func offersGoalLine(_ tracker: TrackerRef?, entries: [EntryRef], viewer: UnitsViewer, now: Date,
                               cal: JSCalendar) -> Bool {
        guard draft.type == .line || draft.type == .area || draft.type == .bar else { return false }
        return Dashboard.hasGoalLine(tracker, entries: entries, viewer: viewer, now: now, cal: cal)
    }

    // MARK: Sharing the saved chart

    /// What the sheet says about Share to Bluesky. A post is always the saved
    /// chart, so it waits while the sheet holds changes.
    public enum Share: Sendable, Hashable {
        /// Not offered.
        case hidden
        case ready
        /// Held, with `saveFirst`.
        case held
        /// Its tracker is off your profile: the words, no button.
        case locked(String)
    }

    public static let saveFirst = "Save the chart first, then share it."

    /// `savedCanPost`: 06's `ShareBoard.chartSharePayload` made a post of the
    /// saved chart.
    public func share(trackers: [TrackerRef], savedCanPost: Bool) -> Share {
        guard let widget, let saved = Self.tracker(widget.widget.tracker, in: trackers) else { return .hidden }
        if !FieldPrivacy.inSpace(saved), !Units.isString(saved.value["visibility"], "public") {
            let name = Analytics.truthyString(saved.value["name"]) ?? "This tracker"
            return .locked("\(name) is off your profile, so this chart isn’t shared to Bluesky.")
        }
        guard savedCanPost else { return .hidden }
        return draft == Dashboard.draftFromWidget(widget, tracker: saved) ? .ready : .held
    }

    // MARK: Saving

    /// Save is pressed: what to write, nil while it is held (no tracker, a
    /// refusal, a save running). `finish` or `failed` follows.
    public mutating func save(on board: DashboardRef?, trackers: [TrackerRef], viewer: UnitsViewer, now: Date,
                              cal: JSCalendar) -> Write? {
        guard !busy, let tracker = tracker(in: trackers), refusal(on: board, trackers: trackers).isEmpty else { return nil }
        busy = true
        error = ""
        var fields = Dashboard.draftFields(draft, tracker: tracker, viewer: viewer, now: now, cal: cal)
        guard let widget else { return .create(fields: fields.values) }
        if fields.changes["title"] == .remove { fields["title"] = .set("") }
        return .update(widget: widget, patch: fields)
    }

    /// The store answered: saved, the sheet closes; refused (the store said
    /// why), it stays.
    public mutating func finish(saved: Bool) {
        busy = false
        if saved { isOpen = false }
    }

    /// Plain words, never the thrown ones.
    public mutating func failed() {
        busy = false
        error = "That didn’t save. Try again."
    }

    // MARK: Words

    public var title: String { isEditing ? "Change the chart" : "Add a chart" }
    public static func description(_ board: DashboardRef?) -> String? { board.map { "On \(Dashboard.boardName($0))" } }

    /// The trackers to pick from: one in a space is listed, so the sheet can
    /// say why it can't go on a board.
    public static func trackerOptions(_ trackers: [TrackerRef]) -> [ChartOption<String>] {
        Dashboard.chartPickList(trackers).map { t in
            let name = Analytics.truthyString(t.value["name"]) ?? "Untitled"
            return ChartOption(id: t.uri, label: FieldPrivacy.inSpace(t) ? "\(name) (private space)" : name)
        }
    }

    /// The sheet's one line when nothing can be charted; nil when something
    /// can. Where the chartable ones are archived, unarchiving is the way.
    public static func emptyWords(_ trackers: [TrackerRef]) -> String? {
        guard Dashboard.chartPickList(trackers).isEmpty else { return nil }
        guard Dashboard.archivedChartable(trackers) > 0 else {
            return "No tracker can be charted yet. Make one that logs a number, a time, a note or a row, and chart it here."
        }
        return trackers.allSatisfy(\.tracker.isArchived)
            ? "Every tracker is archived. Unarchive one to chart it."
            : "Your trackers that log a number, a time, a note or a row are archived. Unarchive one to chart it."
    }

    private static func tracker(_ uri: String?, in trackers: [TrackerRef]) -> TrackerRef? {
        uri.flatMap { uri in trackers.first { $0.uri == uri } }
    }
}
