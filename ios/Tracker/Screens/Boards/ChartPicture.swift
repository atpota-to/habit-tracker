// One board chart's drawing (docs/ios/port/12-screens-trackers.md §5.7;
// `ChartPicture.jsx`): a line, bars, a calendar or a split on the tracker's
// tint, as `Dashboard.widgetTile` chose, with the goal as a dashed line across
// it.

import SwiftUI
import TrackerKit

struct ChartPicture: View {
    let drawing: WidgetDrawing
    /// What it shows, in words.
    let words: String
    let height: CGFloat

    var body: some View {
        switch drawing {
        case .line(let values, let min, let max, let goalTop):
            TrendLine(values: values, min: min, max: max, height: height, label: words).goalLine(goalTop)
        case .bars(let values, let max, let goalTop, let labels):
            MiniBars(values: values, longLabels: labels, max: max, height: height, label: words).goalLine(goalTop)
        case .heatmap(let columns): HeatmapView(columns: columns, words: words)
        case .split(let segments): HBar(segments: segments, label: words.isEmpty ? nil : words)
        }
    }
}

private extension View {
    /// The goal, `top` percent of the way down.
    @ViewBuilder func goalLine(_ top: Double?) -> some View {
        if let top { overlay { GoalLine(top: top) } } else { self }
    }
}

private struct GoalLine: View {
    let top: Double
    @Environment(\.trackerLabel) private var label

    var body: some View {
        GeometryReader { box in
            let y = box.size.height * top / 100 + Self.width / 2
            Path { line in
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: box.size.width, y: y))
            }
            .stroke(label.palette.ink, style: StrokeStyle(lineWidth: Self.width, dash: [Self.dash, Self.gap(across: box.size.width)]))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let width: CGFloat = 2
    private static let dash: CGFloat = 6

    /// The gap nearest 4 that ends the line on a whole dash, as a browser's
    /// dashed border does.
    private static func gap(across length: CGFloat) -> CGFloat {
        let count = ((length + 4) / (dash + 4)).rounded()
        return count > 1 ? (length - count * dash) / (count - 1) : 4
    }
}

// MARK: - The calendar

/// Week columns, Monday at the top; a day's shade is its step against the
/// busiest one.
struct HeatmapView: View {
    let columns: HeatmapColumns
    let words: String
    @Environment(\.trackerLabel) private var label

    var body: some View {
        HeatmapFrame(weeks: columns.weeks) {
            Canvas { context, size in
                let grid = HeatmapGrid(weeks: columns.weeks, width: size.width - 2 * Self.ring)
                context.translateBy(x: Self.ring, y: Self.ring)
                for (week, days) in columns.cols.enumerated() {
                    for (day, cell) in days.enumerated() { draw(cell, in: grid.cell(week: week, day: day), context) }
                }
            }
            // Today's ring stands outside its cell, so past the grid's edge.
            .padding(-Self.ring)
        }
        .chartElement(words)
    }

    private static let ring: CGFloat = 1.5
    private static let corner: CGFloat = 3

    private func draw(_ cell: HeatmapCell, in box: CGRect, _ context: GraphicsContext) {
        let shape = Path(roundedRect: box, cornerRadius: min(Self.corner, box.width / 2), style: .continuous)
        if cell.future {
            let inside = Path(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerRadius: min(Self.corner - 0.5, box.width / 2), style: .continuous)
            context.stroke(inside, with: .color(label.palette.mark.opacity(0.25)), lineWidth: 1)
        } else {
            context.fill(shape, with: .color(shade(cell.step)))
        }
        if cell.today {
            let out = Self.ring / 2
            let round = Path(roundedRect: box.insetBy(dx: -out, dy: -out), cornerRadius: Self.corner + out, style: .continuous)
            context.stroke(round, with: .color(Palette.ink), lineWidth: Self.ring)
        }
    }

    /// Soft, mid, halfway from mid to mark, then mark: stronger each step in
    /// both themes, which the solid isn't.
    private func shade(_ step: Int?) -> Color {
        let palette = label.palette
        return switch step {
        case 1: palette.soft
        case 2: palette.mid
        case 3: .cssMix(palette.mid, 0.5, palette.mark)
        case 4: palette.mark
        default: palette.soft.opacity(0.45)
        }
    }
}

/// Where a calendar's days stand: square cells 3 apart, at most 18 points a
/// week. A long one on a phone narrows its gaps before its cells.
nonisolated struct HeatmapGrid: Equatable {
    let cell: CGFloat
    let gap: CGFloat

    init(weeks: Int, width: CGFloat) {
        let weeks = CGFloat(max(weeks, 1)), width = max(width, 0)
        gap = min(3, width / weeks * 0.3)
        cell = max((width - gap * (weeks - 1)) / weeks, 0)
    }

    var height: CGFloat { cell * 7 + gap * 6 }

    func cell(week: Int, day: Int) -> CGRect {
        CGRect(x: CGFloat(week) * (cell + gap), y: CGFloat(day) * (cell + gap), width: cell, height: cell)
    }

    /// As wide as it is drawn in a space.
    static func width(weeks: Int, in space: CGFloat?) -> CGFloat {
        let most = CGFloat(max(weeks, 1)) * 18
        return min(space ?? most, most)
    }
}

/// The calendar's size, which follows from its width.
private nonisolated struct HeatmapFrame: Layout {
    let weeks: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = HeatmapGrid.width(weeks: weeks, in: proposal.width)
        return CGSize(width: width, height: HeatmapGrid(weeks: weeks, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

#Preview("ChartPicture") {
    let days = (0..<91).map { n in
        HeatmapCell(key: "\(n)", value: nil, today: n == 87, future: n > 87, step: n < 40 ? nil : n % 5 == 0 ? nil : n % 5)
    }
    let weeks = stride(from: 0, to: 91, by: 7).map { Array(days[$0..<$0 + 7]) }
    VStack(alignment: .leading, spacing: Space.s4) {
        ChartPicture(drawing: .line(values: [3, 4, 2, 5, 4, 3], min: 1, max: 5, goalTop: 30), words: "Line of each day", height: 56)
        ChartPicture(drawing: .bars(values: [nil, 12, 20, 24, 16], max: 24, goalTop: 17, labels: []), words: "Each week", height: 56)
        ChartPicture(drawing: .heatmap(HeatmapColumns(cols: weeks, top: 4)), words: "Calendar of 13 weeks", height: 56)
    }
    .padding(Space.s4)
    .background(TrackerLabel.slate.palette.tint)
    .trackerLabel(.slate)
}
