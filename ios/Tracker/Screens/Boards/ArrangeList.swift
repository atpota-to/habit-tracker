// Arrange (docs/ios/port/12-screens-trackers.md §5.5; `ArrangeList.jsx`): the
// board's charts as rows, moved with their buttons or dragged. What moved is
// spoken, with where it went.

import SwiftUI
import TrackerKit

struct ArrangeList: View {
    let model: DashboardViewModel
    let dashboard: DashboardRef
    let charts: [DashboardViewModel.Chart]
    let focus: AccessibilityFocusState<DashboardViewModel.Focus?>.Binding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let order = charts.map(\.id)
        VStack(spacing: 0) {
            ForEach(charts) { chart in
                let index = order.firstIndex(of: chart.id) ?? 0, isLast = index == order.count - 1
                ArrangeRow(chart: chart, isFirst: index == 0, isLast: isLast, focus: focus) { dir in
                    model.move(chart, by: dir, on: dashboard, order: order)
                } edit: {
                    model.open(chart.widget, on: dashboard)
                }
                .hairline(.bottom, isLast ? .clear : Palette.rule)
            }
            .reorderable()
        }
        .reorderContainer(for: DashboardViewModel.Chart.self) { change in
            guard let uri = change.sources.first, let chart = charts.first(where: { $0.id == uri }) else { return }
            model.drop(chart, before: change.destination.position.next, on: dashboard, order: order)
        }
        .animation(reduceMotion ? nil : Motion.card, value: order)
        .frame(maxWidth: 760, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Charts on \(Dashboard.boardName(dashboard)), in order"))
    }
}

private struct ArrangeRow: View {
    let chart: DashboardViewModel.Chart
    let isFirst: Bool
    let isLast: Bool
    let focus: AccessibilityFocusState<DashboardViewModel.Focus?>.Binding
    let move: (Int) -> Void
    let edit: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let heading = chart.tile.heading
        // At the largest text the buttons go under the name.
        let arrangement = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s3))
        arrangement {
            HStack(spacing: Space.s3) {
                RowIcon(
                    mark: chart.tracker.map { LeadMark.emoji(TrackerGlyph.emoji(for: $0)) } ?? .icon(.alert),
                    color: chart.tracker.map { TrackerLabels.colorIdOf($0) } ?? .grey)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: heading).type(.row, weight: .heavy).foregroundStyle(Palette.ink)
                    Text(verbatim: BoardChartsState.arrangeMeta(chart.tile, tracker: chart.tracker))
                        .type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                // Before its buttons, which small text leaves taller than it.
                .accessibilitySortPriority(1)
            }
            HStack(spacing: 2) {
                mover("Move \(heading) up", by: -1, isOff: isFirst).rotationEffect(.degrees(180))
                mover("Move \(heading) down", by: 1, isOff: isLast)
                Button("Edit", action: edit)
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .accessibilityLabel(Text(verbatim: "Edit \(heading)"))
                    .accessibilityFocused(focus, equals: chart.id)
            }
        }
        .accessibilityElement(children: .contain)
        .padding(.vertical, Space.s2)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
    }

    private func mover(_ label: String, by dir: Int, isOff: Bool) -> some View {
        IconButton(label: label, icon: .chevronDown, variant: .bare, iconSize: 18) { move(dir) }.disabled(isOff)
    }
}
