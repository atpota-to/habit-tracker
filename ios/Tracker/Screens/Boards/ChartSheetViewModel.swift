// Add a chart, or change one, over the board's state (docs/ios/port/
// 12-screens-trackers.md §5.6; `ChartSheet.jsx`): what the sheet draws from its
// draft as it stands. `ChartSheetState` has the rules, `DashboardViewModel` the
// writes.

import SwiftUI
import TrackerKit

@MainActor struct ChartSheetViewModel {
    let board: DashboardViewModel
    let dashboard: DashboardRef
    /// The minute the board draws with, so a post says what its tile showed.
    let now: Date

    var state: ChartSheetState { board.state.sheet }
    var draft: ChartDraft { state.draft }
    private var store: TrackerStore { board.store }

    /// One value of the draft, for a control.
    func binding<Value>(_ path: WritableKeyPath<ChartDraft, Value>) -> Binding<Value> {
        Binding { board.state.sheet.draft[keyPath: path] } set: { board.state.sheet.draft[keyPath: path] = $0 }
    }

    // MARK: Its tracker

    /// Why there is nothing to pick; nil when there is.
    var emptyWords: String? { ChartSheetState.emptyWords(store.trackers) }

    var tracker: TrackerRef? { state.tracker(in: store.trackers) }

    /// Another tracker starts from what fits it.
    var pick: Binding<String> {
        Binding { draft.trackerUri } set: { board.state.sheet.pickTracker($0, trackers: store.trackers) }
    }

    /// Why this board can't hold the draft, `""` when it can.
    var refusal: String { state.refusal(on: dashboard, trackers: store.trackers) }

    /// Whether Save can be pressed.
    var isReady: Bool { tracker != nil && refusal.isEmpty }

    // MARK: The chart

    /// The chart as drafted, as its tile will draw it; nil while the board
    /// can't hold it.
    var preview: DashboardViewModel.Chart? {
        guard let tracker, refusal.isEmpty else { return nil }
        var value = Dashboard.draftFields(draft, tracker: tracker, viewer: store.unitsViewer, now: now, cal: board.clock.cal).values
        value["dashboard"] = .string(dashboard.uri)
        let collection = TrackerCollection.dashboardWidget.nsid
        return board.chart(RepoRecord(uri: "preview", rkey: "", collection: collection, value: value), tracker: tracker, now: now)
    }

    var offersGoalLine: Bool {
        guard let tracker else { return false }
        return state.offersGoalLine(tracker, entries: store.entries(for: tracker.uri), viewer: store.unitsViewer, now: now, cal: board.clock.cal)
    }

    // MARK: Sharing

    /// The saved chart as a post, and what the sheet says about sharing it.
    func sharing(_ session: ShareSession?) -> (offer: ChartSheetState.Share, post: SharePayload?) {
        guard let widget = state.widget else { return (.hidden, nil) }
        let post = board.post(widget, session: session, now: now)
        return (state.share(trackers: store.trackers, savedCanPost: post != nil), post)
    }
}
