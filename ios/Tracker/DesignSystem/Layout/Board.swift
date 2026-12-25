// The grid of tiles (docs/ios/port/10-design-system.md §9.2; the web's
// `Board.jsx`): as many equal columns as fit, never fewer than two, where a
// tile may take two. At the largest text sizes (§4.5) the columns widen with
// the text, down to one. One with more tiles than a few screens hold is a
// `LongBoard`, which keeps only the rows near the screen.

import SwiftUI
import TrackerKit

struct Board<Tiles: View>: View {
    private let label: String
    private let tiles: Tiles
    @BoardGrid private var grid: BoardLayout

    /// - Parameters:
    ///   - label: What it holds, usually its section's heading.
    ///   - minColumn: The least a column is wide, where more than two fit.
    ///   - tiles: Each as tall as its row: give a tile `maxHeight: .infinity`,
    ///     and `.boardSpan(2)` to one that takes two columns.
    init(label: String, minColumn: CGFloat = 220, @ViewBuilder tiles: () -> Tiles) {
        self.label = label
        _grid = BoardGrid(minColumn: minColumn)
        self.tiles = tiles()
    }

    var body: some View {
        grid { tiles }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: label))
    }
}

/// How many rows or tiles a page keeps whole. Scrolling costs a frame for each
/// that is kept, on the screen or not, so a page with more of them is lazy:
/// `ConceptList` by itself, a board by being a `LongBoard`.
nonisolated enum LongPage {
    static let over = 40
}

/// A page's sections, one under another. Where the page is long each is made as
/// it nears the screen: a lazy board or list in a stack that isn't lazy still
/// makes its first rows.
struct PageStack<Content: View>: View {
    let isLong: Bool
    var spacing: CGFloat = 0
    @ViewBuilder let content: Content

    var body: some View {
        if isLong {
            LazyVStack(alignment: .leading, spacing: spacing) { content }
        } else {
            VStack(alignment: .leading, spacing: spacing) { content }
        }
    }
}

/// The same grid for more tiles than a page keeps whole: a row is made as it
/// nears the screen. It is told what each tile spans, which it needs before the
/// tile is there to ask.
struct LongBoard<Item: Identifiable, Tile: View>: View {
    private let label: String
    private let items: [Item]
    private let spans: [Int]
    private let tile: (Item) -> Tile
    @BoardGrid private var grid: BoardLayout
    /// None until it was laid out once, as the least columns.
    @State private var width: CGFloat = 0

    /// - Parameters:
    ///   - items: One tile's worth each, in order.
    ///   - span: How many columns an item's tile takes, which its tile says too
    ///     (`.boardSpan(…)`).
    init(label: String, minColumn: CGFloat = 220, items: [Item], span: (Item) -> Int, @ViewBuilder tile: @escaping (Item) -> Tile) {
        self.label = label
        self.items = items
        spans = items.map(span)
        self.tile = tile
        _grid = BoardGrid(minColumn: minColumn)
    }

