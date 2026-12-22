// Connecting a tracker to another app, or changing how it counts, from its
// settings (docs/ios/port/12-screens-trackers.md §10.9; the web's
// `useConnectionEditor`): `ConnectionEditorState` over the store. What it
// writes doesn't wait for the page's Save.

import Observation
import SwiftUI
import TrackerKit

@MainActor @Observable final class ConnectionEditorViewModel {
    private(set) var state = ConnectionEditorState()
    /// How many saves were stopped: what is missing is marked from the first.
    private(set) var tries = 0
    private(set) var isBackfilling = false
    /// What the page's own draft takes from a connection just written, or nil
    /// for one just dropped.
    @ObservationIgnored var onWritten: (ConnectionConfig?, ConnectionShape?) -> Void = { _, _ in }

    @ObservationIgnored private let uri: String
    @ObservationIgnored private let tools: TrackerSettingsTools
    private var store: TrackerStore { tools.store }

    init(uri: String, tools: TrackerSettingsTools) {
        self.uri = uri
        self.tools = tools
    }

    func standing(_ tracker: TrackerRef, entries: [EntryRef], now: Date) -> ConnectionStanding {
        ConnectionStanding(tracker, entries: entries, now: now, cal: tools.clock.cal)
    }

    /// Something here would be lost by leaving.
    var isDirty: Bool {
        guard state.isEditing, let tracker = store.tracker(byUri: uri) else { return false }
        return state.isDirty(standing(tracker, entries: store.entries(for: uri), now: tools.clock.now()))
    }

    // MARK: The form

    func begin(_ at: ConnectionStanding) {
        tries = 0
        state.begin(at)
    }

    func cancel() { state.cancel() }
    func edit(_ draft: ConnectionDraft) { state.edit(draft) }
    func pickSource(_ collection: String) { state.pickSource(collection) }
    func pickMetric(_ metric: ConnectionMetric) { state.pickMetric(metric) }

    var unit: String {
        get { state.unit }
        set { state.setUnit(newValue) }
    }

    var scale: Int {
        get { state.scale }
        set { state.scale = newValue }
    }

    var importsPast: Bool {
        get { state.importsPast }
        set { state.importsPast = newValue }
    }

    // MARK: Saving

    /// Whether it was written. Bringing in the past runs on after it.
    func save(_ at: ConnectionStanding) async -> Bool {
        guard state.blocker.isEmpty else {
            tries += 1
            return false
        }
        let clock = tools.clock
        let dates = Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal))
        switch state.save(at, online: tools.sync.online, viewer: store.unitsViewer, dates: dates) {
        case .busy: return false
        case .blocked(let why):
            tools.toasts.push(why)
            return false
        case .write(let write):
            if let patch = write.patch { store.updateTracker(store.tracker(byUri: uri) ?? at.tracker, patch) }
            await store.connectTracker(store.tracker(byUri: uri) ?? at.tracker, connection: write.connection)
            state.saved(true)
            // Another account's by now.
            guard store.tracker(byUri: uri) != nil else { return false }
            onWritten(write.connection, write.shape)
            tools.toasts.push(write.words(online: tools.sync.online))
            if write.importsPast { bringInPast() }
            return true
        }
    }

    func disconnect() {
        guard let tracker = store.tracker(byUri: uri) else { return }
        store.disconnectTracker(tracker)
        state.cancel()
        onWritten(nil, nil)
        tools.toasts.push(ConnectionEditorState.disconnected)
    }

    func bringInPast() {
        guard !isBackfilling, let tracker = store.tracker(byUri: uri) else { return }
        isBackfilling = true
        Task {
            await store.backfillWithFeedback(tracker)
            isBackfilling = false
        }
    }
}
