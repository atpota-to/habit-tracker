// Your own boards over the store (docs/ios/port/12-screens-trackers.md §5;
// `DashboardView.jsx`, `ChartSheet.jsx`, `BoardControls.jsx`): what each
// control writes, when the Undo is up, and where focus and the composer come
// after a sheet. The charts' figures, words and rules are TrackerKit's, tested
// there.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct DashboardViewModelTests {
    /// The `dashboards` account on Weekly review.
    @MainActor final class Desk {
        let container: AppContainer
        let model: DashboardViewModel
        let controls = BoardControlsViewModel()
        private let uri: String

        var store: TrackerStore { container.store }
        var now: Date { container.clock.now() }
        var board: DashboardRef { store.dashboardByUri(uri)! }
        var charts: [DashboardViewModel.Chart] { model.charts(on: board, now: now) }
        var headings: [String] { charts.map(\.tile.heading) }
        var toasts: [String] { container.toasts.toasts.filter { !$0.leaving }.map(\.message) }
        var sheet: ChartSheetViewModel { ChartSheetViewModel(board: model, dashboard: board, now: now) }
        var session: ShareSession { ShareSession(did: store.did, handle: "alex.bsky.social") }

        init(_ title: String = "Weekly review", _ more: String...) async throws {
            let words = ["Tracker", "-fixture", "dashboards", "-now", "2026-10-18T20:20"] + more
            let arguments = try #require(try PreviewArguments(launch: words))
            let container = AppContainer.preview(
                try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            self.container = container
            await container.start()
            for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            container.router.gate(.ready)
            let board = try #require(container.store.dashboards.first { Dashboard.boardName($0) == title })
            uri = board.uri
            model = DashboardViewModel(
                board: board, store: container.store, router: container.router, toasts: container.toasts, clock: container.clock)
            controls.bind(store: container.store, router: container.router, toasts: container.toasts)
        }

        func chart(_ heading: String) throws -> DashboardViewModel.Chart { try #require(charts.first { $0.tile.heading == heading }) }
        func tracker(_ name: String) throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == name }) }
        func undo() { container.toasts.toasts.last { !$0.leaving && $0.action != nil }?.action?.perform() }
    }

    // MARK: The charts

    @Test func theChartsInTheBoardsOrder() async throws {
        let desk = try await Desk()
        #expect(desk.headings == ["Run", "Mood", "Water", "Reading time", "Strength volume"])
        let figures = desk.charts.map { "\($0.tile.value) \($0.tile.unit)".trimmingCharacters(in: .whitespaces) }
        #expect(figures == ["163.4 km", "3.3", "393 glasses", "28h 28m", "47,287.5 kg"])
        #expect(desk.charts.allSatisfy { $0.hold == nil })
        #expect(desk.model.shown(desk.charts, query: " strength ").map(\.tile.heading) == ["Strength volume"])
        #expect(desk.model.shown(desk.charts, query: "zzz").isEmpty && desk.model.shown(desk.charts, query: "  ").count == 5)
    }

    /// Something logged elsewhere shows at once.
    @Test func aTileFollowsWhatIsLogged() async throws {
        let desk = try await Desk()
        let before = try desk.chart("Water").tile.value
        #expect(desk.store.logNumber(try desk.tracker("Water"), value: 1, op: .add, date: "2026-10-18").ok)
        let after = try desk.chart("Water").tile.value
        #expect(before == "393" && after == "394")
    }

    /// The phone's region changed and nothing else: its units are the account's.
    @Test func aTileIsInTheRegionsFigures() async throws {
        let desk = try await Desk("Weekly review", "-units", "metric"), clock = Abroad(desk.container.clock)
        let model = DashboardViewModel(
            board: desk.board, store: desk.store, router: desk.container.router, toasts: desk.container.toasts, clock: clock)
        func mood() -> String? { model.charts(on: desk.board, now: desk.now).first { $0.tile.heading == "Mood" }?.tile.value }
        #expect(mood() == "3.3")
        try clock.go(to: "Europe/London", locale: "de_DE")
        #expect(mood() == "3,3")
    }

    // MARK: Arrange

    @Test func arranging() async throws {
        let desk = try await Desk()
        desk.model.toggleArrange(charts: 5)
        #expect(desk.model.state.arranging)
        desk.model.move(try desk.chart("Run"), by: 1, on: desk.board, order: desk.charts.map(\.id))
        #expect(desk.headings == ["Mood", "Run", "Water", "Reading time", "Strength volume"])
        #expect(desk.model.state.said == "Run moved to 2 of 5.")
        // At the end already, nothing is written.
        let board = desk.board
        desk.model.move(try desk.chart("Strength volume"), by: 1, on: desk.board, order: desk.charts.map(\.id))
        #expect(desk.board == board)
        desk.model.drop(try desk.chart("Strength volume"), before: try desk.chart("Mood").id, on: desk.board, order: desk.charts.map(\.id))
        #expect(desk.headings == ["Strength volume", "Mood", "Run", "Water", "Reading time"])
        #expect(desk.model.state.said == "Strength volume moved to 1 of 5.")
        desk.container.router.trackersView.query = "run"
        desk.model.state.keepArranging(charts: 5, query: "run")
        #expect(!desk.model.state.arranging)
    }

    // MARK: The chart sheet

    @Test func changingAChart() async throws {
        let desk = try await Desk()
        let run = try desk.chart("Run")
        desk.model.open(run.widget, on: desk.board)
        let sheet = desk.sheet
        #expect(sheet.state.title == "Change the chart" && sheet.preview?.tile == run.tile && sheet.isReady && sheet.offersGoalLine)
        #expect(sheet.sharing(desk.session).offer == .ready)
        sheet.binding(\.type).wrappedValue = .line
        sheet.binding(\.title).wrappedValue = "Weekly km"
        // The picture is the draft's, and a post waits for it to be saved.
        #expect(sheet.preview?.tile.heading == "Weekly km" && sheet.preview?.tile.kindWord == "Line, each day")
        #expect(sheet.sharing(desk.session).offer == .held && desk.headings.first == "Run")
        desk.model.save(on: desk.board, now: desk.now)
        #expect(!desk.model.state.sheet.isOpen && desk.headings.first == "Weekly km" && desk.model.sheetClosed() == nil)
        // A name taken away puts the tracker's back.
        desk.model.open(try desk.chart("Weekly km").widget, on: desk.board)
        desk.sheet.binding(\.title).wrappedValue = ""
        desk.model.save(on: desk.board, now: desk.now)
        #expect(desk.headings.first == "Run")
    }

    @Test func whatIsOffYourProfileIsNotShared() async throws {
        let desk = try await Desk()
        desk.model.open(try desk.chart("Mood").widget, on: desk.board)
        #expect(desk.sheet.sharing(desk.session).offer
            == .locked("Mood is off your profile, so this chart isn’t shared to Bluesky."))
    }

    /// The first chart takes the empty board's button with it, so focus goes to
    /// the chart; after that the button stays.
    @Test func addingCharts() async throws {
        let desk = try await Desk("Garden")
        let garden = try desk.chart("Garden log")
        desk.store.deleteWidget(garden.widget)
        #expect(desk.charts.isEmpty)
        desk.model.add(to: desk.board, charts: 0)
        #expect(desk.sheet.state.title == "Add a chart" && desk.model.state.sheet.isOpen && desk.sheet.sharing(desk.session).offer == .hidden)
        desk.sheet.pick.wrappedValue = try desk.tracker("Water").uri
        desk.model.save(on: desk.board, now: desk.now)
        #expect(desk.headings == ["Water"] && desk.model.sheetClosed() == desk.charts.first?.id)
        desk.model.add(to: desk.board, charts: 1)
        desk.model.save(on: desk.board, now: desk.now)
        #expect(desk.charts.count == 2 && desk.model.sheetClosed() == nil)
    }

    @Test func aFullBoardTakesNoMore() async throws {
        let desk = try await Desk()
        desk.model.add(to: desk.board, charts: Dashboard.boardMaxCharts)
        #expect(!desk.model.state.sheet.isOpen && desk.toasts == ["A board holds 100 charts. Remove one to add another."])
    }

    // MARK: Remove, and its Undo

    @Test func removingAndUndo() async throws {
        let desk = try await Desk()
        let water = try desk.chart("Water")
        desk.model.open(water.widget, on: desk.board)
        desk.model.remove(water.widget, from: desk.board, now: desk.now)
        #expect(!desk.model.state.sheet.isOpen && desk.toasts == ["Removed Water"])
        #expect(desk.headings == ["Run", "Mood", "Reading time", "Strength volume"])
        // The chart now in its place.
        let inItsPlace = try desk.chart("Reading time").id
        #expect(desk.model.sheetClosed() == inItsPlace)
        desk.undo()
        #expect(desk.headings == ["Run", "Mood", "Water", "Reading time", "Strength volume"])
        let back = try desk.chart("Water")
        #expect(back.tile == water.tile)
    }

    /// The last chart leaves Add a chart, and its Undo may come from the list.
    @Test func removingTheOnlyChart() async throws {
        let desk = try await Desk("Garden")
        desk.model.remove(try desk.chart("Garden log").widget, from: desk.board, now: desk.now)
        #expect(desk.charts.isEmpty && desk.model.sheetClosed() == DashboardViewModel.add)
        desk.container.router.trackersView.openList()
        desk.undo()
        #expect(desk.headings == ["Garden log"])
    }

    /// A sheet over the board takes the Undo away, and so does the next one.
    @Test func aSheetTakesTheUndoAway() async throws {
        let desk = try await Desk()
        desk.model.remove(try desk.chart("Water").widget, from: desk.board, now: desk.now)
        desk.model.remove(try desk.chart("Mood").widget, from: desk.board, now: desk.now)
        #expect(desk.toasts == ["Removed Mood"])
        desk.model.open(try desk.chart("Run").widget, on: desk.board)
        #expect(desk.toasts.isEmpty)
        desk.model.state.sheet.close()
        desk.model.remove(try desk.chart("Run").widget, from: desk.board, now: desk.now)
        desk.controls.open(.rename(desk.board))
        #expect(desk.toasts.isEmpty)
    }

    // MARK: The board itself

    @Test func makingNamingAndDeleting() async throws {
        let desk = try await Desk()
        desk.controls.open(.new)
        desk.controls.write(.create(title: "Strength block"))
        let made = try #require(desk.store.dashboards.first { Dashboard.boardName($0) == "Strength block" })
        #expect(desk.container.router.trackersView.boardKey == made.rkey && !desk.controls.isSheetUp)
        #expect(desk.controls.closed() && !desk.controls.closed())
        desk.controls.open(.rename(made))
        desk.controls.write(.rename(made, title: "Strength"))
        #expect(desk.store.dashboardByUri(made.uri).map(Dashboard.boardName) == "Strength" && !desk.controls.closed())
        let charts = desk.store.widgets.count
        desk.controls.open(.delete(desk.board, charts: 5))
        desk.controls.delete(desk.board)
        #expect(desk.container.router.trackersView.boardKey == Dashboard.defaultBoard && desk.controls.closed())
        #expect(desk.store.widgets.count == charts - 5)
    }

    // MARK: Sharing

    /// The composer opens once the sheet has gone, on the saved chart.
    @Test func sharingAChartAndABoard() async throws {
        let desk = try await Desk()
        let overlays = desk.container.router.overlays
        desk.model.open(try desk.chart("Run").widget, on: desk.board)
        let post = try #require(desk.sheet.sharing(desk.session).post)
        #expect(post.message.contains("163.4 km") && post.ogImageUrl.contains("/api/og?"))
        desk.model.share(post)
        #expect(!desk.model.state.sheet.isOpen && overlays.presented == nil)
        #expect(desk.model.sheetClosed() == nil)
        guard case .compose(let opened)? = overlays.presented?.payload else { Issue.record("the composer"); return }
        #expect(opened == post)

        let board = try #require(desk.model.post(desk.board, charts: desk.charts, session: desk.session, now: desk.now))
        #expect(board.message.hasPrefix("Weekly review:\nRun: 163.4 km") && board.omitted == ["Mood"])
        // The figures follow what is logged.
        #expect(desk.store.logNumber(try desk.tracker("Water"), value: 1, op: .add, date: "2026-10-18").ok)
        let after = try #require(desk.model.post(desk.board, charts: desk.charts, session: desk.session, now: desk.now))
        #expect(board.message.contains("393") && after.message.contains("394"))
    }

    // MARK: The calendar's cells

    /// The web's: at most 18 points a week, 3 between, and square.
    @Test func theCalendarsGrid() {
        #expect(HeatmapGrid.width(weeks: 13, in: 346) == 234 && HeatmapGrid.width(weeks: 13, in: 200) == 200)
        let grid = HeatmapGrid(weeks: 13, width: 234)
        #expect(abs(grid.cell - (234 - 36) / 13) < 0.001 && grid.gap == 3)
        #expect(abs(grid.cell(week: 12, day: 6).maxX - 234) < 0.001 && abs(grid.cell(week: 12, day: 6).maxY - grid.height) < 0.001)
        // Four years on a phone still has cells to see.
        let long = HeatmapGrid(weeks: 208, width: 346)
        #expect(long.cell > 1 && abs(long.cell(week: 207, day: 0).maxX - 346) < 0.001)
    }
}
