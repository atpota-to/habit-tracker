// One of your own boards over the store (docs/ios/port/12-screens-trackers.md
// §5.3 to §5.6; `DashboardView.jsx`): its charts as they are drawn, what Add,
// Arrange, Remove and its Undo write, and where focus goes after each. The
// rules and the words are TrackerKit's `BoardChartsState` and `Dashboard`.

import Observation
import SwiftUI
import TrackerKit

@MainActor @Observable final class DashboardViewModel {
    /// Where VoiceOver goes when the control it was on has gone: a chart's
    /// Edit, by the chart's URI, or `add`.
    typealias Focus = String
    static let add: Focus = "add-a-chart"

    /// One chart as its tile draws it.
    struct Chart: Identifiable {
        let widget: WidgetRef
        /// nil once it was deleted.
        let tracker: TrackerRef?
        /// Its figure reads a private column this device hasn't read.
        let hold: PartsHold?
        let tile: WidgetTile

        var id: String { widget.uri }
    }

    /// What a chart's tile is worked out from.
    private struct Facts: Equatable {
        let widget: WidgetRef
        let tracker: TrackerRef?
        let entries: [EntryRef]
        let viewer: UnitsViewer
        let cal: JSCalendar
        let locale: Locale
        let minute: Int
    }

    var state: BoardChartsState
    @ObservationIgnored let store: TrackerStore
    @ObservationIgnored let router: AppRouter
    @ObservationIgnored let toasts: ToastCenter
    @ObservationIgnored let clock: any StoreClock
    /// This device's Apple Health links; nil without them.
    @ObservationIgnored let health: HealthDeviceStore?
    @ObservationIgnored private var kept: [String: (facts: Facts, tile: WidgetTile)] = [:]
    @ObservationIgnored private var keptPost: (facts: [Facts], board: DashboardRef, session: ShareSession?, post: SharePayload?)?
    /// What follows the chart sheet, once it has gone: focus, or the composer.
    @ObservationIgnored private var next: (focus: Focus?, post: SharePayload?)

    init(board: DashboardRef, store: TrackerStore, router: AppRouter, toasts: ToastCenter, clock: any StoreClock, health: HealthDeviceStore? = nil) {
        state = BoardChartsState(boardUri: board.uri)
        self.store = store
        self.router = router
        self.toasts = toasts
        self.clock = clock
        self.health = health
    }

    // MARK: The charts

    /// The board's charts, in its order. A tile is kept while what it was
    /// worked out from stands.
    func charts(on board: DashboardRef, now: Date) -> [Chart] {
        let trackers = Dictionary(store.trackers.map { ($0.uri, $0) }) { first, _ in first }
        let charts = Dashboard.boardCharts(board, widgets: store.widgets).map { widget in
            chart(widget, tracker: widget.widget.tracker.flatMap { trackers[$0] }, now: now)
        }
        if kept.count > charts.count {
            let live = Set(charts.map(\.id))
            kept = kept.filter { live.contains($0.key) }
        }
        return charts
    }

    /// The ones the header's search finds, by their name or their tracker's.
    func shown(_ charts: [Chart], query: String) -> [Chart] {
        guard !JSText.trim(query).isEmpty else { return charts }
        let found = Set(BoardChartsState.search(charts.map(\.widget), query: query, trackers: store.trackers).map(\.uri))
        return charts.filter { found.contains($0.id) }
    }

    /// One chart, and the sheet's live picture of one that isn't saved.
    func chart(_ widget: WidgetRef, tracker: TrackerRef?, now: Date) -> Chart {
        let facts = facts(widget, tracker, now: now)
        let tile = tile(facts, now: now)
        let hold = tracker.flatMap { tracker in
            !tile.missing && Dashboard.widgetReadsPrivate(widget, tracker: tracker)
                ? store.privatePartsHold(for: tracker, entries: facts.entries) : nil
        }
        return Chart(widget: widget, tracker: tracker, hold: hold, tile: tile)
    }

    private func tile(_ facts: Facts, now: Date) -> WidgetTile {
        if let held = kept[facts.widget.uri], held.facts == facts { return held.tile }
        let tile = Dashboard.widgetTile(
            facts.widget, tracker: facts.tracker, entries: facts.entries, viewer: facts.viewer, now: now, cal: facts.cal, locale: facts.locale)
        kept[facts.widget.uri] = (facts, tile)
        return tile
    }

    private func facts(_ widget: WidgetRef, _ tracker: TrackerRef?, now: Date) -> Facts {
        Facts(widget: widget, tracker: tracker, entries: tracker.map { store.entries(for: $0.uri) } ?? [], viewer: store.unitsViewer,
              cal: clock.cal, locale: clock.locale, minute: Int((now.timeIntervalSince1970 / 60).rounded(.down)))
    }

