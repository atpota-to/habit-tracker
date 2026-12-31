// The landing's board (docs/ios/port/11-screens-home-checkin.md §10.1;
// `Landing.module.css#.board`): a CSS grid of equal columns whose cells may
// take two columns, and two rows, each row at least as tall as a large tile on
// iPad. `BoardLayout` has no cell of two rows.

import SwiftUI

nonisolated struct LandingBoardLayout: Layout {
    /// How many columns and rows a cell takes.
    struct Span: Equatable, Sendable {
        var columns = 1
        var rows = 1
    }

    /// The most there is room for: half as many where one would be narrower
    /// than `leastColumn` (an iPad's window made narrow).
    var columns: Int
    var leastColumn: CGFloat = 0
    var gap: CGFloat
    /// The least a row is tall.
    var minRow: CGFloat = 0

    /// Where a cell stands: its first row and column.
    struct Slot: Equatable {
        var row: Int
        var column: Int
        var span: Span
    }

    /// CSS's own placing: each cell goes in the first place after the last
    /// one's that has room for all of it.
    static func slots(_ spans: [Span], columns: Int) -> [Slot] {
        var taken: Set<[Int]> = []
        var row = 0, column = 0
        return spans.map { span in
            // One as wide as the board has nothing beside it to be as tall as.
            let span = Span(columns: min(max(span.columns, 1), columns), rows: span.columns >= columns ? 1 : max(span.rows, 1))
            func cells() -> [[Int]] {
                (row..<row + span.rows).flatMap { r in (column..<column + span.columns).map { [r, $0] } }
            }
            while column + span.columns > columns || !taken.isDisjoint(with: cells()) {
                column += 1
                if column + span.columns > columns { (row, column) = (row + 1, 0) }
            }
            taken.formUnion(cells())
            return Slot(row: row, column: column, span: span)
        }
    }

    /// As tall as the tallest cell of one row in each; then a cell of two that
    /// still doesn't fit makes its rows taller, evenly.
    static func rowHeights(_ slots: [Slot], _ heights: [CGFloat], gap: CGFloat, minRow: CGFloat) -> [CGFloat] {
        var rows = Array(repeating: minRow, count: slots.map { $0.row + $0.span.rows }.max() ?? 0)
        let cells = zip(slots, heights).sorted { $0.0.span.rows < $1.0.span.rows }
        for (slot, height) in cells {
            let range = slot.row..<slot.row + slot.span.rows
            let short = height - rows[range].reduce(0, +) - gap * CGFloat(slot.span.rows - 1)
            if short > 0 { for row in range { rows[row] += short / CGFloat(slot.span.rows) } }
        }
        return rows
    }

    func columns(in width: CGFloat) -> Int {
        columns > 1 && column(in: width, of: columns) < leastColumn ? columns / 2 : columns
    }

    private func column(in width: CGFloat, of columns: Int) -> CGFloat {
        max((width - gap * CGFloat(columns - 1)) / CGFloat(columns), 0)
    }

    private func width(of span: Span, _ column: CGFloat) -> CGFloat {
        column * CGFloat(span.columns) + gap * CGFloat(span.columns - 1)
    }

    /// The last width laid out: SwiftUI asks for a size and then places the same one.
    struct Cache {
        fileprivate var width: CGFloat?
        fileprivate var slots: [Slot] = []
        fileprivate var rows: [CGFloat] = []
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    private func lay(out subviews: Subviews, in width: CGFloat, _ cache: inout Cache) {
        guard cache.width != width else { return }
        let columns = columns(in: width), column = column(in: width, of: columns)
        let slots = Self.slots(subviews.map { $0[LandingBoardSpan.self] }, columns: columns)
        let heights = zip(subviews, slots).map { subview, slot in
            subview.sizeThatFits(ProposedViewSize(width: self.width(of: slot.span, column), height: nil)).height
        }
        cache = Cache(width: width, slots: slots, rows: Self.rowHeights(slots, heights, gap: gap, minRow: minRow))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? max($0, 0) : 0 } ?? 0
        lay(out: subviews, in: width, &cache)
        return CGSize(width: width, height: cache.rows.reduce(0, +) + gap * CGFloat(max(cache.rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        lay(out: subviews, in: bounds.width, &cache)
        let column = column(in: bounds.width, of: columns(in: bounds.width))
        for (subview, slot) in zip(subviews, cache.slots) {
            let above = cache.rows[..<slot.row].reduce(0, +) + gap * CGFloat(slot.row)
            let height = cache.rows[slot.row..<slot.row + slot.span.rows].reduce(0, +) + gap * CGFloat(slot.span.rows - 1)
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(slot.column) * (column + gap), y: bounds.minY + above),
                proposal: ProposedViewSize(width: width(of: slot.span, column), height: height))
        }
    }
}

nonisolated struct LandingBoardSpan: LayoutValueKey {
    static let defaultValue = LandingBoardLayout.Span()
}

extension View {
    /// How many of the landing board's columns and rows this cell takes.
    func landingSpan(columns: Int, rows: Int = 1) -> some View {
        layoutValue(key: LandingBoardSpan.self, value: LandingBoardLayout.Span(columns: columns, rows: rows))
    }
}

#Preview("LandingBoard") {
    LandingBoardLayout(columns: 4, gap: 14, minRow: 60) {
        ForEach(0..<10) { n in
            Text(verbatim: "\(n)").frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.sunken)
                .landingSpan(columns: [0, 7].contains(n) ? 2 : 1, rows: [0, 7].contains(n) ? 2 : 1)
        }
    }
    .padding()
}