    var body: some View {
        let count = grid.count(in: width)
        LazyVStack(spacing: grid.gap) {
            ForEach(LongBoardRow.rows(items, spans: spans, columns: count)) { row in
                BoardLayout(columns: .exactly(count), gap: grid.gap) { ForEach(row.items, content: tile) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
    }
}

/// One row of a `LongBoard`, named for its first tile.
nonisolated struct LongBoardRow<Item: Identifiable>: Identifiable {
    let items: [Item]

    var id: Item.ID? { items.first?.id }

    static func rows(_ items: [Item], spans: [Int], columns: Int) -> [LongBoardRow] {
        var rows: [[Item]] = []
        for (item, slot) in zip(items, BoardLayout.slots(spans: spans, columns: columns)) {
            if slot.row == rows.count { rows.append([item]) } else { rows[slot.row].append(item) }
        }
        return rows.map(LongBoardRow.init)
    }
}

/// The grid of a board here: its gap by the layout, its columns by the text
/// size.
@propertyWrapper private struct BoardGrid: DynamicProperty {
    private let minColumn: CGFloat
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    init(minColumn: CGFloat) { self.minColumn = minColumn }

    var wrappedValue: BoardLayout {
        BoardLayout(
            columns: textSize.isAccessibilitySize ? .fitting(minColumn * textScale, least: 1) : .fitting(minColumn),
            gap: layout == .desktop ? 14 : 10)
    }
}

extension View {
    /// How many of a board's columns this tile takes.
    func boardSpan(_ columns: Int) -> some View { layoutValue(key: BoardSpan.self, value: columns) }
}

nonisolated struct BoardSpan: LayoutValueKey {
    static let defaultValue = 1
}

/// A CSS grid of equal columns whose rows are as tall as their tallest cell.
/// `LazyVGrid` has no cell of two columns.
nonisolated struct BoardLayout: Layout {
    enum Columns: Equatable, Sendable {
        /// As many at least this wide as fit, and `least` of them however
        /// narrow that makes them.
        case fitting(CGFloat, least: Int = 2)
        case exactly(Int)
    }

    var columns: Columns
    var gap: CGFloat

    /// Where a cell stands.
    struct Slot: Equatable {
        var row: Int
        var column: Int
        var span: Int
    }

    /// How many columns a width holds.
    func count(in width: CGFloat) -> Int {
        switch columns {
        case .exactly(let n): return max(n, 1)
        case .fitting(let minimum, let least):
            guard minimum > 0, width.isFinite else { return least }
            // A hair over, so that a width of exactly N columns holds them.
            return max(least, Int(((width + gap) / (minimum + gap) + 0.0001).rounded(.down)))
        }
    }

    /// Fills the rows in order. A cell too wide for what is left of its row
    /// starts the next one.
    static func slots(spans: [Int], columns: Int) -> [Slot] {
        var row = 0
        var column = 0
        return spans.map { span in
            let span = min(max(span, 1), columns)
            if column + span > columns {
                row += 1
                column = 0
            }
            defer { column += span }
            return Slot(row: row, column: column, span: span)
        }
    }

    /// The last width laid out, since SwiftUI asks for a size and then places
    /// the same one.
    struct Cache {
        fileprivate var width: CGFloat?
        fileprivate var slots: [Slot] = []
        fileprivate var heights: [CGFloat] = []
        fileprivate var column: CGFloat = 0
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let width = width(for: proposal, subviews)
        lay(out: subviews, in: width, &cache)
        return CGSize(
            width: width, height: cache.heights.reduce(0, +) + gap * CGFloat(max(cache.heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        guard !subviews.isEmpty else { return }
        lay(out: subviews, in: bounds.width, &cache)
        var tops: [CGFloat] = []
        var y = bounds.minY
        for height in cache.heights {
            tops.append(y)
            y += height + gap
        }
        for (subview, slot) in zip(subviews, cache.slots) {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(slot.column) * (cache.column + gap), y: tops[slot.row]),
                proposal: ProposedViewSize(width: cellWidth(slot, cache.column), height: cache.heights[slot.row]))
        }
    }

    /// The width offered; with none (a row that scrolls sideways), the least
    /// the columns ask for, or what the widest cell would like.
    private func width(for proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        if let width = proposal.width, width.isFinite { return max(width, 0) }
        switch columns {
        case .fitting(let minimum, let least): return minimum * CGFloat(least) + gap * CGFloat(least - 1)
        case .exactly(let n):
            let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
            return widest * CGFloat(max(n, 1)) + gap * CGFloat(max(n, 1) - 1)
        }
    }

    private func cellWidth(_ slot: Slot, _ column: CGFloat) -> CGFloat {
        column * CGFloat(slot.span) + gap * CGFloat(slot.span - 1)
    }

    private func lay(out subviews: Subviews, in width: CGFloat, _ cache: inout Cache) {
        guard cache.width != width else { return }
        let count = count(in: width)
        cache.width = width
        cache.column = max((width - gap * CGFloat(count - 1)) / CGFloat(count), 0)
        cache.slots = Self.slots(spans: subviews.map { $0[BoardSpan.self] }, columns: count)
        cache.heights = Array(repeating: 0, count: (cache.slots.last?.row ?? -1) + 1)
        for (subview, slot) in zip(subviews, cache.slots) {
            let size = subview.sizeThatFits(ProposedViewSize(width: cellWidth(slot, cache.column), height: nil))
            cache.heights[slot.row] = max(cache.heights[slot.row], size.height)
        }
    }
}

#Preview("Board") {
    ScrollView {
        Board(label: "Trackers") {
            ForEach(0..<7) { n in
                Text(verbatim: n == 2 ? "A tile of two columns" : "Tile \(n)")
                    .padding()
                    .frame(maxWidth: .infinity, minHeight: n == 1 ? 120 : 80, maxHeight: .infinity, alignment: .topLeading)
                    .background(TrackerLabel.allCases[n].palette.tint, in: .rounded(Radius.card))
                    .boardSpan(n == 2 ? 2 : 1)
            }
        }
        .padding()
    }
}
