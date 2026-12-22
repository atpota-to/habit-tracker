// The parts of a row beside each other (docs/ios/port/10-design-system.md §9.6
// ListRow, §9.11 CheckinCard and CheckinQueue): a value at its end never
// squeezes the words before it past a share of the row, CSS's `max-width: 55%`.
//
//     RowLayout(gap: Space.s3) {
//         icon
//         words.layoutValue(key: RowPart.self, value: .words)
//         figure.layoutValue(key: RowPart.self, value: .value)
//     }

import SwiftUI

/// What a row's parts are to `RowLayout`.
nonisolated enum RowPart: LayoutValueKey {
    case fixed
    /// The words, which take what is left.
    case words
    /// At its own width, and at most a share of the row's.
    case value

    static let defaultValue = RowPart.fixed
}

/// A row's parts beside each other, centred: the value's room is measured
/// against the whole row, which an `HStack` can't say.
nonisolated struct RowLayout: Layout {
    var gap: CGFloat
    /// How much of the row the value may take before it wraps, or is cut.
    var valueShare = 0.55

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = sizes(proposal.width, subviews)
        let natural = sizes.map(\.width).reduce(0, +) + gap * CGFloat(max(subviews.count - 1, 0))
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? natural
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, size) in zip(subviews, sizes(bounds.width, subviews)) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(size))
            x += size.width + gap
        }
    }

    private func sizes(_ offered: CGFloat?, _ subviews: Subviews) -> [CGSize] {
        guard let width = offered, width.isFinite else { return subviews.map { $0.sizeThatFits(.unspecified) } }
        var taken = gap * CGFloat(max(subviews.count - 1, 0))
        var sizes = subviews.map { subview -> CGSize in
            switch subview[RowPart.self] {
            case .words: return .zero
            case .value:
                let natural = subview.sizeThatFits(.unspecified)
                let most = width * valueShare
                let size = natural.width > most
                    ? subview.sizeThatFits(ProposedViewSize(width: most, height: nil)) : natural
                taken += size.width
                return size
            case .fixed:
                let size = subview.sizeThatFits(.unspecified)
                taken += size.width
                return size
            }
        }
        for i in subviews.indices where subviews[i][RowPart.self] == .words {
            let room = max(width - taken, 0)
            sizes[i] = CGSize(
                width: room, height: subviews[i].sizeThatFits(ProposedViewSize(width: room, height: nil)).height)
        }
        return sizes
    }
}
