// Your boards of charts (docs/ios/port/02-store.md §1.12, §3.4;
// `src/state/trackerStore.js#createDashboard`, `#createWidget` and their
// neighbours): a board is a title and an ordered list of charts by their URIs;
// each chart is a record of its own, naming the board and the tracker it draws.
//
// Both are public records of yours, so no chart may name a tracker kept in a
// space: it would publish the space, and the tracker. `boardShare` and
// `chartShare` are what the composer is opened on (`shareBoard.js`).

import Foundation

public extension TrackerStore {
    /// - Returns: nil with no account, or where the free limits leave no room
    ///   for one (D-43; said).
    @discardableResult
    func createDashboard(_ fields: JSONObject = [:]) -> RepoRecord? {
        guard !noAccount, !refusesAnotherBoard() else { return nil }
        let collection = TrackerCollection.dashboard
        let rkey = ids.tid(), now = nowIso
        var value: JSONObject = [
            "$type": .string(collection.nsid), "visibility": .string(TrackerVisibility.unlisted.rawValue), "widgets": [],
        ]
        value.merge(fields) { _, given in given }
        value["createdAt"] = .string(now)
        value["updatedAt"] = .string(now)
        let board = record(collection, rkey, value)
        dashboards.insert(board, at: 0)
        persist()
        enqueuePut(collection, rkey, value)
        return board
    }

    /// Refused, and said, on a board past the free limit: it is view only.
    func updateDashboard(_ d: RepoRecord, _ patch: RecordPatch) {
        guard !noAccount, !refusesBoard(d.uri) else { return }
        writeDashboard(d, patch)
    }

    private func writeDashboard(_ d: RepoRecord, _ patch: RecordPatch) {
        let collection = TrackerCollection.dashboard
        var value = patch.applied(to: (dashboardByUri(d.uri) ?? d).value)
        value["$type"] = .string(collection.nsid)
        value["updatedAt"] = .string(nowIso)
        if let i = dashboards.firstIndex(where: { $0.uri == d.uri }) { dashboards[i].value = value }
        persist()
        enqueuePut(collection, d.rkey, value)
    }

    /// The board and every chart on it: those it lists, and any that names it.
    func deleteDashboard(_ d: RepoRecord) {
        guard !noAccount else { return }
        let listed = Set(charts(on: dashboardByUri(d.uri) ?? d).compactMap(\.stringValue))
        let gone = widgets.filter { listed.contains($0.uri) || $0.value["dashboard"] == .string(d.uri) }
        let uris = Set(gone.map(\.uri))
        dashboards.removeAll { $0.uri == d.uri }
        widgets.removeAll { uris.contains($0.uri) }
        persist()
        enqueueDelete(.dashboard, d.rkey)
        enqueueDeletes(.dashboardWidget, gone.map(\.rkey))
    }

    /// `createWidget`: a chart, last on its board.
    ///
    /// - Returns: nil with no account, on a view-only board, or for a tracker
    ///   kept in a space (said).
    @discardableResult
    func createWidget(dashboardUri: String, fields: JSONObject = [:]) -> RepoRecord? {
        guard !noAccount, !refusesBoard(dashboardUri), !refusesChart(of: fields["tracker"]) else { return nil }
        let collection = TrackerCollection.dashboardWidget
        let rkey = ids.tid(), now = nowIso
        var value: JSONObject = ["$type": .string(collection.nsid), "dashboard": .string(dashboardUri)]
        value.merge(fields) { _, given in given }
        value["createdAt"] = .string(now)
        value["updatedAt"] = .string(now)
        let chart = record(collection, rkey, value)
        widgets.insert(chart, at: 0)
        persist()
        enqueuePut(collection, rkey, value)
        if let board = dashboardByUri(dashboardUri) {
            updateDashboard(board, ["widgets": .set(.array(charts(on: board) + [.string(chart.uri)]))])
        }
        return chart
    }

    /// Changes a chart; one on a view-only board, or drawn from a tracker kept
    /// in a space, is refused, and said.
    func updateWidget(_ w: RepoRecord, _ patch: RecordPatch) {
        let held = widgets.first { $0.uri == w.uri } ?? w
        guard !noAccount, !refusesBoard(held.value["dashboard"]?.stringValue), !refusesChart(of: patch.values["tracker"]) else { return }
        let collection = TrackerCollection.dashboardWidget
        var value = patch.applied(to: held.value)
        value["$type"] = .string(collection.nsid)
        value["updatedAt"] = .string(nowIso)
        if let i = widgets.firstIndex(where: { $0.uri == w.uri }) { widgets[i].value = value }
        persist()
        enqueuePut(collection, w.rkey, value)
    }