    // MARK: Arrange

    func toggleArrange(charts: Int) { state.toggleArrange(charts: charts, query: router.trackersView.query) }

    /// Move up (-1) or down (1).
    func move(_ chart: Chart, by dir: Int, on board: DashboardRef, order: [String]) {
        write(state.move(chart.id, by: dir, heading: chart.tile.heading, order: order), on: board)
    }

    /// Dragged to stand before `next`, or last.
    func drop(_ chart: Chart, before next: String?, on board: DashboardRef, order: [String]) {
        write(state.drop(chart.id, before: next, heading: chart.tile.heading, order: order), on: board)
    }

    private func write(_ order: [String]?, on board: DashboardRef) {
        guard let order else { return }
        store.reorderWidgets(board, orderedUris: order)
        AccessibilityNotification.Announcement(state.said).post()
    }

    // MARK: The chart sheet

    /// Add a chart; a full board says why it takes no more.
    func add(to board: DashboardRef, charts: Int) {
        if let full = BoardChartsState.fullWords(charts: charts) {
            toasts.push(full)
        } else {
            open(nil, on: board)
        }
    }

    func open(_ widget: WidgetRef?, on board: DashboardRef) {
        router.boardUndo.drop(from: toasts)
        next = (nil, nil)
        state.sheet.open(widget, on: board, trackers: store.trackers)
    }

    /// Save, or Add the chart.
    func save(on board: DashboardRef, now: Date) {
        let isFirst = Dashboard.boardCharts(board, widgets: store.widgets).isEmpty
        switch state.sheet.save(on: board, trackers: store.trackers, viewer: store.unitsViewer, now: now, cal: clock.cal) {
        case .create(let fields)?:
            guard let made = store.createWidget(dashboardUri: board.uri, fields: fields) else { return state.sheet.failed() }
            // The empty board's Add a chart went with it.
            if isFirst { next.focus = made.uri }
            state.sheet.finish(saved: true)
        case .update(let widget, let patch)?:
            store.updateWidget(widget, patch)
            state.sheet.finish(saved: true)
        case nil: break
        }
    }

    /// Takes a chart off the board, with an Undo that makes it again in its
    /// place.
    func remove(_ widget: WidgetRef, from board: DashboardRef, now: Date) {
        let shown = shown(charts(on: board, now: now), query: router.trackersView.query)
        let heading = chart(widget, tracker: store.trackers.first { $0.uri == widget.widget.tracker }, now: now).tile.heading
        let removed = state.remove(widget, heading: heading, order: order(of: board), drawn: shown.map(\.id))
        store.deleteWidget(widget)
        let undo = ToastAction(label: "Undo") { [store] in
            guard let back = store.createWidget(dashboardUri: board.uri, fields: removed.fields),
                  let board = store.dashboardByUri(board.uri) else { return }
            store.reorderWidgets(board, orderedUris: removed.restored(Self.order(of: board), uri: back.uri))
        }
        router.boardUndo.hold(toasts.push(removed.toast, .info, ttl: HeldUndo.ttl, action: undo), in: toasts)
        let left = shown.map(\.id).filter { $0 != widget.uri }
        next.focus = BoardChartsState.focus(after: removed.at, drawn: left) ?? Self.add
    }

    /// The saved chart, in the composer once the sheet has gone.
    func share(_ post: SharePayload) {
        next.post = post
        state.sheet.close()
    }

    /// The sheet has gone. Opens the composer it was closed for, or answers
    /// where focus goes.
    func sheetClosed() -> Focus? {
        defer { next = (nil, nil) }
        if let post = next.post { router.overlays.openCompose(post) }
        return next.focus
    }

    private func order(of board: DashboardRef) -> [String] { Self.order(of: store.dashboardByUri(board.uri) ?? board) }

    /// The URIs the board's record lists, one that is gone among them.
    private static func order(of board: DashboardRef) -> [String] {
        (board.value["widgets"]?.arrayValue ?? []).compactMap(\.stringValue)
    }

    // MARK: Posts

    /// The board as a post, with the figures its tiles show; nil when no chart
    /// on it may be posted. Kept while they stand.
    func post(_ board: DashboardRef, charts: [Chart], session: ShareSession?, now: Date) -> SharePayload? {
        let facts = charts.map { facts($0.widget, $0.tracker, now: now) }
        if let keptPost, keptPost.facts == facts, keptPost.board == board, keptPost.session == session { return keptPost.post }
        let post = store.boardShare(board, session: session, now: now) { [health] in health?.entry($0) }
        keptPost = (facts, board, session, post)
        return post
    }

    func post(_ widget: WidgetRef, session: ShareSession?, now: Date) -> SharePayload? {
        store.chartShare(widget, session: session, now: now) { [health] in health?.entry($0) }
    }
}
