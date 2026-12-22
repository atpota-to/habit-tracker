// Boards and their charts (docs/ios/port/02-store.md §1.12, §3.4;
// `src/state/trackerStore.js#createDashboard`, `#createWidget` and their
// neighbours).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct DashboardStoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static let run = V.uri("number", "run"), pulse = V.uri(in: V.personal, "number", "pulse")
    static let now: JSONValue = "2026-10-18T19:20:00.000Z"

    private func order(_ board: RepoRecord) -> [String] { store.widgetsForDashboard(board.uri).map(\.rkey) }

    @Test func aBoard() async throws {
        await world.signInThenOffline()
        let week = try #require(store.createDashboard(["title": "Week"]))
        #expect(week.value == ["$type": .string(TrackerCollection.dashboard.nsid), "visibility": "unlisted", "title": "Week", "widgets": [],
                               "createdAt": Self.now, "updatedAt": Self.now])
        #expect(world.sent(week) == week.value && store.dashboardByUri(week.uri) == week)
        let line = try #require(store.createWidget(dashboardUri: week.uri, fields: ["tracker": .string(Self.run), "type": "line", "config": ["rangeDays": 30]]))
        #expect(line.value == ["$type": .string(TrackerCollection.dashboardWidget.nsid), "dashboard": .string(week.uri), "tracker": .string(Self.run),
                               "type": "line", "config": ["rangeDays": 30], "createdAt": Self.now, "updatedAt": Self.now])
        let bar = try #require(store.createWidget(dashboardUri: week.uri, fields: ["tracker": .string(Self.run), "type": "bar"]))
        #expect(order(week) == [line.rkey, bar.rkey] && world.sent(line) == line.value)
        #expect(world.sent(week)?["widgets"] == [.string(line.uri), .string(bar.uri)])

        store.reorderWidgets(week, orderedUris: [bar.uri, "at://gone", line.uri])
        #expect(order(week) == [bar.rkey, line.rkey] && store.dashboardByUri(week.uri)?.value["title"] == "Week")
        store.updateDashboard(week, ["title": .set("Month")])
        #expect(store.dashboardByUri(week.uri)?.value["title"] == "Month" && order(week).count == 2, "from the store's copy, not the caller's")
        store.updateWidget(line, ["type": .set("area"), "config": .remove])
        #expect(world.sent(line)?["type"] == "area" && world.sent(line)?["config"] == nil && world.sent(line)?["tracker"] == .string(Self.run))
        store.deleteWidget(bar)
        #expect(order(week) == [line.rkey] && world.sent(week)?["widgets"] == ["at://gone", .string(line.uri)])
        #expect(world.queuedKeys.contains("delete dashboard.widget/\(bar.rkey)"))
    }

    /// The board goes with every chart on it: those it lists, and those that
    /// only name it.
    @Test func aBoardDeleted() async throws {
        await world.signInThenOffline()
        let week = try #require(store.createDashboard(["title": "Week"])), other = try #require(store.createDashboard(["title": "Other"]))
        let line = try #require(store.createWidget(dashboardUri: week.uri, fields: ["type": "line"]))
        let stray = try #require(store.createWidget(dashboardUri: week.uri, fields: ["type": "bar"]))
        let kept = try #require(store.createWidget(dashboardUri: other.uri, fields: ["type": "stat"]))
        store.reorderWidgets(week, orderedUris: [line.uri])
        store.deleteDashboard(week)
        #expect(store.dashboards.map(\.uri) == [other.uri] && store.widgets.map(\.uri) == [kept.uri])
        #expect(Set(world.queued.filter { $0.type == .delete }.map(\.rkey)) == [week.rkey, line.rkey, stray.rkey])
        #expect(store.widgetsForDashboard(week.uri).isEmpty)
    }

    /// A public record naming a tracker kept in a space would publish both.
    @Test func neverOneOfASpace() async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let week = try #require(store.createDashboard())
        #expect(store.createWidget(dashboardUri: week.uri, fields: ["tracker": .string(Self.pulse)]) == nil)
        let line = try #require(store.createWidget(dashboardUri: week.uri, fields: ["tracker": .string(Self.run)]))
        let queued = world.queued
        store.updateWidget(line, ["tracker": .set(.string(Self.pulse))])
        #expect(world.queued == queued && store.widgets == [line])
        #expect(world.messages == [LeakRefusal.widget.message, LeakRefusal.widget.message])
    }
}