    /// The chart, off its board too, a view-only one included.
    func deleteWidget(_ w: RepoRecord) {
        guard !noAccount else { return }
        let board = (widgets.first { $0.uri == w.uri } ?? w).value["dashboard"]?.stringValue.flatMap(dashboardByUri)
        widgets.removeAll { $0.uri == w.uri }
        persist()
        enqueueDelete(.dashboardWidget, w.rkey)
        if let board {
            writeDashboard(board, ["widgets": .set(.array(charts(on: board).filter { $0 != .string(w.uri) }))])
        }
    }

    /// The board's charts in a new order.
    func reorderWidgets(_ d: RepoRecord, orderedUris: [String]) {
        updateDashboard(d, ["widgets": .set(.array(orderedUris.map(JSONValue.string)))])
    }

    /// A board's charts, in its order; one it lists that is gone is left out.
    func widgetsForDashboard(_ uri: String) -> [RepoRecord] {
        guard let board = dashboardByUri(uri) else { return [] }
        let byUri = Dictionary(widgets.map { ($0.uri, $0) }) { _, last in last }
        return charts(on: board).compactMap { $0.stringValue.flatMap { byUri[$0] } }
    }

    func dashboardByUri(_ uri: String) -> RepoRecord? {
        dashboards.first { $0.uri == uri }
    }

    /// The chart URIs a board lists.
    private func charts(on board: RepoRecord) -> [JSONValue] {
        board.value["widgets"]?.arrayValue ?? []
    }

    private func refusesChart(of tracker: JSONValue?) -> Bool {
        if LeakRule.canReference(dest: nil, uri: tracker?.stringValue) { return false }
        toasts.push(LeakRefusal.widget.message, .error)
        return true
    }
}

// MARK: - Posts

public extension TrackerStore {
    /// A board as a post for the composer: each chart's figure as its tile
    /// shows it. nil when no chart on it may be posted, or this build has no
    /// web app for the link to open (C-35).
    ///
    /// - Parameter device: what this device keeps of a tracker's Apple Health
    ///   link. A chart of figures that stay here is left out, and its tracker
    ///   named, as one off your profile is (C-87).
    func boardShare(_ board: DashboardRef, session: ShareSession?, now: Date,
                    device: (String) -> HealthDeviceEntry? = { _ in nil }) -> SharePayload? {
        guard !links.origin.isEmpty else { return nil }
        let seen = trackers.map { tracker in
            guard Self.staysOnDevice(tracker, device(tracker.uri)) else { return tracker }
            var held = tracker
            held.value["visibility"] = .string(TrackerVisibility.unlisted.rawValue)
            return held
        }
        return ShareBoard.boardSharePayload(board: board, widgets: widgets, trackers: seen, entriesByTracker: entriesByTracker,
                                            session: session, links: links, now: now, cal: clock.cal, locale: clock.locale,
                                            viewer: unitsViewer)
    }

    /// One saved chart as a post, by the same rules.
    func chartShare(_ chart: WidgetRef, session: ShareSession?, now: Date,
                    device: (String) -> HealthDeviceEntry? = { _ in nil }) -> SharePayload? {
        guard !links.origin.isEmpty, let uri = chart.widget.tracker, let tracker = trackers.first(where: { $0.uri == uri }),
              !Self.staysOnDevice(tracker, device(uri)) else { return nil }
        return ShareBoard.chartSharePayload(widget: chart, tracker: tracker, entries: entries(for: uri), session: session, links: links,
                                            now: now, cal: clock.cal, locale: clock.locale, viewer: unitsViewer)
    }

    private static func staysOnDevice(_ tracker: TrackerRef, _ entry: HealthDeviceEntry?) -> Bool {
        guard let (link, source) = HealthGate.effectiveLink(record: tracker.tracker.health, device: entry) else { return false }
        return !HealthGate.mayLeaveDevice(link: link, source: source, flags: .shipping)
    }
}
