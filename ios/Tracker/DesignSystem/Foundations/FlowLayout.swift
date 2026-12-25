// Things on lines, each line as full as it gets: chips, a card's foot, an empty
// state's buttons (docs/ios/port/10-design-system.md §9.6, §9.11; CSS's
// `flex-wrap`).

import SwiftUI

nonisolated struct FlowLayout: Layout {
    /// How a line that isn't full sits in the width.
    enum Lines: Sendable {
        case leading, center
        /// Its first at one edge and its last at the other
        /// (`justify-content: space-between`).
        case spread
    }

    var spacing: CGFloat = Space.s2
    /// Between lines; as `spacing` when `nil`.
    var lineSpacing: CGFloat?
    var lines: Lines = .leading
    /// What a line holds stands on its foot, not about its middle.
    var isOnFoot = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(subviews, in: proposal.width ?? .infinity)
        let natural = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + CGFloat(max(rows.count - 1, 0)) * (lineSpacing ?? spacing)
        // Lines that sit against both edges need the whole width.
        let width = proposal.width.flatMap { $0.isFinite && lines != .leading ? $0 : nil } ?? natural
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, in: bounds.width) {
            let spare = max(bounds.width - row.width, 0)
            var x = bounds.minX + (lines == .center ? spare / 2 : 0)
            let gap = spacing + (lines == .spread && row.items.count > 1 ? spare / CGFloat(row.items.count - 1) : 0)
            for item in row.items {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + row.height / (isOnFoot ? 1 : 2)), anchor: isOnFoot ? .bottomLeading : .leading,
                    proposal: ProposedViewSize(item.size))
                x += item.size.width + gap
            }
            y += row.height + (lineSpacing ?? spacing)
        }
    }

    private struct Row {
        var items: [(index: Int, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(_ subviews: Subviews, in width: CGFloat) -> [Row] {
        var rows: [Row] = []
        for (index, subview) in subviews.enumerated() {
            var size = subview.sizeThatFits(.unspecified)
            // One wider than the line wraps its own words.
            if size.width > width { size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if let last = rows.last, last.width + spacing + size.width <= width + 0.5 {
                rows[rows.count - 1].width += spacing + size.width
                rows[rows.count - 1].height = max(last.height, size.height)
                rows[rows.count - 1].items.append((index, size))
            } else {
                rows.append(Row(items: [(index, size)], width: size.width, height: size.height))
            }
        }
        return rows
    }
}

#Preview("FlowLayout") {
    VStack(alignment: .leading, spacing: Space.s6) {
        FlowLayout(spacing: 6) {
            ForEach(["Water 8 of 8", "Run 8.4 km", "Reading 1h 06m", "Meditate", "Mood"], id: \.self) {
                Text(verbatim: $0).type(.secondary).padding(Space.s2).background(Palette.fill, in: .rounded(Radius.chip))
            }
        }
        FlowLayout(spacing: Space.s3, lines: .spread) {
            Text(verbatim: "Back").type(.rowSm)
            Text(verbatim: "Later").type(.rowSm)
        }
    }
    .padding()
}
