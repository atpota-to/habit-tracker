// One of your boards on the Board screen (docs/ios/port/12-screens-trackers.md
// §5.3; artboards D5, DD3; `DashboardView.jsx`): its charts as tiles, Add a
// chart, Arrange, and each chart's own Edit, which also removes it, with Undo.
// The header's search narrows the charts by their name or their tracker's.

import SwiftUI
import TrackerKit

struct DashboardView: View {
    let dashboard: DashboardRef
    /// The minute its figures are worked out for: the screen's, so nothing
    /// round a tile here hides how many columns it takes.
    let now: Date
    let controls: BoardControlsViewModel
    let isAtPicker: AccessibilityFocusState<Bool>.Binding
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(\.storeClock) private var clock

    var body: some View {
        DashboardCharts(
            dashboard: dashboard, now: now, controls: controls, isAtPicker: isAtPicker,
            model: DashboardViewModel(board: dashboard, store: store, router: router, toasts: toasts, clock: clock, health: health))
    }
}

private struct DashboardCharts: View {
    let dashboard: DashboardRef
    let now: Date
    let controls: BoardControlsViewModel
    let isAtPicker: AccessibilityFocusState<Bool>.Binding
    /// The first one made is kept: another board is told to it, so a sheet
    /// going away does so over the board it was opened on.
    @State var model: DashboardViewModel
    @AccessibilityFocusState private var focus: DashboardViewModel.Focus?
    @Environment(AppRouter.self) private var router
    @Environment(AuthSession.self) private var auth
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout

    /// Past the free limit (D-43): no Add, Arrange or Edit.
    private var isViewOnly: Bool { dashboard.overLimit != nil }

    var body: some View {
        let charts = model.charts(on: dashboard, now: now), query = router.trackersView.query
        let shown = model.shown(charts, query: query)
        VStack(alignment: .leading, spacing: 0) {
            tools(charts, query: query)
            if isViewOnly {
                LimitNote(LimitsWords.boardReadOnly(store.room.limits?.boards ?? 0))
                    .padding(EdgeInsets(top: Space.s2, leading: 6, bottom: Space.s1, trailing: 6))
            }
            content(charts, shown, query: query)
            if layout == .phone, !charts.isEmpty, !model.state.arranging, !isViewOnly { add(charts.count).padding(.top, Space.s4) }
        }
        .onChange(of: dashboard.uri) { _, uri in model.state.show(uri) }
        .onChange(of: isViewOnly) { _, isViewOnly in if isViewOnly, model.state.arranging { model.toggleArrange(charts: charts.count) } }
        .onChange(of: charts.count) { _, count in model.state.keepArranging(charts: count, query: query) }
        .onChange(of: query) { _, query in model.state.keepArranging(charts: charts.count, query: query) }
        .sheet(isPresented: Binding { model.state.sheet.isOpen } set: { if !$0 { model.state.sheet.close() } }) {
            if let next = model.sheetClosed() { focus = next }
        } content: {
            ChartSheet(model: ChartSheetViewModel(board: model, dashboard: dashboard, now: now))
        }
    }

    // MARK: The tools

    private func tools(_ charts: [DashboardViewModel.Chart], query: String) -> some View {
        BoardToolsRow {
            BoardPicker(isHeard: isAtPicker)
            if layout == .desktop, !charts.isEmpty, !isViewOnly { add(charts.count) }
            HStack(spacing: Space.s2) {
                if !isViewOnly, BoardChartsState.canArrange(charts: charts.count, query: query) {
                    Button(model.state.arranging ? "Done" : "Arrange") { model.toggleArrange(charts: charts.count) }
                        .buttonStyle(.concept(.text, size: .sm))
                }
                BoardMenu(
                    dashboard: dashboard, charts: charts.count,
                    post: model.post(dashboard, charts: charts, session: session, now: now), controls: controls)
            }
        }
    }

    private var session: ShareSession? { auth.session.map { ShareSession(did: $0.did, handle: $0.handle) } }

    private func add(_ charts: Int, size: ButtonSize = .sm) -> some View {
        Button("Add a chart") { model.add(to: dashboard, charts: charts) }
            .buttonStyle(.concept(.secondary, size: size, icon: .plus, waits: BoardChartsState.fullWords(charts: charts) != nil))
            .accessibilityFocused($focus, equals: DashboardViewModel.add)
    }

    // MARK: The charts

    @ViewBuilder private func content(
        _ charts: [DashboardViewModel.Chart], _ shown: [DashboardViewModel.Chart], query: String
    ) -> some View {
        if charts.isEmpty {
            EmptyState(title: BoardChartsState.emptyTitle(dashboard)) { if !isViewOnly { add(0, size: .lg) } }.padding(.top, Space.s4)
        } else if shown.isEmpty {
            EmptyState(
                title: BoardChartsState.noMatchTitle, message: BoardChartsState.noMatchText(query: query, dashboard), live: true
            ) {
                Button(DesignStrings.clearSearch) { router.trackersView.query = "" }.buttonStyle(.concept(.secondary))
            }
            .padding(.top, Space.s4)
        } else if model.state.arranging {
            ArrangeList(model: model, dashboard: dashboard, charts: charts, focus: $focus).padding(.top, Space.s3)
        } else {
            let spans = layout == .phone ? Dashboard.phoneSpans(shown.map(\.tile.wide)) : shown.map { $0.tile.deskWide ? 2 : 1 }
            Board(label: Dashboard.boardName(dashboard)) {
                ForEach(Array(zip(shown, spans)), id: \.0.id) { chart, span in
                    WidgetTileView(chart: chart, span: span, edit: isViewOnly ? nil : edit(chart))
                }
            }
            .padding(.top, Space.s3)
        }
    }

    private func edit(_ chart: DashboardViewModel.Chart) -> TileAction {
        TileAction(
            label: "Edit the chart \(chart.tile.heading)", icon: .edit, focus: .init(on: $focus, id: chart.id)
        ) { model.open(chart.widget, on: dashboard) }
    }
}
