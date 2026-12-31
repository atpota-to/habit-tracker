// The parts of a row beside each other (docs/ios/port/10-design-system.md §9.6
// ListRow, §9.11 CheckinCard and CheckinQueue): a value at its end never
// squeezes the words before it past a share of the row, CSS's `max-width: 55%`,
// nor breaks one of them.
//
//     RowLayout(gap: Space.s3) {
//         icon
//         words.layoutValue(key: RowPart.self, value: .words)
//         Text(verbatim: BalancedLines.stacked(title)).type(.row).rowMeasure()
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
    /// The words one over another, only measured: the value leaves room for the
    /// widest of them.
    case measure

    static let defaultValue = RowPart.fixed
}

extension View {
    /// `BalancedLines.stacked` words, in the type of the row's own.
    func rowMeasure() -> some View { hidden().layoutValue(key: RowPart.self, value: .measure) }
}

/// A row's parts beside each other, centred: the value's room is measured
/// against the whole row, which an `HStack` can't say.
nonisolated struct RowLayout: Layout {
    var gap: CGFloat
    /// How much of the row the value may take before it wraps, or is cut.
    var valueShare = 0.55

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = sizes(proposal.width, subviews)
        let natural = sizes.map(\.width).reduce(0, +) + gaps(subviews)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? natural
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, size) in zip(subviews, sizes(bounds.width, subviews)) {
            if subview[RowPart.self] == .measure {
                subview.place(at: bounds.origin, proposal: .zero)
                continue
            }
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(size))
            x += size.width + gap
        }
    }

    private func gaps(_ subviews: Subviews) -> CGFloat {
        gap * CGFloat(max(subviews.count { $0[RowPart.self] != .measure } - 1, 0))
    }

    /// The most the value may take: its share, or less where that would break a
    /// word before it. A third of their room is the value's whatever the word.
    private func most(_ width: CGFloat, _ subviews: Subviews) -> CGFloat {
        let share = width * valueShare
        let word = subviews.filter { $0[RowPart.self] == .measure }.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        guard word > 0 else { return share }
        let fixed = subviews.filter { $0[RowPart.self] == .fixed }.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
        let room = max(width - fixed - gaps(subviews), 0)
        return min(share, room - min(word.rounded(.up), room * 2 / 3))
    }

    private func sizes(_ offered: CGFloat?, _ subviews: Subviews) -> [CGSize] {
        guard let width = offered, width.isFinite else {
            return subviews.map { $0[RowPart.self] == .measure ? .zero : $0.sizeThatFits(.unspecified) }
        }
        var taken = gaps(subviews)
        var sizes = subviews.map { subview -> CGSize in
            switch subview[RowPart.self] {
            case .words, .measure: return .zero
            case .value:
                let natural = subview.sizeThatFits(.unspecified)
                let most = most(width, subviews)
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
