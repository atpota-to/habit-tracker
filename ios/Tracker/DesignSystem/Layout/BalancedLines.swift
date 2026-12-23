// A headline broken into even lines (docs/ios/port/10-design-system.md §4.2,
// "Text wrapping"; the web's `text-wrap: balance`): the landing's, first run's
// questions, a check-in card's question and its hero's words.

import SwiftUI

/// CSS's `text-wrap: balance` for the one text in it: as many lines as its
/// width gives, in the narrowest measure that keeps to them, so the last line
/// is no shorter than it has to be.
nonisolated struct BalancedLines: Layout {
    /// The narrowest width, to half a point, at which `height` is no more than
    /// at `width`.
    static func narrowest(_ width: CGFloat, height: (CGFloat) -> CGFloat) -> CGFloat {
        let most = height(width)
        var (tooNarrow, fits) = (CGFloat.zero, width)
        while fits - tooNarrow > 0.5 {
            let middle = (tooNarrow + fits) / 2
            if height(middle) > most { tooNarrow = middle } else { fits = middle }
        }
        return fits
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let text = subviews.first else { return }
        let width = proposal.width ?? bounds.width
        let height = { text.sizeThatFits(ProposedViewSize(width: $0, height: nil)).height }
        // One line has nothing to even out, and a figure held to its line would
        // only shrink in a narrower measure.
        let isOneLine = height(width) <= height(.infinity)
        text.place(
            at: bounds.origin,
            proposal: ProposedViewSize(width: isOneLine ? width : Self.narrowest(width, height: height), height: nil))
    }
}
