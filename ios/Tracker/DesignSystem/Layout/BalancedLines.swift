// A headline broken into even lines (docs/ios/port/10-design-system.md §4.2,
// "Text wrapping"; the web's `text-wrap: balance`): the landing's, first run's
// questions, a check-in card's, and Home's next check-in.

import SwiftUI

/// CSS's `text-wrap: balance` for the one text in it: as many lines as its
/// width gives, in the narrowest measure that keeps to them, so the last line
/// is no shorter than it has to be.
nonisolated struct BalancedLines: Layout {
    /// The narrowest width, to half a point, at which `height` is no more than
    /// at `width`. Words that take one line have nothing to even out, and words
    /// held to one ("6 to go") are never cut to it.
    static func narrowest(_ width: CGFloat, oneLine: CGFloat = 0, height: (CGFloat) -> CGFloat) -> CGFloat {
        let most = height(width)
        if most <= oneLine + 0.5 || !width.isFinite { return width }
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
        // Asked how wide it could be, it has no measure to even out in.
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? bounds.width
        let width = Self.narrowest(offered, oneLine: text.sizeThatFits(.unspecified).height) {
            text.sizeThatFits(ProposedViewSize(width: $0, height: nil)).height
        }
        text.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: nil))
    }
}
